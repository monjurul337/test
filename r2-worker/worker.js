/** Stock Content Studio R2 Gateway + Cloudflare Cron Auto-Scheduler (v24)
 *
 * Bindings / Secrets in Cloudflare Worker Settings -> Variables & Secrets:
 *   - MEDIA_BUCKET (or MY_BUCKET): R2 bucket binding
 *   - GH_TOKEN (Secret): GitHub Personal Access Token (repo + workflow scope)
 *   - GH_REPO (Variable): e.g. "username/your-repo-name"
 *   - FIREBASE_SECRET (Optional Secret): only if your Firebase RTDB requires auth
 *   - FIREBASE_URL (Secret/Variable): your Firebase Realtime Database URL
 *   - AUTH_TOKEN (Optional Secret): X-Auth-Token for R2 uploads/deletes
 *
 * Cron Trigger in Cloudflare Dashboard -> Triggers -> Cron Triggers:
 *   - Every 5 minutes (cron expression: star/5 star star star star) to check Asia/Dhaka scheduleTime
 */
const PROTOCOL = 'r2-delete-v1';
const PUBLIC_BASE_URL = '';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, HEAD, POST, PUT, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': '*',
  'Access-Control-Max-Age': '86400',
};
const json = (data, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { ...CORS, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
  });
const validKey = (key) => typeof key === 'string' && key.length > 0 && !key.includes('\0');

function getDhakaNow() {
  const bdt = new Date(Date.now() + 6 * 60 * 60 * 1000);
  const yyyy = bdt.getUTCFullYear();
  const mm = String(bdt.getUTCMonth() + 1).padStart(2, '0');
  const dd = String(bdt.getUTCDate()).padStart(2, '0');
  const hh = String(bdt.getUTCHours()).padStart(2, '0');
  const mi = String(bdt.getUTCMinutes()).padStart(2, '0');
  return { today: `${yyyy}-${mm}-${dd}`, hm: `${hh}:${mi}` };
}

async function fbFetchUrl(fbBase, fbSecret, path, method = 'GET', payload = null) {
  const base = String(fbBase || '').trim().replace(/\/+$/, '');
  if (!base) throw new Error('Missing Firebase URL');
  const sec = String(fbSecret || '').trim();
  const url = `${base}/${path}.json${sec ? `?auth=${encodeURIComponent(sec)}` : ''}`;
  const opts = { method, headers: { 'Content-Type': 'application/json' } };
  if (payload !== null) opts.body = JSON.stringify(payload);
  const res = await fetch(url, opts);
  if (!res.ok) throw new Error(`Firebase HTTP ${res.status}`);
  const txt = await res.text();
  return txt && txt !== 'null' ? JSON.parse(txt) : {};
}

function hmToMin(hmStr, fallbackMin) {
  const m = String(hmStr || '').trim().match(/^(\d{1,2}):(\d{2})$/);
  if (!m) return fallbackMin;
  return Math.max(0, Math.min(1439, parseInt(m[1], 10) * 60 + parseInt(m[2], 10)));
}
function minToHm(mins) {
  const m = ((mins % 1440) + 1440) % 1440;
  return `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
}

function getConfiguredAccounts(env) {
  const list = [
    {
      id: 'acc1',
      firebaseUrl: String(env.FIREBASE_URL || '').trim(),
      firebaseSecret: String(env.FIREBASE_SECRET || '').trim(),
      eventType: 'stock-upload',
      ghRepo: String(env.GH_REPO || '').trim(),
    },
    {
      id: 'acc2',
      firebaseUrl: String(env.FIREBASE_URL_ACC2 || '').trim(),
      firebaseSecret: String(env.FIREBASE_SECRET_ACC2 || '').trim(),
      eventType: 'stock-upload-acc2',
      ghRepo: String(env.GH_REPO_ACC2 || env.GH_REPO || '').trim(),
    },
  ];
  if (env.ACCOUNTS_JSON) {
    try {
      const extra = JSON.parse(env.ACCOUNTS_JSON);
      if (Array.isArray(extra)) {
        for (const a of extra) {
          if (a && a.firebaseUrl && a.eventType) list.push(a);
        }
      }
    } catch (_) {}
  }
  return list.filter(a => a.firebaseUrl);
}

async function checkSingleAccount(env, acc, dryRun = false) {
  const { today, hm } = getDhakaNow();
  const ds = (await fbFetchUrl(acc.firebaseUrl, acc.firebaseSecret, 'dashboardSettings')) || {};
  const enabled = ds.scheduleEnabled !== false && String(ds.scheduleEnabled).toLowerCase() !== 'false';
  const schedMode = String(ds.scheduleMode || 'exact').toLowerCase() === 'random' ? 'random' : 'exact';
  let targetHm = minToHm(hmToMin(ds.scheduleTime || '10:00', 600));
  if (schedMode === 'random') {
    const startM = hmToMin(ds.scheduleWindowStart || '09:00', 540);
    const endM = Math.max(startM, hmToMin(ds.scheduleWindowEnd || '14:00', 840));
    const prevPick = String(ds.randomPickTime || '').trim();
    const prevM = /^\d{1,2}:\d{2}$/.test(prevPick) ? hmToMin(prevPick, -1) : -1;
    if (String(ds.randomPickDate || '') === today && prevM >= startM && prevM <= endM) {
      targetHm = minToHm(prevM);
    } else {
      const span = Math.max(1, endM - startM + 1);
      const picked = startM + Math.floor(Math.random() * span);
      targetHm = minToHm(picked);
      if (!dryRun) {
        await fbFetchUrl(acc.firebaseUrl, acc.firebaseSecret, 'dashboardSettings', 'PATCH', { randomPickDate: today, randomPickTime: targetHm });
      }
    }
  }
  const lastRun = String(ds.lastAutoRunDate || '').trim();
  const ghRepo = String(acc.ghRepo || ds.ghRepo || '').trim();
  const hasToken = Boolean(String(env.GH_TOKEN || '').trim());

  const info = {
    account: acc.id,
    eventType: acc.eventType,
    dhakaNow: `${today} ${hm}`,
    scheduleEnabled: enabled,
    scheduleTime: targetHm,
    lastAutoRunDate: lastRun,
    ghRepoConfigured: Boolean(ghRepo),
    ghTokenConfigured: hasToken,
    triggered: false,
    reason: '',
  };

  if (!enabled) { info.reason = 'Auto-Schedule is OFF'; return info; }
  if (lastRun === today) { info.reason = 'Already triggered today'; return info; }
  if (hmToMin(hm, 0) < hmToMin(targetHm, 600)) { info.reason = `Waiting (${hm} < ${targetHm})`; return info; }
  if (!ghRepo || !hasToken) { info.reason = 'Missing GH_REPO or GH_TOKEN in Cloudflare Worker Secrets'; return info; }
  if (dryRun) { info.reason = 'Ready to trigger (dryRun)'; return info; }

  const ghRes = await fetch(`https://api.github.com/repos/${ghRepo}/dispatches`, {
    method: 'POST',
    headers: {
      'Accept': 'application/vnd.github+json',
      'Authorization': `Bearer ${String(env.GH_TOKEN).trim()}`,
      'User-Agent': 'AutomationHub-Cloudflare-Scheduler',
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ event_type: acc.eventType, client_payload: { source: 'cloudflare-cron', account: acc.id, dhakaTime: `${today} ${hm}` } }),
  });

  if (ghRes.status === 204 || ghRes.ok) {
    await fbFetchUrl(acc.firebaseUrl, acc.firebaseSecret, 'dashboardSettings', 'PATCH', { lastAutoRunDate: today, lastAutoRunAt: Date.now() });
    info.triggered = true;
    info.reason = `Dispatched ${acc.eventType} to ${ghRepo}`;
  } else {
    info.reason = `GitHub API HTTP ${ghRes.status}`;
  }
  return info;
}

async function runCloudflareScheduleCheck(env, dryRun = false) {
  const accounts = getConfiguredAccounts(env);
  const results = [];
  for (const acc of accounts) {
    try {
      results.push(await checkSingleAccount(env, acc, dryRun));
    } catch (e) {
      results.push({ account: acc.id, eventType: acc.eventType, triggered: false, error: e?.message || String(e) });
    }
  }
  return { ...(results[0] || {}), accounts: results };
}

export default {
  async scheduled(event, env, ctx) {
    ctx.waitUntil(
      runCloudflareScheduleCheck(env, false)
        .then((res) => console.log('[CF-CRON]', JSON.stringify(res)))
        .catch((err) => console.error('[CF-CRON-ERR]', err?.message || err))
    );
  },

  async fetch(request, env, ctx) {
    if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });

    const endpoint = new URL(request.url);
    if (request.method === 'GET' && endpoint.pathname === '/_schedule-status') {
      try {
        const status = await runCloudflareScheduleCheck(env, true);
        return json({ ok: true, ...status });
      } catch (e) {
        return json({ ok: false, error: e instanceof Error ? e.message : String(e) }, 500);
      }
    }

    const bucket = env.MEDIA_BUCKET || env.MY_BUCKET;
    if (!bucket) return json({ error: 'R2 bucket binding (MEDIA_BUCKET or MY_BUCKET) is missing' }, 500);

    // Optional X-Auth-Token protection for write/delete operations
    if ((request.method === 'POST' || request.method === 'PUT' || request.method === 'DELETE') && env.AUTH_TOKEN) {
      if (request.headers.get('X-Auth-Token') !== env.AUTH_TOKEN) {
        return json({ error: 'Unauthorized: invalid X-Auth-Token' }, 401);
      }
    }

    try {
      // ===== R2 MULTIPART CHUNKED UPLOAD (supports 500MB - 5GB+ 4K videos via 25MB chunks) =====
      if (request.method === 'POST' && endpoint.pathname === '/_mp/create') {
        const body = await request.json();
        const key = String(body.key || '').replace(/^\/+/, '');
        if (!validKey(key)) return json({ error: 'key required' }, 400);
        const ct = String(body.contentType || 'application/octet-stream');
        const mpu = await bucket.createMultipartUpload(key, { httpMetadata: { contentType: ct } });
        return json({ uploadId: mpu.uploadId, key: mpu.key });
      }
      if (request.method === 'PUT' && endpoint.pathname === '/_mp/part') {
        const key = String(endpoint.searchParams.get('key') || '').replace(/^\/+/, '');
        const uploadId = String(endpoint.searchParams.get('uploadId') || '');
        const partNumber = parseInt(endpoint.searchParams.get('partNumber') || '0', 10);
        if (!validKey(key) || !uploadId || partNumber < 1) return json({ error: 'key, uploadId, partNumber required' }, 400);
        const mpu = bucket.resumeMultipartUpload(key, uploadId);
        const uploadedPart = await mpu.uploadPart(partNumber, request.body);
        return json({ partNumber: uploadedPart.partNumber, etag: uploadedPart.etag });
      }
      if (request.method === 'POST' && endpoint.pathname === '/_mp/complete') {
        const body = await request.json();
        const key = String(body.key || '').replace(/^\/+/, '');
        const uploadId = String(body.uploadId || '');
        const parts = Array.isArray(body.parts) ? body.parts : [];
        if (!validKey(key) || !uploadId || !parts.length) return json({ error: 'key, uploadId, parts required' }, 400);
        const mpu = bucket.resumeMultipartUpload(key, uploadId);
        await mpu.complete(parts);
        const base = (env.PUBLIC_BASE_URL || PUBLIC_BASE_URL || endpoint.origin).replace(/\/+$/, '');
        return json({ url: `${base}/${key.split('/').map(encodeURIComponent).join('/')}`, key });
      }

      if (request.method === 'POST' || request.method === 'PUT') {
        const key = (request.headers.get('X-File-Name') || decodeURIComponent(endpoint.pathname.replace(/^\/+/, ''))).replace(/^\/+/, '');
        if (!validKey(key)) return json({ error: 'X-File-Name header required' }, 400);
        await bucket.put(key, request.body, {
          httpMetadata: { contentType: request.headers.get('X-File-Type') || 'application/octet-stream' },
        });
        const base = (env.PUBLIC_BASE_URL || PUBLIC_BASE_URL || endpoint.origin).replace(/\/+$/, '');
        return json({ url: `${base}/${key.split('/').map(encodeURIComponent).join('/')}`, key });
      }
      if (request.method === 'DELETE') {
        let key, sourceUrl = '';
        if (request.headers.get('X-R2-Delete-Protocol') === PROTOCOL) {
          const body = await request.json();
          sourceUrl = body.url;
          if (typeof sourceUrl !== 'string') return json({ error: 'A media URL is required' }, 400);
          const media = new URL(sourceUrl);
          key = decodeURIComponent(media.pathname.replace(/^\/+/, ''));
        } else {
          const header = request.headers.get('X-File-Name');
          key = header !== null ? header.replace(/^\/+/, '') : decodeURIComponent(endpoint.pathname.replace(/^\/+/, ''));
        }
        if (!validKey(key)) return json({ error: 'An exact object key is required' }, 400);
        const before = await bucket.head(key);
        if (before) await bucket.delete(key);
        if (await bucket.head(key)) return json({ error: 'R2 object still exists; deletion not verified', key }, 502);
        return json({ ok: true, deleteProtocol: PROTOCOL, absent: true, key, sourceUrl, removed: !!before });
      }
      if (request.method === 'GET' || request.method === 'HEAD') {
        const key = decodeURIComponent(endpoint.pathname.replace(/^\/+/, ''));
        if (!key) return json({ ok: true, service: 'Stock Content Studio R2 Gateway + Cron Scheduler', deleteProtocol: PROTOCOL });
        const obj = request.method === 'HEAD' ? await bucket.head(key) : await bucket.get(key);
        if (!obj) return json({ error: 'not found' }, 404);
        const headers = new Headers(CORS);
        obj.writeHttpMetadata(headers);
        headers.set('etag', obj.httpEtag);
        headers.set('Cache-Control', 'no-cache, max-age=0, must-revalidate');
        return new Response(request.method === 'HEAD' ? null : obj.body, { headers });
      }
      return json({ error: 'method not allowed' }, 405);
    } catch (e) {
      return json({ error: e instanceof Error ? e.message : 'R2 request failed' }, 500);
    }
  },
};

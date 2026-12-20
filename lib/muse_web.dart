import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import 'android_gecko.dart';
import 'browser/chromium_browser.dart';
import 'browser/image_prompt_service.dart';
import 'secure_store.dart';

/// Muse AI (muse.ai) web-session image generation - the third
/// image engine, built exactly like the Gemini one: NO API key. The
/// user signs in himself once in the app's own browser profile
/// (Settings > Muse web session); generation then runs inside that
/// signed-in muse.ai page: the driver types the prompt into the
/// composer, sends it, waits for the generated picture and downloads
/// it. Nothing is copied out and no password is ever asked or stored.
///
/// Honest limit: the muse.ai page structure was NOT live-tested when
/// this was built (no signed-in session was available to the builder),
/// so the driver uses resilient selectors with several fallbacks and
/// every failure names the exact stage that broke, so a screenshot of
/// the error is enough to fix it.
class MuseWebException implements Exception {
  const MuseWebException(this.message, {this.expired = false});
  final String message;

  /// True when the fix is signing in again in Settings.
  final bool expired;

  @override
  String toString() => message;
}

const museHomeUrl = 'https://muse.ai/';

/// True when a saved Muse session JSON actually holds cookies with
/// values (an empty/analytics-only blob must not read "Signed in").
bool museSessionLooksValid(String json) {
  try {
    final v = jsonDecode(json);
    if (v is! Map) return false;
    final cookies = v['cookies'];
    if (cookies is! List || cookies.isEmpty) return false;
    return cookies.any((c) =>
        c is Map && (c['value'] ?? '').toString().trim().isNotEmpty);
  } catch (_) {
    return false;
  }
}

/// Single source of truth for Muse signed-in state. The Settings
/// pill, Test and generation all read this - they can never disagree
/// again (v1.30.3 pill said Signed in from any saved cookie while
/// Test said Not signed in from a 15s probe on a 12 KB/s net).
enum MuseAuthState { signedIn, sessionSaved, checking, notSignedIn }

/// Number of saved Muse cookies with values (diagnostic only -
/// never names/values/emails).
int museCookieCount(String json) {
  try {
    final v = jsonDecode(json);
    if (v is! Map) return 0;
    final cookies = v['cookies'];
    if (cookies is! List) return 0;
    return cookies
        .where((c) =>
            c is Map && (c['value'] ?? '').toString().trim().isNotEmpty)
        .length;
  } catch (_) {
    return 0;
  }
}

/// Maps one status-probe answer to an auth state. Not-signed-in is
/// declared ONLY on positive login evidence (login page / password
/// field / sign-in button with no composer); a probe that simply
/// could not confirm (slow load, odd DOM) is [MuseAuthState.checking],
/// never a false "Not signed in".
MuseAuthState museAuthFromProbe({
  required bool composer,
  required bool login,
  required bool signInButton,
}) {
  if (composer && !login) return MuseAuthState.signedIn;
  if (login || (signInButton && !composer)) {
    return MuseAuthState.notSignedIn;
  }
  return MuseAuthState.checking;
}

/// Bangla-friendly, stage-named error for the user (screenshot-able).
({String message, bool expired}) museStageError(String stage, String err,
    {bool login = false}) {
  final where = switch (stage) {
    'newchat' => 'New chat khola jay ni',
    'composer' => login
        ? 'Muse sign-in pawa jay ni'
        : 'Muse page load hoy ni (slow net hote pare)',
    'attach' => 'Reference image attach hoy ni',
    'send' => 'Prompt pathano jay ni',
    'wait' => 'Image ashe ni',
    'download' => 'Image download hoy ni',
    _ => 'Muse driver-e problem',
  };
  return (
    message: 'Muse generation failed ($stage): $where. $err'
        '${stage == 'composer' && login ? ' Settings-e giye Muse sign in koro.' : ''}'
        '${stage == 'composer' && !login ? ' Net slow hole abar try koro.' : ''}',
    expired: stage == 'composer' && login,
  );
}

/// Stages where nothing was sent to Muse yet, so one automatic retry
/// cannot burn quota or double-generate.
bool museStageRetryable(String stage) =>
    stage == 'newchat' ||
    stage == 'composer' ||
    stage == 'attach' ||
    stage == 'send';

/// Magic-byte check so an HTML error page can never pass as an image.
bool museBytesLookLikeImage(List<int> b) =>
    b.length > 5000 &&
    ((b[0] == 0xFF && b[1] == 0xD8) ||
        (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E) ||
        (b[0] == 0x52 && b[1] == 0x49 && b[8] == 0x57) ||
        (b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46));


/// In-page driver shared by the desktop (CDP evaluate) and Android
/// (GeckoView content script, android_native/assets/ais_cookies/
/// muse_bridge.js - keep the two copies in sync). Called as
/// `museDrive(prompt, refsBase64Array, timeoutMs)` and answers a JSON
/// string: {ok:true, x:"<base64 image>"} or
/// {ok:false, stage:"composer|send|wait|download", e:"..."}.
const museDriverJs = r'''
function museLib() {
  const sleep = (ms) => new Promise(r => setTimeout(r, ms));
  const visible = (e) => {
    if (!e) return false;
    const cs = getComputedStyle(e);
    if (cs.display === 'none' || cs.visibility === 'hidden' ||
      parseFloat(cs.opacity || '1') <= 0.05) return false;
    if (innerWidth < 50 || innerHeight < 50) return true; // view=0x0 tab
    const r = e.getBoundingClientRect();
    return r.width >= 8 && r.height >= 8;
  };
  const loginPage = () =>
    /\/(login|signin|sign-in|auth)(\/|\?|#|$)/i.test(location.pathname) ||
    !!document.querySelector('input[type="password"]');
  const imgSrc = (i) => i.currentSrc || i.src || '';
  const srcsetUrls = (ss) => (ss || '').split(',')
    .map(x => x.trim().split(/\s+/)).filter(x => x[0])
    .sort((a, b) => (parseInt(b[1]) || 0) - (parseInt(a[1]) || 0))
    .map(x => x[0]);
  const abs = (u) => { try { return new URL(u, location.href).href; }
    catch (e) { return u; } };
  // Every URL an <img> could show: current/src, lazy data-* attrs,
  // srcset and <picture><source> - a generated picture may exist
  // ONLY in srcset/data-src until something loads it (v1.30.7: the
  // image WAS generated on muse.ai, capture just never saw it).
  const imgUrls = (i) => {
    const out = [];
    const push = (u) => { if (u) { const a = abs(u);
      if (!out.includes(a)) out.push(a); } };
    push(i.currentSrc); push(i.src);
    for (const a of ['data-src', 'data-original', 'data-lazy-src',
        'data-url']) push(i.getAttribute(a));
    for (const u of srcsetUrls(i.getAttribute('srcset'))) push(u);
    const pic = i.closest && i.closest('picture');
    if (pic) for (const so of pic.querySelectorAll('source'))
      for (const u of srcsetUrls(so.getAttribute('srcset'))) push(u);
    return out.filter(u => !u.startsWith('data:image/svg'));
  };
  const allImgs = () => {
    const out = [...document.images];
    const walk = (root) => {
      for (const e of root.querySelectorAll('*'))
        if (e.shadowRoot) {
          out.push(...e.shadowRoot.querySelectorAll('img'));
          walk(e.shadowRoot);
        }
    };
    try { walk(document); } catch (e) {}
    return out;
  };
  // Hidden tab is view=0x0: IntersectionObserver never fires, so
  // lazy images never load on their own. Force them.
  const forceLoad = (i) => {
    try {
      i.loading = 'eager'; i.decoding = 'sync';
      try { i.fetchPriority = 'high'; } catch (e) {}
      const ds = i.getAttribute('data-src') ||
        i.getAttribute('data-original') ||
        i.getAttribute('data-lazy-src');
      const ss = srcsetUrls(i.getAttribute('srcset'));
      const cur = i.getAttribute('src') || '';
      if (ds && (!cur || cur.startsWith('data:'))) i.src = abs(ds);
      else if (!cur && ss.length) i.src = abs(ss[0]);
      if (i.scrollIntoView) i.scrollIntoView({block: 'center'});
      if (i.decode) i.decode().catch(() => {});
    } catch (e) {}
  };
  const bodyText = () => document.body ? document.body.innerText || '' : '';
  const findBox = () => {
    const cand = [...document.querySelectorAll(
      'textarea, [contenteditable]:not([contenteditable="false"]), ' +
      '[role="textbox"], [data-testid*="composer" i], ' +
      '[data-testid*="message-input" i]')]
      .filter(e => visible(e) && !e.disabled && !e.readOnly &&
        e.getAttribute('aria-disabled') !== 'true');
    let best = null, bestScore = -1;
    for (const e of cand) {
      const hint = ((e.getAttribute('placeholder') || '') + ' ' +
        (e.getAttribute('data-placeholder') || '') + ' ' +
        (e.getAttribute('aria-label') || '')).toLowerCase();
      if (/search|email|password|name|title/.test(hint)) continue;
      let s = 0;
      if (/message|ask|chat|prompt|describe|type/.test(hint)) s += 4;
      if (e.tagName === 'TEXTAREA') s += 3;
      if (e.isContentEditable && e.tagName !== 'SPAN') s += 3;
      if (e.tagName === 'SPAN') s -= 2; // placeholder span, not editor
      const r = e.getBoundingClientRect();
      if (r.width >= 200) s += 2;
      if (innerHeight >= 50 && r.bottom > innerHeight * 0.45) s += 2;
      if (s > bestScore) { bestScore = s; best = e; }
    }
    if (!best) return null;
    // A span hit is usually the placeholder inside the real editor.
    const ed = best.closest && best.closest('[contenteditable]');
    return ed || best;
  };
  // Install lightweight desktop blob + <a download> hook if not already hooked
  // by muse_bridge.js (GeckoView hooks pageWin via wrappedJSObject at document_start).
  try {
    window.__aisBlobs = window.__aisBlobs || [];
    if (!window.__aisMuseHooked && typeof URL !== 'undefined' &&
        typeof URL.createObjectURL === 'function') {
      window.__aisMuseHooked = true;
      const keepUrls = new Set();
      const origCreate = URL.createObjectURL.bind(URL);
      URL.createObjectURL = function (obj) {
        const u = origCreate(obj);
        try {
          const sz = obj && typeof obj.size === 'number' ? obj.size : 0;
          const tp = obj && obj.type ? String(obj.type) : '';
          if (typeof u === 'string' && u.startsWith('blob:') && sz > 10000 &&
              (!tp || /^image\//i.test(tp) || /octet-stream/i.test(tp))) {
            keepUrls.add(u);
            window.__aisBlobs.push({url: u, size: sz, type: tp, t: Date.now()});
            if (window.__aisBlobs.length > 40) window.__aisBlobs.shift();
          }
        } catch (e) {}
        return u;
      };
      if (typeof URL.revokeObjectURL === 'function') {
        const origRevoke = URL.revokeObjectURL.bind(URL);
        URL.revokeObjectURL = function (u) {
          const su = String(u || '');
          if (keepUrls.has(su)) {
            setTimeout(() => { keepUrls.delete(su); try { origRevoke(su); } catch (e) {} }, 60000);
            return;
          }
          return origRevoke(u);
        };
      }
      const origAClick = HTMLAnchorElement.prototype.click;
      HTMLAnchorElement.prototype.click = function () {
        try {
          const href = String(this.href || '');
          if (window.__aisCaptureDownload && href.startsWith('blob:')) {
            keepUrls.add(href);
            window.__aisDownloadBlob = href;
            return;
          }
        } catch (e) {}
        return origAClick.apply(this, arguments);
      };
    }
  } catch (e) {}
  const generating = () => {
    if (document.querySelector('[aria-busy="true"]')) return true;
    const stop = [...document.querySelectorAll('button, [role="button"]')]
      .some(e => {
        if (!/stop|cancel generation/i.test(e.getAttribute('aria-label') || '')) return false;
        if (e.disabled || e.getAttribute('aria-disabled') === 'true') return false;
        const cs = getComputedStyle(e);
        if (cs.display === 'none' || cs.visibility === 'hidden' || cs.pointerEvents === 'none') return false;
        if (parseFloat(cs.opacity || '1') < 0.2) return false;
        const tf = cs.transform || '';
        if (/^matrix\(\s*0[\s,]/i.test(tf) || /scale\(\s*0/i.test(tf)) return false;
        return visible(e);
      });
    if (stop) return true;
    return /(generating|creating (your )?image|thinking|working on it)/i
      .test(bodyText().slice(-3000));
  };
  // Snapshot = URLs actually DISPLAYED pre-send (current/src, srcset
  // variants, bg, image links). Lazy data-* URLs of a placeholder
  // img are NOT snapshotted: when that placeholder swaps to the
  // real picture, the real URL must read as new, not "already seen".
  const snapshotSrcs = () => {
    const out = new Set();
    for (const i of allImgs()) {
      const shown = imgSrc(i);
      const placeholder = !shown || shown.startsWith('data:');
      for (const u of imgUrls(i)) {
        const lazy = ['data-src', 'data-original', 'data-lazy-src']
          .some(a => i.getAttribute(a) && abs(i.getAttribute(a)) === u);
        if (placeholder && lazy) continue;
        out.add(u);
      }
    }
    for (const e of document.querySelectorAll('div, figure, a')) {
      const bg = getComputedStyle(e).backgroundImage || '';
      const m = bg.match(/url\(["']?([^"')]+)["']?\)/);
      if (m) out.add(abs(m[1]));
      if (e.tagName === 'A' && e.href &&
          /\.(png|jpe?g|webp|gif)(\?|#|$)/i.test(e.href)) out.add(e.href);
    }
    for (const b of (window.__aisBlobs || [])) {
      if (b && b.url) out.add(b.url);
    }
    return [...out];
  };
  const canvasKey = (c) => {
    let h = c.width + 'x' + c.height;
    try {
      const d = c.getContext('2d')
        .getImageData(0, 0, Math.min(8, c.width), Math.min(8, c.height)).data;
      let s = 0; for (let i = 0; i < d.length; i += 7) s = (s * 31 + d[i]) >>> 0;
      h += ':' + s;
    } catch (e) { /* tainted canvas: dims only */ }
    return h;
  };
  const snapshotCanvases = () =>
    [...document.querySelectorAll('canvas')].map(canvasKey);
  // Normalized image identity: same picture, different signed
  // token / resize params / srcset size = same image. Exact-URL
  // snapshot diff was defeated by token changes (v1.30.10 live
  // evidence: the SAME brown bag returned twice).
  const normUrl = (u) => {
    if (!u) return '';
    if (u.startsWith('data:')) return 'data:' + u.length + ':' + u.slice(0, 64);
    if (u.startsWith('blob:')) return u;
    try {
      const x = new URL(u, location.href);
      // Preserve inner identity on image proxies (e.g. Next.js /_next/image?url=...)
      // while still stripping rotating signed tokens / resize params.
      const inner = x.searchParams.get('url') || x.searchParams.get('src');
      if (inner) {
        const innerAbs = inner.startsWith('/') ? abs(inner) : inner;
        return x.origin + x.pathname + '?u=' + normUrl(innerAbs);
      }
      for (const k of ['id', 'imageId', 'file', 'key', 'path', 'asset']) {
        const v = x.searchParams.get(k);
        if (v) return x.origin + x.pathname + '?' + k + '=' + v;
      }
      return x.origin + x.pathname;
    } catch (e) { return u.split('?')[0]; }
  };
  return {sleep, visible, loginPage, imgSrc, imgUrls, allImgs,
    forceLoad, srcsetUrls, abs, bodyText, findBox,
    generating, snapshotSrcs, canvasKey, snapshotCanvases, normUrl};
}

async function museSnapshot() {
  const L = museLib();
  return JSON.stringify({ok: true, before: L.snapshotSrcs(),
    canvases: L.snapshotCanvases(), textLen: L.bodyText().length,
    imgCount: L.allImgs().length, path: location.pathname});
}

// Is the open page a FRESH, empty chat? v1.30.9 live evidence:
// generation ran in whatever chat was open and capture returned an
// OLD image, not the one just generated. Every command now starts
// a new chat and verifies it is empty before sending; capture then
// only ever sees images from THIS chat.
function museChatStateObj() {
  const L = museLib();
  const chrome = (e) => e.closest &&
    e.closest('header, nav, aside, footer');
  const msgs = [...document.querySelectorAll(
    '[data-testid*="message" i], [data-message-id], ' +
    '[class*="message-bubble" i], article')]
    .filter(e => !chrome(e));
  const badAlt = /avatar|profile|icon|logo|emoji|favicon/i;
  const bigImgs = L.allImgs().filter(i => {
    if (chrome(i)) return false;
    if (badAlt.test((i.alt || '') + ' ' + (i.className || ''))) return false;
    if (!L.imgUrls(i).length) return false;
    if (!i.complete || !i.naturalWidth) return true; // not loaded yet
    return Math.max(i.naturalWidth, i.naturalHeight) >= 384 &&
      Math.min(i.naturalWidth, i.naturalHeight) >= 200;
  });
  // v1.30.17 HAR proof: muse.ai "/" is main_chat (is_primary_thread:true)
  // with old history, NEVER an empty new chat! The real new-chat route is
  // "/thread/new" (is_new_thread:true), which soft-navigates to "/thread/<uuid>"
  // after sending.
  const isPrimaryRoot = /^\/?$/.test(location.pathname);
  const isExistingThread = /^\/thread\/(?!new\/?$)[^/]+/i.test(location.pathname);
  const rootOrNew = /^\/(thread\/new|new|home|app|create|studio|chat\/new|chats\/new)\/?$/i
    .test(location.pathname);
  const composer = !!L.findBox();
  const login = L.loginPage();
  // Empty = composer, no login wall, NEVER primary "/" or existing "/thread/<id>",
  // no message bubbles, and no big pictures (unless on /thread/new where
  // starter art may sit beside the composer - covered by pre-send snapshot).
  const empty = composer && !login && !isPrimaryRoot && !isExistingThread &&
    msgs.length === 0 && (bigImgs.length === 0 || rootOrNew);
  return {composer: composer, login: login, empty: empty,
    msgs: msgs.length, bigImgs: bigImgs.length,
    rootOrNew: rootOrNew, path: location.pathname,
    ready: document.readyState};
}
async function museChatState() {
  return JSON.stringify(Object.assign({ok: true}, museChatStateObj()));
}

// On-device DOM debug dump (v1.30.16): copies exact Muse img/button/chat
// structure so capture & new-chat selectors can be locked 100% accurately.
async function museDebugDump() {
  const L = museLib();
  const box = L.findBox();
  const boxR = box ? box.getBoundingClientRect() : null;
  const imgs = L.allImgs().slice(0, 40).map(i => {
    const r = i.getBoundingClientRect();
    return {
      w: i.naturalWidth, h: i.naturalHeight,
      rw: Math.round(r.width), rh: Math.round(r.height),
      top: Math.round(r.top),
      alt: (i.alt || '').slice(0, 50),
      cls: (i.className || '').toString().slice(0, 80),
      src: (L.imgSrc(i) || '').slice(0, 160),
      urls: L.imgUrls(i).slice(0, 2).map(u => u.slice(0, 140)),
      pCls: (i.parentElement && i.parentElement.className || '').toString().slice(0, 80),
      gpCls: (i.parentElement && i.parentElement.parentElement &&
        i.parentElement.parentElement.className || '').toString().slice(0, 80),
      testId: i.closest('[data-testid]') ? i.closest('[data-testid]').getAttribute('data-testid') : null,
      chrome: !!(i.closest && i.closest('header, nav, aside, footer, form')),
    };
  });
  const bgImgs = [];
  document.querySelectorAll('div, figure, a').forEach(e => {
    if (bgImgs.length >= 15) return;
    const bg = getComputedStyle(e).backgroundImage || '';
    const m = bg.match(/url\(["']?([^"')]+)["']?\)/);
    if (m && !m[1].startsWith('data:image/svg')) {
      const r = e.getBoundingClientRect();
      bgImgs.push({rw: Math.round(r.width), rh: Math.round(r.height),
        top: Math.round(r.top), url: m[1].slice(0, 140),
        cls: (e.className || '').toString().slice(0, 60)});
    }
  });
  const btns = [...document.querySelectorAll('button, a, [role="button"]')]
    .filter(e => L.visible(e)).slice(0, 40).map(b => {
      const r = b.getBoundingClientRect();
      return {
        tag: b.tagName,
        txt: (b.innerText || '').trim().slice(0, 40),
        aria: b.getAttribute('aria-label'),
        title: b.title || null,
        href: b.getAttribute('href'),
        cls: (b.className || '').toString().slice(0, 60),
        top: Math.round(r.top), left: Math.round(r.left),
      };
    });
  const msgNodes = [...document.querySelectorAll(
    '[data-testid*="message" i], [data-message-id], [class*="message-bubble" i], article')]
    .filter(e => !(e.closest && e.closest('header, nav, aside, footer'))).slice(-3);
  const msgSummary = msgNodes.map(m => ({
    tag: m.tagName,
    testId: m.getAttribute('data-testid'),
    imgs: m.querySelectorAll('img').length,
    canvases: m.querySelectorAll('canvas').length,
    svgs: m.querySelectorAll('svg').length,
    btns: m.querySelectorAll('button').length,
    txt: (m.innerText || '').trim().slice(0, 120),
  }));
  return JSON.stringify({
    url: location.href,
    hookOk: !!window.__aisMuseHookOk,
    ioHookOk: !!window.__aisIoHookOk,
    viewport: {w: window.innerWidth, h: window.innerHeight, vis: document.visibilityState},
    blobs: (window.__aisBlobs || []).slice(-12),
    msgSummary: msgSummary,
    state: museChatStateObj(),
    box: box ? {tag: box.tagName, role: box.getAttribute('role'),
      ph: box.getAttribute('placeholder'), top: Math.round(boxR.top)} : null,
    imgs: imgs,
    bgImgs: bgImgs,
    btns: btns,
  }, null, 2);
}

// Phase 0: start a NEW chat for this command. Already-empty page
// passes at once; else click New chat and wait for the empty
// state; else navigate to the muse.ai root (new conversation)
// and answer {navigating:true} BEFORE leaving, so Dart can poll
// museChatState() in the fresh page - navigation kills this JS
// context, so returning after it would never arrive.
async function museNewChat() {
  const L = museLib();
  const t0 = Date.now();
  const diag = (s) => 'newchat ' +
    Math.round((Date.now() - t0) / 1000) + 's via ' + s + ', ' +
    JSON.stringify(museChatStateObj());
  try {
    if (museChatStateObj().empty) {
      return JSON.stringify({ok: true, stage: 'newchat',
        via: 'already-empty', diag: diag('already-empty')});
    }
    const btn = [...document.querySelectorAll(
        'button, a, [role="button"]')]
      .find(e => L.visible(e) && (
        /^\/thread\/new\/?$/i.test(e.getAttribute('href') || '') ||
        /new thread|new chat|new conversation|start (a )?new/i.test(
          (e.getAttribute('aria-label') || '') + ' ' +
          (e.title || '') + ' ' + (e.innerText || '').trim())));
    if (btn) {
      btn.click();
      const until = Date.now() + 60000;
      while (Date.now() < until) {
        await L.sleep(200);
        if (museChatStateObj().empty) {
          return JSON.stringify({ok: true, stage: 'newchat',
            via: 'button', diag: diag('button')});
        }
        if (L.loginPage()) break;
      }
    }
    if (L.loginPage()) {
      return JSON.stringify({ok: false, stage: 'newchat',
        login: true, unsent: true,
        e: 'Muse is showing the sign-in page - session expired ' +
          'or not signed in.', diag: diag('login')});
    }
    // v1.30.17 HAR proof: navigate to /thread/new (never "/" primary chat).
    setTimeout(() => { location.href = location.origin + '/thread/new'; }, 50);
    return JSON.stringify({ok: false, stage: 'newchat',
      navigating: true, unsent: true, diag: diag('navigate-root')});
  } catch (e) {
    return JSON.stringify({ok: false, stage: 'newchat',
      unsent: true, e: String(e), diag: diag('error')});
  }
}

// Phase 1: attach + type + send, with REAL submission evidence.
// Answers {ok:true, stage:'sent', before, canvases, textLen, evidence}
// or {ok:false, stage, e, unsent:bool, diag}. unsent=true only when
// the prompt provably never left the composer (safe to retry).
async function museSend(prompt, refs) {
  const L = museLib();
  const t0 = Date.now();
  const fail = (stage, e, extra) => JSON.stringify(Object.assign(
    {ok: false, stage: stage, e: String(e), url: location.href,
     diag: 'send ' + Math.round((Date.now() - t0) / 1000) + 's, path=' +
       location.pathname}, extra || {}));
  try {
    let box = null;
    const boxUntil = Date.now() + 180000;
    while (!box && Date.now() < boxUntil) {
      box = L.findBox();
      if (!box) {
        if (L.loginPage() && Date.now() > boxUntil - 150000) break;
        await L.sleep(200);
      }
    }
    if (!box) return fail('composer', L.loginPage()
      ? 'Muse is showing the sign-in page - session expired or not signed in.'
      : 'No message box found on muse.ai after 3 minutes (slow net?).',
      {login: L.loginPage(), unsent: true});
    if (refs && refs.length) {
      let input = document.querySelector(
        'input[type="file"][accept*="image"], input[type="file"]');
      if (!input) {
        const btn = [...document.querySelectorAll('button, [role="button"]')]
          .find(e => L.visible(e) && /attach|upload|add (image|photo|file)/i
            .test(e.getAttribute('aria-label') || e.title || ''));
        if (btn) {
          try { btn.dispatchEvent(new PointerEvent('pointerdown', {bubbles: true, cancelable: true, button: 0, pointerType: 'mouse'})); } catch (_) {}
          try { btn.dispatchEvent(new PointerEvent('pointerup', {bubbles: true, cancelable: true, button: 0, pointerType: 'mouse'})); } catch (_) {}
          try { btn.click(); } catch (_) {}
          const t = Date.now() + 8000;
          let triedSub = false;
          while (!input && Date.now() < t) {
            await L.sleep(300);
            input = document.querySelector(
              'input[type="file"][accept*="image"], input[type="file"]');
            if (!input && !triedSub && Date.now() > t - 6500) {
              const sub = [...document.querySelectorAll(
                '[role="menuitem"], [data-radix-collection-item], button, [role="button"]')]
                .find(e => e !== btn && L.visible(e) && e.children.length <= 3 &&
                  /upload|photo|image|gallery|computer|device|from file/i.test(
                    ((e.getAttribute('aria-label') || '') + ' ' + (e.innerText || '').trim()).trim()) &&
                  ((e.innerText || '').trim().length < 36));
              if (sub) {
                triedSub = true;
                try { sub.click(); } catch (_) {}
              }
            }
          }
        }
      }
      if (!input) return fail('attach',
        'Reference image could not be attached (no upload control found).',
        {unsent: true});
      const preBefore = new Set(L.snapshotSrcs());
      try {
        const dt = new DataTransfer();
        refs.forEach((b64, i) => {
          const bin = atob(b64); const u8 = new Uint8Array(bin.length);
          for (let j = 0; j < bin.length; j++) u8[j] = bin.charCodeAt(j);
          dt.items.add(new File([u8], 'ref' + (i + 1) + '.jpg',
            {type: 'image/jpeg'}));
        });
        input.files = dt.files;
        input.dispatchEvent(new Event('input', {bubbles: true}));
        input.dispatchEvent(new Event('change', {bubbles: true}));
      } catch (e) {
        return fail('attach', 'Reference attach failed: ' + e,
          {unsent: true});
      }
      const t = Date.now() + 45000;
      let preview = false;
      while (Date.now() < t) {
        if (L.snapshotSrcs().some(s => !preBefore.has(s))) {
          preview = true; break;
        }
        await L.sleep(400);
      }
      if (!preview) return fail('attach',
        'Reference image preview ashe ni (upload atke ache / slow net).',
        {unsent: true});
      // Let the upload itself settle before sending, or Muse may
      // send the prompt without the reference on a slow net.
      const upT = Date.now() + 120000;
      while (Date.now() < upT &&
          /(uploading|processing image)/i.test(L.bodyText().slice(-2000))) {
        await L.sleep(700);
      }
      await L.sleep(800);
    }
    // Snapshot AFTER attaching: reference preview is never the result.
    const before = L.snapshotSrcs();
    const imgCount = L.allImgs().length;
    const canvases = L.snapshotCanvases();
    const textLen = L.bodyText().length;
    const head = prompt.slice(0, 40);
    const boxText = () =>
      (box.value !== undefined ? box.value : box.innerText || '');
    const typeOnce = () => {
      box.click && box.click();
      box.focus();
      if (box.tagName === 'TEXTAREA' || box.tagName === 'INPUT') {
        const proto = box.tagName === 'TEXTAREA'
          ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
        const setter = Object.getOwnPropertyDescriptor(proto, 'value').set;
        setter.call(box, '');
        box.dispatchEvent(new InputEvent('input',
          {bubbles: true, inputType: 'deleteContentBackward'}));
        setter.call(box, prompt);
        box.dispatchEvent(new InputEvent('input',
          {bubbles: true, inputType: 'insertText', data: prompt}));
        box.dispatchEvent(new Event('change', {bubbles: true}));
      } else {
        const sel = getSelection();
        sel.selectAllChildren(box);
        box.dispatchEvent(new InputEvent('beforeinput',
          {bubbles: true, cancelable: true, inputType: 'insertText',
           data: prompt}));
        if (!document.execCommand('insertText', false, prompt)) {
          box.textContent = prompt;
        }
        box.dispatchEvent(new InputEvent('input',
          {bubbles: true, inputType: 'insertText', data: prompt}));
      }
    };
    typeOnce();
    await L.sleep(200);
    // A beforeinput handler + execCommand can insert twice; a doubled
    // prompt wastes quota and confuses the model - retype clean.
    if (boxText().length > prompt.length * 1.5 + 40) {
      typeOnce(); await L.sleep(800);
    }
    const normS = (s) => (s || '').replace(/\s+/g, ' ').trim();
    const headNorm = normS(head);
    if (!normS(boxText()).includes(headNorm)) { typeOnce(); await L.sleep(800); }
    if (!normS(boxText()).includes(headNorm)) return fail('send',
      'The prompt could not be typed into the Muse message box.',
      {unsent: true});
    // Real submission evidence. The old check counted composer
    // ANCESTORS as a "user bubble" and composer-cleared alone as
    // sent: a React re-render clearing the span read as submitted,
    // then wait timed out on an image that was never requested.
    const startPath = location.pathname;
    const countBubbles = () => [...document.querySelectorAll('div, p, span, li')]
      .filter(e => e !== box && !box.contains(e) && !e.contains(box) &&
        (e.innerText || '').includes(head) && e.children.length < 6 &&
        (e.innerText || '').length < prompt.length + 200).length;
    const preBubbles = countBubbles();
    const preMsgs = museChatStateObj().msgs;
    const evidence = () => {
      if (/^\/thread\/new\/?$/i.test(startPath) &&
          /^\/thread\/(?!new\/?$)[^/]+/i.test(location.pathname)) {
        return 'thread-created';
      }
      if (countBubbles() > preBubbles || museChatStateObj().msgs > preMsgs) {
        return 'bubble';
      }
      if (L.generating() && !normS(boxText()).includes(headNorm)) {
        return 'generating';
      }
      return '';
    };
    const waitEvidence = async (ms) => {
      const t = Date.now() + ms;
      while (Date.now() < t) {
        const ev = evidence();
        if (ev) return ev;
        await L.sleep(200);
      }
      return evidence();
    };
    const pressEnter = async (mods) => {
      box.focus();
      for (const type of ['keydown', 'keypress', 'keyup']) {
        box.dispatchEvent(new KeyboardEvent(type, Object.assign(
          {key: 'Enter', code: 'Enter', keyCode: 13, which: 13,
           bubbles: true, cancelable: true}, mods)));
      }
      return waitEvidence(6000);
    };
    let ev = '';
    const sendSels = [
      'button[aria-label*="send" i]', 'button[aria-label*="submit" i]',
      'button[aria-label*="generate" i]', 'button[aria-label*="create" i]',
      '[role="button"][aria-label*="send" i]', 'button[type="submit"]'
    ];
    const btnUntil = Date.now() + 10000;
    while (!ev && Date.now() < btnUntil) {
      let clicked = false;
      for (const s of sendSels) {
        const b = [...document.querySelectorAll(s)].filter(e =>
          L.visible(e) && !e.disabled &&
          e.getAttribute('aria-disabled') !== 'true');
        if (b.length) { b[b.length - 1].click(); clicked = true; break; }
      }
      if (clicked) ev = await waitEvidence(15000);
      else await L.sleep(200);
      if (!ev && !boxText().includes(head)) break; // cleared: check below
    }
    if (!ev && boxText().includes(head)) {
      for (const mods of [{}, {ctrlKey: true}, {metaKey: true}]) {
        ev = await pressEnter(mods);
        if (ev || !boxText().includes(head)) break;
      }
    }
    if (!ev) ev = await waitEvidence(30000); // slow net: bubble lags
    const cleared = !boxText().includes(head);
    if (!ev && !cleared) return fail('send',
      'The prompt was typed but could not be sent (no working send ' +
      'button / Enter, prompt still in the box).', {unsent: true});
    // Cleared with no bubble/generating seen: probably sent on a very
    // slow net, NOT provably unsent - proceed to wait, never re-send.
    return JSON.stringify({ok: true, stage: 'sent', before: before,
      canvases: canvases, textLen: textLen, imgCount: imgCount,
      genSeen: ev === 'generating',
      evidence: ev || 'cleared-only', url: location.href});
  } catch (e) {
    return fail('driver', e, {unsent: false});
  }
}

// Phase 2: wait for + download the generated picture. Idempotent and
// re-askable: Dart calls it in chunks, so a page navigation (new
// chat route) killing this JS context loses nothing - the next chunk
// runs in the new page. Chunk expiry with generation alive answers
// {ok:false, stage:'wait', pending:true, diag}.
// opts: {imgCount: pre-send img count, recover: bool}. In recover
// mode there is no pre-send snapshot: the newest large picture on
// the page is taken (manual "Recover image (current chat)").
// v1.30.7 live evidence: image WAS generated on muse.ai, capture
// missed it - so detection now sees srcset/data-src-only imgs,
// force-loads lazy imgs in the 0x0 hidden tab, accepts portrait
// thumbnails (<200px wide), tries several candidates (one bad
// pending candidate used to block the real one), and reports why
// candidates were rejected.
async function museWait(beforeArr, canvasesArr, textLen, timeoutMs, head,
    opts) {
  const L = museLib();
  const o = opts || {};
  const recover = !!o.recover;
  const manual = !!o.manual;
  const beforeCount = o.imgCount || 0;
  const t0 = Date.now();
  const before = new Set((beforeArr || []).map(u => L.normUrl(u)));
  const beforeCanvas = new Set(canvasesArr || []);
  const badAlt = /avatar|profile|icon|logo|emoji|favicon/i;
  // Lifecycle evidence carried across Dart's wait chunks: a
  // candidate seen BEFORE generation was ever observed is a
  // suspect (home suggestion / history art) forever, across chunks.
  let genSeen = !!o.genSeenBefore, genSeenAt = genSeen ? t0 : 0;
  let genEndedAt = 0, lastCand = 0, lastPending = 0, lastOutside = 0;
  let bubbleFound = false, capturedWhere = '', lastDlErr = '', dlStep = '';
  const suspects = new Set(o.suspects || []);
  const firstSeenAt = {};
  let rej = {};
  const replyTail = () => {
    const t = L.bodyText().replace(/\s+/g, ' ').trim();
    return t.slice(-140);
  };
  const diag = () => 'wait ' + Math.round((Date.now() - t0) / 1000) +
    's, path=' + location.pathname + ', imgs=' + L.allImgs().length +
    ', cand=' + lastCand + ', pending=' + lastPending +
    ', outsideReply=' + lastOutside + ', bubble=' + bubbleFound +
    (capturedWhere ? ', captured=' + capturedWhere : '') +
    (lastDlErr ? ', dlErr=' + lastDlErr.slice(0, 80) : '') +
    (dlStep ? ', dlStep=' + dlStep : '') +
    ', blobs=' + ((window.__aisBlobs || []).length) +
    ', rej=' + JSON.stringify(rej) +
    ', generating=' + (genSeen ? 'seen' : 'never') +
    ', reply="..."' + replyTail() + '"';
  const fail = (stage, e, pending) => JSON.stringify({ok: false,
    stage: stage, e: String(e), pending: !!pending, diag: diag(),
    genSeen: genSeen, suspects: [...suspects].slice(0, 40),
    url: location.href});
  // Real Muse generated images are >25 KB and >=384px on the long side.
  // Live screenshot (v1.30.15) proved a 256x256 (17399B) UI briefcase
  // icon slipped past the old 256px / 5 KB floor.
  // Compact WebP generated images can be 12-24 KB; JPEG/PNG stay > 25000B,
  // while 256x256 UI icons are already rejected by dimsOk (>=384px) & chrome.
  const magicOk = (b) => {
    const isWebp = b.length > 10000 && b[0] === 0x52 && b[1] === 0x49 && b[8] === 0x57;
    if (isWebp) return true;
    return b.length > 25000 && (
      (b[0] === 0xFF && b[1] === 0xD8) ||
      (b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4E) ||
      (b[0] === 0x47 && b[1] === 0x49 && b[2] === 0x46));
  };
  const dimsOk = (w, h) => Math.max(w, h) >= 384 &&
    Math.min(w, h) >= 200 && w * h >= 90000;
  const fetchBuf = async (u) => {
    if (u.startsWith('blob:') || u.startsWith('data:')) {
      const r = await fetch(u);
      if (!r.ok) throw new Error('HTTP ' + r.status);
      const b = new Uint8Array(await r.arrayBuffer());
      if (!magicOk(b)) throw new Error('not an image (' + b.length + 'B)');
      return b;
    }
    const tryOnce = async (cred) => {
      const ctl = new AbortController();
      const killer = setTimeout(() => ctl.abort(), 60000);
      try {
        const r = await fetch(u, {
          credentials: cred,
          headers: {'Accept': 'image/jpeg,image/png,image/webp,*/*;q=0.8'},
          signal: ctl.signal,
        });
        if (!r.ok) throw new Error('HTTP ' + r.status);
        const b = new Uint8Array(await r.arrayBuffer());
        if (!magicOk(b)) throw new Error('not an image (' + b.length + 'B)');
        return b;
      } finally { clearTimeout(killer); }
    };
    try {
      return await tryOnce('include');
    } catch (e1) {
      // CDNs with Access-Control-Allow-Origin: * reject credentials:'include'.
      return await tryOnce('omit');
    }
  };
  const bufDims = async (buf) => {
    try {
      const bmp = await createImageBitmap(new Blob([buf]));
      return [bmp.width, bmp.height];
    } catch (e) { return [0, 0]; }
  };
  const candidates = () => {
    const out = [];
    rej = {seen: 0, small: 0, alt: 0, chrome: 0, oldLazy: 0, outside: 0, suspect: 0, early: 0};
    // Real DOM position (recover = newest last), across kinds.
    const pos = new Map();
    document.querySelectorAll('*').forEach((e, i) => pos.set(e, i));
    const at = (e) => pos.has(e) ? pos.get(e) : 0;
    // Ranking (v1.30.9 screenshot: chat showed a portrait card in
    // the latest assistant message, app returned an unrelated
    // image from elsewhere on the page): a candidate inside a
    // message element beats one outside, later message beats
    // earlier, portrait beats landscape.
    const msgAt = (e) => {
      const m = e.closest && e.closest(
        '[data-testid*="message" i], [data-message-id], article');
      return m ? at(m) : -1;
    };
    // OUR prompt bubble: smallest element holding the prompt head,
    // outside the composer. The result must sit AFTER it in DOM
    // order, inside the reply flow - never home suggestion art,
    // sidebar/history or header images (the twice-returned bag).
    const normTxt = (s) => (s || '').replace(/\s+/g, ' ').trim();
    const boxNow = L.findBox();
    let bubble = null;
    if (head) {
      const heads = [normTxt(head), normTxt(head.slice(0, 28)),
        normTxt(head.slice(0, 18))];
      const allTextEls = [...document.querySelectorAll(
        'div, p, span, li, pre, article, section')];
      for (const h of heads) {
        if (!h) continue;
        const hits = allTextEls.filter(e =>
          (!boxNow || (e !== boxNow && !boxNow.contains(e) &&
            !e.contains(boxNow))) &&
          normTxt(e.innerText || e.textContent || '').includes(h));
        // v1.30.29 Same-Chat-Per-Set: filter to innermost matching bubbles
        // and pick the NEWEST (bottom-most in DOM) so chained prompts in the
        // same thread always anchor after the latest prompt, not an earlier one.
        const leaves = hits.filter(e => !hits.some(o => o !== e && e.contains(o)));
        const pool = leaves.length ? leaves : hits;
        pool.sort((a, b) => {
          const posDiff = at(b) - at(a);
          if (posDiff) return posDiff;
          return normTxt(a.innerText || a.textContent || '').length -
            normTxt(b.innerText || b.textContent || '').length;
        });
        if (pool.length) { bubble = pool[0]; break; }
      }
    }
    bubbleFound = !!bubble;
    const boxAfterBubble = !!(bubble && boxNow &&
      (bubble.compareDocumentPosition(boxNow) & Node.DOCUMENT_POSITION_FOLLOWING));
    const isInsideBubble = (e) => {
      if (!bubble) return false;
      const rel = bubble.compareDocumentPosition(e);
      return !!(rel & Node.DOCUMENT_POSITION_CONTAINED_BY);
    };
    const inReply = (e) => {
      if (manual) return true;
      if (!bubble) return false;
      if (e.closest && e.closest(
          'header, nav, aside, footer, form')) return false;
      if (boxNow && (boxNow.contains(e) || e.contains(boxNow))) return false;
      const rel = bubble.compareDocumentPosition(e);
      // Inside our own bubble = the reference attachment preview,
      // never the result (compareDocumentPosition reports a
      // descendant as FOLLOWING|CONTAINED_BY - v1.30.11 harness:
      // the reference image was returned instead of the result).
      if (rel & Node.DOCUMENT_POSITION_CONTAINED_BY) return false;
      if (!(rel & Node.DOCUMENT_POSITION_FOLLOWING)) return false;
      // Must also sit BEFORE the composer (never bottom-bar / post-composer
      // drawers or icons - v1.30.15 live screenshot fix).
      if (boxAfterBubble &&
          !(boxNow.compareDocumentPosition(e) & Node.DOCUMENT_POSITION_PRECEDING)) {
        return false;
      }
      return true;
    };
    // Returns 2 for strict in-reply match, 1 for safe fallback
    // (separate preview panel / column-reverse / Shadow DOM where
    // the image is genuinely brand-new post-send), or 0 to reject.
    const eligibleTier = (e, src) => {
      const key = L.normUrl(src);
      if (e.closest && e.closest(
          'header, nav, aside, footer, form, .space-icon, .space-icon-hoverable, ' +
          '[data-testid*="hatch-nav-artifact"], [data-testid*="hatch-library-card"], ' +
          '[data-testid*="hatch-dock"]')) {
        rej.chrome++; return 0;
      }
      const clsStr = (e.className || '').toString();
      if (/\bsize-\[44px\]|\bsize-11\b/.test(clsStr)) {
        rej.chrome++; return 0;
      }
      const er = e.getBoundingClientRect ? e.getBoundingClientRect() : null;
      if (er && er.width > 0 && er.height > 0 && Math.max(er.width, er.height) < 96) {
        rej.small++; return 0;
      }
      if (boxNow && (boxNow.contains(e) || e.contains(boxNow))) {
        rej.chrome++; return 0;
      }
      if (!manual && boxAfterBubble &&
          (boxNow.compareDocumentPosition(e) & Node.DOCUMENT_POSITION_FOLLOWING)) {
        rej.chrome++; return 0;
      }
      if (isInsideBubble(e)) { rej.outside++; return 0; }
      if (suspects.has(key)) { rej.suspect++; return 0; }
      if (!firstSeenAt[key]) firstSeenAt[key] = Date.now();
      const strict = inReply(e);
      if (strict) {
        // Strictly inside our reply (after prompt bubble, not in
        // pre-send snapshot, not inside user bubble): even if Muse
        // finished generating before museWait started (fast model /
        // slow museSend waitEvidence), NEVER permanently blacklist
        // it as a suspect (v1.30.12 fix).
        if (!manual && !recover && !o.startedBefore && !o.genSeenBefore &&
            !genSeen && Date.now() - t0 < 2000) {
          rej.early++; return 0;
        }
        return 2;
      }
      // Outside strict DOM-following reply: could be home suggestion
      // art (must block!) OR a real generated image in a separate
      // preview panel / column-reverse list / Shadow DOM.
      if (!manual && !recover) {
        if (!o.startedBefore && !genSeen &&
            firstSeenAt[key] - t0 < 10000) {
          suspects.add(key); rej.suspect++; return 0;
        }
        if (!o.startedBefore &&
            firstSeenAt[key] < genSeenAt - 2000 && !o.genSeenBefore) {
          suspects.add(key); rej.suspect++; return 0;
        }
        if (!genSeen && !o.genSeenBefore &&
            (Date.now() - t0 < 12000 || firstSeenAt[key] - t0 < 8000)) {
          rej.outside++; return 0;
        }
      }
      return 1;
    };
    const imgs = L.allImgs();
    imgs.forEach((i, idx) => {
      const urls = L.imgUrls(i);
      const fresh = urls.filter(u => !before.has(L.normUrl(u)));
      if (!fresh.length) { rej.seen++; return; }
      const shown = L.imgSrc(i);
      const shownFresh = shown && !shown.startsWith('data:') &&
        !before.has(L.normUrl(L.abs(shown)));
      const isNewEl = recover || !beforeCount || idx >= beforeCount;
      // Old history img whose lazy data-src was never snapshotted:
      // only its fresh lazy URL is "new" - not the result. A new
      // element, or a displayed src that changed, is.
      if (!isNewEl && !shownFresh) { rej.oldLazy++; return; }
      if (badAlt.test((i.alt || '') + ' ' + (i.className || ''))) {
        rej.alt++; return;
      }
      if (i.closest && i.closest('header, nav, aside, footer')) {
        rej.chrome++; return;
      }
      const tier = eligibleTier(i, fresh[0]);
      if (!tier) return;
      L.forceLoad(i);
      const dl = fresh.filter(u => !u.startsWith('data:'))
        .concat(fresh.filter(u => u.startsWith('data:')));
      const isBlob = dl[0].startsWith('blob:') ? 1 : 0;
      if (!i.complete || !i.naturalWidth) {
        out.push({kind: 'img', el: i, src: dl[0], urls: dl,
          pending: true, area: 1, idx: at(i), msg: msgAt(i),
          portrait: 0, tier: tier, isBlob: isBlob});
      } else if (dimsOk(i.naturalWidth, i.naturalHeight)) {
        out.push({kind: 'img', el: i, src: dl[0], urls: dl,
          pending: false, area: i.naturalWidth * i.naturalHeight,
          idx: at(i), msg: msgAt(i),
          portrait: i.naturalHeight > i.naturalWidth ? 1 : 0,
          tier: tier, isBlob: isBlob, museMedia: /outline-media-protection-border/i.test((i.className || '').toString()) ? 1 : 0});
      } else rej.small++;
    });
    document.querySelectorAll('canvas').forEach((c, ci) => {
      if (!dimsOk(c.width, c.height)) return;
      if (beforeCanvas.has(L.canvasKey(c))) return;
      if (c.closest('header, nav, aside, footer')) return;
      const tier = eligibleTier(c, 'canvas:' + L.canvasKey(c));
      if (!tier) return;
      out.push({kind: 'canvas', el: c, src: 'canvas:' + L.canvasKey(c),
        urls: [], pending: false, area: c.width * c.height,
        idx: at(c), msg: msgAt(c),
        portrait: c.height > c.width ? 1 : 0, tier: tier});
    });
    document.querySelectorAll('div, figure, a').forEach((e, ei) => {
      const bg = getComputedStyle(e).backgroundImage || '';
      const m = bg.match(/url\(["']?([^"')]+)["']?\)/);
      if (m && !before.has(L.normUrl(L.abs(m[1]))) &&
          !m[1].startsWith('data:image/svg') &&
          !e.closest('header, nav, aside, footer')) {
        const tier = eligibleTier(e, L.abs(m[1]));
        if (tier) {
          out.push({kind: 'bg', el: e, src: L.abs(m[1]),
            urls: [L.abs(m[1])], pending: true, area: 1,
            idx: at(e), msg: msgAt(e), portrait: 0, tier: tier});
        }
      }
      if (e.tagName === 'A' && e.href && !before.has(L.normUrl(e.href)) &&
          /\.(png|jpe?g|webp|gif)(\?|#|$)/i.test(e.href) &&
          !e.closest('header, nav, aside, footer')) {
        const tier = eligibleTier(e, e.href);
        if (tier) {
          out.push({kind: 'bg', el: e, src: e.href, urls: [e.href],
            pending: true, area: 1, idx: at(e), msg: msgAt(e),
            portrait: 0, tier: tier});
        }
      }
    });
    // Latest assistant-message portrait card first, then loaded,
    // large, newest. Several are still tried, none blocks the rest.
    // Latest in the reply beats larger: a big reference/decoy
    // earlier in the flow must not outrank the generated card.
    return out.sort((a, b) =>
      ((b.museMedia || 0) - (a.museMedia || 0)) ||
      ((b.tier || 0) - (a.tier || 0)) ||
      ((b.isBlob || 0) - (a.isBlob || 0)) ||
      (b.msg - a.msg) || (a.pending - b.pending) ||
      (b.portrait - a.portrait) || (b.idx - a.idx) ||
      (b.area - a.area));
  };
  const download = async (cand) => {
    if (cand.kind === 'canvas') {
      const blob = await new Promise(res =>
        cand.el.toBlob(res, 'image/jpeg', 0.95));
      if (!blob) throw new Error('canvas empty');
      const b = new Uint8Array(await blob.arrayBuffer());
      if (!magicOk(b)) throw new Error('canvas not an image');
      return b;
    }
    let lastErr = '';
    for (const u of cand.urls) {
      try {
        const b = await fetchBuf(u);
        const d = await bufDims(b);
        if (dimsOk(d[0], d[1])) return b;
        lastErr = 'too small ' + d[0] + 'x' + d[1];
      } catch (e) { lastErr = String(e); }
    }
    if (cand.kind === 'img' && cand.el.naturalWidth) {
      try {
        const c = document.createElement('canvas');
        c.width = cand.el.naturalWidth; c.height = cand.el.naturalHeight;
        c.getContext('2d').drawImage(cand.el, 0, 0);
        const blob = await new Promise(res =>
          c.toBlob(res, 'image/jpeg', 0.95));
        if (blob) {
          const b = new Uint8Array(await blob.arrayBuffer());
          if (magicOk(b)) return b;
        }
      } catch (e) { lastErr = String(e); }
    }
    throw new Error(lastErr || 'download failed');
  };
  const finish = async (buf) => {
    if (buf.length > 3500000) {
      try {
        const bmp = await createImageBitmap(new Blob([buf]));
        const scale = Math.min(1, 2560 / Math.max(bmp.width, bmp.height));
        if (scale < 1) {
          const c = document.createElement('canvas');
          c.width = Math.round(bmp.width * scale);
          c.height = Math.round(bmp.height * scale);
          c.getContext('2d').drawImage(bmp, 0, 0, c.width, c.height);
          const blob = await new Promise(res =>
            c.toBlob(res, 'image/jpeg', 0.92));
          if (blob && blob.size > 5000 && blob.size < buf.length) {
            buf = new Uint8Array(await blob.arrayBuffer());
          }
        }
      } catch (e) { /* keep original */ }
    }
    let bin = '';
    for (let i = 0; i < buf.length; i += 32768) {
      bin += String.fromCharCode.apply(null, buf.subarray(i, i + 32768));
    }
    return JSON.stringify({ok: true, x: btoa(bin), diag: diag(),
      genSeen: genSeen, url: location.href});
  };
  const errPhrases = ['limit reached', 'rate limit',
    'too many requests', 'try again later', 'something went wrong',
    'unable to generate', 'cannot generate', "can't generate",
    'content policy', 'quota'];
  // v1.30.20: Live debug dump proved Muse creates its own 1600x1600 (311510B)
  // mascot blob + space-icon blobs during thread load at elapsed=0s!
  // NEVER blindly grab background __aisBlobs on tick 1. ONLY capture a blob
  // created AFTER explicitly clicking More options -> Download on an assistant
  // image reply (which triggers fs.raw -> URL.createObjectURL -> <a download>).
  const tryDownloadBlobs = async (beforeClickSet) => {
    const list = [];
    // <a download>.click() only fires for the explicitly downloaded image,
    // so always accept __aisDownloadBlob even if Muse reused a cached blob URL.
    if (window.__aisDownloadBlob) {
      list.push(window.__aisDownloadBlob);
    }
    const blobs = (window.__aisBlobs || []).slice().reverse();
    for (const b of blobs) {
      if (b && b.url && !beforeClickSet.has(b.url) && !list.includes(b.url)) {
        list.push(b.url);
      }
    }
    for (const u of list) {
      try {
        const buf = await fetchBuf(u);
        const d = await bufDims(buf);
        if (dimsOk(d[0], d[1])) return {buf: buf, url: u};
      } catch (e) { lastDlErr = String(e); }
    }
    return null;
  };
  // v1.30.24: Also accept any NEW image blob created AFTER museWait started
  // (t >= t0 - 2000, not in pre-send snapshot, not Muse's 311510B mascot logo,
  // and passing dimsOk >= 384x200). Works with the document_start
  // IntersectionObserver shim even if Muse renders via canvas/shadow DOM.
  const tryPostSendBlobs = async () => {
    if (!recover && !manual &&
        /^\/(ideas|feed|goals|library|settings)(\/|$)/i.test(location.pathname)) return null;
    // If a blob URL is already mounted on an <img> in the DOM, let candidates()
    // judge it (so rejected chrome/hatch-library-card/size-11 icons can NEVER
    // slip through tryPostSendBlobs!).
    const domImgSrcs = new Set();
    for (const i of L.allImgs()) {
      for (const u of L.imgUrls(i)) domImgSrcs.add(u);
    }
    const blobs = (window.__aisBlobs || []).slice().reverse();
    for (const b of blobs) {
      if (!b || !b.url) continue;
      if (domImgSrcs.has(b.url)) continue;
      if (b.t && b.t < t0 - 2000) continue;
      if (b.size === 311510 || b.size === 177028 || (b.size && b.size < 15000)) continue;
      if (!recover && seenUrl(b.url)) continue;
      const last = triedAt[b.url] || 0;
      if (Date.now() - last < 15000) continue;
      triedAt[b.url] = Date.now();
      try {
        const buf = await fetchBuf(b.url);
        const d = await bufDims(buf);
        if (dimsOk(d[0], d[1])) return {buf: buf, url: b.url};
      } catch (e) { lastDlErr = String(e); }
    }
    return null;
  };
  // Single-gesture pointer press (never double-toggles Radix DropdownMenuTrigger).
  const pointerTap = (el) => {
    try { el.focus && el.focus(); } catch (e) {}
    try {
      el.dispatchEvent(new PointerEvent('pointerdown', {bubbles: true, cancelable: true, button: 0, pointerType: 'mouse'}));
      el.dispatchEvent(new PointerEvent('pointerup', {bubbles: true, cancelable: true, button: 0, pointerType: 'mouse'}));
    } catch (e) {
      try { el.dispatchEvent(new MouseEvent('mousedown', {bubbles: true, cancelable: true, button: 0})); } catch (_) {}
      try { el.dispatchEvent(new MouseEvent('mouseup', {bubbles: true, cancelable: true, button: 0})); } catch (_) {}
    }
  };
  const closeMenus = () => {
    try {
      document.dispatchEvent(new KeyboardEvent('keydown', {key: 'Escape', code: 'Escape', bubbles: true, cancelable: true}));
      document.body && document.body.dispatchEvent(new KeyboardEvent('keydown', {key: 'Escape', code: 'Escape', bubbles: true, cancelable: true}));
    } catch (e) {}
  };
  // Returns candidate assistant More options buttons in priority order:
  // 1) Paired with Share (100% image/media attachment)
  // 2) Other non-first More options buttons (when msgs >= 2, skip the 1st which is the user prompt)
  const findAssistantMoreBtns = () => {
    const btns = [...document.querySelectorAll(
      'button[aria-label="More options"], [role="button"][aria-label*="More options" i]')];
    if (btns.length < 2 && !manual && !recover) return [];
    const hasSibling = (b, sel) => {
      let cur = b.parentElement;
      for (let d = 0; d < 6 && cur; d++, cur = cur.parentElement) {
        if (cur.querySelector(sel)) return true;
      }
      return false;
    };
    const shareBtns = btns.filter(b => hasSibling(b, 'button[aria-label="Share"]')).reverse();
    // Skip btns[0] (user prompt More options) when there are >= 2 More options buttons.
    const others = (btns.length >= 2 ? btns.slice(1) : btns)
      .filter(b => !shareBtns.includes(b))
      .reverse();
    return shareBtns.concat(others);
  };
  let dlMenuTriedAt = 0;
  const triggerMuseDownload = async () => {
    const moreBtns = findAssistantMoreBtns();
    if (!moreBtns.length) { dlStep = 'no-more-btn'; return null; }
    dlMenuTriedAt = Date.now();
    const findDlItem = (skip) => {
      const match = (e) => {
        if (e === skip || e.getAttribute('role') === 'menu') return false;
        if (e.querySelector && e.querySelector('[role="menuitem"], [data-radix-collection-item]')) return false;
        if (e.children.length > 3) return false;
        const txt = ((e.getAttribute('aria-label') || '') + ' ' + (e.innerText || '').trim()).trim();
        return /^(download|save( image| photo)?)$/i.test(txt) ||
          (/download|save image|save photo/i.test(txt) && txt.length < 40);
      };
      return [...document.querySelectorAll(
        '[role="menuitem"], [data-radix-collection-item], button, a, [role="button"]')].find(match) ||
        [...document.querySelectorAll(
          '[role="menu"] div, [role="menu"] li, [data-radix-popper-content-wrapper] div')].find(match) ||
        null;
    };
    for (let bi = 0; bi < moreBtns.length; bi++) {
      const moreBtn = moreBtns[bi];
      dlStep = 'opening-menu-' + bi;
      pointerTap(moreBtn);
      let dlBtn = null;
      const menuUntil = Date.now() + 2400;
      let triedClick = false, triedKey = false;
      while (!dlBtn && Date.now() < menuUntil) {
        await L.sleep(200);
        dlBtn = findDlItem(moreBtn);
        if (!dlBtn && !triedClick && Date.now() > menuUntil - 1700) {
          triedClick = true;
          if (!document.querySelector('[role="menuitem"], [data-radix-collection-item]')) {
            try { moreBtn.click(); } catch (e) {}
          }
        }
        if (!dlBtn && !triedKey && Date.now() > menuUntil - 900) {
          triedKey = true;
          if (!document.querySelector('[role="menuitem"], [data-radix-collection-item]')) {
            try {
              moreBtn.focus && moreBtn.focus();
              moreBtn.dispatchEvent(new KeyboardEvent('keydown', {key: 'Enter', code: 'Enter', bubbles: true, cancelable: true}));
            } catch (e) {}
          }
        }
      }
      if (!dlBtn) {
        closeMenus();
        await L.sleep(250);
        continue;
      }
      // Snapshot ALL existing blobs RIGHT BEFORE clicking Download so startup
      // mascot/space blobs can NEVER be returned as the download result!
      const beforeClickSet = new Set((window.__aisBlobs || []).map(b => b && b.url).filter(Boolean));
      window.__aisCaptureDownload = true;
      window.__aisDownloadBlob = '';
      dlStep = 'clicked-dl-' + bi;
      try {
        pointerTap(dlBtn); try { dlBtn.click(); } catch (e) {}
        const waitUntil = Date.now() + 20000;
        while (Date.now() < waitUntil) {
          const hasNew = window.__aisDownloadBlob ||
            (window.__aisBlobs || []).some(b => b && b.url && !beforeClickSet.has(b.url));
          if (hasNew) {
            dlStep = 'got-blob-' + bi;
            const hit = await tryDownloadBlobs(beforeClickSet);
            if (hit) return hit;
          }
          await L.sleep(300);
        }
        dlStep = 'blob-timeout-' + bi;
        const hit = await tryDownloadBlobs(beforeClickSet);
        if (hit) return hit;
      } finally {
        window.__aisCaptureDownload = false;
        closeMenus();
      }
    }
    if (!dlStep.startsWith('blob-timeout')) dlStep = 'no-dl-item';
    return null;
  };
  const deadline = Date.now() + (timeoutMs || 150000);
  const stable = {};
  const triedAt = {};
  try {
    while (Date.now() < deadline) {
      const gen = L.generating();
      if (gen) { if (!genSeen) genSeenAt = Date.now();
        genSeen = true; genEndedAt = 0; }
      else if (genSeen && !genEndedAt) genEndedAt = Date.now();
      const offThread = !recover && !manual &&
        /^\/(ideas|feed|goals|library|settings)(\/|$)/i.test(location.pathname);
      const cand = offThread ? [] : candidates();
      lastOutside = rej.outside || 0;
      lastCand = cand.filter(c => !c.pending).length;
      lastPending = cand.filter(c => c.pending).length;
      // Try several candidates: a placeholder/erroring one must
      // never block the real picture behind it.
      for (const c of cand.slice(0, 6)) {
        if (!c.pending && !recover && !(c.museMedia && c.isBlob)) {
          stable[c.src] = (stable[c.src] || 0) + 1;
          if (stable[c.src] < 2) continue; // placeholder-swap guard
        }
        const last = triedAt[c.src] || 0;
        if (Date.now() - last < (c.pending ? 15000 : 30000)) continue;
        triedAt[c.src] = Date.now();
        try {
          const buf = await download(c);
          capturedWhere = (c.tier === 2 ? 'in-reply' : 'post-send') +
            ' kind=' + c.kind + ' msgPos=' + c.msg + ' elapsed=' +
            Math.round((Date.now() - t0) / 1000) + 's';
          return await finish(buf);
        } catch (e) {
          lastDlErr = String(e);
          // If the image IS loaded with valid dimensions on screen
          // (or is a direct http(s) URL) but browser CORS blocked
          // fetch() and tainted canvas, hand the verified URL(s) to
          // Dart so native http.get downloads it without CORS.
          const httpUrls = (c.urls || []).filter(u => /^https?:\/\//i.test(u));
          const sizeRejected = /too small|not an image/i.test(lastDlErr);
          if (!sizeRejected && httpUrls.length && (!c.pending || recover)) {
            capturedWhere = (c.tier === 2 ? 'in-reply-remote' : 'post-send-remote') +
              ' kind=' + c.kind + ' msgPos=' + c.msg + ' elapsed=' +
              Math.round((Date.now() - t0) / 1000) + 's';
            return JSON.stringify({ok: true, remoteUrls: httpUrls,
              diag: diag(), genSeen: genSeen, url: location.href});
          }
        }
        if (Date.now() >= deadline) break;
      }
      // Headless 0x0 tab rescue + full-res fs.raw download: when the assistant
      // reply's React/Share/More options buttons are present but no <img> mounted,
      // click More options -> Download to pull the full-resolution image blob!
      const onThread = /^\/thread\/(?!new\/?$)[^/]+/i.test(location.pathname);
      if (!cand.length && !offThread && (recover || manual || (onThread && Date.now() - t0 >= 12000))) {
        const pbHit = await tryPostSendBlobs();
        if (pbHit) {
          capturedWhere = 'post-send-blob elapsed=' +
            Math.round((Date.now() - t0) / 1000) + 's';
          return await finish(pbHit.buf);
        }
      }
      // v1.30.26: Do NOT auto-click More options menus during wait! Live
      // Android dump proved Muse's More options menu only has Reply/Copy/Share
      // (no Download) and clicking it can navigate the tab to /ideas. With the
      // 1080x2400 offscreen GeckoDisplay, Muse mounts <img class="outline-media-protection-border">
      // directly in the thread.
      if (!recover) {
        // Explicit limit/error reply near the end of the page:
        // fail fast, don't burn 15 min. (Whole-page search used
        // to match stale sidebar text.)
        const now = L.bodyText();
        if (genSeen && now.length > (textLen || 0) && !gen) {
          const tail = now.slice(-2500).toLowerCase();
          const hit = errPhrases.find(p => tail.includes(p));
          if (hit) return fail('wait',
            'Muse replied with an error/limit message ("' + hit +
            '"). Wait a bit or check the account, then try again.');
        }
        // Generation ended, reply present, still no candidate
        // after force-loading everything: text-only reply.
        // v1.30.24: Muse often sends an async ack ("Generating your ... now.")
        // and turns off Stop while the image generates in the background.
        // Do not abort at 60s on an ack reply; wait up to 180s.
        const ackTail = now.slice(-1500);
        const isGenAck = /(generating your|creating your|making your|baniye dicchi|working on it|coming right up|i'll generate|i am generating)/i.test(ackTail);
        const textOnlyMs = isGenAck ? 180000 : 90000;
        if (genEndedAt && Date.now() - genEndedAt > textOnlyMs &&
            !cand.length) {
          return fail('wait', 'Muse replied with text only, no ' +
            'image. Reply tail is in the diagnostic below.');
        }
      }
      await L.sleep(300);
    }
    return fail('wait', recover
      ? 'No generated image found on the Muse page yet.'
      : 'No generated image appeared yet (slow net / still generating).',
      true);
  } catch (e) {
    return fail('driver', e, true);
  }
}

// Back-compat single-call wrapper (desktop/tests).
async function museDrive(prompt, refs, timeoutMs) {
  const s = JSON.parse(await museSend(prompt, refs));
  if (!s.ok) return JSON.stringify(s);
  return museWait(s.before, s.canvases, s.textLen,
    timeoutMs || 240000, prompt.slice(0, 40), {imgCount: s.imgCount});
}
''';

/// Status probe: signed in (composer present) or not. Answers JSON
/// {composer:bool, url:"..."}.
const museStatusJs = r'''
(async () => {
  const sleep = (ms) => new Promise(r => setTimeout(r, ms));
  const visible = (e) => {
    const cs = getComputedStyle(e);
    if (cs.display === 'none' || cs.visibility === 'hidden') return false;
    if (innerWidth < 50 || innerHeight < 50) return true;
    const r = e.getBoundingClientRect();
    return r.width >= 8 && r.height >= 8;
  };
  const composerEl = () => [...document.querySelectorAll(
    'textarea, [contenteditable]:not([contenteditable="false"]), ' +
    '[role="textbox"], [data-testid*="composer" i], ' +
    '[data-testid*="message-input" i]')]
    .find(e => visible(e) && !e.disabled && !e.readOnly &&
      !/search|password/.test(((e.getAttribute('placeholder') || '') +
        ' ' + (e.getAttribute('aria-label') || '')).toLowerCase()));
  const loginEvidence = () =>
    /\/(login|signin|sign-in|auth)(\/|\?|#|$)/i.test(location.pathname) ||
    [...document.querySelectorAll('input[type="password"]')]
      .some(e => visible(e));
  const signInBtn = () =>
    [...document.querySelectorAll('button, a, [role="button"]')]
      .some(e => visible(e) &&
        /^(sign in|log in|login)$/i.test((e.innerText || '').trim()));
  // 90s: his net can be ~12 KB/s - the old 15s probe declared
  // "Not signed in" while the signed-in page was still loading.
  const until = Date.now() + 90000;
  while (true) {
    const box = composerEl();
    const login = loginEvidence();
    const btn = signInBtn();
    const diag = {
      composer: !!box,
      composerTag: box ? box.tagName.toLowerCase() : '',
      login: login,
      signInButton: btn,
      ready: document.readyState,
      path: location.pathname,
      bodyChars: document.body ? (document.body.innerText || '').length : 0,
      vw: innerWidth, vh: innerHeight,
      url: location.href,
    };
    if (box && !login) return JSON.stringify(diag);
    if (login && Date.now() > until - 60000) return JSON.stringify(diag);
    if (Date.now() >= until) return JSON.stringify(diag);
    await sleep(700);
  }
})()
''';

class MuseSessionManager {
  MuseSessionManager._();

  /// One Muse tab, one job: Test/Recover/Refresh resetting the tab
  /// mid-generation killed the running generation. Generation claims
  /// the tab; the others refuse with a clear message instead.
  static bool _generating = false;

  /// Diagnostic of the last successful capture (in-reply position,
  /// generating seen, elapsed) - shown in the result trace so a
  /// wrong image can be pinpointed to a stage.
  static String lastCaptureDiag = '';
  static bool get generating => _generating;
  static void _claimIdle(String what) {
    if (_generating) {
      throw MuseWebException(
          'Muse generation cholche - sesh hole $what dao. '
          'Majhkhane tab reset korle generation nosto hobe.');
    }
  }

  static bool get browserSupported =>
      Platform.isWindows ||
      Platform.isLinux ||
      Platform.isMacOS ||
      AndroidGecko.supported;

  /// True when a Muse session was saved on this device.
  static Future<bool> hasSavedSession() async =>
      // Tombstone wins even if a stale synced copy reappears.
      !await MuseWebStore.wasRemoved() &&
      museSessionLooksValid(await MuseWebStore.load());

  /// One-time sign-in in the app's own browser profile. The user signs
  /// in himself on muse.ai; afterwards the session cookies are saved
  /// (status only - no email is read or shown). Returns true when a
  /// session was captured.
  static Future<bool> signInWithBrowser() async {
    if (AndroidGecko.supported) {
      final cookies = await AndroidGecko.museSignIn();
      if (cookies.isEmpty) return false;
      await MuseWebStore.save(jsonEncode({'cookies': cookies}));
      return true;
    }
    if (!ChromiumBrowser.supported) {
      throw const MuseWebException(
          'Muse sign-in needs the desktop (Windows) or Android build.');
    }
    final svc = ImagePromptService.instance;
    await svc.closeBrowserForSignIn();
    // Normal browser window on muse.ai; the user signs in and closes
    // the window, then the cookies are read from the profile.
    await ChromiumBrowser.launchPlain(
      preferredExecutable: svc.browserPath,
      url: museHomeUrl,
      autoClose: false,
    );
    await Future.delayed(const Duration(milliseconds: 600));
    return refreshFromBrowser();
  }

  /// Re-reads the muse.ai cookies from the signed-in browser profile
  /// and saves them. False when the profile is not signed in.
  static Future<bool> refreshFromBrowser() async {
    _claimIdle('Refresh');
    List<Map<String, dynamic>> cookies;
    if (AndroidGecko.supported) {
      cookies = await AndroidGecko.museCookies();
    } else if (ChromiumBrowser.supported) {
      final b = await ChromiumBrowser.backgroundBrowser(
          preferredExecutable: ImagePromptService.instance.browserPath);
      if (b == null) return false;
      cookies = await b.museCookies();
    } else {
      return false;
    }
    if (cookies.isEmpty) return false;
    await MuseWebStore.save(jsonEncode({'cookies': cookies}));
    return true;
  }

  /// Opens muse.ai in the signed-in profile and checks the composer
  /// is there. Slow-net proof: up to 3 probe attempts (90s in-page
  /// each, tab reset between), progress lines while waiting, and
  /// "Not signed in" ONLY on positive login evidence. Returns the
  /// shared [MuseAuthState] plus diagnostic lines (stage, cookie
  /// count, tab/probe result - never cookie values or emails).
  static Future<
      ({
        bool ok,
        MuseAuthState state,
        String message,
        List<String> lines
      })> test({void Function(String line)? onProgress}) async {
    _claimIdle('Test');
    var cookies = 0;
    try {
      cookies = museCookieCount(await MuseWebStore.load());
    } catch (_) {}
    final lines = <String>['Saved Muse cookies: $cookies'];
    MuseAuthState state = cookies > 0
        ? MuseAuthState.sessionSaved
        : MuseAuthState.notSignedIn;
    for (var attempt = 1; attempt <= 3; attempt++) {
      onProgress?.call(
          'Muse check $attempt/3: page load hocche (slow net hole '
          '2-3 minute lagte pare)...');
      try {
        final r = await _eval(museStatusJs,
            timeout: const Duration(seconds: 150));
        final j = jsonDecode(r) as Map<String, dynamic>;
        state = museAuthFromProbe(
          composer: j['composer'] == true,
          login: j['login'] == true,
          signInButton: j['signInButton'] == true,
        );
        lines.add('Probe $attempt: tab connected, path=${j['path']}, '
            'ready=${j['ready']}, composer=${j['composer']} '
            '(${j['composerTag']}), login=${j['login']}, '
            'signInBtn=${j['signInButton']}, page=${j['bodyChars']} chars, '
            'view=${j['vw']}x${j['vh']}');
        if (state != MuseAuthState.checking) break;
      } catch (e) {
        lines.add('Probe $attempt: tab answer pay ni ($e)');
        state = MuseAuthState.checking;
      }
      if (attempt < 3) {
        onProgress?.call('Abar check kori (fresh tab)...');
        await resetTab();
        await Future.delayed(const Duration(seconds: 3));
      }
    }
    final message = switch (state) {
      MuseAuthState.signedIn => 'Muse: Signed in (composer found). '
          'Generate korte paro.',
      MuseAuthState.notSignedIn =>
        'Muse: Not signed in - Settings-e giye Muse sign in koro.',
      _ => 'Muse: Session saved ache, kintu slow net-er jonno page '
          'confirm kora jay ni. Net ektu valo hole Test abar dao, '
          'na hole generate try koro.',
    };
    return (
      ok: state == MuseAuthState.signedIn,
      state: state,
      message: message,
      lines: [message, ...lines],
    );
  }

  /// Remove = real sign-out on Android: clears muse.ai cookies in
  /// the built-in profile + drops the hidden tab + tombstones the
  /// saved copy, so Refresh cannot resurrect a removed session.
  static Future<void> removeSession() async {
    _claimIdle('Remove');
    await MuseWebStore.clear();
    if (AndroidGecko.supported) {
      await AndroidGecko.museClearSession().catchError((_) {});
    } else if (ChromiumBrowser.supported) {
      try {
        final b = await ChromiumBrowser.backgroundBrowser(
            preferredExecutable: ImagePromptService.instance.browserPath);
        await b?.clearMuseCookies();
      } catch (_) {}
    }
  }

  /// Drops the hidden muse.ai tab so the next probe/generation
  /// opens a fresh one in the signed-in profile.
  static Future<void> resetTab() async {
    if (AndroidGecko.supported) {
      await AndroidGecko.museResetTab().catchError((_) {});
    } else if (ChromiumBrowser.supported) {
      try {
        final b = await ChromiumBrowser.backgroundBrowser(
            preferredExecutable: ImagePromptService.instance.browserPath);
        await b?.closeMuseTab();
      } catch (_) {}
    }
  }

  /// Generates one image through the signed-in muse.ai page and
  /// returns its raw bytes. [refs] are reference image bytes.
  static Future<Uint8List> generateImage(
    String prompt, {
    List<Uint8List> refs = const [],
    bool keepChat = false,
    Duration timeout = const Duration(minutes: 15),
  }) async {
    if (_generating) {
      throw const MuseWebException(
          'Muse generation already cholche - ekta sesh hole porer ta.');
    }
    _generating = true;
    lastCaptureDiag = '';
    try {
      return await _generateImage(prompt,
          refs: refs, keepChat: keepChat, timeout: timeout);
    } finally {
      _generating = false;
    }
  }

  static Future<Uint8List> _generateImage(
    String prompt, {
    List<Uint8List> refs = const [],
    bool keepChat = false,
    Duration timeout = const Duration(minutes: 15),
  }) async {
    if (!await hasSavedSession()) {
      final got = await MuseWebStore.wasRemoved()
          ? false
          : await refreshFromBrowser().catchError((_) => false);
      if (!got) {
        throw const MuseWebException(
            'No Muse session: Settings-e giye Muse sign in koro.',
            expired: true);
      }
    }
    // One command = one NEW chat (his order, v1.30.9): generating
    // in the previously open chat returned an old image. Verified
    // empty before anything is sent; single/double reference
    // images of this command all happen inside this one chat.
    // v1.30.29 Same-Chat-Per-Set: when keepChat is true (chained variant in
    // the active set: Foldable, 24h, Dual, Battery, Mix), stay in the open
    // /thread/<uuid> chat if composer is ready; otherwise open a fresh chat.
    var stayedInChat = false;
    var before = <dynamic>[];
    var canvases = <dynamic>[];
    var textLen = 0;
    var imgCount = 0;
    var hasPreSnap = false;
    if (keepChat) {
      try {
        final st = jsonDecode(await _eval(
            '$museDriverJs\n(function(){const s=museChatStateObj();'
            r'const ok=s.composer&&!s.login&&/^\/thread\/(?!new\/?$)[^\/]+/i.test(s.path||"");'
            'if(!ok)return JSON.stringify({stay:false});'
            'const L=museLib();'
            'return JSON.stringify({stay:true,before:L.snapshotSrcs(),'
            'canvases:L.snapshotCanvases(),textLen:L.bodyText().length,'
            'imgCount:L.allImgs().length});})()',
            timeout: const Duration(seconds: 30))) as Map<String, dynamic>;
        if (st['stay'] == true) {
          stayedInChat = true;
          before = (st['before'] as List?) ?? [];
          canvases = (st['canvases'] as List?) ?? [];
          textLen = (st['textLen'] as num?)?.toInt() ?? 0;
          imgCount = (st['imgCount'] as num?)?.toInt() ?? 0;
          hasPreSnap = true;
        }
      } catch (_) {}
    }
    if (!stayedInChat) {
      await _startNewChat();
    }
    final deadline = DateTime.now().add(timeout);
    Duration left() => deadline.difference(DateTime.now());
    // Pre-send snapshot of the EMPTY chat: if the send eval is
    // lost to a page navigation, wait can still tell the new
    // image from anything that was already on the page.
    if (!hasPreSnap) {
      try {
        final snap = jsonDecode(await _eval('$museDriverJs\nmuseSnapshot()',
            timeout: const Duration(seconds: 90))) as Map<String, dynamic>;
        before = (snap['before'] as List?) ?? [];
        canvases = (snap['canvases'] as List?) ?? [];
        textLen = (snap['textLen'] as num?)?.toInt() ?? 0;
        imgCount = (snap['imgCount'] as num?)?.toInt() ?? 0;
      } catch (_) {/* send phase snapshots again */}
    }
    // Phase 1: send. Retry once ONLY when provably unsent.
    var sent = false;
    var genSeenFromSend = false;
    for (var attempt = 0; attempt < 2 && !sent; attempt++) {
      final args = jsonEncode([
        prompt,
        [for (final r in refs) base64Encode(r)],
      ]);
      Map<String, dynamic>? j;
      try {
        j = jsonDecode(await _eval('$museDriverJs\nmuseSend(...$args)',
            timeout: const Duration(minutes: 6))) as Map<String, dynamic>;
      } on MuseWebException catch (e) {
        if (e.expired) rethrow;
        // No answer: page may have navigated after submitting.
        // Never re-send (quota); go to wait with pre-snapshot.
        sent = true;
        break;
      } catch (_) {
        // No answer: page may have navigated after submitting.
        // Never re-send (quota); go to wait with pre-snapshot.
        sent = true;
        break;
      }
      if (j['ok'] == true) {
        before = (j['before'] as List?) ?? before;
        canvases = (j['canvases'] as List?) ?? canvases;
        textLen = (j['textLen'] as num?)?.toInt() ?? textLen;
        imgCount = (j['imgCount'] as num?)?.toInt() ?? imgCount;
        if (j['genSeen'] == true) genSeenFromSend = true;
        sent = true;
        break;
      }
      final stage = (j['stage'] ?? 'driver').toString();
      final unsent = j['unsent'] == true;
      if (attempt == 0 && unsent && museStageRetryable(stage)) {
        await resetTab();
        await refreshFromBrowser().catchError((_) => false);
        await Future.delayed(const Duration(seconds: 2));
        // Fresh tab = fresh page: verify a new empty chat again
        // before the retry send (still this one command).
        await _startNewChat();
        continue;
      }
      final mapped = museStageError(
          stage, '${j['e'] ?? 'unknown error'} [${j['diag'] ?? ''}]',
          login: j['login'] == true);
      throw MuseWebException(mapped.message, expired: mapped.expired);
    }
    // Phase 2: wait in re-askable chunks. Navigation, bridge
    // reconnects and slow-net stalls lose nothing: each chunk runs
    // in whatever muse.ai page is current. 15 min total for his
    // ~1 KB/s net; explicit limit/text-only replies fail fast in JS.
    var lastDiag = '';
    var genSeenBefore = genSeenFromSend;
    var startedBefore = false;
    var suspects = <dynamic>[];
    final head = prompt.substring(0, prompt.length < 40 ? prompt.length : 40);
    while (left() > const Duration(seconds: 20)) {
      final chunkMs = left().inMilliseconds > 170000
          ? 150000
          : left().inMilliseconds - 20000;
      final args = jsonEncode([
        before, canvases, textLen, chunkMs,
        head,
        {'imgCount': imgCount, 'genSeenBefore': genSeenBefore,
         'startedBefore': startedBefore, 'suspects': suspects},
      ]);
      Map<String, dynamic>? j;
      try {
        j = jsonDecode(await _eval('$museDriverJs\nmuseWait(...$args)',
            timeout: Duration(milliseconds: chunkMs + 60000)))
            as Map<String, dynamic>;
      } catch (e) {
        lastDiag = 'tab answer pay ni ($e), abar check kori';
        startedBefore = true;
        await Future.delayed(const Duration(seconds: 5));
        continue;
      }
      if (j['ok'] == true) {
        final bytes = await _extractCapturedBytes(j);
        if (bytes != null) {
          lastCaptureDiag = (j['diag'] ?? '').toString();
          return bytes;
        }
        if (j['x'] is String) {
          throw const MuseWebException(
              'Muse generation failed (download): Image download hoy ni. '
              'The downloaded file was not a real image.');
        }
        // Transient remoteUrls download failure (slow net / 502): keep waiting.
        lastDiag = 'remoteUrls download retry [${j['diag'] ?? ''}]';
        startedBefore = true;
        if (j['genSeen'] == true) genSeenBefore = true;
        await Future.delayed(const Duration(seconds: 4));
        continue;
      }
      lastDiag = (j['diag'] ?? '').toString();
      lastCaptureDiag = lastDiag;
      startedBefore = true;
      if (j['genSeen'] == true) genSeenBefore = true;
      if (j['suspects'] is List) suspects = j['suspects'] as List;
      if (j['pending'] == true) continue;
      // Capture may have missed a finished picture (live evidence
      // v1.30.6: image WAS on muse.ai). Recovery-scan before
      // failing - never re-sends, so no quota risk.
      final recovered = await _recoverScan(before, canvases, imgCount, head, genSeenBefore, suspects);
      if (recovered != null) return recovered;
      final mapped = museStageError((j['stage'] ?? 'wait').toString(),
          '${j['e'] ?? 'unknown error'} [$lastDiag]');
      throw MuseWebException(mapped.message, expired: mapped.expired);
    }
    final recovered = await _recoverScan(before, canvases, imgCount, head, genSeenBefore, suspects);
    if (recovered != null) return recovered;
    final mapped = museStageError('wait',
        '15 minute-eo image ashe ni (net khub slow / generation atke '
        'ache). Muse-e dhuke dekho image hoise kina; hoile Settings '
        'theke "Recover image (current chat)" dao. [$lastDiag]');
    throw MuseWebException(mapped.message, expired: mapped.expired);
  }

  /// Starts a NEW, verified-empty chat for one generation command.
  /// Routes: already empty -> pass; New chat button; navigate to
  /// muse.ai root then poll the fresh page (slow-net generous).
  /// Fails stage 'newchat' rather than generating in the old chat,
  /// where capture returned an old image (v1.30.9 live report).
  static Future<void> _startNewChat() async {
    var lastDiag = '';
    var login = false;
    for (var round = 0; round < 2; round++) {
      Map<String, dynamic>? j;
      try {
        j = jsonDecode(await _eval('$museDriverJs\nmuseNewChat()',
            timeout: const Duration(seconds: 120)))
            as Map<String, dynamic>;
      } catch (e) {
        // Navigation may have killed the eval, or the page is
        // still loading on a ~1 KB/s net: poll the state instead.
        lastDiag = 'newchat eval answer pay ni ($e)';
      }
      if (j != null) {
        lastDiag = (j['diag'] ?? '').toString();
        login = j['login'] == true;
        if (j['ok'] == true) return;
        if (login) break;
      }
      // Navigating (or eval lost): wait for the fresh page to
      // prove it is an empty chat with a composer.
      final polled = await _pollEmptyChat(
          const Duration(minutes: 4));
      if (polled.ok) return;
      lastDiag = polled.diag;
      login = polled.login;
      if (login) break;
      if (round == 0) {
        await resetTab();
        await Future.delayed(const Duration(seconds: 2));
      }
    }
    final mapped = museStageError(
        'newchat',
        '${login ? 'Muse sign-in page dekhacche.' : 'Purano chat-e generate korbo na - wrong/old image ashte pare.'} '
        'Net slow hole abar try koro. [$lastDiag]',
        login: login);
    throw MuseWebException(mapped.message, expired: login);
  }

  /// Polls museChatState() until the page is a verified empty
  /// chat (composer present, no messages), login evidence, or
  /// [budget] runs out. Eval failures while the page loads are
  /// normal on a slow net and just keep polling.
  static Future<({bool ok, bool login, String diag})> _pollEmptyChat(
      Duration budget) async {
    final until = DateTime.now().add(budget);
    var diag = 'newchat poll: page answer pay ni';
    while (DateTime.now().isBefore(until)) {
      try {
        final j = jsonDecode(await _eval(
            '$museDriverJs\nmuseChatState()',
            timeout: const Duration(seconds: 60)))
            as Map<String, dynamic>;
        diag = 'newchat poll: path=${j['path']}, '
            'composer=${j['composer']}, msgs=${j['msgs']}, '
            'bigImgs=${j['bigImgs']}, login=${j['login']}, '
            'ready=${j['ready']}';
        if (j['empty'] == true) return (ok: true, login: false, diag: diag);
        if (j['login'] == true) {
          return (ok: false, login: true, diag: diag);
        }
      } catch (_) {/* page still loading / bridge reconnecting */}
      await Future.delayed(const Duration(seconds: 1));
    }
    return (ok: false, login: false, diag: diag);
  }

  /// Recovery scan: the picture may already be finished in THIS
  /// command's chat even though wait missed it. Scans only the
  /// current chat page - never reloads home or opens history,
  /// which is how an old/other chat's image got returned
  /// (v1.30.9). Only images NOT in the pre-send snapshot of the
  /// empty chat are taken. Null when not found.
  static Future<Uint8List?> _recoverScan(List<dynamic> before,
      List<dynamic> canvases, int imgCount, String head,
      bool genSeenBefore, List<dynamic> suspects) async {
    for (var round = 0; round < 2; round++) {
      try {
        final args = jsonEncode([
          before, canvases, 1 << 30, 100000, head,
          {'imgCount': imgCount, 'recover': true,
           'genSeenBefore': genSeenBefore, 'startedBefore': true,
           'suspects': suspects},
        ]);
        final j = jsonDecode(await _eval('$museDriverJs\nmuseWait(...$args)',
            timeout: const Duration(seconds: 160)))
            as Map<String, dynamic>;
        if (j['ok'] == true) {
          final bytes = await _extractCapturedBytes(j);
          if (bytes != null) return bytes;
        }
      } catch (_) {/* second scan round below */}
      if (round == 0) {
        await Future.delayed(const Duration(seconds: 8));
      }
    }
    return null;
  }

  /// Manual recovery (Settings): pulls the newest generated
  /// picture from the CURRENT chat only - never reloads home or
  /// history, so it cannot return another chat's image. For when
  /// generation finished in this chat but capture missed it.
  static Future<Uint8List> recoverLastImage() async {
    _claimIdle('Recover');
    if (!await hasSavedSession()) {
      throw const MuseWebException(
          'No Muse session: Settings-e giye Muse sign in koro.',
          expired: true);
    }
    var lastDiag = '';
    for (var round = 0; round < 2; round++) {
      try {
        final args = jsonEncode([
          <dynamic>[], <dynamic>[], 1 << 30, 100000, '',
          {'imgCount': 0, 'recover': true, 'manual': true},
        ]);
        final j = jsonDecode(await _eval('$museDriverJs\nmuseWait(...$args)',
            timeout: const Duration(seconds: 160)))
            as Map<String, dynamic>;
        if (j['ok'] == true) {
          final bytes = await _extractCapturedBytes(j);
          if (bytes != null) return bytes;
        }
        lastDiag = (j['diag'] ?? '').toString();
      } catch (e) {
        lastDiag = '$e';
      }
      if (round == 0) {
        await Future.delayed(const Duration(seconds: 8));
      }
    }
    throw MuseWebException(
        'Current Muse chat-e generated image pawa jay ni. '
        'Generate kore image ashle abar Recover dao. [$lastDiag]');
  }

  /// Captures a sanitized JSON snapshot of the current muse.ai DOM
  /// (images, buttons, URL, chat state) for 1-click mobile debugging.
  static Future<String> captureDebugDump() async {
    _claimIdle('Debug');
    if (!await hasSavedSession()) {
      throw const MuseWebException(
          'No Muse session: Settings-e giye Muse sign in koro.',
          expired: true);
    }
    final raw = await _eval('$museDriverJs\nmuseDebugDump()',
        timeout: const Duration(seconds: 60));
    final diag = lastCaptureDiag;
    if (diag.isEmpty) return raw;
    return '$raw\n\n// lastCaptureDiag: $diag';
  }

  /// Extracts captured image bytes from a driver answer: either inline
  /// base64 (`x`) or CORS-free Dart download from `remoteUrls` when the
  /// CDN blocked in-page fetch() and tainted the canvas (v1.30.12).
  /// Guarantees downloaded/recovered Muse bytes are always real JPG
  /// (converts PNG/WebP/GIF to JPEG q95 in a background isolate;
  /// passes existing JPEG bytes through untouched).
  static Future<Uint8List> _ensureJpegBytes(Uint8List bytes) async {
    if (bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
      return bytes;
    }
    return Isolate.run(() {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return bytes;
      return Uint8List.fromList(img.encodeJpg(decoded, quality: 95));
    });
  }

  static Future<Uint8List?> _extractCapturedBytes(
      Map<String, dynamic> j) async {
    if (j['x'] is String) {
      final bytes = base64Decode(j['x'] as String);
      if (museBytesLookLikeImage(bytes)) return _ensureJpegBytes(bytes);
      return null;
    }
    if (j['remoteUrls'] is List) {
      final urls = (j['remoteUrls'] as List)
          .map((e) => e.toString())
          .where((u) => u.startsWith('http://') || u.startsWith('https://'))
          .toList();
      if (urls.isNotEmpty) {
        final dl = await _downloadRemoteUrls(urls);
        if (dl != null) return _ensureJpegBytes(dl);
      }
    }
    return null;
  }

  static Future<String> _savedCookieHeader() async {
    try {
      final raw = await MuseWebStore.load();
      if (raw.isEmpty) return '';
      final v = jsonDecode(raw);
      if (v is! Map || v['cookies'] is! List) return '';
      final parts = <String>[];
      for (final c in v['cookies'] as List) {
        if (c is Map) {
          final name = (c['name'] ?? '').toString().trim();
          final val = (c['value'] ?? '').toString();
          if (name.isNotEmpty && val.isNotEmpty) parts.add('$name=$val');
        }
      }
      return parts.join('; ');
    } catch (_) {
      return '';
    }
  }

  static Future<Uint8List?> _downloadRemoteUrls(List<String> urls) async {
    final cookieHeader = await _savedCookieHeader();
    for (final u in urls) {
      final uri = Uri.tryParse(u);
      if (uri == null) continue;
      // Try with Muse cookies + Referer first (needed for protected URLs),
      // then plain without cookies (needed for signed CDN URLs that reject extra cookies).
      const accept = 'image/jpeg,image/png,image/webp,*/*;q=0.8';
      final headerSets = <Map<String, String>>[
        if (cookieHeader.isNotEmpty)
          {'Cookie': cookieHeader, 'Referer': museHomeUrl, 'Accept': accept},
        {'Referer': museHomeUrl, 'Accept': accept},
        const {'Accept': accept},
      ];
      for (final headers in headerSets) {
        try {
          final r = await http
              .get(uri, headers: headers)
              .timeout(const Duration(seconds: 60));
          if (r.statusCode == 200 && r.bodyBytes.length > 25000 &&
              museBytesLookLikeImage(r.bodyBytes)) {
            final okDims = await Isolate.run(() {
              final d = img.decodeImage(r.bodyBytes);
              if (d == null) return false;
              final hi = d.width > d.height ? d.width : d.height;
              final lo = d.width < d.height ? d.width : d.height;
              return hi >= 384 && lo >= 200 && d.width * d.height >= 90000;
            });
            if (okDims) return r.bodyBytes;
          }
        } catch (_) {}
      }
    }
    return null;
  }

  /// Runs [js] inside a muse.ai tab of the signed-in profile
  /// (Android: GeckoView content script; desktop: CDP evaluate).
  static Future<String> _eval(String js, {required Duration timeout}) async {
    if (AndroidGecko.supported) {
      final r = await AndroidGecko.museEval(js, timeout: timeout);
      if (r == null || r.trim().isEmpty) {
        throw const MuseWebException(
            'The built-in browser did not answer the Muse request. '
            'Settings-e giye Muse sign in kore abar try koro.',
            expired: true);
      }
      return r;
    }
    if (ChromiumBrowser.supported) {
      final b = await ChromiumBrowser.backgroundBrowser(
          preferredExecutable: ImagePromptService.instance.browserPath);
      if (b == null) {
        throw const MuseWebException(
            'Could not open the app browser profile. Close any open '
            'browser window of the app and try again.');
      }
      return b.museEval(js, timeout: timeout);
    }
    throw const MuseWebException(
        'Muse engine needs the desktop (Windows) or Android build.');
  }
}

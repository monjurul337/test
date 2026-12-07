import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

class PlatformDef {
  final String id;
  final String name;
  final String shortCode;
  final Color color;
  final double threshold;
  final bool harPending;
  const PlatformDef(this.id, this.name, this.shortCode, this.color, this.threshold, {this.harPending = false});
}

class ContentTypeDef {
  final String id;
  final String label;
  final String queueNode;
  final List<String> supported;
  const ContentTypeDef(this.id, this.label, this.queueNode, this.supported);
}

class ArchivePair {
  final String mainName;
  final Uint8List mainBytes;
  final String contentType;
  final String? previewName;
  final Uint8List? previewBytes;
  ArchivePair({
    required this.mainName,
    required this.mainBytes,
    required this.contentType,
    this.previewName,
    this.previewBytes,
  });
}

const kPlatforms = <PlatformDef>[
  PlatformDef('adobe', 'Adobe Stock', 'Ad', Color(0xFFFF3366), 25),
  PlatformDef('shutterstock', 'Shutterstock', 'SS', Color(0xFFEE2B24), 35),
  PlatformDef('pond5', 'Pond5', 'P5', Color(0xFF7C3AED), 25),
  PlatformDef('freepik', 'Freepik', 'FP', Color(0xFF0EA5E9), 25),
  PlatformDef('vecteezy', 'Vecteezy', 'VZ', Color(0xFFF59E0B), 25, harPending: true),
  PlatformDef('istock', 'iStock', 'iS', Color(0xFF00875A), 100, harPending: true),
];

const kContentTypes = <ContentTypeDef>[
  ContentTypeDef('VECTOR', 'Vector (EPS/AI/SVG)', 'vectorQueue', ['adobe', 'shutterstock', 'pond5', 'freepik', 'vecteezy', 'istock']),
  ContentTypeDef('PHOTO', 'Photo / Image', 'photoQueue', ['adobe', 'shutterstock', 'pond5', 'freepik', 'vecteezy', 'istock']),
  ContentTypeDef('VIDEO', 'Stock Video', 'videoQueue', ['adobe', 'shutterstock', 'pond5', 'freepik', 'vecteezy', 'istock']),
  ContentTypeDef('PSD', 'PSD Template', 'psdQueue', ['pond5', 'freepik', 'vecteezy']),
  ContentTypeDef('MOTION', 'Motion & Loops', 'motionQueue', ['adobe', 'shutterstock', 'pond5', 'freepik', 'vecteezy', 'istock']),
  ContentTypeDef('AUDIO', 'Audio & SFX', 'audioQueue', ['pond5']),
];

const kSecretKeys = [
  'FIREBASE_URL', 'FIREBASE_SECRET', 'R2_WORKER_URL', 'R2_AUTH_TOKEN',
  'TG_BOT_TOKEN', 'TG_CHAT_ID', 'GEMINI_API_KEY',
  'ADOBE_EMAIL', 'ADOBE_PASSWORD', 'ADOBE_GMAIL_USER', 'ADOBE_GMAIL_PASS',
  'SHUTTERSTOCK_USER', 'SHUTTERSTOCK_PASSWORD',
  'POND5_USER', 'POND5_PASSWORD',
  'FREEPIK_EMAIL', 'FREEPIK_PASSWORD',
  'VECTEEZY_EMAIL', 'VECTEEZY_PASSWORD',
  'ISTOCK_EMAIL', 'ISTOCK_PASSWORD',
];

const kAllQueueNodes = ['vectorQueue', 'photoQueue', 'videoQueue', 'psdQueue', 'motionQueue', 'audioQueue', 'uploadQueue'];
const kAiBlocked = {'shutterstock', 'pond5', 'istock'};
const kPausedPlatforms = {'vecteezy', 'istock'};
const kBannedTerms = {
  'adobe', 'shutterstock', 'freepik', 'vecteezy', 'pond5', 'istock', 'istockphoto', 'getty', 'getty images',
  'eps', 'eps10', 'svg', 'ai', 'psd', 'jpg', 'jpeg', 'png', 'mp4', '4k', 'hd',
  'royalty free', 'royalty-free', 'copyright', 'copyright free', 'trademark', 'vector file',
  'nike', 'adidas', 'apple', 'iphone', 'samsung', 'google', 'facebook', 'instagram', 'tiktok', 'disney', 'marvel',
};

String detectContentType(String fileName) {
  final ext = p.extension(fileName).toLowerCase();
  if (['.eps', '.svg', '.ai'].contains(ext)) return 'VECTOR';
  if (['.mp4', '.mov', '.avi', '.webm'].contains(ext)) return 'VIDEO';
  if (ext == '.psd') return 'PSD';
  if (['.mp3', '.wav', '.aiff', '.flac'].contains(ext)) return 'AUDIO';
  return 'PHOTO';
}

String formatBytes(int bytes) {
  if (bytes <= 0) return '';
  final kb = bytes / 1024.0;
  if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
  return '${(kb / 1024.0).toStringAsFixed(2)} MB';
}

List<String> sanitizeKeywords(List<String> raw) {
  final out = <String>[];
  final seen = <String>{};
  for (final k in raw) {
    final c = k.trim().toLowerCase();
    if (c.length >= 2 && !kBannedTerms.contains(c) && seen.add(c)) {
      out.add(c);
    }
    if (out.length >= 49) break;
  }
  return out;
}

int computeSeoScore(String title, List<String> keywords) {
  int score = 0;
  final tLen = title.trim().length;
  if (tLen >= 35 && tLen <= 120) {
    score += 35;
  } else if (tLen >= 15 && tLen <= 160) {
    score += 22;
  } else if (tLen > 0) {
    score += 10;
  }
  final n = keywords.length;
  if (n >= 35) {
    score += 45;
  } else if (n >= 20) {
    score += 35;
  } else if (n >= 10) {
    score += 22;
  } else if (n >= 5) {
    score += 12;
  }
  final hasBanned = keywords.any((k) => kBannedTerms.contains(k.toLowerCase()));
  if (!hasBanned && n > 0) score += 20;
  return score.clamp(0, 100);
}

List<ArchivePair> unpackSmartArchive(Uint8List zipBytes) {
  final archive = ZipDecoder().decodeBytes(zipBytes);
  final byStem = <String, List<MapEntry<String, Uint8List>>>{};
  for (final f in archive) {
    if (!f.isFile) continue;
    final name = p.basename(f.name).trim();
    if (name.isEmpty || name.startsWith('.') || f.name.contains('__MACOSX')) continue;
    final stem = p.basenameWithoutExtension(name).toLowerCase();
    byStem.putIfAbsent(stem, () => []).add(MapEntry(name, Uint8List.fromList(f.content as List<int>)));
  }

  final out = <ArchivePair>[];
  const masterExts = {'.eps', '.ai', '.svg', '.psd', '.mp4', '.mov', '.webm', '.wav', '.mp3', '.aiff', '.flac'};
  const imgExts = {'.jpg', '.jpeg', '.png', '.webp', '.tif', '.tiff'};

  for (final group in byStem.values) {
    MapEntry<String, Uint8List>? master;
    MapEntry<String, Uint8List>? img;
    for (final e in group) {
      final ext = p.extension(e.key).toLowerCase();
      if (master == null && masterExts.contains(ext)) master = e;
      if (img == null && imgExts.contains(ext)) img = e;
    }
    if (master != null) {
      out.add(ArchivePair(
        mainName: master.key,
        mainBytes: master.value,
        contentType: detectContentType(master.key),
        previewName: img?.key,
        previewBytes: img?.value,
      ));
    } else if (img != null) {
      out.add(ArchivePair(
        mainName: img.key,
        mainBytes: img.value,
        contentType: 'PHOTO',
      ));
    }
  }
  return out;
}

// ===== Microstock seasonal calendar (copied exactly from web panel) =====

const kMicrostockSeasons = [
  {'m': 1, 'd': 1, 'icon': '🎆', 'name': 'New Year', 'tip': 'Fireworks, 2027 banners, resolution vectors'},
  {'m': 2, 'd': 14, 'icon': '❤️', 'name': "Valentine's Day", 'tip': 'Love cards, hearts, romantic vectors & video'},
  {'m': 3, 'd': 8, 'icon': '💐', 'name': "Women's Day", 'tip': 'Floral portraits, empowerment illustrations'},
  {'m': 3, 'd': 20, 'icon': '🌙', 'name': 'Ramadan / Eid Season', 'tip': 'Islamic lanterns, crescent, Eid Mubarak cards'},
  {'m': 4, 'd': 14, 'icon': '🌸', 'name': 'Spring & Pohela Boishakh', 'tip': 'Spring blossoms, festive patterns & pastel UI'},
  {'m': 5, 'd': 10, 'icon': '🌷', 'name': "Mother's Day", 'tip': 'Greeting cards, family, floral templates'},
  {'m': 6, 'd': 21, 'icon': '☀️', 'name': 'Summer & Travel', 'tip': 'Beach backgrounds, summer sale flyers'},
  {'m': 8, 'd': 15, 'icon': '🎒', 'name': 'Back to School', 'tip': 'Education icons, stationery, study vectors'},
  {'m': 10, 'd': 31, 'icon': '🎃', 'name': 'Halloween', 'tip': 'Spooky posters, pumpkins, dark motion loops'},
  {'m': 11, 'd': 27, 'icon': '🏷️', 'name': 'Black Friday & Cyber Monday', 'tip': 'Sale badges, 3D discount banners, promos'},
  {'m': 12, 'd': 25, 'icon': '🎄', 'name': 'Christmas', 'tip': 'Holiday cards, winter snow, gold tree posters'},
];

/// Event-day note, or the 45-days-early "Upload Now" note, else null.
/// Mirrors web getSeasonalNoteForDate().
Map<String, dynamic>? seasonalNoteForDate(DateTime d) {
  final y = d.year, m = d.month, day = d.day;
  for (final s in kMicrostockSeasons) {
    if (s['m'] == m && s['d'] == day) {
      return {'icon': s['icon'], 'name': '${s['name']} (Event Day)', 'meta': s['tip']};
    }
    final ev = DateTime(y, s['m'] as int, s['d'] as int);
    final diffDays = ev.difference(DateTime(y, m, day)).inDays;
    if (diffDays == 45) {
      return {'icon': s['icon'], 'name': '🔥 Upload Now for ${s['name']}', 'meta': '45 days early · ${s['tip']}'};
    }
  }
  return null;
}

/// Top 3 upcoming seasonal events by days left. Mirrors web renderSeasonalRadar().
List<Map<String, dynamic>> nextSeasons(DateTime today) {
  final ref = DateTime(today.year, today.month, today.day);
  final list = <Map<String, dynamic>>[];
  for (final s in kMicrostockSeasons) {
    var ev = DateTime(ref.year, s['m'] as int, s['d'] as int);
    if (ev.isBefore(ref)) ev = DateTime(ref.year + 1, s['m'] as int, s['d'] as int);
    list.add({...s, 'daysLeft': ev.difference(ref).inDays});
  }
  list.sort((a, b) => (a['daysLeft'] as int).compareTo(b['daysLeft'] as int));
  return list.take(3).toList();
}

String _isoDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Pending items only. Mirrors web buildScheduleMap(): an item's scheduledDate
/// (yyyy-MM-dd prefix) is honoured first, then pinned items sorted by pinnedAt,
/// then the rest auto-distributed into dailyLimit slots/day starting dhakaToday.
/// Each entry is a copy of the queue item with an extra '_schedPinned' bool.
Map<String, List<Map<String, dynamic>>> buildScheduleMap(
    List queue, int dailyLimit, DateTime dhakaToday) {
  final map = <String, List<Map<String, dynamic>>>{};
  final start = DateTime(dhakaToday.year, dhakaToday.month, dhakaToday.day);
  final pinnedPriority = <Map<String, dynamic>>[];
  final unpinned = <Map<String, dynamic>>[];

  for (final raw in queue) {
    final it = Map<String, dynamic>.from(raw as Map);
    if ('${it['status'] ?? 'pending'}' != 'pending') continue;
    final sd = '${it['scheduledDate'] ?? ''}';
    final prefix = sd.length >= 10 ? sd.substring(0, 10) : '';
    if (prefix.isNotEmpty && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(prefix)) {
      it['_schedPinned'] = true;
      (map[prefix] ??= []).add(it);
    } else if (it['pinned'] == true) {
      it['_schedPinned'] = true;
      pinnedPriority.add(it);
    } else {
      it['_schedPinned'] = false;
      unpinned.add(it);
    }
  }
  int pinnedAtOf(Map m) => int.tryParse('${m['pinnedAt'] ?? 0}') ?? 0;
  pinnedPriority.sort((a, b) => pinnedAtOf(a).compareTo(pinnedAtOf(b)));
  final ordered = [...pinnedPriority, ...unpinned];
  var cursor = start;
  for (final entry in ordered) {
    while ((map[_isoDate(cursor)] ?? []).length >= dailyLimit) {
      cursor = cursor.add(const Duration(days: 1));
    }
    final iso = _isoDate(cursor);
    (map[iso] ??= []).add(entry);
  }
  return map;
}

// ===== Queue CSV export =====

String _csvCell(String v) {
  if (v.contains('"') || v.contains(',') || v.contains('\n')) {
    return '"${v.replaceAll('"', '""')}"';
  }
  return v;
}

String buildQueueCsv(List<Map<String, dynamic>> queue) {
  final sb = StringBuffer('fileName,title,contentType,status,targets,keywords,createdAt\n');
  for (final q in queue) {
    final targets = ((q['targets'] as List?) ?? []).map((e) => '$e').join(';');
    final kws = ((q['keywords'] as List?) ?? []).map((e) => '$e').join(';');
    sb.writeln([
      _csvCell('${q['fileName'] ?? ''}'),
      _csvCell('${q['title'] ?? ''}'),
      _csvCell('${q['contentType'] ?? ''}'),
      _csvCell('${q['status'] ?? ''}'),
      _csvCell(targets),
      _csvCell(kws),
      _csvCell('${q['createdAt'] ?? ''}'),
    ].join(','));
  }
  return sb.toString();
}

// ===== VPN config inspector (mirrors web vpnInspectConfig) =====

/// Returns {'empty', 'type' (wireguard/openvpn/unknown), 'endpoint',
/// 'keyOk' (count of valid 44-char base64 keys), 'keyBad' (names),
/// 'notes' (warnings)}.
Map<String, dynamic> vpnInspectConfig(String raw) {
  final txt = raw.replaceAll(RegExp(r'\r\n?'), '\n').trim();
  if (txt.isEmpty) {
    return {'empty': true, 'type': 'unknown', 'endpoint': null, 'keyOk': 0, 'keyBad': <String>[], 'notes': <String>[]};
  }
  final isWg = RegExp(r'^\s*\[Interface\]', multiLine: true).hasMatch(txt) ||
      RegExp(r'^\s*\[Peer\]', multiLine: true).hasMatch(txt) ||
      RegExp(r'^\s*PrivateKey\s*=', multiLine: true).hasMatch(txt);
  final isOvpn = RegExp(r'^\s*(remote|client|dev\s+tun|proto\s+(udp|tcp))', multiLine: true).hasMatch(txt);
  final type = isWg ? 'wireguard' : (isOvpn ? 'openvpn' : 'unknown');
  String? endpoint;
  int keyOk = 0;
  final keyBad = <String>[];
  final notes = <String>[];
  if (type == 'wireguard') {
    final ep = RegExp(r'^\s*Endpoint\s*=\s*([^\s#]+)', multiLine: true).firstMatch(txt);
    endpoint = ep?.group(1);
    if (endpoint == null) notes.add('Missing Endpoint line');
    for (final k in ['PrivateKey', 'PublicKey', 'PresharedKey']) {
      final m = RegExp('^\\s*$k\\s*=\\s*([^\\s#]+)', multiLine: true).firstMatch(txt);
      if (m == null) {
        if (k != 'PresharedKey') notes.add('Missing $k');
        continue;
      }
      final v = m.group(1)!.trim().replaceAll(RegExp("^['\"]|['\"]\$"), '');
      if (RegExp(r'^[A-Za-z0-9+/]{42,43}=$').hasMatch(v) && v.length == 44) {
        keyOk++;
      } else {
        keyBad.add(k);
        notes.add('$k is invalid (length ${v.length}, must be 44-char Base64 key).');
      }
    }
  } else if (type == 'openvpn') {
    final rem = RegExp(r'^\s*remote\s+(\S+(?:\s+\d+)?)', multiLine: true).firstMatch(txt);
    endpoint = rem?.group(1);
    if (endpoint == null) notes.add('Missing remote line');
  } else {
    notes.add('Unrecognized config');
  }
  return {'empty': false, 'type': type, 'endpoint': endpoint, 'keyOk': keyOk, 'keyBad': keyBad, 'notes': notes};
}

// ===== Live Sync earnings bookmarklet (port of web buildLiveSyncBookmarkletCode) =====

const _liveSyncFn = r'''async function(fbBase, authQ) {
  var h = location.hostname.toLowerCase();
  function note(m) {
    var d = document.createElement('div');
    d.textContent = m;
    d.style.cssText = 'position:fixed;bottom:20px;right:20px;z-index:999999;background:#111;color:#FFD400;border:2px solid #FFD400;padding:12px 18px;border-radius:12px;font-family:system-ui,sans-serif;font-weight:700;font-size:13px;box-shadow:0 12px 30px rgba(0,0,0,.5)';
    document.body.appendChild(d);
    setTimeout(function() { d.remove(); }, 4500);
  }
  async function patch(path, obj) {
    var r = await fetch(fbBase + '/' + path + '.json' + authQ, { method: 'PATCH', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(obj) });
    if (!r.ok) throw new Error('Firebase HTTP ' + r.status);
  }
  try {
    var nowIso = new Date().toISOString();
    if (h.indexOf('shutterstock.com') !== -1) {
      note('Syncing Shutterstock earnings...');
      var hdr = await fetch('/api/next/v2/earnings/header', { credentials: 'include' }).then(function(r) { return r.json(); });
      var summ = await fetch('/api/next/v2/earnings/summary', { credentials: 'include' }).then(function(r) { return r.json(); }).catch(function() { return {}; });
      var unpaid = Number(hdr.unpaid_earnings != null ? hdr.unpaid_earnings : (hdr.unpaid != null ? hdr.unpaid : (summ.unpaid || 0)));
      var month = Number(summ.current_month_earnings != null ? summ.current_month_earnings : (summ.currentMonth != null ? summ.currentMonth : (hdr.current_month || 0)));
      var lifetime = Number(hdr.lifetime_earnings != null ? hdr.lifetime_earnings : (hdr.lifetime != null ? hdr.lifetime : (summ.lifetime != null ? summ.lifetime : unpaid)));
      var dl = Number(hdr.unpaid_downloads != null ? hdr.unpaid_downloads : (hdr.total_downloads != null ? hdr.total_downloads : (summ.downloads || 0)));
      await patch('earnings/shutterstock', { unpaid: unpaid, currentMonth: month, lifetime: lifetime, unpaidDownloads: dl, totalDownloads: dl, updatedAt: nowIso, source: 'browser_bookmarklet' });
      await patch('earnings/summary', { updatedAt: nowIso });
      note('Synced Shutterstock ($' + unpaid.toFixed(2) + ' unpaid) to Automation Hub!');
    } else if (h.indexOf('magnific.com') !== -1 || h.indexOf('freepik.com') !== -1) {
      note('Syncing Freepik earnings...');
      var end = nowIso.slice(0, 10);
      var stDate = new Date(Date.now() - 13 * 86400000).toISOString().slice(0, 10);
      var st = await fetch('/xhr/stats?format=daily&license=all&typeFile=all&dateStart=' + stDate + '&dateEnd=' + end, { credentials: 'include', headers: { 'X-Requested-With': 'XMLHttpRequest' } }).then(function(r) { return r.json(); });
      var tot = (st.meta && st.meta.totals) || {};
      var bal = Number(tot.balance || 0), rev = Number(tot.revenue || 0), dl2 = Number(tot.totalDownloads || 0);
      await patch('earnings/freepik', { balance: bal, monthEarnings: rev, totalEarnings: Math.max(bal, rev), downloads: dl2, updatedAt: nowIso, source: 'browser_bookmarklet' });
      await patch('earnings/summary', { updatedAt: nowIso });
      note('Synced Freepik ($' + bal.toFixed(2) + ') to Automation Hub!');
    } else if (h.indexOf('stock.adobe.com') !== -1) {
      note('Syncing Adobe Stock earnings...');
      var ov = await fetch('/en/user/statistics/overview', { credentials: 'include' }).then(function(r) { return r.json(); });
      var avail = Number(ov.available_earnings != null ? ov.available_earnings : (ov.available || 0));
      var yr = Number(ov.yearly_earnings != null ? ov.yearly_earnings : (ov.yearlyEarnings || 0));
      var dl3 = Number(ov.yearly_downloads != null ? ov.yearly_downloads : (ov.downloads || 0));
      await patch('earnings/adobe', { available: avail, yearlyEarnings: yr, yearlyDownloads: dl3, updatedAt: nowIso, source: 'browser_bookmarklet' });
      await patch('earnings/summary', { updatedAt: nowIso });
      note('Synced Adobe Stock ($' + avail.toFixed(2) + ') to Automation Hub!');
    } else if (h.indexOf('pond5.com') !== -1) {
      note('Syncing Pond5 earnings...');
      var b = await fetch('/ajax/user/balance', { credentials: 'include' }).then(function(r) { return r.json(); });
      var bal2 = Number(b.balance != null ? b.balance : (b.available || 0));
      await patch('earnings/pond5', { balance: bal2, updatedAt: nowIso, source: 'browser_bookmarklet' });
      await patch('earnings/summary', { updatedAt: nowIso });
      note('Synced Pond5 ($' + bal2.toFixed(2) + ') to Automation Hub!');
    } else if (h.indexOf('vecteezy.com') !== -1) {
      note('Syncing Vecteezy earnings...');
      var s = await fetch('/api/v1/finance/account_summaries', { credentials: 'include' }).then(function(r) { return r.json(); });
      var acct = Array.isArray(s) ? (s[0] || {}) : (s || {});
      var bal3 = Number((acct.unpaid && acct.unpaid.cents) || 0) / 1000000;
      await patch('earnings/vecteezy', { balance: Math.round(bal3 * 100) / 100, updatedAt: nowIso, source: 'browser_bookmarklet' });
      await patch('earnings/summary', { updatedAt: nowIso });
      note('Synced Vecteezy ($' + bal3.toFixed(2) + ') to Automation Hub!');
    } else {
      note('Open Shutterstock, Freepik, Adobe Stock, Pond5, or Vecteezy dashboard first!');
    }
  } catch (e) {
    note('Sync error: ' + (e && e.message ? e.message : e));
  }
}''';

String buildLiveSyncBookmarklet(String fbBase, String fbSecret) {
  final base = fbBase.trim().replaceAll(RegExp(r'/+$'), '');
  final authQ = fbSecret.trim().isEmpty ? '' : '?auth=${Uri.encodeComponent(fbSecret.trim())}';
  return 'javascript:($_liveSyncFn)(${jsonEncode(base)},${jsonEncode(authQ)});';
}

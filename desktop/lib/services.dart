import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:pinenacl/x25519.dart' show PublicKey, SealedBox;
import 'package:shared_preferences/shared_preferences.dart';

const kFirebaseApiKey = 'AIzaSyDU-JqiwCVTla3FToSzR2wLCEc1HVumUk4';
const kFirebaseAuthDomain = 'stock-automation-99ed7.firebaseapp.com';
const kFirebaseDatabaseUrl = 'https://stock-automation-99ed7-default-rtdb.firebaseio.com';
const kFirebaseProjectId = 'stock-automation-99ed7';
const kFirebaseStorageBucket = 'stock-automation-99ed7.firebasestorage.app';
const kFirebaseMessagingSenderId = '31006332149';
const kFirebaseAppId = '1:31006332149:web:aa68dc8a4759f913a261bc';
const kR2WorkerUrl = 'https://stock.graphics21-bd.workers.dev';

class StudioConfig {
  String firebaseUrl;
  String firebaseSecret;
  String r2Url;
  String r2Token;
  String ghRepo;
  String ghToken;
  bool darkMode;

  StudioConfig({
    this.firebaseUrl = 'https://stock-automation-99ed7-default-rtdb.firebaseio.com',
    this.firebaseSecret = '',
    this.r2Url = 'https://stock.graphics21-bd.workers.dev',
    this.r2Token = '',
    this.ghRepo = '',
    this.ghToken = '',
    this.darkMode = false,
  });

  static Future<StudioConfig> load() async {
    final p = await SharedPreferences.getInstance();
    return StudioConfig(
      firebaseUrl: p.getString('scs_fb_url') ?? 'https://stock-automation-99ed7-default-rtdb.firebaseio.com',
      firebaseSecret: p.getString('scs_fb_sec') ?? '',
      r2Url: p.getString('scs_r2_url') ?? 'https://stock.graphics21-bd.workers.dev',
      r2Token: p.getString('scs_r2_tok') ?? '',
      ghRepo: p.getString('scs_gh_repo') ?? '',
      ghToken: p.getString('scs_gh_tok') ?? '',
      darkMode: p.getBool('scs_dark_v38') ?? false,
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('scs_fb_url', firebaseUrl);
    await p.setString('scs_fb_sec', firebaseSecret);
    await p.setString('scs_r2_url', r2Url);
    await p.setString('scs_r2_tok', r2Token);
    await p.setString('scs_gh_repo', ghRepo);
    await p.setString('scs_gh_tok', ghToken);
    await p.setBool('scs_dark_v38', darkMode);
  }
}

class StudioApi {
  final StudioConfig cfg;
  StudioApi(this.cfg);

  Uri _fb(String path) {
    final base = '${cfg.firebaseUrl.replaceAll(RegExp(r'/+$'), '')}/$path.json';
    return Uri.parse(cfg.firebaseSecret.isNotEmpty ? '$base?auth=${Uri.encodeComponent(cfg.firebaseSecret)}' : base);
  }

  Future<Map<String, dynamic>> fetchQueue() async {
    final r = await http.get(_fb('stockQueue'));
    if (r.statusCode != 200) throw Exception('Firebase HTTP ${r.statusCode}');
    final decoded = jsonDecode(r.body);
    return decoded is Map<String, dynamic> ? decoded : {};
  }

  Future<Map<String, dynamic>> fetchEarnings() async {
    final r = await http.get(_fb('earnings'));
    if (r.statusCode != 200) return {};
    final decoded = jsonDecode(r.body);
    return decoded is Map<String, dynamic> ? decoded : {};
  }

  Future<List<String>> listGithubSecrets() async {
    if (cfg.ghRepo.isEmpty || cfg.ghToken.isEmpty) throw Exception('Configure GitHub Repo & PAT first');
    final hdrs = {'Accept': 'application/vnd.github+json', 'Authorization': 'Bearer ${cfg.ghToken}'};
    final res = await http.get(Uri.parse('https://api.github.com/repos/${cfg.ghRepo}/actions/secrets?per_page=100'), headers: hdrs);
    if (res.statusCode >= 400) throw Exception('List secrets HTTP ${res.statusCode}');
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final arr = (data['secrets'] as List?) ?? [];
    return arr.map((e) => '${(e as Map)['name'] ?? ''}').where((s) => s.isNotEmpty).toList();
  }

  Future<int> saveImportedSession(String site, String rawJson) async {
    final decoded = jsonDecode(rawJson);
    final list = decoded is List ? decoded : (decoded is Map && decoded['cookies'] is List ? decoded['cookies'] as List : []);
    final cleaned = list.whereType<Map>().where((c) => '${c['name'] ?? ''}'.isNotEmpty && '${c['domain'] ?? ''}'.isNotEmpty).map((c) => {
      'name': '${c['name']}',
      'value': '${c['value'] ?? ''}',
      'domain': '${c['domain']}',
      'path': '${c['path'] ?? '/'}',
      'secure': c['secure'] == true,
      'httpOnly': c['httpOnly'] == true,
      'sameSite': '${c['sameSite'] ?? ''}',
      'expirationDate': c['expirationDate'] ?? c['expires'],
    }).toList();
    if (cleaned.isEmpty) throw Exception('No valid cookies found in JSON');
    final res = await http.put(
      _fb('sessionCache/$site'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'importedCookies': cleaned, 'source': 'desktop_cookie_editor', 'updatedAt': DateTime.now().toIso8601String()}),
    );
    if (res.statusCode >= 400) throw Exception('Firebase HTTP ${res.statusCode}');
    return cleaned.length;
  }

  Future<void> deleteGithubSecret(String name) async {
    if (cfg.ghRepo.isEmpty || cfg.ghToken.isEmpty) throw Exception('Configure GitHub Repo & PAT first');
    final hdrs = {'Accept': 'application/vnd.github+json', 'Authorization': 'Bearer ${cfg.ghToken}'};
    final res = await http.delete(Uri.parse('https://api.github.com/repos/${cfg.ghRepo}/actions/secrets/${Uri.encodeComponent(name)}'), headers: hdrs);
    if (res.statusCode != 204 && res.statusCode >= 400) throw Exception('Delete HTTP ${res.statusCode}');
  }

  Future<int> pushGithubSecrets(Map<String, String> secrets) async {
    if (cfg.ghRepo.isEmpty || cfg.ghToken.isEmpty) throw Exception('Configure GitHub repo & PAT first');
    final hdrs = {'Accept': 'application/vnd.github+json', 'Authorization': 'Bearer ${cfg.ghToken}', 'Content-Type': 'application/json'};
    final pkRes = await http.get(Uri.parse('https://api.github.com/repos/${cfg.ghRepo}/actions/secrets/public-key'), headers: hdrs);
    if (pkRes.statusCode != 200) throw Exception('Public key HTTP ${pkRes.statusCode}');
    final pkJson = jsonDecode(pkRes.body) as Map<String, dynamic>;
    final keyId = '${pkJson['key_id']}';
    final pubBytes = Uint8List.fromList(base64Decode('${pkJson['key']}'));
    final box = SealedBox(PublicKey(pubBytes));

    var pushed = 0;
    for (final entry in secrets.entries) {
      final val = entry.value.trim();
      if (val.isEmpty) continue;
      final enc = base64Encode(box.encrypt(Uint8List.fromList(utf8.encode(val))));
      final putRes = await http.put(
        Uri.parse('https://api.github.com/repos/${cfg.ghRepo}/actions/secrets/${entry.key}'),
        headers: hdrs,
        body: jsonEncode({'encrypted_value': enc, 'key_id': keyId}),
      );
      if (putRes.statusCode == 201 || putRes.statusCode == 204 || (putRes.statusCode >= 200 && putRes.statusCode < 300)) {
        pushed++;
      }
    }
    return pushed;
  }

  Future<void> triggerGithubWorkflow(String workflowFile, Map<String, dynamic> inputs) async {
    if (cfg.ghRepo.isEmpty || cfg.ghToken.isEmpty) throw Exception('Configure GitHub repo & PAT first');
    final r = await http.post(
      Uri.parse('https://api.github.com/repos/${cfg.ghRepo}/actions/workflows/$workflowFile/dispatches'),
      headers: {'Accept': 'application/vnd.github+json', 'Authorization': 'Bearer ${cfg.ghToken}', 'Content-Type': 'application/json'},
      body: jsonEncode({'ref': 'main', 'inputs': inputs}),
    );
    if (r.statusCode != 204 && (r.statusCode < 200 || r.statusCode >= 300)) throw Exception('GitHub HTTP ${r.statusCode}');
  }

  Future<void> _deleteFromR2({String? fileUrl, String? r2Key}) async {
    if ((fileUrl == null || fileUrl.isEmpty) && (r2Key == null || r2Key.isEmpty)) return;
    final baseR2 = cfg.r2Url.replaceAll(RegExp(r'/+$'), '');
    if (baseR2.isEmpty) return;
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'X-R2-Delete-Protocol': 'r2-delete-v1',
      if (r2Key != null && r2Key.isNotEmpty) 'X-File-Name': r2Key,
      if (cfg.r2Token.isNotEmpty) 'X-Auth-Token': cfg.r2Token,
    };
    try {
      await http.delete(
        Uri.parse('$baseR2/'),
        headers: headers,
        body: jsonEncode({'url': fileUrl ?? '', 'key': r2Key ?? ''}),
      );
    } catch (_) {}
  }

  Future<void> deleteQueueItem(String id, {String? fileUrl, String? r2Key, String? previewUrl, String? uiThumbUrl}) async {
    await _deleteFromR2(fileUrl: fileUrl, r2Key: r2Key);
    if (previewUrl != null && previewUrl.isNotEmpty) {
      await _deleteFromR2(fileUrl: previewUrl);
    }
    if (uiThumbUrl != null && uiThumbUrl.isNotEmpty) {
      await _deleteFromR2(fileUrl: uiThumbUrl);
    }
    await http.delete(_fb('stockQueue/$id'));
  }

  String _extractArtboardSize(Uint8List bytes, String ext) {
    try {
      final e = ext.toLowerCase();
      if (e == 'eps') {
        final scanLen = bytes.length < 524288 ? bytes.length : 524288;
        final txt = latin1.decode(bytes.sublist(0, scanLen), allowInvalid: true);
        final m = RegExp(r'%%(?:HiRes)?BoundingBox:\s*([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)').firstMatch(txt);
        if (m != null) {
          final w = (double.parse(m.group(3)!) - double.parse(m.group(1)!)).round();
          final h = (double.parse(m.group(4)!) - double.parse(m.group(2)!)).round();
          if (w > 0 && h > 0) return '$w × $h pt';
        }
      } else if (e == 'svg') {
        final scanLen = bytes.length < 65536 ? bytes.length : 65536;
        final txt = latin1.decode(bytes.sublist(0, scanLen), allowInvalid: true);
        final vb = RegExp(r'viewBox\s*=\s*["\x27]\s*[-\d.]+\s+[-\d.]+\s+([\d.]+)\s+([\d.]+)', caseSensitive: false).firstMatch(txt);
        if (vb != null) {
          return '${double.parse(vb.group(1)!).round()} × ${double.parse(vb.group(2)!).round()} px';
        }
      } else if (e == 'png' && bytes.length > 24 && bytes[0] == 0x89 && bytes[1] == 0x50) {
        final bd = ByteData.sublistView(bytes, 16, 24);
        final w = bd.getUint32(0, Endian.big);
        final h = bd.getUint32(4, Endian.big);
        if (w > 0 && h > 0) return '$w × $h px';
      } else if ((e == 'jpg' || e == 'jpeg') && bytes.length > 12) {
        int i = 2;
        while (i + 9 < bytes.length) {
          if (bytes[i] != 0xFF) break;
          final marker = bytes[i + 1];
          final len = (bytes[i + 2] << 8) | bytes[i + 3];
          if (marker == 0xC0 || marker == 0xC2) {
            final h = (bytes[i + 5] << 8) | bytes[i + 6];
            final w = (bytes[i + 7] << 8) | bytes[i + 8];
            if (w > 0 && h > 0) return '$w × $h px';
            break;
          }
          if (len < 2) break;
          i += 2 + len;
        }
      }
    } catch (_) {}
    return '';
  }

  Uint8List? _extractEpsPreviewJpeg(Uint8List bytes) {
    try {
      final scanLen = bytes.length < 4194304 ? bytes.length : 4194304;
      final text = latin1.decode(bytes.sublist(0, scanLen), allowInvalid: true);
      final xmp = RegExp(r'<xmpGImg:image>([\s\S]*?)</xmpGImg:image>', caseSensitive: false).firstMatch(text);
      if (xmp != null) {
        final b64 = xmp.group(1)!.replaceAll(RegExp(r'&#xA;|&#10;|\s+', caseSensitive: false), '');
        final dec = base64Decode(b64);
        if (dec.length > 256) return dec;
      }
      for (int i = 0; i < scanLen - 4; i++) {
        if (bytes[i] == 0xFF && bytes[i + 1] == 0xD8 && bytes[i + 2] == 0xFF &&
            (bytes[i + 3] == 0xE0 || bytes[i + 3] == 0xE1 || bytes[i + 3] == 0xDB)) {
          for (int j = i + 4; j < bytes.length - 1; j++) {
            if (bytes[j] == 0xFF && bytes[j + 1] == 0xD9) {
              if (j + 2 - i > 256) return bytes.sublist(i, j + 2);
              break;
            }
          }
        }
      }
    } catch (_) {}
    return null;
  }

  Future<Map<String, dynamic>> generateAiMetadata(File file, String contentType) async {
    final aiRes = await http.get(_fb('dashboardSettings/ai'));
    String rawKeys = '';
    if (aiRes.statusCode == 200 && aiRes.body != 'null') {
      final decoded = jsonDecode(aiRes.body);
      if (decoded is Map) rawKeys = '${decoded['geminiKeys'] ?? ''}';
    }
    final keys = rawKeys.split(RegExp(r'[,\r\n]+')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    if (keys.isEmpty) throw Exception('Save Gemini API key(s) in Web Panel first');
    final fileName = file.uri.pathSegments.last;
    final ext = fileName.split('.').last.toLowerCase();
    final parts = <Map<String, dynamic>>[
      {'text': 'You are a microstock SEO expert for Adobe Stock, Shutterstock, Freepik & Pond5. Return ONLY raw JSON with keys: title (50-140 chars, English, no brands), description (1-2 sentences), keywords (array of 45-49 ranked SEO keywords) for $contentType asset "$fileName".'}
    ];
    if (['jpg', 'jpeg', 'png', 'webp'].contains(ext)) {
      final bytes = await file.readAsBytes();
      if (bytes.length < 4 * 1024 * 1024) {
        parts.add({'inline_data': {'mime_type': ext == 'png' ? 'image/png' : 'image/jpeg', 'data': base64Encode(bytes)}});
      }
    }
    for (final k in keys) {
      final r = await http.post(
        Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-lite-latest:generateContent?key=${Uri.encodeComponent(k)}'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'contents': [{'parts': parts}], 'generationConfig': {'temperature': 0.35, 'responseMimeType': 'application/json'}}),
      );
      if (r.statusCode == 429) continue;
      if (r.statusCode != 200) continue;
      final j = jsonDecode(r.body);
      final txt = '${j['candidates']?[0]?['content']?['parts']?[0]?['text'] ?? ''}'.replaceAll(RegExp(r'^```json\s*|```$', caseSensitive: false), '').trim();
      final parsed = jsonDecode(txt);
      return {
        'title': '${parsed['title'] ?? ''}',
        'description': '${parsed['description'] ?? ''}',
        'keywords': (parsed['keywords'] is List) ? (parsed['keywords'] as List).map((e) => '$e').take(49).join(', ') : '',
      };
    }
    throw Exception('All Gemini API keys failed or rate-limited');
  }

  Future<bool> generateAiMetadataForQueueItem(String id, Map<String, dynamic> item) async {
    final aiRes = await http.get(_fb('dashboardSettings/ai'));
    String rawKeys = '';
    if (aiRes.statusCode == 200 && aiRes.body != 'null') {
      final decoded = jsonDecode(aiRes.body);
      if (decoded is Map) rawKeys = '${decoded['geminiKeys'] ?? ''}';
    }
    final keys = rawKeys.split(RegExp(r'[,\r\n]+')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    if (keys.isEmpty) throw Exception('Save Gemini API key(s) in Web Panel first');
    final fileName = '${item['fileName'] ?? id}';
    final contentType = '${item['contentType'] ?? 'VECTOR'}';
    final parts = <Map<String, dynamic>>[
      {'text': 'You are a microstock SEO expert for Adobe Stock, Shutterstock, Freepik & Pond5. Return ONLY raw JSON with keys: title (50-140 chars, English, no brands), description (1-2 sentences), keywords (array of 45-49 ranked SEO keywords) for $contentType asset "$fileName".'}
    ];
    final imgUrl = (item['previewUrl']?.toString().isNotEmpty == true)
        ? item['previewUrl'].toString()
        : ((item['uiThumbUrl']?.toString().isNotEmpty == true)
            ? item['uiThumbUrl'].toString()
            : ((item['fileUrl']?.toString().toLowerCase().contains(RegExp(r'\.(jpg|jpeg|png|webp)$')) == true) ? item['fileUrl'].toString() : ''));
    if (imgUrl.isNotEmpty) {
      try {
        final ir = await http.get(Uri.parse(imgUrl));
        if (ir.statusCode == 200 && ir.bodyBytes.length < 4 * 1024 * 1024) {
          parts.add({'inline_data': {'mime_type': imgUrl.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg', 'data': base64Encode(ir.bodyBytes)}});
        }
      } catch (_) {}
    }
    for (final k in keys) {
      final r = await http.post(
        Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-lite-latest:generateContent?key=${Uri.encodeComponent(k)}'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'contents': [{'parts': parts}], 'generationConfig': {'temperature': 0.35, 'responseMimeType': 'application/json'}}),
      );
      if (r.statusCode == 429 || r.statusCode != 200) continue;
      final j = jsonDecode(r.body);
      final txt = '${j['candidates']?[0]?['content']?['parts']?[0]?['text'] ?? ''}'.replaceAll(RegExp(r'^```json\s*|```$', caseSensitive: false), '').trim();
      final parsed = jsonDecode(txt);
      final kwList = (parsed['keywords'] is List) ? (parsed['keywords'] as List).map((e) => '$e'.trim()).where((e) => e.isNotEmpty).take(49).toList() : <String>[];
      final patchRes = await http.patch(
        _fb('stockQueue/$id'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'title': '${parsed['title'] ?? item['title'] ?? fileName}',
          'description': '${parsed['description'] ?? item['description'] ?? ''}',
          'keywords': kwList,
        }),
      );
      return patchRes.statusCode >= 200 && patchRes.statusCode < 300;
    }
    return false;
  }

  Future<void> togglePinQueueItem(String id, bool pinned) async {
    await http.patch(
      _fb('stockQueue/$id'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'pinned': pinned, 'pinnedAt': pinned ? DateTime.now().millisecondsSinceEpoch : null}),
    );
  }

  Future<void> saveVpnProfile(String pid, Map<String, dynamic> data) async {
    await http.put(_fb('dashboardSettings/vpn/profiles/$pid'), headers: {'Content-Type': 'application/json'}, body: jsonEncode(data));
  }

  Future<void> saveVpnMode(String mode, String? activeProfileId, {bool keepProxy = false, Map<String, String>? proxy}) async {
    final body = <String, dynamic>{'mode': mode, 'keepProxy': keepProxy};
    if (proxy != null) body['proxy'] = proxy;
    if (activeProfileId != null) body['activeProfileId'] = activeProfileId;
    await http.patch(_fb('dashboardSettings/vpn'), headers: {'Content-Type': 'application/json'}, body: jsonEncode(body));
  }

  Future<Map<String, dynamic>> fetchScheduleSettings() async {
    try {
      final res = await http.get(_fb('dashboardSettings'));
      if (res.statusCode == 200 && res.body != 'null') {
        final m = jsonDecode(res.body) as Map<String, dynamic>;
        return {
          'enabled': m['scheduleEnabled'] != false,
          'time': (m['scheduleTime'] is String && RegExp(r'^\d{2}:\d{2}$').hasMatch(m['scheduleTime'])) ? m['scheduleTime'] : '10:00',
        };
      }
    } catch (_) {}
    return {'enabled': true, 'time': '10:00'};
  }

  Future<String> fetchGeminiKeysRaw() async {
    try {
      final res = await http.get(_fb('dashboardSettings/ai'));
      if (res.statusCode == 200 && res.body != 'null') {
        final m = jsonDecode(res.body);
        if (m is Map) return '${m['geminiKeys'] ?? ''}';
      }
    } catch (_) {}
    return '';
  }

  Future<void> saveGeminiKeysRaw(String raw) async {
    final cleaned = raw.split(RegExp(r'[,\r\n\s]+')).map((s) => s.trim()).where((s) => s.isNotEmpty).toSet().join('\n');
    await http.patch(_fb('dashboardSettings/ai'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'geminiKeys': cleaned, 'updatedAt': DateTime.now().millisecondsSinceEpoch}));
  }

  Future<void> saveScheduleSettings({bool? enabled, String? time}) async {
    final body = <String, dynamic>{};
    if (enabled != null) body['scheduleEnabled'] = enabled;
    if (time != null) body['scheduleTime'] = time;
    if (body.isNotEmpty) {
      await http.patch(_fb('dashboardSettings'), headers: {'Content-Type': 'application/json'}, body: jsonEncode(body));
    }
  }

  Future<void> retryQueueItem(String id) async {
    await http.patch(_fb('stockQueue/$id'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'status': 'pending'}));
  }

  Future<void> uploadAndEnqueue({
    required File file,
    required String contentType,
    required List<String> targets,
    required String title,
    required String description,
    required List<String> keywords,
    required bool isAi,
    required bool isEditorial,
    required bool includesAudio,
    required bool seamlessLoop,
  }) async {
    final cleanName = file.uri.pathSegments.last.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final r2Key = 'stock/${DateTime.now().millisecondsSinceEpoch}_$cleanName';
    final headers = <String, String>{
      'X-File-Name': r2Key,
      'X-File-Type': 'application/octet-stream',
    };
    if (cfg.r2Token.isNotEmpty) headers['X-Auth-Token'] = cfg.r2Token;

    final bytes = await file.readAsBytes();
    final upRes = await http.post(Uri.parse('${cfg.r2Url.replaceAll(RegExp(r'/+$'), '')}/'), headers: headers, body: bytes);
    if (upRes.statusCode < 200 || upRes.statusCode >= 300) {
      throw Exception('R2 upload failed (${upRes.statusCode})');
    }
    final upJson = jsonDecode(upRes.body) as Map<String, dynamic>;

    String uiThumbUrl = '';
    String uiThumbFileName = '';
    if (cleanName.toLowerCase().endsWith('.eps')) {
      final jpgBytes = _extractEpsPreviewJpeg(bytes);
      if (jpgBytes != null) {
        try {
          final pName = '${cleanName.replaceAll(RegExp(r'\.[^.]+$'), '')}_preview.jpg';
          final pKey = 'stock/previews/${DateTime.now().millisecondsSinceEpoch}_$pName';
          final pHeaders = <String, String>{'X-File-Name': pKey, 'X-File-Type': 'image/jpeg'};
          if (cfg.r2Token.isNotEmpty) pHeaders['X-Auth-Token'] = cfg.r2Token;
          final pRes = await http.post(Uri.parse('${cfg.r2Url.replaceAll(RegExp(r'/+$'), '')}/'), headers: pHeaders, body: jpgBytes);
          if (pRes.statusCode >= 200 && pRes.statusCode < 300) {
            final pJson = jsonDecode(pRes.body) as Map<String, dynamic>;
            uiThumbUrl = (pJson['url'] ?? '').toString();
            uiThumbFileName = pName;
          }
        } catch (_) {}
      }
    }

    final item = {
      'fileName': file.uri.pathSegments.last,
      'fileUrl': upJson['url'] ?? '',
      'r2Key': upJson['key'] ?? r2Key,
      'uiThumbUrl': uiThumbUrl,
      'uiThumbFileName': uiThumbFileName,
      'fileSize': bytes.length,
      'fileFormat': cleanName.contains('.') ? cleanName.split('.').last.toUpperCase() : '',
      'artboardSize': _extractArtboardSize(bytes, cleanName.contains('.') ? cleanName.split('.').last : ''),
      'contentType': contentType,
      'isAI': isAi,
      'isEditorial': isEditorial,
      'includesAudio': includesAudio,
      'seamlessLoop': seamlessLoop,
      'autoConvertVector': true,
      'targets': targets,
      'title': title.isNotEmpty ? title : cleanName,
      'description': description.isNotEmpty ? description : title,
      'keywords': keywords,
      'status': 'pending',
      'scheduledDate': '',
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    };

    final fbRes = await http.post(_fb('stockQueue'), headers: {'Content-Type': 'application/json'}, body: jsonEncode(item));
    if (fbRes.statusCode < 200 || fbRes.statusCode >= 300) {
      throw Exception('Firebase save failed (${fbRes.statusCode})');
    }
  }
}

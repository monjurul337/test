import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:pinenacl/x25519.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';

import 'models.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    await windowManager.ensureInitialized();
    const opts = WindowOptions(
      size: Size(1400, 880),
      minimumSize: Size(920, 600),
      center: true,
      title: 'Automation Hub · Unified Microstock Content Studio',
    );
    await windowManager.waitUntilReadyToShow(opts, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }
  runApp(const AutomationHubDesktopApp());
}

class AutomationHubDesktopApp extends StatefulWidget {
  const AutomationHubDesktopApp({super.key});
  @override
  State<AutomationHubDesktopApp> createState() => _AutomationHubDesktopAppState();
}

class _AutomationHubDesktopAppState extends State<AutomationHubDesktopApp> {
  bool _dark = true;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final sp = await SharedPreferences.getInstance();
    if (mounted) setState(() => _dark = sp.getBool('darkMode') ?? true);
  }

  Future<void> _toggleTheme() async {
    final next = !_dark;
    setState(() => _dark = next);
    final sp = await SharedPreferences.getInstance();
    await sp.setBool('darkMode', next);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _dark
        ? const ColorScheme.dark(
            primary: Color(0xFFFFD400),
            onPrimary: Colors.black,
            surface: Color(0xFF111111),
            onSurface: Color(0xFFF5F5F5),
          )
        : const ColorScheme.light(
            primary: Color(0xFFFFAB00),
            onPrimary: Colors.black,
            surface: Color(0xFFFFFFFF),
            onSurface: Color(0xFF211D12),
          );
    // Web panel tokens (index.html :root / [data-theme="dark"]).
    final bg = _dark ? const Color(0xFF080808) : const Color(0xFFFFFDF6);
    final surface = _dark ? const Color(0xFF111111) : Colors.white;
    final inputBg = _dark ? const Color(0xFF171717) : const Color(0xFFFFF9E6);
    final border = _dark ? const Color(0xFF252525) : const Color(0xFFF2EBD8);
    final gold = _dark ? const Color(0xFFFFD400) : const Color(0xFFFFAB00);
    final muted = _dark ? const Color(0xFF9A9A9A) : const Color(0xFF8D8471);
    final rad = BorderRadius.circular(12);
    final pillRad = BorderRadius.circular(999);

    return MaterialApp(
      title: 'Automation Hub',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Inter',
        colorScheme: scheme,
        scaffoldBackgroundColor: bg,
        cardColor: surface,
        dividerColor: border,
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: inputBg,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          border: OutlineInputBorder(borderRadius: rad, borderSide: BorderSide(color: border)),
          enabledBorder: OutlineInputBorder(borderRadius: rad, borderSide: BorderSide(color: border)),
          focusedBorder: OutlineInputBorder(borderRadius: rad, borderSide: BorderSide(color: gold, width: 1.5)),
          labelStyle: TextStyle(color: muted, fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: inputBg,
          selectedColor: gold.withValues(alpha: _dark ? 0.22 : 0.24),
          disabledColor: inputBg.withValues(alpha: 0.45),
          side: BorderSide(color: border),
          shape: RoundedRectangleBorder(borderRadius: pillRad),
          labelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _dark ? const Color(0xFFF6F6F9) : const Color(0xFF18150E)),
          checkmarkColor: gold,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: gold,
            foregroundColor: const Color(0xFF141108),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: rad),
            textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: _dark ? const Color(0xFFF6F6F9) : const Color(0xFF18150E),
            backgroundColor: inputBg,
            side: BorderSide(color: border),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: rad),
            textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
          ),
        ),
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.black : muted),
          trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? gold : inputBg),
          trackOutlineColor: WidgetStatePropertyAll(border),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: border)),
        ),
      ),
      home: HubDesktopShell(dark: _dark, onToggleTheme: _toggleTheme),
    );
  }
}

class HubDesktopShell extends StatefulWidget {
  final bool dark;
  final VoidCallback onToggleTheme;
  const HubDesktopShell({super.key, required this.dark, required this.onToggleTheme});
  @override
  State<HubDesktopShell> createState() => _HubDesktopShellState();
}

class _HubDesktopShellState extends State<HubDesktopShell> {
  int _tab = 0;
  bool _loading = false;
  bool _uploading = false;
  bool _aiBusy = false;
  bool _bulkAiBusy = false;
  bool _pushingSecret = false;
  Timer? _clockTimer;
  DateTime _nowDhaka = DateTime.now().toUtc().add(const Duration(hours: 6));

  final _fbUrlCtrl = TextEditingController(text: 'https://stock-automation-99ed7-default-rtdb.firebaseio.com');
  final _fbSecCtrl = TextEditingController();
  final _r2UrlCtrl = TextEditingController(text: 'https://stock.graphics21-bd.workers.dev');
  final _r2TokCtrl = TextEditingController();
  final _gemKeyCtrl = TextEditingController();
  final _ghRepoCtrl = TextEditingController();
  final _ghBranchCtrl = TextEditingController(text: 'main');
  final _ghTokenCtrl = TextEditingController();
  final _maxFilesCtrl = TextEditingController(text: '5');
  String _siteFilter = 'all';
  String _earningsFilter = 'all';
  // Schedule calendar view state
  DateTime _calStart = DateTime.now().toUtc().add(const Duration(hours: 6));
  int _calDays = 6;
  // Portfolio status filter
  String _psFilter = 'all';
  // VPN profiles + live test (same Firebase shape as web)
  List<Map<String, dynamic>> _vpnProfiles = [];
  String? _vpnActiveId;
  Map<String, dynamic>? _vpnLastTest;
  bool _vpnKeepProxy = false;
  String _vpnProxyProto = 'http';
  final _vpnProxyHostCtrl = TextEditingController();
  final _vpnProxyPortCtrl = TextEditingController();
  final _vpnProxyQuickCtrl = TextEditingController();
  String? _vpnEditId;
  final _vpnProfNameCtrl = TextEditingController();
  String _vpnProfType = 'wireguard';
  final _vpnProfUserCtrl = TextEditingController();
  final _vpnProfPassCtrl = TextEditingController();
  final _vpnProfExtraCtrl = TextEditingController();
  bool _vpnSetActive = true;
  // Picked-file preview bytes (desktop file_picker bytes may be null)
  final Map<String, Uint8List> _pickedPreviewBytes = {};

  List<Map<String, dynamic>> _queue = [];
  Map<String, dynamic> _earningsRaw = {};
  Set<String> _lockedSites = {};
  Map<String, bool> _formatRules = {'shutterstock_VECTOR': false, 'freepik_VIDEO': false, 'freepik_MOTION': false};
  bool _scheduleEnabled = true;
  final _schedTimeCtrl = TextEditingController(text: '10:00');
  final _dailyLimitCtrl = TextEditingController(text: '5');
  String _vpnMode = 'direct';
  final _vpnCfgCtrl = TextEditingController();
  final _proxySrvCtrl = TextEditingController();
  final _proxyUsrCtrl = TextEditingController();
  final _proxyPwdCtrl = TextEditingController();
  List<Map<String, dynamic>> _ghRuns = [];
  List<String> _savedSecrets = [];
  String _selectedSecretKey = 'ADOBE_EMAIL';
  final _secretValCtrl = TextEditingController();
  Map<String, dynamic> _sessionCache = {};
  String _sessSite = 'shutterstock';
  final _sessJsonCtrl = TextEditingController();

  List<PlatformFile> _pickedFiles = [];
  String _contentType = 'VECTOR';
  bool _isAi = false;
  bool _autoConvertVector = true;
  Set<String> _selectedTargets = {'adobe', 'pond5', 'freepik'};
  final _titleCtrl = TextEditingController();
  final _kwCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _calStart = DateTime(_nowDhaka.year, _nowDhaka.month, _nowDhaka.day);
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _nowDhaka = DateTime.now().toUtc().add(const Duration(hours: 6)));
    });
    _initLoad();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  Future<void> _initLoad() async {
    final sp = await SharedPreferences.getInstance();
    _fbUrlCtrl.text = sp.getString('firebaseUrl') ?? _fbUrlCtrl.text;
    _fbSecCtrl.text = sp.getString('firebaseSecret') ?? '';
    _r2UrlCtrl.text = sp.getString('r2WorkerUrl') ?? _r2UrlCtrl.text;
    _r2TokCtrl.text = sp.getString('r2AuthToken') ?? '';
    _gemKeyCtrl.text = sp.getString('geminiApiKey') ?? '';
    _ghRepoCtrl.text = sp.getString('ghRepo') ?? '';
    _ghBranchCtrl.text = sp.getString('ghBranch') ?? 'main';
    _ghTokenCtrl.text = sp.getString('ghToken') ?? '';
    await _refreshAll();
  }

  Future<void> _saveLocalPrefs() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('firebaseUrl', _fbUrlCtrl.text.trim().replaceAll(RegExp(r'/+$'), ''));
    await sp.setString('firebaseSecret', _fbSecCtrl.text.trim());
    await sp.setString('r2WorkerUrl', _r2UrlCtrl.text.trim().replaceAll(RegExp(r'/+$'), ''));
    await sp.setString('r2AuthToken', _r2TokCtrl.text.trim());
    await sp.setString('geminiApiKey', _gemKeyCtrl.text.trim());
    await sp.setString('ghRepo', _ghRepoCtrl.text.trim());
    await sp.setString('ghBranch', _ghBranchCtrl.text.trim().isEmpty ? 'main' : _ghBranchCtrl.text.trim());
    await sp.setString('ghToken', _ghTokenCtrl.text.trim());
    _toast('✅ Settings saved permanently!');
  }

  Uri _fbUri(String path) {
    final base = _fbUrlCtrl.text.trim().replaceAll(RegExp(r'/+$'), '');
    final sec = _fbSecCtrl.text.trim();
    final q = sec.isNotEmpty ? '?auth=${Uri.encodeComponent(sec)}' : '';
    return Uri.parse('$base/$path.json$q');
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 3)));
  }

  bool _isFormatPaused(String siteId, String ct) {
    final s = siteId.toLowerCase();
    final c = ct.toUpperCase();
    if (_formatRules['${s}_$c'] == false) return true;
    if (s == 'freepik' && c == 'MOTION' && _formatRules['freepik_VIDEO'] == false) return true;
    return false;
  }

  Set<String> _allowedTargets(String ct, bool isAi) {
    final def = kContentTypes.firstWhere((e) => e.id == ct, orElse: () => kContentTypes.first);
    final out = def.supported.toSet();
    if (isAi) out.removeAll(kAiBlocked);
    out.removeAll(kPausedPlatforms);
    out.removeAll(_lockedSites);
    out.removeWhere((s) => _isFormatPaused(s, ct));
    return out;
  }

  Future<void> _refreshAll() async {
    setState(() => _loading = true);
    try {
      final dsRes = await http.get(_fbUri('dashboardSettings'));
      if (dsRes.statusCode == 200 && dsRes.body != 'null') {
        final d = jsonDecode(dsRes.body) as Map<String, dynamic>;
        _scheduleEnabled = d['scheduleEnabled'] != false;
        _schedTimeCtrl.text = (d['scheduleTime'] ?? '10:00').toString();
        _dailyLimitCtrl.text = (d['dailyLimit'] ?? 5).toString();
        final ls = d['lockedSites'];
        _lockedSites = {};
        if (ls is Map) {
          ls.forEach((k, v) {
            if (v == true || v.toString().toLowerCase() == 'true') _lockedSites.add(k.toString().toLowerCase());
          });
        }
        final fr = d['platformFormatRules'];
        _formatRules = {'shutterstock_VECTOR': false, 'freepik_VIDEO': false, 'freepik_MOTION': false};
        if (fr is Map) {
          fr.forEach((k, v) {
            _formatRules[k.toString()] = !(v == false || v.toString().toLowerCase() == 'false');
          });
        }
        final vpn = d['vpn'];
        if (vpn is Map) {
          _vpnMode = (vpn['mode'] ?? 'direct').toString();
          _vpnKeepProxy = vpn['keepProxy'] == true;
          _vpnProfiles = [];
          final profs = vpn['profiles'];
          if (profs is Map) {
            profs.forEach((k, v) {
              if (v is Map) {
                final m = Map<String, dynamic>.from(v);
                m['id'] = k.toString();
                _vpnProfiles.add(m);
              }
            });
          }
          _vpnActiveId = vpn['activeProfileId']?.toString();
          Map<String, dynamic>? lt;
          Map<String, dynamic>? lr;
          if (vpn['lastTest'] is Map) lt = Map<String, dynamic>.from(vpn['lastTest']);
          if (vpn['lastRun'] is Map) lr = Map<String, dynamic>.from(vpn['lastRun']);
          int atOf(Map<String, dynamic>? m) => int.tryParse('${m?['at'] ?? 0}') ?? 0;
          _vpnLastTest = (lt != null && lr != null) ? (atOf(lt) >= atOf(lr) ? lt : lr) : (lt ?? lr);
          // Proxy: object shape first, legacy flat fields as fallback.
          final px = vpn['proxy'];
          if (px is Map) {
            _vpnProxyProto = (px['protocol'] ?? 'http').toString();
            _vpnProxyHostCtrl.text = (px['host'] ?? '').toString();
            _vpnProxyPortCtrl.text = (px['port'] ?? '').toString();
            _proxySrvCtrl.text = (px['server'] ?? '').toString();
            _proxyUsrCtrl.text = (px['username'] ?? '').toString();
            _proxyPwdCtrl.text = (px['password'] ?? '').toString();
          } else {
            _proxySrvCtrl.text = (vpn['proxyServer'] ?? '').toString();
            _proxyUsrCtrl.text = (vpn['proxyUser'] ?? '').toString();
            _proxyPwdCtrl.text = (vpn['proxyPass'] ?? '').toString();
            final srv = _proxySrvCtrl.text.trim();
            if (srv.isNotEmpty) {
              final m = RegExp(r'^(?:(https?|socks5):\/\/)?([^:\/]+)(?::(\d+))?', caseSensitive: false).firstMatch(srv);
              if (m != null) {
                if (m.group(1) != null) _vpnProxyProto = m.group(1)!.toLowerCase();
                _vpnProxyHostCtrl.text = m.group(2) ?? '';
                _vpnProxyPortCtrl.text = m.group(3) ?? '';
              }
            }
          }
          // Editor shows the active profile's config when not editing (single-config
          // behaviour through the profile editor); legacy flat config otherwise.
          if (_vpnEditId == null && _vpnProfNameCtrl.text.trim().isEmpty) {
            Map<String, dynamic>? active;
            for (final p in _vpnProfiles) {
              if (p['id'] == _vpnActiveId) active = p;
            }
            if (active != null) {
              _vpnCfgCtrl.text = (active['config'] ?? '').toString();
              if ('${active['type'] ?? ''}' == 'wireguard' || '${active['type'] ?? ''}' == 'openvpn') {
                _vpnProfType = '${active['type']}';
              }
            } else {
              _vpnCfgCtrl.text = (vpn['config'] ?? '').toString();
            }
          }
        }
      }

      final erRes = await http.get(_fbUri('earnings'));
      if (erRes.statusCode == 200 && erRes.body != 'null') {
        final dec = jsonDecode(erRes.body);
        if (dec is Map<String, dynamic>) _earningsRaw = dec;
      }

      final list = <Map<String, dynamic>>[];
      for (final node in kAllQueueNodes) {
        final qr = await http.get(_fbUri(node));
        if (qr.statusCode == 200 && qr.body != 'null') {
          final map = jsonDecode(qr.body);
          if (map is Map) {
            map.forEach((k, v) {
              if (v is Map) {
                final m = Map<String, dynamic>.from(v);
                m['_id'] = k.toString();
                m['_node'] = node;
                list.add(m);
              }
            });
          }
        }
      }
      list.sort((a, b) {
        final pa = a['pinned'] == true ? 1 : 0;
        final pb = b['pinned'] == true ? 1 : 0;
        if (pa != pb) return pb.compareTo(pa);
        final ta = int.tryParse('${a['createdAt'] ?? 0}') ?? 0;
        final tb = int.tryParse('${b['createdAt'] ?? 0}') ?? 0;
        return tb.compareTo(ta);
      });
      _queue = list;
      _selectedTargets = _allowedTargets(_contentType, _isAi);

      final scRes = await http.get(_fbUri('sessionCache'));
      if (scRes.statusCode == 200 && scRes.body != 'null') {
        final dec = jsonDecode(scRes.body);
        if (dec is Map<String, dynamic>) _sessionCache = dec;
      } else {
        _sessionCache = {};
      }

      await _fetchGhRuns();
      await _loadGhSecrets();
    } catch (e) {
      _toast('Sync error: $e');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _fetchGhRuns() async {
    final repo = _ghRepoCtrl.text.trim();
    final tok = _ghTokenCtrl.text.trim();
    if (repo.isEmpty || tok.isEmpty) return;
    try {
      final r = await http.get(
        Uri.parse('https://api.github.com/repos/$repo/actions/runs?per_page=10'),
        headers: {'Authorization': 'Bearer $tok', 'Accept': 'application/vnd.github+json'},
      );
      if (r.statusCode == 200) {
        final arr = (jsonDecode(r.body)['workflow_runs'] as List?) ?? [];
        _ghRuns = arr.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (_) {}
  }

  Future<void> _loadGhSecrets() async {
    final repo = _ghRepoCtrl.text.trim();
    final tok = _ghTokenCtrl.text.trim();
    if (repo.isEmpty || tok.isEmpty) return;
    try {
      final r = await http.get(
        Uri.parse('https://api.github.com/repos/$repo/actions/secrets?per_page=100'),
        headers: {'Authorization': 'Bearer $tok', 'Accept': 'application/vnd.github+json'},
      );
      if (r.statusCode == 200) {
        final arr = (jsonDecode(r.body)['secrets'] as List?) ?? [];
        _savedSecrets = arr.map((e) => '${(e as Map)['name'] ?? ''}').where((s) => s.isNotEmpty).toList();
      }
    } catch (_) {}
  }

  Future<void> _pushSecret() async {
    final repo = _ghRepoCtrl.text.trim();
    final tok = _ghTokenCtrl.text.trim();
    final val = _secretValCtrl.text.trim();
    if (repo.isEmpty || tok.isEmpty) {
      _toast('Save GitHub Repo & PAT Token first!');
      return;
    }
    if (val.isEmpty) {
      _toast('Enter a value for $_selectedSecretKey first!');
      return;
    }
    setState(() => _pushingSecret = true);
    try {
      final pkRes = await http.get(
        Uri.parse('https://api.github.com/repos/$repo/actions/secrets/public-key'),
        headers: {'Authorization': 'Bearer $tok', 'Accept': 'application/vnd.github+json'},
      );
      if (pkRes.statusCode != 200) throw Exception('Public key HTTP ${pkRes.statusCode}');
      final pk = jsonDecode(pkRes.body) as Map<String, dynamic>;
      final pubKey = PublicKey(base64Decode('${pk['key']}'));
      final sealed = SealedBox(pubKey).encrypt(Uint8List.fromList(utf8.encode(val)));
      final encB64 = base64Encode(sealed);

      final putRes = await http.put(
        Uri.parse('https://api.github.com/repos/$repo/actions/secrets/$_selectedSecretKey'),
        headers: {'Authorization': 'Bearer $tok', 'Accept': 'application/vnd.github+json', 'Content-Type': 'application/json'},
        body: jsonEncode({'encrypted_value': encB64, 'key_id': pk['key_id']}),
      );
      if (putRes.statusCode < 200 || putRes.statusCode >= 300) throw Exception('PUT HTTP ${putRes.statusCode}');
      _secretValCtrl.clear();
      _toast('🔐 Encrypted & pushed $_selectedSecretKey to GitHub!');
      await _loadGhSecrets();
    } catch (e) {
      _toast('Secret push failed: $e');
    }
    if (mounted) setState(() => _pushingSecret = false);
  }

  Future<void> _triggerWorkflow(String wf, Map<String, String> inputs) async {
    final repo = _ghRepoCtrl.text.trim();
    final tok = _ghTokenCtrl.text.trim();
    if (repo.isEmpty || tok.isEmpty) {
      _toast('Save GitHub Repo & PAT Token first!');
      return;
    }
    final r = await http.post(
      Uri.parse('https://api.github.com/repos/$repo/actions/workflows/$wf/dispatches'),
      headers: {'Authorization': 'Bearer $tok', 'Accept': 'application/vnd.github+json', 'Content-Type': 'application/json'},
      body: jsonEncode({'ref': _ghBranchCtrl.text.trim().isEmpty ? 'main' : _ghBranchCtrl.text.trim(), 'inputs': inputs}),
    );
    if (r.statusCode == 204 || (r.statusCode >= 200 && r.statusCode < 300)) {
      _toast('🚀 Triggered $wf!');
      await _fetchGhRuns();
      if (mounted) setState(() {});
    } else {
      _toast('GitHub HTTP ${r.statusCode}');
    }
  }

  Future<Map<String, dynamic>> _callGeminiMeta(String fileName, String ct) async {
    final key = _gemKeyCtrl.text.trim();
    if (key.isEmpty) throw Exception('Set Gemini API Key in GitHub Control first!');
    final prompt = 'Generate commercial microstock SEO metadata for a $ct file named "$fileName". '
        'Return STRICT JSON only: {"title":"...","keywords":["k1","k2",...]}. '
        '40-48 English keywords ordered by 3-tier priority (core, concept, style). Zero brands or file formats.';
    final res = await http.post(
      Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${Uri.encodeComponent(key)}'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'contents': [{'parts': [{'text': prompt}]}],
        'generationConfig': {'responseMimeType': 'application/json'},
      }),
    );
    if (res.statusCode != 200) throw Exception('Gemini HTTP ${res.statusCode}');
    final text = jsonDecode(res.body)['candidates'][0]['content']['parts'][0]['text'].toString();
    final clean = text.trim().replaceAll(RegExp(r'^```json|```$'), '').trim();
    final j = jsonDecode(clean) as Map<String, dynamic>;
    final kws = sanitizeKeywords(((j['keywords'] as List?) ?? []).map((e) => '$e').toList());
    return {'title': '${j['title'] ?? ''}', 'keywords': kws};
  }

  Future<void> _generateAiMetadata() async {
    setState(() => _aiBusy = true);
    try {
      final fn = _pickedFiles.isNotEmpty ? _pickedFiles.first.name : (_titleCtrl.text.trim().isEmpty ? 'vector_asset.eps' : _titleCtrl.text.trim());
      final j = await _callGeminiMeta(fn, _contentType);
      _titleCtrl.text = '${j['title']}';
      final kws = j['keywords'] as List<String>;
      _kwCtrl.text = kws.join(', ');
      _toast('✨ Generated ${kws.length} SEO keywords!');
    } catch (e) {
      _toast('AI error: $e');
    }
    if (mounted) setState(() => _aiBusy = false);
  }

  Future<void> _bulkAiMetadata() async {
    final targets = _queue.where((q) {
      final st = '${q['status'] ?? ''}'.toLowerCase();
      final kws = (q['keywords'] as List?) ?? [];
      return (st == 'pending' || st == 'partial_failed') && ('${q['title'] ?? ''}'.trim().isEmpty || kws.length < 5);
    }).toList();
    if (targets.isEmpty) {
      _toast('All pending items already have metadata!');
      return;
    }
    setState(() => _bulkAiBusy = true);
    int done = 0;
    for (final q in targets) {
      try {
        final j = await _callGeminiMeta('${q['fileName'] ?? 'asset'}', '${q['contentType'] ?? 'PHOTO'}');
        await http.patch(
          _fbUri('${q['_node']}/${q['_id']}'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'title': j['title'], 'description': j['title'], 'keywords': j['keywords']}),
        );
        done++;
      } catch (_) {}
    }
    setState(() => _bulkAiBusy = false);
    _toast('✨ Bulk AI filled $done/${targets.length} item(s)!');
    await _refreshAll();
  }

  Future<void> _importSmartArchive() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['zip']);
    if (res == null || res.files.isEmpty) return;
    setState(() => _uploading = true);
    try {
      final f = res.files.first;
      final zipBytes = f.bytes ?? (f.path != null ? await File(f.path!).readAsBytes() : null);
      if (zipBytes == null) throw Exception('Cannot read ZIP');
      final pairs = unpackSmartArchive(zipBytes);
      if (pairs.isEmpty) throw Exception('No valid stock assets inside ZIP');
      int done = 0;
      for (final pair in pairs) {
        final r2Base = _r2UrlCtrl.text.trim().replaceAll(RegExp(r'/+$'), '');
        final headers = <String, String>{'Content-Type': 'application/octet-stream'};
        if (_r2TokCtrl.text.trim().isNotEmpty) headers['X-Auth-Token'] = _r2TokCtrl.text.trim();

        final safeMain = pair.mainName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
        final r2Key = 'uploads/${DateTime.now().millisecondsSinceEpoch}_$safeMain';
        final fileUrl = '$r2Base/$r2Key';
        final up = await http.put(Uri.parse(fileUrl), headers: headers, body: pair.mainBytes);
        if (up.statusCode < 200 || up.statusCode >= 300) throw Exception('R2 HTTP ${up.statusCode}');

        String previewUrl = '';
        if (pair.previewBytes != null && pair.previewName != null) {
          final safePrev = pair.previewName!.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
          previewUrl = '$r2Base/uploads/${DateTime.now().millisecondsSinceEpoch}_$safePrev';
          await http.put(Uri.parse(previewUrl), headers: {...headers, 'Content-Type': 'image/jpeg'}, body: pair.previewBytes);
        }

        final ctDef = kContentTypes.firstWhere((c) => c.id == pair.contentType, orElse: () => kContentTypes.first);
        final t = p.basenameWithoutExtension(pair.mainName).replaceAll(RegExp(r'[_-]+'), ' ');
        await http.post(
          _fbUri(ctDef.queueNode),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'fileName': pair.mainName,
            'fileUrl': fileUrl,
            'r2Key': r2Key,
            if (previewUrl.isNotEmpty) 'previewUrl': previewUrl,
            'title': t,
            'description': t,
            'keywords': <String>[],
            'contentType': pair.contentType,
            'fileSize': formatBytes(pair.mainBytes.length),
            'fileFormat': p.extension(pair.mainName).replaceFirst('.', '').toUpperCase(),
            'isAI': _isAi,
            'autoConvertVector': _autoConvertVector,
            'targets': _allowedTargets(pair.contentType, _isAi).toList(),
            'status': 'pending',
            'createdAt': DateTime.now().millisecondsSinceEpoch,
          }),
        );
        done++;
      }
      _toast('📦 Smart Archive imported $done asset(s)!');
      await _refreshAll();
    } catch (e) {
      _toast('Archive error: $e');
    }
    if (mounted) setState(() => _uploading = false);
  }

  Future<void> _uploadPickedFiles() async {
    if (_pickedFiles.isEmpty || _selectedTargets.isEmpty) return;
    setState(() => _uploading = true);
    int done = 0;
    final ctDef = kContentTypes.firstWhere((c) => c.id == _contentType, orElse: () => kContentTypes.first);
    final cleanKws = sanitizeKeywords(_kwCtrl.text.split(','));

    for (final f in _pickedFiles) {
      try {
        final bytes = f.bytes ?? (f.path != null ? await File(f.path!).readAsBytes() : null);
        if (bytes == null) continue;
        final safe = f.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
        final r2Key = 'uploads/${DateTime.now().millisecondsSinceEpoch}_$safe';
        final r2Url = '${_r2UrlCtrl.text.trim().replaceAll(RegExp(r'/+$'), '')}/$r2Key';
        final headers = <String, String>{'Content-Type': 'application/octet-stream'};
        if (_r2TokCtrl.text.trim().isNotEmpty) headers['X-Auth-Token'] = _r2TokCtrl.text.trim();
        final up = await http.put(Uri.parse(r2Url), headers: headers, body: bytes);
        if (up.statusCode < 200 || up.statusCode >= 300) throw Exception('R2 HTTP ${up.statusCode}');

        final t = (_pickedFiles.length == 1 && _titleCtrl.text.trim().isNotEmpty)
            ? _titleCtrl.text.trim()
            : p.basenameWithoutExtension(f.name).replaceAll(RegExp(r'[_-]+'), ' ');
        await http.post(
          _fbUri(ctDef.queueNode),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'fileName': f.name,
            'fileUrl': r2Url,
            'r2Key': r2Key,
            'title': t,
            'description': t,
            'keywords': cleanKws,
            'contentType': _contentType,
            'fileSize': formatBytes(bytes.length),
            'fileFormat': p.extension(f.name).replaceFirst('.', '').toUpperCase(),
            'isAI': _isAi,
            'autoConvertVector': _autoConvertVector,
            'targets': _selectedTargets.toList(),
            'status': 'pending',
            'createdAt': DateTime.now().millisecondsSinceEpoch,
          }),
        );
        done++;
      } catch (e) {
        _toast('Upload error (${f.name}): $e');
      }
    }
    _pickedFiles = [];
    _pickedPreviewBytes.clear();
    _titleCtrl.clear();
    _kwCtrl.clear();
    setState(() => _uploading = false);
    _toast('✅ Uploaded & queued $done file(s)!');
    await _refreshAll();
  }

  Future<void> _openEditDialog(Map<String, dynamic> q) async {
    final tCtrl = TextEditingController(text: '${q['title'] ?? ''}');
    final kwsRaw = (q['keywords'] as List?)?.map((e) => '$e').toList() ?? <String>[];
    final kCtrl = TextEditingController(text: kwsRaw.join(', '));
    final ct = '${q['contentType'] ?? 'PHOTO'}'.toUpperCase();
    final allowed = _allowedTargets(ct, q['isAI'] == true);
    final selTargets = ((q['targets'] as List?) ?? []).map((e) => '$e').toSet();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Edit ${q['fileName'] ?? 'Item'}', maxLines: 1, overflow: TextOverflow.ellipsis),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SeoScorePill(title: tCtrl.text, keywords: kCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()),
                  const SizedBox(height: 10),
                  TextField(controller: tCtrl, onChanged: (_) => setDlg(() {}), decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  TextField(controller: kCtrl, onChanged: (_) => setDlg(() {}), maxLines: 4, decoration: const InputDecoration(labelText: 'Keywords', border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    children: kPlatforms.map((pl) {
                      final ok = allowed.contains(pl.id);
                      return FilterChip(
                        label: Text(pl.name),
                        selected: ok && selTargets.contains(pl.id),
                        onSelected: ok ? (v) => setDlg(() => v ? selTargets.add(pl.id) : selTargets.remove(pl.id)) : null,
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final clean = sanitizeKeywords(kCtrl.text.split(','));
                await http.patch(
                  _fbUri('${q['_node']}/${q['_id']}'),
                  headers: {'Content-Type': 'application/json'},
                  body: jsonEncode({'title': tCtrl.text.trim(), 'description': tCtrl.text.trim(), 'keywords': clean, 'targets': selTargets.toList()}),
                );
                if (ctx.mounted) Navigator.pop(ctx);
                _toast('✅ Updated metadata');
                await _refreshAll();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  double _siteAvail(String id) {
    final m = _earningsRaw[id];
    if (m is! Map) return 0;
    final raw = id == 'adobe' ? m['available'] : (id == 'shutterstock' ? m['unpaid'] : m['balance']);
    return double.tryParse('${raw ?? 0}') ?? 0;
  }

  double _siteNum(String id, String field) {
    final m = _earningsRaw[id];
    if (m is! Map) return 0;
    return double.tryParse('${m[field] ?? 0}') ?? 0;
  }

  /// "in Xh Ym" until today's scheduled run time (Asia/Dhaka wall clock).
  /// Mirrors web updateHeroScheduleCountdown().
  String _dhakaCountdown() {
    final parts = _schedTimeCtrl.text.trim().split(':');
    final hh = int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 10;
    final mm = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0;
    var target = DateTime(_nowDhaka.year, _nowDhaka.month, _nowDhaka.day, hh, mm);
    if (!target.isAfter(_nowDhaka)) target = target.add(const Duration(days: 1));
    final diff = target.difference(_nowDhaka);
    return 'in ${diff.inHours}h ${diff.inMinutes % 60}m ${diff.inSeconds % 60}s';
  }

  /// Desktop file_picker returns null bytes unless withData:true — read image
  /// bytes from disk for the preview strip.
  Future<void> _loadPickedPreviews() async {
    for (final f in _pickedFiles) {
      if (f.bytes != null || f.path == null) continue;
      final ext = p.extension(f.name).toLowerCase();
      if (!{'.jpg', '.jpeg', '.png', '.webp', '.gif'}.contains(ext)) continue;
      try {
        final b = await File(f.path!).readAsBytes();
        if (mounted) setState(() => _pickedPreviewBytes[f.name] = b);
      } catch (_) {}
    }
  }

  Future<void> _exportQueueCsv() async {
    final csv = buildQueueCsv(_queue);
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Export queue CSV',
      fileName: 'automation-hub-queue.csv',
      bytes: Uint8List.fromList(utf8.encode(csv)),
    );
    if (path == null) return;
    _toast('✅ Queue CSV exported');
  }

  // ===== Schedule slot reschedule dialog =====

  Future<void> _openScheduleSlotDialog(Map<String, dynamic> q) async {
    DateTime sel = DateTime(_nowDhaka.year, _nowDhaka.month, _nowDhaka.day);
    final cur = '${q['scheduledDate'] ?? ''}';
    if (cur.length >= 10) {
      final parsed = DateTime.tryParse(cur.substring(0, 10));
      if (parsed != null) sel = parsed;
    }
    String isoOf(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Reschedule ${q['fileName'] ?? 'Item'}', maxLines: 1, overflow: TextOverflow.ellipsis),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${q['title'] ?? q['fileName'] ?? 'Untitled'}', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('${q['contentType'] ?? 'ASSET'} · ${q['status'] ?? 'pending'}'),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: Text('Date: ${isoOf(sel)}', style: const TextStyle(fontWeight: FontWeight.w700))),
                OutlinedButton(
                  onPressed: () async {
                    final picked = await showDatePicker(context: ctx, initialDate: sel, firstDate: DateTime(2024), lastDate: DateTime(2030));
                    if (picked != null) setDlg(() => sel = picked);
                  },
                  child: const Text('📅 Pick date'),
                ),
              ]),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await http.patch(
                  _fbUri('${q['_node']}/${q['_id']}'),
                  headers: {'Content-Type': 'application/json'},
                  body: jsonEncode({'scheduledDate': '', 'pinned': false, 'pinnedAt': null}),
                );
                if (ctx.mounted) Navigator.pop(ctx);
                _toast('📌 Unpinned — moved back to auto queue');
                await _refreshAll();
              },
              child: const Text('Unpin', style: TextStyle(color: Color(0xFFEF4444))),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final iso = isoOf(sel);
                await http.patch(
                  _fbUri('${q['_node']}/${q['_id']}'),
                  headers: {'Content-Type': 'application/json'},
                  body: jsonEncode({'scheduledDate': '$iso' 'T${_schedTimeCtrl.text.trim()}:00+06:00'}),
                );
                if (ctx.mounted) Navigator.pop(ctx);
                _toast('✅ Rescheduled to $iso');
                await _refreshAll();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  // ===== VPN helpers (same Firebase shape as web) =====

  void _vpnResetEditor() {
    setState(() {
      _vpnEditId = null;
      _vpnProfNameCtrl.clear();
      _vpnProfType = 'wireguard';
      _vpnCfgCtrl.clear();
      _vpnProfUserCtrl.clear();
      _vpnProfPassCtrl.clear();
      _vpnProfExtraCtrl.clear();
      _vpnSetActive = true;
    });
  }

  void _vpnEditProfile(Map<String, dynamic> prof) {
    setState(() {
      _vpnEditId = '${prof['id'] ?? ''}';
      _vpnProfNameCtrl.text = '${prof['name'] ?? ''}';
      _vpnProfType = '${prof['type'] ?? 'openvpn'}' == 'wireguard' ? 'wireguard' : 'openvpn';
      _vpnCfgCtrl.text = '${prof['config'] ?? ''}';
      _vpnProfUserCtrl.text = '${prof['username'] ?? ''}';
      _vpnProfPassCtrl.text = '${prof['password'] ?? ''}';
      _vpnProfExtraCtrl.text = '${prof['extra'] ?? ''}';
      _vpnSetActive = _vpnActiveId == prof['id'];
    });
  }

  Future<void> _vpnUseProfile(String pid) async {
    Map<String, dynamic>? prof;
    for (final p in _vpnProfiles) {
      if (p['id'] == pid) prof = p;
    }
    final mode = '${prof?['type'] ?? 'openvpn'}';
    await http.patch(
      _fbUri('dashboardSettings/vpn'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'activeProfileId': pid, 'mode': mode}),
    );
    _toast('✅ Activated ${prof?['name'] ?? pid} (${mode.toUpperCase()})');
    await _refreshAll();
  }

  Future<void> _vpnDeleteProfile(String pid) async {
    await http.delete(_fbUri('dashboardSettings/vpn/profiles/$pid'));
    _toast('🗑️ VPN profile deleted');
    await _refreshAll();
  }

  Future<void> _saveVpnProfile({bool runTestAfter = false}) async {
    final config = _vpnCfgCtrl.text.trim();
    if (config.isEmpty) {
      _toast('Paste or drop a .conf / .ovpn config first!');
      return;
    }
    final info = vpnInspectConfig(config);
    final badNotes = (info['notes'] as List).where((n) => '$n'.contains('invalid')).toList();
    if (badNotes.isNotEmpty) {
      _toast('Fix config error: ${badNotes.first}');
      return;
    }
    final pid = _vpnEditId ?? 'prof_${DateTime.now().millisecondsSinceEpoch}';
    final name = _vpnProfNameCtrl.text.trim().isEmpty ? pid : _vpnProfNameCtrl.text.trim();
    await http.put(
      _fbUri('dashboardSettings/vpn/profiles/$pid'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'name': name,
        'type': _vpnProfType,
        'config': config,
        'username': _vpnProfUserCtrl.text.trim(),
        'password': _vpnProfPassCtrl.text.trim(),
        'extra': _vpnProfExtraCtrl.text.trim(),
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      }),
    );
    // Also write legacy flat mode/config so old clients still work.
    final patchBody = <String, dynamic>{'mode': _vpnProfType, 'config': config};
    if (_vpnSetActive) {
      patchBody['activeProfileId'] = pid;
      patchBody['keepProxy'] = _vpnKeepProxy;
    }
    await http.patch(
      _fbUri('dashboardSettings/vpn'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(patchBody),
    );
    _toast('✅ Saved VPN profile: $name');
    _vpnResetEditor();
    await _refreshAll();
    if (runTestAfter) await _testVpnProfile(pid);
  }

  Future<void> _testVpnProfile(String? pid) async {
    Map<String, dynamic>? prof;
    if (pid != null) {
      for (final p in _vpnProfiles) {
        if (p['id'] == pid) prof = p;
      }
    }
    final profileName = prof == null ? 'VPN' : '${prof['name'] ?? pid}';
    await _triggerWorkflow('stock-automation.yml', {'run_mode': 'vpn_test', 'force_run': 'true'});
    await http.put(
      _fbUri('dashboardSettings/vpn/lastTest'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'status': 'running',
        'stage': 'connecting',
        'at': DateTime.now().millisecondsSinceEpoch,
        'profileName': profileName,
        'profileId': pid,
      }),
    );
    await _refreshAll();
  }

  Future<void> _saveVpnMode() async {
    final body = <String, dynamic>{'mode': _vpnMode, 'keepProxy': _vpnKeepProxy};
    if (_vpnMode == 'proxy') {
      if (_vpnProxyHostCtrl.text.trim().isEmpty && _vpnProxyQuickCtrl.text.trim().isNotEmpty) _vpnParseQuickProxy();
      final px = _vpnProxyPayload();
      if ((px['server'] as String).isNotEmpty) body['proxy'] = px;
    }
    await http.patch(
      _fbUri('dashboardSettings/vpn'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    _toast('✅ VPN mode saved (${_vpnMode.toUpperCase()})');
    await _refreshAll();
  }

  Map<String, dynamic> _vpnProxyPayload() {
    var proto = _vpnProxyProto;
    var host = _vpnProxyHostCtrl.text.trim();
    var port = _vpnProxyPortCtrl.text.trim();
    var user = _proxyUsrCtrl.text.trim();
    var pass = _proxyPwdCtrl.text.trim();
    if (host.contains('://') || host.contains(':')) {
      final m = RegExp(r'^(?:(https?|socks5h?):\/\/)?(?:([^:@]+):([^@]+)@)?([^:\/]+)(?::(\d+))?$', caseSensitive: false).firstMatch(host);
      if (m != null) {
        if (m.group(1) != null) proto = m.group(1)!.toLowerCase().replaceAll('socks5h', 'socks5');
        if (m.group(2) != null && user.isEmpty) user = Uri.decodeComponent(m.group(2)!);
        if (m.group(3) != null && pass.isEmpty) pass = Uri.decodeComponent(m.group(3)!);
        host = m.group(4) ?? host;
        if (m.group(5) != null && port.isEmpty) port = m.group(5)!;
      }
    }
    final server = (host.isNotEmpty && port.isNotEmpty) ? '$proto://$host:$port' : '';
    return {'protocol': proto, 'host': host, 'port': port, 'server': server, 'username': user, 'password': pass};
  }

  bool _vpnParseQuickProxy() {
    final raw = _vpnProxyQuickCtrl.text.trim();
    if (raw.isEmpty) {
      _toast('Paste a proxy string first!');
      return false;
    }
    var proto = _vpnProxyProto;
    var s = raw;
    final protoM = RegExp(r'^(https?|socks5h?):\/\/', caseSensitive: false).firstMatch(s);
    if (protoM != null) {
      proto = protoM.group(1)!.toLowerCase().replaceAll('socks5h', 'socks5');
      s = s.substring(protoM.group(0)!.length);
    }
    s = s.replaceAll(RegExp(r'/+$'), '');
    String host = '', port = '', user = '', pass = '';
    if (s.contains('@')) {
      final atIdx = s.lastIndexOf('@');
      final auth = s.substring(0, atIdx);
      final hp = s.substring(atIdx + 1).split(':');
      final ai = auth.indexOf(':');
      if (ai >= 0) {
        user = auth.substring(0, ai);
        pass = auth.substring(ai + 1);
      } else {
        user = auth;
      }
      host = hp.isNotEmpty ? hp[0] : '';
      port = hp.length > 1 ? hp[1] : '';
    } else {
      final parts = s.split(':');
      if (parts.length >= 4) {
        host = parts[0];
        port = parts[1];
        user = parts[2];
        pass = parts.sublist(3).join(':');
      } else if (parts.length == 2) {
        host = parts[0];
        port = parts[1];
      } else {
        _toast('Invalid proxy format. Use host:port:user:pass or user:pass@host:port');
        return false;
      }
    }
    if (host.isEmpty || port.isEmpty) {
      _toast('Could not detect host & port from proxy string');
      return false;
    }
    setState(() {
      _vpnProxyProto = proto;
      _vpnProxyHostCtrl.text = host.trim();
      _vpnProxyPortCtrl.text = port.trim();
      _proxyUsrCtrl.text = user;
      _proxyPwdCtrl.text = pass;
      _proxySrvCtrl.text = '$proto://${host.trim()}:$port';
    });
    _toast('Parsed proxy: $proto://${host.trim()}:$port');
    return true;
  }

  Future<void> _saveVpnProxy({bool activateMode = false}) async {
    if (_vpnProxyHostCtrl.text.trim().isEmpty && _vpnProxyQuickCtrl.text.trim().isNotEmpty) _vpnParseQuickProxy();
    final px = _vpnProxyPayload();
    if ((px['host'] as String).isEmpty || (px['port'] as String).isEmpty) {
      _toast('Proxy Host and Port both required (or paste in Quick Paste box)');
      return;
    }
    final payload = <String, dynamic>{'keepProxy': _vpnKeepProxy, 'proxy': px};
    if (activateMode) payload['mode'] = 'proxy';
    await http.patch(
      _fbUri('dashboardSettings/vpn'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(payload),
    );
    _toast(activateMode ? '✅ Proxy saved & active (${px['server']})' : '✅ Proxy settings saved (${px['server']})');
    await _refreshAll();
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    // Web panel tokens (index.html :root / [data-theme="dark"]).
    final cardBg = dark ? const Color(0xFF111111) : Colors.white;
    final surface2 = dark ? const Color(0xFF171717) : const Color(0xFFFFF9E6);
    final borderCol = dark ? const Color(0xFF252525) : const Color(0xFFF2EBD8);
    final gold = const Color(0xFFFFD400);
    final goldDeep = const Color(0xFFFFAB00);
    final muted = dark ? const Color(0xFF9A9A9A) : const Color(0xFF8D8471);
    final textCol = dark ? const Color(0xFFF5F5F5) : const Color(0xFF211D12);
    final sidebarBg = dark ? const Color(0xFF0D0D0D) : Colors.white;
    final sidebarBorder = dark ? const Color(0xFF222222) : const Color(0xFFF2EBD8);

    const navItems = [
      (Icons.dashboard_rounded, 'Dashboard'),
      (Icons.cloud_upload_rounded, 'Upload Queue'),
      (Icons.calendar_month_rounded, 'Schedule Calendar'),
      (Icons.attach_money_rounded, 'Earnings'),
      (Icons.grid_on_rounded, 'Platform Matrix'),
      (Icons.shield_rounded, 'VPN & Proxy'),
      (Icons.bolt_rounded, 'GitHub Control'),
    ];

    return Scaffold(
      body: Row(
        children: [
          Container(
            width: 268,
            decoration: BoxDecoration(color: sidebarBg, border: Border(right: BorderSide(color: sidebarBorder, width: 1.5))),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: dark
                          ? [const Color(0xFF0D0D0D), const Color(0xFF141414), const Color(0xFF1A1A1A)]
                          : [const Color(0xFFFFE14D), const Color(0xFFFFC300), const Color(0xFFFF9D00)],
                    ),
                    border: Border(bottom: BorderSide(color: dark ? const Color(0xFF242424) : const Color(0x1F211D12))),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(13)),
                        child: ClipRRect(borderRadius: BorderRadius.circular(13), child: Image.asset('assets/icon/app_icon_256.png', width: 44, height: 44, fit: BoxFit.cover)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Automation Hub',
                                style: TextStyle(color: dark ? gold : const Color(0xFF211D12), fontFamily: 'Outfit', fontWeight: FontWeight.w900, fontSize: 18)),
                            const SizedBox(height: 2),
                            Text('MICROSTOCK STUDIO',
                                style: TextStyle(
                                    color: dark ? const Color(0xFF9A9A9A) : const Color(0xB3211D12), fontWeight: FontWeight.w800, fontSize: 9.5, letterSpacing: 0.9)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: navItems.length,
                    itemBuilder: (_, i) {
                      final active = _tab == i;
                      final navCol = dark ? const Color(0xFFCCCCCC) : const Color(0xFF463E2A);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => setState(() => _tab = i),
                            hoverColor: dark ? const Color(0xFF1A1A1A) : const Color(0xFFFFF7D6),
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                              decoration: BoxDecoration(
                                gradient: active
                                    ? LinearGradient(colors: dark ? [gold, goldDeep] : [const Color(0xFF211D12), const Color(0xFF211D12)])
                                    : null,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                children: [
                                  Icon(navItems[i].$1, size: 19, color: active ? (dark ? const Color(0xFF080808) : gold) : navCol),
                                  const SizedBox(width: 12),
                                  Text(
                                    navItems[i].$2,
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: active ? (dark ? const Color(0xFF080808) : gold) : navCol,
                                        fontSize: 13.5),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: widget.onToggleTheme,
                      borderRadius: BorderRadius.circular(13),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                        decoration: BoxDecoration(color: surface2, borderRadius: BorderRadius.circular(13), border: Border.all(color: borderCol)),
                        child: Row(
                          children: [
                            Icon(dark ? Icons.light_mode : Icons.dark_mode, size: 16, color: gold),
                            const SizedBox(width: 10),
                            Text(dark ? 'Light' : 'Dark', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: textCol)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              children: [
                _buildTopbar(),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(26, 22, 26, 68),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1260),
                        child: switch (_tab) {
                          0 => _buildDashboard(cardBg, borderCol, gold, muted),
                          1 => _buildQueue(cardBg, borderCol, gold, muted),
                          2 => _buildSchedule(cardBg, borderCol, gold, muted),
                          3 => _buildEarnings(cardBg, borderCol, gold, muted),
                          4 => _buildMatrix(cardBg, borderCol, gold, muted),
                          5 => _buildVpn(cardBg, borderCol, gold, muted),
                          _ => _buildControl(cardBg, borderCol, gold, muted),
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }


  Widget _buildTopbar() {
    final dark = widget.dark;
    const titles = ['Dashboard', 'Upload Queue', 'Schedule Calendar', 'Earnings', 'Platform Matrix', 'VPN & Proxy', 'GitHub Control'];
    final borderCol = dark ? const Color(0xFF222222) : const Color(0xFFF2EBD8);
    final textCol = dark ? const Color(0xFFF5F5F5) : const Color(0xFF211D12);
    final liveGreen = dark ? const Color(0xFF34D399) : const Color(0xFF059669);
    const gold = Color(0xFFFFD400);
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 26),
      decoration: BoxDecoration(
        color: dark ? const Color(0xE00A0A0A) : const Color(0xFFFFFDF6),
        border: Border(bottom: BorderSide(color: borderCol, width: 1.5)),
      ),
      child: Row(
        children: [
          Text(titles[_tab],
              style: TextStyle(fontFamily: 'Outfit', fontSize: 20, fontWeight: FontWeight.w800, color: textCol)),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: liveGreen.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: liveGreen)),
                const SizedBox(width: 6),
                Text('LIVE', style: TextStyle(color: liveGreen, fontSize: 11, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _topbarIconButton(borderCol, Icon(dark ? Icons.light_mode : Icons.dark_mode, size: 18, color: gold),
              widget.onToggleTheme, 'Toggle theme'),
          const SizedBox(width: 10),
          _topbarIconButton(
              borderCol,
              _loading
                  ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: gold))
                  : Icon(Icons.refresh_rounded, size: 18, color: gold),
              _refreshAll,
              'Refresh'),
        ],
      ),
    );
  }

  Widget _topbarIconButton(Color borderCol, Widget child, VoidCallback onTap, String tooltip) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderCol, width: 1.5),
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _card(Color bg, Color bd, Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18), border: Border.all(color: bd)),
        child: child,
      );

  Widget _pickedTileIcon(String icon) => Container(
        width: 96,
        height: 96,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          gradient: const LinearGradient(colors: [Color(0xFFFFD400), Color(0xFFFFAB00)]),
        ),
        child: Text(icon, style: const TextStyle(fontSize: 30)),
      );

  // ===== Dashboard helpers (web panel parity) =====

  /// Web updateDhakaClock() greeting (Asia/Dhaka hour).
  String _heroGreeting() {
    final h = _nowDhaka.hour;
    final greet = h < 5
        ? 'Working late'
        : (h < 12
            ? 'Good morning'
            : (h < 17 ? 'Good afternoon' : (h < 21 ? 'Good evening' : 'Good night')));
    return '$greet, Automation Hub';
  }

  /// "04:59:33 PM" — web dhakaClock (en-US, hour12, 2-digit).
  String _dhakaClockText() {
    final h12 = _nowDhaka.hour % 12 == 0 ? 12 : _nowDhaka.hour % 12;
    final ap = _nowDhaka.hour < 12 ? 'AM' : 'PM';
    return '${h12.toString().padLeft(2, '0')}:${_nowDhaka.minute.toString().padLeft(2, '0')}:${_nowDhaka.second.toString().padLeft(2, '0')} $ap';
  }

  /// "Mon, Dec 7, 2026 · Dhaka (GMT+6)".
  String _dhakaDateText() {
    const wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${wd[_nowDhaka.weekday - 1]}, ${mo[_nowDhaka.month - 1]} ${_nowDhaka.day}, ${_nowDhaka.year} · Dhaka (GMT+6)';
  }

  /// Port of web _fmtTimeAgo().
  String _fmtTimeAgo(dynamic raw) {
    if (raw == null || '$raw'.isEmpty) return 'Not synced';
    int ms = 0;
    if (raw is num) {
      ms = raw < 1e12 ? (raw * 1000).toInt() : raw.toInt();
    } else {
      final n = num.tryParse('$raw');
      if (n != null && n > 1e9) {
        ms = n < 1e12 ? (n * 1000).toInt() : n.toInt();
      } else {
        final parsed = DateTime.tryParse('$raw');
        if (parsed == null) return 'Synced';
        ms = parsed.millisecondsSinceEpoch;
      }
    }
    if (ms == 0) return 'Synced';
    final diffMin = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms)).inMinutes;
    if (diffMin < 1) return 'just now';
    if (diffMin < 60) return '$diffMin min ago';
    final diffH = diffMin ~/ 60;
    if (diffH < 24) return '$diffH h ago';
    return '${diffH ~/ 24} d ago';
  }

  /// Web siteRows dl: adobe yearlyDownloads, shutterstock unpaidDownloads,
  /// pond5 recentSalesCount, others downloads.
  double _siteDl(String id) {
    final m = _earningsRaw[id];
    if (m is! Map) return 0;
    final field = id == 'adobe'
        ? 'yearlyDownloads'
        : (id == 'shutterstock' ? 'unpaidDownloads' : (id == 'pond5' ? 'recentSalesCount' : 'downloads'));
    return double.tryParse('${m[field] ?? 0}') ?? 0;
  }

  /// Web siteRows total: adobe yearlyEarnings||available, shutterstock
  /// lifetimeTotal||unpaid, pond5 totalSales||balance, others totalEarnings.
  double _siteTotal(String id) {
    final m = _earningsRaw[id];
    if (m is! Map) return 0;
    double num(String f) => double.tryParse('${m[f] ?? 0}') ?? 0;
    return switch (id) {
      'adobe' => num('yearlyEarnings') != 0 ? num('yearlyEarnings') : num('available'),
      'shutterstock' => num('lifetimeTotal') != 0 ? num('lifetimeTotal') : num('unpaid'),
      'pond5' => num('totalSales') != 0 ? num('totalSales') : num('balance'),
      _ => num('totalEarnings'),
    };
  }

  /// (label, isLive, isLocked) for the dashboard platform status pill.
  /// Mirrors web: locked -> "Locked"; synced -> "Live"; else the site's
  /// default status (Paused for Vecteezy, HAR Pending for iStock, Pending).
  ({String label, bool isLive, bool isLocked}) _siteStatus(String id) {
    if (_lockedSites.contains(id)) return (label: '🔒 Locked', isLive: false, isLocked: true);
    if (_earningsRaw[id] is Map) return (label: '● Live', isLive: true, isLocked: false);
    final def = id == 'vecteezy' ? 'Paused' : (id == 'istock' ? 'HAR Pending' : 'Pending');
    return (label: def, isLive: false, isLocked: false);
  }

  /// "Synced X ago" for a site, from its updatedAt (or the global one).
  String _siteSyncedAgo(String id) {
    final m = _earningsRaw[id];
    dynamic ts;
    if (m is Map) ts = m['updatedAt'] ?? m['syncedAt'] ?? m['lastUpdated'] ?? m['timestamp'];
    ts ??= _earningsRaw['updatedAt'] ?? _earningsRaw['syncedAt'] ?? _earningsRaw['lastUpdated'] ?? _earningsRaw['timestamp'];
    if (ts == null && _earningsRaw['summary'] is Map) {
      final s = _earningsRaw['summary'] as Map;
      ts = s['updatedAt'] ?? s['lastUpdated'];
    }
    return _fmtTimeAgo(ts);
  }

  /// Toggle Daily Auto-Schedule from the hero (same Firebase field the
  /// Schedule tab saves).
  Future<void> _toggleAutoSchedule() async {
    final next = !_scheduleEnabled;
    setState(() => _scheduleEnabled = next);
    await http.patch(_fbUri('dashboardSettings'),
        headers: {'Content-Type': 'application/json'}, body: jsonEncode({'scheduleEnabled': next}));
    await _refreshAll();
  }

  Widget _buildDashboard(Color cardBg, Color borderCol, Color gold, Color muted) {
    final dark = widget.dark;
    final surface2 = dark ? const Color(0xFF171717) : const Color(0xFFFFF9E6);
    final textCol = dark ? const Color(0xFFF5F5F5) : const Color(0xFF211D12);
    final linkGold = dark ? const Color(0xFFFFD400) : const Color(0xFFC97A00);
    final totalAvail = kPlatforms.fold<double>(0, (s, p) => s + _siteAvail(p.id));
    final totalGross = kPlatforms.fold<double>(0, (s, p) => s + _siteTotal(p.id));
    final pendingCnt = _queue.where((q) => '${q['status'] ?? 'pending'}' == 'pending').length;
    final submittedCnt = _queue.where((q) => q['status'] == 'submitted').length;
    final failedCnt = _queue.where((q) => '${q['status'] ?? ''}'.contains('fail')).length;
    final dailyLimit = int.tryParse(_dailyLimitCtrl.text.trim()) ?? 5;
    final schedDays = pendingCnt > 0 ? (pendingCnt / dailyLimit).ceil() : 0;
    int countByType(String t) => _queue.where((q) => '${q['contentType'] ?? ''}'.toUpperCase() == t).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heroBanner(),
        _sectionHead('💰 Stock Earnings', 'Full Earnings Report ↗', () => setState(() => _tab = 3), textCol, linkGold),
        _platformGrid(cardBg, borderCol, surface2, muted, textCol),
        const SizedBox(height: 12),
        _earnSummaryBar(totalAvail, totalGross, cardBg, borderCol, textCol, linkGold),
        _statGrid(cardBg, borderCol, muted, textCol, pendingCnt, submittedCnt, failedCnt, dailyLimit, schedDays, countByType),
        const SizedBox(height: 22),
        _recentSection(cardBg, borderCol, surface2, muted, textCol, linkGold),
      ],
    );
  }

  Widget _sectionHead(String title, String linkLabel, VoidCallback onLink, Color textCol, Color linkGold) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: TextStyle(fontFamily: 'Outfit', fontSize: 18, fontWeight: FontWeight.w800, color: textCol)),
          InkWell(
            onTap: onLink,
            borderRadius: BorderRadius.circular(6),
            child: Text(linkLabel, style: TextStyle(color: linkGold, fontSize: 13, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  // ===== Hero banner (web .hero-banner) =====

  Widget _heroSolidButton(String label, VoidCallback onTap) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFFFD400), Color(0xFFFFAB00)]),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(label, style: const TextStyle(color: Color(0xFF211D12), fontSize: 13, fontWeight: FontWeight.w800)),
        ),
      ),
    );
  }

  Widget _heroGhostButton(String label, VoidCallback onTap) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: const Color(0x1FFFD400),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0x6BFFD400), width: 1.5),
          ),
          child: Text(label, style: const TextStyle(color: Color(0xFFFFD400), fontSize: 13, fontWeight: FontWeight.w800)),
        ),
      ),
    );
  }

  Widget _heroToggleButton() {
    final on = _scheduleEnabled;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _toggleAutoSchedule,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? const Color(0x2EC4B5) : const Color(0x24FFD400),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: on ? const Color(0x8CC4B5) : const Color(0x59FFD400)),
          ),
          child: Text(on ? '⏰ Auto: ON' : '⏸ Auto: OFF',
              style: TextStyle(color: on ? const Color(0xFF86EFAC) : const Color(0xFFFFD400), fontSize: 10.5, fontWeight: FontWeight.w800)),
        ),
      ),
    );
  }

  Widget _heroSchedPill() {
    final on = _scheduleEnabled;
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: on ? const LinearGradient(colors: [Color(0xFFFFD400), Color(0xFFFFAB00)]) : null,
        color: on ? null : const Color(0x24FFD400),
        borderRadius: BorderRadius.circular(999),
        border: on ? null : Border.all(color: const Color(0x59FFD400)),
      ),
      child: Text(
        on ? '⏳ ${_dhakaCountdown()}' : '⏸ Paused',
        style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 10.5,
            fontWeight: FontWeight.w900,
            color: on ? const Color(0xFF211D12) : const Color(0xFFFFD400)),
      ),
    );
  }

  Widget _heroMiniPill(String label) {
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0x42FFD400)),
      ),
      child: Text(label, style: const TextStyle(color: Color(0xFFFFFDF6), fontSize: 10.5, fontWeight: FontWeight.w800)),
    );
  }

  Widget _heroBanner() {
    final dark = widget.dark;
    final pendingCnt = _queue.where((q) => '${q['status'] ?? 'pending'}' == 'pending').length;

    final leftCol = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_heroGreeting(),
            style: const TextStyle(fontFamily: 'Outfit', fontSize: 26, fontWeight: FontWeight.w900, color: Colors.white)),
        const SizedBox(height: 5),
        Text('$pendingCnt pending in queue · Auto-Schedule ${_scheduleEnabled ? 'ON' : 'OFF'}',
            style: const TextStyle(color: Color(0xFFE8DEC3), fontSize: 13.5)),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _heroSolidButton('+ Upload Files', () => setState(() => _tab = 1)),
            _heroGhostButton('View Earnings', () => setState(() => _tab = 3)),
          ],
        ),
      ],
    );

    final schedWidget = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _heroToggleButton(),
            const SizedBox(width: 6),
            _heroSchedPill(),
          ],
        ),
        const SizedBox(height: 5),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _heroMiniPill('${_schedTimeCtrl.text} Dhaka'),
            const SizedBox(width: 6),
            _heroMiniPill('${_dailyLimitCtrl.text} / day'),
          ],
        ),
      ],
    );

    final clockCol = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(_dhakaClockText(),
            style: const TextStyle(
                fontFamily: 'Outfit', fontSize: 34, fontWeight: FontWeight.w900, color: Color(0xFFFFD400), letterSpacing: -1)),
        const SizedBox(height: 2),
        Text(_dhakaDateText(), style: const TextStyle(color: Color(0xFFD8CCA9), fontSize: 12.5, fontWeight: FontWeight.w600)),
      ],
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(28, 26, 28, 26),
      margin: const EdgeInsets.only(bottom: 22),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: dark
            ? [const Color(0xFF0E0E0E), const Color(0xFF141414), const Color(0xFF1B1B1B)]
            : [const Color(0xFF211D12), const Color(0xFF312917), const Color(0xFF453717)]),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: dark ? const Color(0xFF282828) : const Color(0x47FFD400)),
      ),
      child: LayoutBuilder(
        builder: (ctx, c) {
          if (c.maxWidth < 720) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                leftCol,
                const SizedBox(height: 20),
                schedWidget,
                const SizedBox(height: 16),
                Align(alignment: Alignment.centerLeft, child: clockCol),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: leftCol),
              schedWidget,
              const SizedBox(width: 24),
              clockCol,
            ],
          );
        },
      ),
    );
  }

  // ===== Platform earnings cards (web .p-earn-card) =====

  Widget _statusPill(({String label, bool isLive, bool isLocked}) st, Color surface2, Color muted, bool dark) {
    final liveGreen = dark ? const Color(0xFF34D399) : const Color(0xFF059669);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: st.isLive ? const Color(0x2410B981) : surface2,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(st.label,
          style: TextStyle(color: st.isLive ? liveGreen : muted, fontSize: 10.5, fontWeight: FontWeight.w700)),
    );
  }

  Widget _platformCard(PlatformDef pl, Color cardBg, Color borderCol, Color surface2, Color muted, Color textCol) {
    final dark = widget.dark;
    final accent = pl.color;
    final av = _siteAvail(pl.id);
    final pct = ((av / pl.threshold) * 100).clamp(0, 100).toInt();
    final dl = _siteDl(pl.id);
    final st = _siteStatus(pl.id);
    final defaultStatus = pl.id == 'vecteezy' ? 'Paused' : (pl.id == 'istock' ? 'HAR Pending' : 'Pending');
    final agoTxt = st.isLive ? _siteSyncedAgo(pl.id) : (_earningsRaw[pl.id] is Map ? 'Synced' : defaultStatus);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => setState(() {
          _earningsFilter = pl.id;
          _tab = 3;
        }),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderCol, width: 1.5),
          ),
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                top: -40,
                right: -40,
                child: Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [accent.withValues(alpha: 0.14), accent.withValues(alpha: 0)],
                      stops: const [0.0, 0.7],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: accent.withValues(alpha: 0.20)),
                          ),
                          child: Text(pl.shortCode, style: TextStyle(color: accent, fontSize: 12, fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(pl.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: textCol)),
                        ),
                        _statusPill(st, surface2, muted, dark),
                      ],
                    ),
                    const SizedBox(height: 13),
                    Text('\$${av.toStringAsFixed(2)}',
                        style: TextStyle(fontFamily: 'Outfit', fontSize: 27, fontWeight: FontWeight.w800, color: textCol)),
                    const SizedBox(height: 8),
                    Container(
                      height: 6,
                      decoration: BoxDecoration(color: surface2, borderRadius: BorderRadius.circular(99)),
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: pct / 100,
                        child: Container(decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(99))),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text('${dl.toInt()} sales · $agoTxt',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
                        ),
                        Text('$pct%', style: TextStyle(color: muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _platformGrid(Color cardBg, Color borderCol, Color surface2, Color muted, Color textCol) {
    return LayoutBuilder(
      builder: (ctx, c) {
        final cols = (c.maxWidth / 220).floor().clamp(1, 6);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: kPlatforms.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            mainAxisExtent: 172,
          ),
          itemBuilder: (_, i) => _platformCard(kPlatforms[i], cardBg, borderCol, surface2, muted, textCol),
        );
      },
    );
  }

  Widget _earnSummaryBar(double totalAvail, double totalGross, Color cardBg, Color borderCol, Color textCol, Color linkGold) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      margin: const EdgeInsets.only(bottom: 18),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderCol),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                style: TextStyle(color: textCol, fontSize: 13),
                children: [
                  const TextSpan(text: 'All platforms available balance: '),
                  TextSpan(text: '\$${totalAvail.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  const TextSpan(text: ' · Total tracked revenue: '),
                  TextSpan(text: '\$${totalGross.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          InkWell(
            onTap: () => setState(() => _tab = 3),
            child: Text('View charts & breakdown ↗',
                style: TextStyle(color: linkGold, fontSize: 13, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  // ===== 10 stat cards (web .stat-grid) =====

  Widget _statGrid(Color cardBg, Color borderCol, Color muted, Color textCol, int pendingCnt, int submittedCnt,
      int failedCnt, int dailyLimit, int schedDays, int Function(String) countByType) {
    const goldGrad = [Color(0xFFFFD400), Color(0xFFFFAB00)];
    const greenGrad = [Color(0xFF2ECC71), Color(0xFF26DE81)];
    const redGrad = [Color(0xFFFF7675), Color(0xFFEE5253)];
    const amberGrad = [Color(0xFFFFC300), Color(0xFFFF8A00)];
    const lemonGrad = [Color(0xFFFFE44D), Color(0xFFFFC300)];
    const darkFg = Color(0xFF211D12);
    final stats = [
      (label: 'Queued Uploads', value: '$pendingCnt', grad: goldGrad, fg: darkFg, icon: Icons.schedule_rounded, tab: 1),
      (label: 'Submitted', value: '$submittedCnt', grad: greenGrad, fg: Colors.white, icon: Icons.check_circle_rounded, tab: 1),
      (label: 'Failed Uploads', value: '$failedCnt', grad: redGrad, fg: Colors.white, icon: Icons.warning_amber_rounded, tab: 1),
      (label: 'Daily Batch Limit', value: '$dailyLimit / day', grad: amberGrad, fg: darkFg, icon: Icons.bolt_rounded, tab: 2),
      (label: 'Scheduled Days', value: '$schedDays', grad: lemonGrad, fg: darkFg, icon: Icons.calendar_month_rounded, tab: 2),
      (label: 'Vectors Loaded', value: '${countByType('VECTOR')}', grad: goldGrad, fg: darkFg, icon: Icons.brush_rounded, tab: 1),
      (label: 'Photos Loaded', value: '${countByType('PHOTO')}', grad: greenGrad, fg: Colors.white, icon: Icons.image_rounded, tab: 1),
      (label: 'Videos Loaded', value: '${countByType('VIDEO')}', grad: amberGrad, fg: darkFg, icon: Icons.movie_rounded, tab: 1),
      (label: 'Audios Loaded', value: '${countByType('AUDIO')}', grad: amberGrad, fg: darkFg, icon: Icons.music_note_rounded, tab: 1),
      (label: 'Templates / PSD', value: '${countByType('PSD')}', grad: lemonGrad, fg: darkFg, icon: Icons.layers_rounded, tab: 1),
    ];
    return LayoutBuilder(
      builder: (ctx, c) {
        final cols = c.maxWidth >= 1020 ? 5 : (c.maxWidth >= 700 ? 3 : 2);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: stats.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 15,
            crossAxisSpacing: 15,
            mainAxisExtent: 104,
          ),
          itemBuilder: (_, i) {
            final s = stats[i];
            return Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => setState(() => _tab = s.tab),
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: borderCol, width: 1.5),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: s.grad),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(s.icon, size: 22, color: s.fg),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(s.label.toUpperCase(),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
                            const SizedBox(height: 3),
                            Text(s.value,
                                style: TextStyle(fontFamily: 'Outfit', fontSize: 22, fontWeight: FontWeight.w800, color: textCol)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ===== Recently Added in Queue (web .recent-grid) =====

  Widget _recentSection(Color cardBg, Color borderCol, Color surface2, Color muted, Color textCol, Color linkGold) {
    final gold = const Color(0xFFFFD400);
    final dark = widget.dark;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderCol, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHead('🕘 Recently Added in Queue', 'Open queue ↗', () => setState(() => _tab = 1), textCol, linkGold),
          if (_queue.isEmpty)
            Text('No files uploaded in stockQueue yet. Open Upload Queue to add files.',
                style: TextStyle(color: muted, fontSize: 13))
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _queue.take(4).length,
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 260,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                mainAxisExtent: 106,
              ),
              itemBuilder: (_, i) {
                final q = _queue[i];
                final targets = ((q['targets'] as List?) ?? []).map((e) => '$e').toList();
                final shown = targets.take(4).toList();
                Widget chip(String t) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: gold.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: gold.withValues(alpha: 0.28)),
                      ),
                      child: Text(t,
                          style: TextStyle(
                              color: dark ? gold : const Color(0xFFB46900), fontSize: 11, fontWeight: FontWeight.w700)),
                    );
                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => setState(() => _tab = 1),
                    borderRadius: BorderRadius.circular(15),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: surface2,
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(color: borderCol),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${q['title'] ?? q['fileName'] ?? 'Untitled'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: textCol)),
                          const SizedBox(height: 4),
                          Text('${q['contentType'] ?? 'ASSET'} · ${q['status'] ?? 'pending'}',
                              style: TextStyle(color: muted, fontSize: 12)),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              ...shown.map(chip),
                              if (targets.length > 4) chip('+${targets.length - 4}'),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildQueue(Color cardBg, Color borderCol, Color gold, Color muted) {
    final allowed = _allowedTargets(_contentType, _isAi);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('☁️ Upload Files & Smart Archive (.zip) to R2', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                SeoScorePill(title: _titleCtrl.text, keywords: _kwCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()),
              ]),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: _uploading ? null : () async {
                      final res = await FilePicker.platform.pickFiles(allowMultiple: true);
                      if (res != null && res.files.isNotEmpty) {
                        setState(() {
                          _pickedFiles = res.files;
                          _contentType = detectContentType(res.files.first.name);
                          _selectedTargets = _allowedTargets(_contentType, _isAi);
                          if (_titleCtrl.text.isEmpty) {
                            _titleCtrl.text = p.basenameWithoutExtension(res.files.first.name).replaceAll(RegExp(r'[_-]+'), ' ');
                          }
                        });
                        _loadPickedPreviews();
                      }
                    },
                    icon: const Icon(Icons.folder_open_rounded, size: 18),
                    label: Text(_pickedFiles.isEmpty ? 'Choose Files' : '${_pickedFiles.length} file(s) selected'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _uploading ? null : _importSmartArchive,
                    icon: const Icon(Icons.folder_zip_rounded, size: 18),
                    label: const Text('📦 Smart Archive (.zip)'),
                  ),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Checkbox(value: _isAi, onChanged: (v) => setState(() { _isAi = v ?? false; _selectedTargets = _allowedTargets(_contentType, _isAi); })),
                    const Text('AI Generated'),
                  ]),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Checkbox(value: _autoConvertVector, onChanged: (v) => setState(() => _autoConvertVector = v ?? true)),
                    const Text('Auto EPS 10 + JPG (AI/SVG/EPS CC)'),
                  ]),
                ],
              ),
              const SizedBox(height: 10),
              if (_pickedFiles.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: _pickedFiles.map((f) {
                      final ext = p.extension(f.name).toLowerCase().replaceFirst('.', '');
                      final bytes = _pickedPreviewBytes[f.name] ?? f.bytes;
                      final isImage = {'jpg', 'jpeg', 'png', 'webp', 'gif'}.contains(ext);
                      final isVideo = {'mp4', 'mov', 'webm', 'avi'}.contains(ext);
                      final isAudio = {'mp3', 'wav', 'aiff', 'flac'}.contains(ext);
                      final isVector = {'eps', 'ai', 'svg'}.contains(ext);
                      final icon = isVideo ? '🎬' : (isAudio ? '🎵' : (isVector ? '✒️' : '📄'));
                      return Container(
                        width: 110,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: borderCol)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (isImage && bytes != null)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.memory(bytes, width: 96, height: 96, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _pickedTileIcon('🖼️')),
                              )
                            else
                              _pickedTileIcon(icon),
                            const SizedBox(height: 6),
                            Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            Text(formatBytes(f.size), style: TextStyle(fontSize: 11, color: muted)),
                            if (isVector)
                              const Text('EPS — JPG preview is generated on upload', style: TextStyle(fontSize: 10, color: Color(0xFFD97706))),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: kContentTypes.map((ct) => ChoiceChip(
                  label: Text(ct.label),
                  selected: _contentType == ct.id,
                  onSelected: (_) => setState(() {
                    _contentType = ct.id;
                    _selectedTargets = _allowedTargets(_contentType, _isAi);
                  }),
                )).toList(),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: kPlatforms.map((pl) {
                  final ok = allowed.contains(pl.id);
                  final sel = ok && _selectedTargets.contains(pl.id);
                  final suffix = _lockedSites.contains(pl.id) ? ' 🔒' : (_isFormatPaused(pl.id, _contentType) ? ' ⏸' : (pl.harPending ? ' (HAR)' : ''));
                  return FilterChip(
                    label: Text('${pl.name}$suffix'),
                    selected: sel,
                    onSelected: ok ? (v) => setState(() => v ? _selectedTargets.add(pl.id) : _selectedTargets.remove(pl.id)) : null,
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(controller: _titleCtrl, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Title (SEO)', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: _kwCtrl, onChanged: (_) => setState(() {}), maxLines: 2, decoration: const InputDecoration(labelText: 'Keywords (comma-separated)', border: OutlineInputBorder())),
              const SizedBox(height: 12),
              Row(children: [
                OutlinedButton.icon(onPressed: _aiBusy ? null : _generateAiMetadata, icon: const Icon(Icons.auto_awesome, size: 16), label: Text(_aiBusy ? 'Generating...' : '✨ AI Metadata')),
                const SizedBox(width: 12),
                FilledButton.icon(onPressed: (_uploading || _pickedFiles.isEmpty) ? null : _uploadPickedFiles, icon: const Icon(Icons.cloud_upload_rounded, size: 18), label: Text(_uploading ? 'Uploading...' : 'Upload to Queue')),
              ]),
            ],
          ),
        ),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('📦 Upload Queue (${_queue.length})', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  Wrap(spacing: 8, children: [
                    OutlinedButton.icon(onPressed: _bulkAiBusy ? null : _bulkAiMetadata, icon: const Icon(Icons.auto_fix_high, size: 16), label: Text(_bulkAiBusy ? 'Running Bulk AI...' : '✨ Bulk AI Metadata')),
                    OutlinedButton.icon(onPressed: _exportQueueCsv, icon: const Icon(Icons.download_rounded, size: 16), label: const Text('Export CSV')),
                    TextButton(
                      onPressed: () async {
                        final failed = _queue.where((q) => q['status'] == 'failed' || q['status'] == 'partial_failed').toList();
                        for (final q in failed) {
                          await http.patch(_fbUri('${q['_node']}/${q['_id']}'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'status': 'pending', 'retryCount': 0}));
                        }
                        _toast('🔄 Reset ${failed.length} failed item(s)');
                        await _refreshAll();
                      },
                      child: const Text('🔄 Retry Failed'),
                    ),
                  ]),
                ],
              ),
              const SizedBox(height: 8),
              if (_queue.isEmpty) Text('Queue is empty.', style: TextStyle(color: muted)),
              ..._queue.take(40).map((q) {
                final kws = ((q['keywords'] as List?) ?? []).map((e) => '$e').toList();
                final thumb = '${q['uiThumbUrl'] ?? q['previewUrl'] ?? ''}'.trim();
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: thumb.isNotEmpty
                      ? ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(thumb, width: 48, height: 48, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.image)))
                      : CircleAvatar(child: Text('${q['contentType'] ?? 'IMG'}'.substring(0, 2))),
                  title: Text('${q['title'] ?? q['fileName'] ?? 'Untitled'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text('${q['fileFormat'] ?? q['contentType']} ${q['fileSize'] ?? ''} · ${(q['targets'] as List? ?? []).join(", ")} · ${q['status']}', style: TextStyle(color: muted, fontSize: 12)),
                    SeoScorePill(title: '${q['title'] ?? ''}', keywords: kws),
                  ]),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => _openEditDialog(q)),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Color(0xFFEF4444)),
                      onPressed: () async {
                        final r2k = '${q['r2Key'] ?? ''}';
                        if (r2k.isNotEmpty) {
                          final headers = <String, String>{};
                          if (_r2TokCtrl.text.trim().isNotEmpty) headers['X-Auth-Token'] = _r2TokCtrl.text.trim();
                          await http.delete(Uri.parse('${_r2UrlCtrl.text.trim().replaceAll(RegExp(r'/+$'), '')}/$r2k'), headers: headers);
                        }
                        await http.delete(_fbUri('${q['_node']}/${q['_id']}'));
                        await _refreshAll();
                      },
                    ),
                  ]),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSchedule(Color cardBg, Color borderCol, Color gold, Color muted) {
    final dailyLimit = (int.tryParse(_dailyLimitCtrl.text.trim()) ?? 5).clamp(1, 30);
    final todayDhaka = DateTime(_nowDhaka.year, _nowDhaka.month, _nowDhaka.day);
    final schedMap = buildScheduleMap(_queue, dailyLimit, todayDhaka);
    final seasons = nextSeasons(todayDhaka);
    final start = DateTime(_calStart.year, _calStart.month, _calStart.day);
    final end = start.add(Duration(days: _calDays - 1));
    final timeParts = _schedTimeCtrl.text.trim().split(':');
    final runH = int.tryParse(timeParts.isNotEmpty ? timeParts[0] : '') ?? 10;
    final runM = int.tryParse(timeParts.length > 1 ? timeParts[1] : '') ?? 0;

    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    String fmtShort(DateTime d) => '${months[d.month - 1]} ${d.day}';
    String isoOf(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    String dayCountdown(DateTime day) {
      final target = DateTime(day.year, day.month, day.day, runH, runM);
      final diff = target.difference(_nowDhaka);
      if (diff.inSeconds <= 0) return 'Run window reached (${_schedTimeCtrl.text} BDT)';
      final d = diff.inDays;
      final h = diff.inHours % 24;
      final m = diff.inMinutes % 60;
      return d > 0 ? 'Starts in ${d}d ${h}h ${m}m' : 'Starts in ${h}h ${m}m';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('⏰ Cloudflare Cron Auto-Schedule (Asia/Dhaka)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                Switch(value: _scheduleEnabled, onChanged: (v) => setState(() => _scheduleEnabled = v)),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: TextField(controller: _schedTimeCtrl, decoration: const InputDecoration(labelText: 'Daily Run Time (24h HH:MM)', border: OutlineInputBorder()))),
                const SizedBox(width: 12),
                Expanded(child: TextField(controller: _dailyLimitCtrl, decoration: const InputDecoration(labelText: 'Daily Batch Limit (1-30)', border: OutlineInputBorder()))),
              ]),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () async {
                  final lim = (int.tryParse(_dailyLimitCtrl.text) ?? 5).clamp(1, 30);
                  await http.patch(_fbUri('dashboardSettings'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'scheduleEnabled': _scheduleEnabled, 'scheduleTime': _schedTimeCtrl.text.trim(), 'dailyLimit': lim}));
                  _toast('✅ Schedule saved!');
                },
                child: const Text('Save Schedule Settings', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🎯 Upload Early (45–60d Lead)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: seasons.map((s) {
                  final dl = s['daysLeft'] as int;
                  final badge = dl <= 60 ? 'Upload Now ($dl d left)' : 'in ${dl}d';
                  return Tooltip(
                    message: '${s['tip'] ?? ''}',
                    child: Chip(label: Text('${s['icon']} ${s['name']} · $badge', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      _scheduleEnabled
                          ? '📅 ${fmtShort(start)} – ${fmtShort(end)}, ${end.year} · Daily ${_schedTimeCtrl.text} BDT ($dailyLimit slots/day)'
                          : '📅 ${fmtShort(start)} – ${fmtShort(end)}, ${end.year} · ⏸ Auto-Schedule OFF (Manual runs only)',
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final n in [3, 6, 9, 14])
                    ChoiceChip(
                      label: Text('$n days'),
                      selected: _calDays == n,
                      onSelected: (_) => setState(() => _calDays = n),
                    ),
                  const SizedBox(width: 4),
                  OutlinedButton(onPressed: () => setState(() => _calStart = start.subtract(Duration(days: _calDays))), child: const Text('‹ Prev')),
                  OutlinedButton(onPressed: () => setState(() => _calStart = todayDhaka), child: const Text('Today')),
                  OutlinedButton(onPressed: () => setState(() => _calStart = start.add(Duration(days: _calDays))), child: const Text('Next ›')),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(context: context, initialDate: start, firstDate: DateTime(2024), lastDate: DateTime(2030));
                      if (picked != null) setState(() => _calStart = DateTime(picked.year, picked.month, picked.day));
                    },
                    icon: const Icon(Icons.calendar_month_rounded, size: 16),
                    label: const Text('Jump to date'),
                  ),
                ],
              ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: List.generate(_calDays, (i) {
              final day = start.add(Duration(days: i));
              final iso = isoOf(day);
              final isToday = iso == isoOf(todayDhaka);
              final items = schedMap[iso] ?? [];
              final note = seasonalNoteForDate(day);
              return Container(
                width: 200,
                margin: const EdgeInsets.only(right: 12, bottom: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: isToday ? gold : borderCol, width: isToday ? 2 : 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('${day.day}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${weekdays[day.weekday - 1]}${isToday ? ' · TODAY' : ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                              Text('${months[day.month - 1]} ${day.year}', style: TextStyle(color: muted, fontSize: 11)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('${items.length} / $dailyLimit slots filled', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w700)),
                    Text(dayCountdown(day), style: TextStyle(color: gold, fontSize: 11, fontWeight: FontWeight.w800)),
                    if (note != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        decoration: BoxDecoration(color: gold.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${note['icon']} ${note['name']}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                            Text('${note['meta']}', style: TextStyle(fontSize: 10.5, color: muted)),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    ...List.generate(dailyLimit, (slotIdx) {
                      final entry = slotIdx < items.length ? items[slotIdx] : null;
                      if (entry == null) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            onTap: () => setState(() => _tab = 1),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: borderCol, style: BorderStyle.solid),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Slot #${slotIdx + 1} · Open', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 2),
                                  Text('+ Add file for ${fmtShort(day)}', style: TextStyle(color: muted, fontSize: 11)),
                                ],
                              ),
                            ),
                          ),
                        );
                      }
                      final pinned = entry['_schedPinned'] == true || entry['pinned'] == true;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: InkWell(
                          onTap: () => _openScheduleSlotDialog(entry),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: gold.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: gold.withValues(alpha: 0.45)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('Slot #${slotIdx + 1}', style: TextStyle(color: gold, fontSize: 11, fontWeight: FontWeight.w800)),
                                    Text(pinned ? '📌 Pinned' : 'Scheduled', style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w700)),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text('${entry['title'] ?? entry['fileName'] ?? 'Untitled Asset'}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                const SizedBox(height: 2),
                                Text('${entry['contentType'] ?? 'ASSET'} · ${_schedTimeCtrl.text} BDT', style: TextStyle(color: muted, fontSize: 10.5)),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  Widget _buildEarnings(Color cardBg, Color borderCol, Color gold, Color muted) {
    final visible = kPlatforms.where((e) => !_lockedSites.contains(e.id)).toList();
    final filtered = _earningsFilter == 'all' ? visible : visible.where((e) => e.id == _earningsFilter).toList();
    final totalAvail = filtered.fold<double>(0, (s, p) => s + _siteAvail(p.id));
    final totalMonth = filtered.fold<double>(0, (s, p) => s + _siteNum(p.id, 'monthEarnings'));
    final totalAll = filtered.fold<double>(0, (s, p) => s + _siteNum(p.id, 'totalEarnings'));
    final totalDl = filtered.fold<int>(0, (s, p) => s + _siteNum(p.id, 'downloads').toInt());
    final daily = ((_earningsRaw['daily'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final allSales = ((_earningsRaw['recentSales'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final sales = _earningsFilter == 'all' ? allSales : allSales.where((s) => '${s['platform'] ?? ''}'.toLowerCase().contains(_earningsFilter)).toList();

    // Per-site totals, mirroring web siteRows.
    double siteTotal(String id) {
      final m = _earningsRaw[id];
      if (m is! Map) return 0;
      double n(String f) => double.tryParse('${m[f] ?? 0}') ?? 0;
      switch (id) {
        case 'adobe':
          return n('yearlyEarnings') != 0 ? n('yearlyEarnings') : n('available');
        case 'shutterstock':
          return n('lifetimeTotal') != 0 ? n('lifetimeTotal') : n('unpaid');
        case 'pond5':
          return n('totalSales') != 0 ? n('totalSales') : n('balance');
        default:
          return n('totalEarnings');
      }
    }

    double siteDownloads(String id) {
      final m = _earningsRaw[id];
      if (m is! Map) return 0;
      switch (id) {
        case 'adobe':
          return double.tryParse('${m['yearlyDownloads'] ?? 0}') ?? 0;
        case 'shutterstock':
          return double.tryParse('${m['unpaidDownloads'] ?? 0}') ?? 0;
        case 'pond5':
          return double.tryParse('${m['recentSalesCount'] ?? 0}') ?? 0;
        default:
          return double.tryParse('${m['downloads'] ?? 0}') ?? 0;
      }
    }

    // Split by Content Type rows (web logic + honest queue-count fallback).
    const ctColors = {
      'VECTOR': Color(0xFFFFAB00),
      'PHOTO': Color(0xFF10B981),
      'VIDEO': Color(0xFF7C3AED),
      'PSD': Color(0xFF0EA5E9),
      'MOTION': Color(0xFFF59E0B),
      'AUDIO': Color(0xFF14B8A6),
    };
    Map<String, dynamic>? ctRaw;
    if (_earningsFilter == 'all') {
      if (_earningsRaw['byContentType'] is Map) ctRaw = Map<String, dynamic>.from(_earningsRaw['byContentType']);
    } else {
      final site = _earningsRaw[_earningsFilter];
      if (site is Map && site['byContentType'] is Map) {
        ctRaw = Map<String, dynamic>.from(site['byContentType']);
      } else if (_earningsRaw['byContentType'] is Map) {
        ctRaw = Map<String, dynamic>.from(_earningsRaw['byContentType']);
      }
    }
    var ctFromQueue = false;
    final ctRows = <Map<String, dynamic>>[];
    if (ctRaw != null && ctRaw.isNotEmpty) {
      for (final ct in kContentTypes) {
        final rec = ctRaw[ct.id];
        double amt = 0, dl = 0;
        if (rec is Map) {
          amt = double.tryParse('${rec['amount'] ?? 0}') ?? 0;
          dl = double.tryParse('${rec['downloads'] ?? 0}') ?? 0;
        }
        ctRows.add({'id': ct.id, 'label': ct.label, 'amount': amt, 'downloads': dl});
      }
    } else {
      ctFromQueue = true;
      for (final ct in kContentTypes) {
        final n = _queue.where((q) => '${q['contentType'] ?? ''}'.toUpperCase() == ct.id).length;
        ctRows.add({'id': ct.id, 'label': ct.label, 'amount': 0.0, 'downloads': n.toDouble()});
      }
    }
    final ctSum = ctRows.fold<double>(0, (s, r) => s + (r['amount'] as double));
    final ctDlSum = ctRows.fold<double>(0, (s, r) => s + (r['downloads'] as double));
    final ctDenom = (ctSum > 0 ? ctSum : ctDlSum) <= 0 ? 0.01 : (ctSum > 0 ? ctSum : ctDlSum);

    // Top niches + best category (web logic).
    const stopWords = {'the', 'and', 'for', 'with', 'from', 'that', 'this', 'your', 'into', 'over', 'under', 'stock', 'photo', 'video', 'vector', 'image', 'sale', 'adobe', 'shutterstock', 'pond5', 'freepik', 'vecteezy', 'istock', 'asset'};
    final wordCounts = <String, int>{};
    for (final r in sales) {
      final dl = (double.tryParse('${r['downloads'] ?? 1}') ?? 1).toInt().clamp(1, 1 << 30);
      for (final w in '${r['title'] ?? ''}'.toLowerCase().replaceAll(RegExp(r'[^a-z0-9 ]'), ' ').split(RegExp(r'\s+'))) {
        if (w.length < 3 || int.tryParse(w) != null || stopWords.contains(w)) continue;
        wordCounts[w] = (wordCounts[w] ?? 0) + dl;
      }
    }
    final topNiches = wordCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topCt = ctRows.isEmpty
        ? null
        : (List<Map<String, dynamic>>.from(ctRows)
          ..sort((a, b) => ((b['amount'] as double) - (a['amount'] as double)).compareTo(0) == 0
              ? (b['downloads'] as double).compareTo(a['downloads'] as double)
              : ((b['amount'] as double) - (a['amount'] as double)).compareTo(0))).first;

    // Payments history.
    final pays = ((_earningsRaw['payments'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .where((p) => _earningsFilter == 'all' || '${p['platform'] ?? ''}'.toLowerCase().contains(_earningsFilter))
        .toList();

    // Portfolio status.
    final psObj = _earningsRaw['portfolioStatus'] is Map ? Map<String, dynamic>.from(_earningsRaw['portfolioStatus']) : <String, dynamic>{};
    final psBySite = psObj['bySite'] is Map ? Map<String, dynamic>.from(psObj['bySite']) : <String, dynamic>{};
    int psApp = 0, psPen = 0, psRej = 0;
    psBySite.forEach((sk, sv) {
      if (_earningsFilter == 'all' || sk == _earningsFilter) {
        if (sv is Map) {
          psApp += int.tryParse('${sv['approved'] ?? 0}') ?? 0;
          psPen += int.tryParse('${sv['pending'] ?? 0}') ?? 0;
          psRej += int.tryParse('${sv['rejected'] ?? 0}') ?? 0;
        }
      }
    });
    final psItems = ((psObj['items'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .where((it) {
          final siteOk = _earningsFilter == 'all' || '${it['platform'] ?? ''}'.toLowerCase().contains(_earningsFilter);
          final stOk = _psFilter == 'all' || '${it['status'] ?? ''}'.toLowerCase() == _psFilter;
          return siteOk && stOk;
        })
        .toList();

    final siteTotalSum = filtered.fold<double>(0, (s, p) => s + siteTotal(p.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('⚡ Live Sync — Earnings Bookmarklet', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 6),
              Text(
                'Drag the golden button to your browser Bookmark Bar. Whenever you open your contributor dashboard in your normal browser, click it once to push live earnings straight to Firebase (syncs Web, Desktop & Android instantly).',
                style: TextStyle(color: muted, fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => _toast('Drag this button to your Bookmark Bar (or click Copy Code)'),
                    icon: const Icon(Icons.bolt_rounded, size: 16),
                    label: const Text('⚡ Sync Earnings to Hub'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final code = buildLiveSyncBookmarklet(_fbUrlCtrl.text.trim(), _fbSecCtrl.text.trim());
                      await Clipboard.setData(ClipboardData(text: code));
                      _toast('📋 Bookmarklet copied! Create a bookmark and paste this as the URL.');
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('📋 Copy Code'),
                  ),
                ],
              ),
            ],
          ),
        ),
        Wrap(spacing: 8, runSpacing: 6, children: [
          ChoiceChip(label: const Text('All Platforms'), selected: _earningsFilter == 'all', onSelected: (_) => setState(() => _earningsFilter = 'all')),
          ...visible.map((pl) => ChoiceChip(label: Text(pl.name), selected: _earningsFilter == pl.id, onSelected: (_) => setState(() => _earningsFilter = pl.id))),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _card(cardBg, borderCol, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('PAYABLE BALANCE', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w800)), Text('\$${totalAvail.toStringAsFixed(2)}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900))]))),
          const SizedBox(width: 12),
          Expanded(child: _card(cardBg, borderCol, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('THIS MONTH', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w800)), Text('\$${totalMonth.toStringAsFixed(2)}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900))]))),
          const SizedBox(width: 12),
          Expanded(child: _card(cardBg, borderCol, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('TOTAL REVENUE', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w800)), Text('\$${totalAll.toStringAsFixed(2)}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900))]))),
          const SizedBox(width: 12),
          Expanded(child: _card(cardBg, borderCol, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('DOWNLOADS', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w800)), Text('$totalDl', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900))]))),
        ]),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🌍 Split by Platform', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: Row(
                  children: filtered.map((pl) {
                    final t = siteTotal(pl.id);
                    return Expanded(
                      flex: siteTotalSum > 0 ? (t * 100).round().clamp(1, 100000) : 1,
                      child: Container(height: 13, color: pl.color),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 14),
              ...filtered.map((pl) {
                final t = siteTotal(pl.id);
                final pct = siteTotalSum > 0 ? (t / siteTotalSum * 100) : 0.0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(pl.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                          Text('\$${t.toStringAsFixed(2)} (${pct.toStringAsFixed(1)}%)', style: TextStyle(color: muted, fontWeight: FontWeight.w700)),
                        ],
                      ),
                      const SizedBox(height: 5),
                      LinearProgressIndicator(value: (pct / 100).clamp(0.0, 1.0), color: pl.color, backgroundColor: borderCol, minHeight: 8, borderRadius: BorderRadius.circular(4)),
                      const SizedBox(height: 3),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Available: \$${_siteAvail(pl.id).toStringAsFixed(2)}', style: TextStyle(color: muted, fontSize: 11.5)),
                          Text('${siteDownloads(pl.id).toInt()} sales/downloads', style: TextStyle(color: muted, fontSize: 11.5)),
                        ],
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🧩 Split by Content Type', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              if (ctFromQueue) ...[
                const SizedBox(height: 6),
                Text('from queue counts — run Earnings Sync for revenue split', style: TextStyle(color: muted, fontSize: 12, fontStyle: FontStyle.italic)),
              ],
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: Row(
                  children: ctRows.map((c) {
                    final metric = ctSum > 0 ? (c['amount'] as double) : (c['downloads'] as double);
                    return Expanded(
                      flex: (metric * 100).round().clamp(1, 100000),
                      child: Container(height: 13, color: ctColors[c['id']] ?? gold),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 14),
              ...ctRows.map((c) {
                final metric = ctSum > 0 ? (c['amount'] as double) : (c['downloads'] as double);
                final pct = (ctSum > 0 || ctDlSum > 0) ? (metric / ctDenom * 100) : 0.0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('${c['label']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                          Text('\$${(c['amount'] as double).toStringAsFixed(2)} (${(c['downloads'] as double).toInt()} sales)', style: TextStyle(color: muted, fontWeight: FontWeight.w700)),
                        ],
                      ),
                      const SizedBox(height: 5),
                      LinearProgressIndicator(value: (pct / 100).clamp(0.0, 1.0), color: ctColors[c['id']] ?? gold, backgroundColor: borderCol, minHeight: 8, borderRadius: BorderRadius.circular(4)),
                      const SizedBox(height: 3),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('${(c['downloads'] as double).toInt()} sales/downloads', style: TextStyle(color: muted, fontSize: 11.5)),
                          Text('${pct.toStringAsFixed(1)}% share', style: TextStyle(color: muted, fontSize: 11.5)),
                        ],
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        _card(cardBg, borderCol, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('📊 Daily Overview (Stacked)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 12),
          DailyStackedBarChart(daily: daily, muted: muted),
        ])),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('📅 Day-by-Day', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 12),
              if (daily.isEmpty)
                Text('No daily records yet.', style: TextStyle(color: muted))
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Date')),
                      DataColumn(label: Text('Adobe'), numeric: true),
                      DataColumn(label: Text('Shutter'), numeric: true),
                      DataColumn(label: Text('Pond5/Freepik'), numeric: true),
                      DataColumn(label: Text('Total'), numeric: true),
                    ],
                    rows: daily.reversed.map((r) {
                      final a = (_earningsFilter == 'all' || _earningsFilter == 'adobe') ? (double.tryParse('${r['adobe'] ?? 0}') ?? 0) : 0.0;
                      final s = (_earningsFilter == 'all' || _earningsFilter == 'shutterstock') ? (double.tryParse('${r['shutterstock'] ?? 0}') ?? 0) : 0.0;
                      final p = (_earningsFilter == 'all' || _earningsFilter == 'pond5') ? (double.tryParse('${r['pond5'] ?? 0}') ?? 0) : 0.0;
                      final f = (_earningsFilter == 'all' || _earningsFilter == 'freepik') ? (double.tryParse('${r['freepik'] ?? 0}') ?? 0) : 0.0;
                      return DataRow(cells: [
                        DataCell(Text('${r['label'] ?? r['date'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700))),
                        DataCell(Text('\$${a.toStringAsFixed(2)}')),
                        DataCell(Text('\$${s.toStringAsFixed(2)}')),
                        DataCell(Text('\$${(p + f).toStringAsFixed(2)}')),
                        DataCell(Text('\$${(a + s + p + f).toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w800))),
                      ]);
                    }).toList(),
                  ),
                ),
            ],
          ),
        ),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🏦 Payout Threshold Progress', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 12),
              ...filtered.map((pl) {
                final av = _siteAvail(pl.id);
                final frac = (av / pl.threshold).clamp(0.0, 1.0);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text(pl.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('\$${av.toStringAsFixed(2)} / \$${pl.threshold.toInt()} (${(frac * 100).toInt()}%)', style: TextStyle(color: muted, fontWeight: FontWeight.w700)),
                    ]),
                    const SizedBox(height: 5),
                    LinearProgressIndicator(value: frac, color: pl.color, backgroundColor: borderCol, minHeight: 8, borderRadius: BorderRadius.circular(4)),
                  ]),
                );
              }),
            ],
          ),
        ),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🧾 Payments History', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 8),
              if (pays.isEmpty)
                Text('No payout received yet.', style: TextStyle(color: muted))
              else
                ...pays.map((p) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text('${p['platform'] ?? '--'}', style: const TextStyle(fontWeight: FontWeight.w800)),
                                Text('· ${p['date'] ?? '--'}', style: TextStyle(color: muted, fontSize: 12)),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(color: gold.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
                                  child: Text('${p['status'] ?? ''}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                                ),
                              ],
                            ),
                          ),
                          Text('\$${(double.tryParse('${p['amount'] ?? 0}') ?? 0).toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w900)),
                        ],
                      ),
                    )),
            ],
          ),
        ),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('🗂️ Portfolio Status', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  Wrap(
                    spacing: 6,
                    children: [
                      Chip(label: Text('✅ Approved: $psApp', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                      Chip(label: Text('⏳ Pending: $psPen', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                      Chip(label: Text('❌ Rejected: $psRej', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  for (final f in ['all', 'pending', 'approved', 'rejected'])
                    ChoiceChip(
                      label: Text(f == 'all' ? 'All' : f[0].toUpperCase() + f.substring(1)),
                      selected: _psFilter == f,
                      onSelected: (_) => setState(() => _psFilter = f),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (psItems.isEmpty)
                Text('Run Earnings Sync to load live Approved / Pending / Rejected files', style: TextStyle(color: muted))
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('')),
                      DataColumn(label: Text('Platform')),
                      DataColumn(label: Text('Status')),
                      DataColumn(label: Text('Title / ID')),
                      DataColumn(label: Text('Type / Reason')),
                    ],
                    rows: psItems.take(30).map((it) {
                      final st = '${it['status'] ?? 'pending'}'.toLowerCase();
                      final stChip = st == 'approved'
                          ? '✅ Approved'
                          : (st == 'rejected' ? '❌ Rejected' : '⏳ Pending');
                      final thumb = '${it['thumbUrl'] ?? ''}'.trim();
                      return DataRow(cells: [
                        DataCell(thumb.isNotEmpty
                            ? ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(thumb, width: 46, height: 46, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.description_outlined)))
                            : Container(width: 46, height: 46, alignment: Alignment.center, decoration: BoxDecoration(color: borderCol, borderRadius: BorderRadius.circular(8)), child: const Text('📄', style: TextStyle(fontSize: 18)))),
                        DataCell(Text('${it['platform'] ?? '--'}', style: const TextStyle(fontWeight: FontWeight.w800))),
                        DataCell(Text(stChip)),
                        DataCell(Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('${it['title'] ?? '--'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                            if ('${it['id'] ?? ''}'.isNotEmpty) Text('ID: ${it['id']}', style: TextStyle(color: muted, fontSize: 11)),
                          ],
                        )),
                        DataCell(Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('${it['mediaType'] ?? 'ASSET'}'),
                            if ('${it['reason'] ?? ''}'.isNotEmpty)
                              Text('${it['reason']}', style: const TextStyle(color: Color(0xFFDC2626), fontSize: 11.5)),
                          ],
                        )),
                      ]);
                    }).toList(),
                  ),
                ),
            ],
          ),
        ),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🏆 Recent Sales & Best Sellers', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (topCt != null && ((topCt['amount'] as double) > 0 || (topCt['downloads'] as double) > 0))
                    Chip(label: Text('⭐ Best Category: ${topCt['label']} (\$${(topCt['amount'] as double).toStringAsFixed(2)})', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
                  ...topNiches.take(6).map((e) => Chip(
                        label: Text('🔥 ${e.key[0].toUpperCase()}${e.key.substring(1)} · ${e.value}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                      )),
                  if (topNiches.isEmpty && topCt == null)
                    Text('Sync live earnings to detect your highest-converting niches & keywords.', style: TextStyle(color: muted, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 8),
              if (sales.isEmpty) Text('No sales synced yet.', style: TextStyle(color: muted)),
              ...sales.take(25).map((m) {
                final thumb = '${m['thumbUrl'] ?? ''}'.trim();
                final mt = '${m['mediaType'] ?? ''}'.toUpperCase();
                final icon = mt.contains('VIDEO')
                    ? '🎬'
                    : (mt.contains('AUDIO') ? '🎵' : (mt.contains('VECTOR') ? '✒️' : '🖼️'));
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: thumb.isNotEmpty
                      ? ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network(thumb, width: 52, height: 52, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: 52, height: 52, alignment: Alignment.center, child: Text(icon, style: const TextStyle(fontSize: 20)))))
                      : Container(width: 52, height: 52, alignment: Alignment.center, decoration: BoxDecoration(color: borderCol, borderRadius: BorderRadius.circular(10)), child: Text(icon, style: const TextStyle(fontSize: 20))),
                  title: Text('${m['title'] ?? 'Asset'}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${m['platform'] ?? ''} · ${m['date'] ?? ''} · ${mt.isEmpty ? 'ASSET' : mt}${(m['itemId'] != null && '${m['itemId']}'.isNotEmpty) ? ' · ID: ${m['itemId']}' : ''}', style: TextStyle(color: muted, fontSize: 12)),
                  trailing: Text('+\$${(double.tryParse('${m['amount'] ?? 0}') ?? 0).toStringAsFixed(2)}', style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.w900)),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMatrix(Color cardBg, Color borderCol, Color gold, Color muted) => _card(
        cardBg,
        borderCol,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('🧩 Platform Compatibility Matrix', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: gold.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
                  child: Text('UI + Backend Guard', style: TextStyle(color: gold, fontSize: 11, fontWeight: FontWeight.w900)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: [
                  const DataColumn(label: Text('Content Type')),
                  ...kPlatforms.map((pl) => DataColumn(label: Text(pl.name))),
                ],
                rows: [
                  ...kContentTypes.map((ct) => DataRow(cells: [
                        DataCell(Text(ct.label, style: const TextStyle(fontWeight: FontWeight.w800))),
                        ...kPlatforms.map((pl) {
                          final sup = ct.supported.contains(pl.id);
                          final paused = _isFormatPaused(pl.id, ct.id);
                          final locked = _lockedSites.contains(pl.id);
                          final lbl = !sup ? '—' : (locked ? '🔒 Locked' : (paused ? '⏸ Paused' : (pl.harPending ? 'HAR' : '✅ Ready')));
                          return DataCell(Text(lbl));
                        }),
                      ])),
                  DataRow(cells: [
                    const DataCell(Text('🤖 AI Generated Flag (ON)', style: TextStyle(fontWeight: FontWeight.w800))),
                    ...kPlatforms.map((pl) {
                      const aiSupported = {'adobe', 'freepik', 'vecteezy'};
                      return DataCell(Text(aiSupported.contains(pl.id) ? '✅ Supported' : '—'));
                    }),
                  ]),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text('Paused/Locked cells follow Control → Locks & Format Toggles.', style: TextStyle(color: muted, fontSize: 12, fontStyle: FontStyle.italic)),
          ],
        ),
      );

  Widget _buildVpn(Color cardBg, Color borderCol, Color gold, Color muted) {
    final det = vpnInspectConfig(_vpnCfgCtrl.text);
    final rec = _vpnLastTest;
    const steps = ['Dispatch', 'Connect', 'Verify IP', 'Ready'];
    int activeStep = -1, failedStep = -1;
    if (rec != null) {
      final st = '${rec['status'] ?? ''}'.toLowerCase();
      final stage = '${rec['stage'] ?? ''}'.toLowerCase();
      if (st == 'ok' || rec['connected'] == true) {
        activeStep = 4;
      } else if (st == 'running') {
        activeStep = stage == 'connecting' ? 1 : 0;
      } else if (st == 'fail' || st == 'failed' || st == 'blocked_no_vpn') {
        failedStep = stage == 'load' ? 0 : (stage == 'connect' ? 1 : 2);
      }
    }

    String fmtIp(dynamic o) {
      if (o == null) return '--';
      if (o is String) return o.isEmpty ? '--' : o;
      if (o is Map) {
        final loc = ['${o['city'] ?? ''}', '${o['region'] ?? ''}', '${o['country'] ?? ''}'].where((e) => e.isNotEmpty).join(', ');
        var s = '${o['ip'] ?? '--'}';
        if (loc.isNotEmpty) s += ' ($loc)';
        if ('${o['org'] ?? ''}'.isNotEmpty) s += ' · ${o['org']}';
        return s;
      }
      return '$o';
    }

    String fmtWhen(dynamic at) {
      final ms = int.tryParse('$at') ?? 0;
      if (ms <= 0) return '';
      final d = DateTime.fromMillisecondsSinceEpoch(ms);
      return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    }

    final isOk = rec != null && ('${rec['status'] ?? ''}'.toLowerCase() == 'ok' || rec['connected'] == true);
    final isBusy = rec != null && '${rec['status'] ?? ''}'.toLowerCase() == 'running';
    final ipAfterObj = rec == null ? null : (rec['ipAfter'] ?? (rec['ip'] != null ? {'ip': rec['ip'], 'city': rec['city'], 'country': rec['country']} : null));
    final durMs = rec == null ? 0 : (int.tryParse('${rec['durationMs'] ?? 0}') ?? 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('🔐 VPN Mode', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: gold.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
                    child: Text(_vpnMode.toUpperCase(), style: TextStyle(color: gold, fontSize: 11, fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ...['direct', 'openvpn', 'wireguard', 'proxy'].map((m) => ChoiceChip(
                        label: Text(m.toUpperCase()),
                        selected: _vpnMode == m,
                        onSelected: (_) => setState(() => _vpnMode = m),
                      )),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Checkbox(value: _vpnKeepProxy, onChanged: (v) => setState(() => _vpnKeepProxy = v ?? false)),
                    const Text('Keep proxy after VPN'),
                  ]),
                  FilledButton(onPressed: _saveVpnMode, child: const Text('Save Mode')),
                ],
              ),
            ],
          ),
        ),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('📁 VPN Profiles', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  OutlinedButton.icon(onPressed: _vpnResetEditor, icon: const Icon(Icons.add_rounded, size: 16), label: const Text('New profile')),
                ],
              ),
              const SizedBox(height: 12),
              if (_vpnProfiles.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: borderCol, style: BorderStyle.solid)),
                  child: Text('No VPN profiles saved yet. Paste a .conf or .ovpn below to add one.', style: TextStyle(color: muted), textAlign: TextAlign.center),
                )
              else
                ..._vpnProfiles.map((prof) {
                  final active = _vpnActiveId == prof['id'] && _vpnMode != 'direct';
                  final info = vpnInspectConfig('${prof['config'] ?? ''}');
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: active ? const Color(0xFF10B981).withValues(alpha: 0.08) : null,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: active ? const Color(0xFF10B981) : borderCol),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (active) const Text('● ', style: TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.w900)),
                            Expanded(child: Text('${prof['name'] ?? prof['id']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5))),
                            if (active)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(color: const Color(0xFF10B981), borderRadius: BorderRadius.circular(99)),
                                child: const Text('Active', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
                              )
                            else if (_vpnActiveId == prof['id'])
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), border: Border.all(color: borderCol)),
                                child: Text('Selected (Mode Off)', style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w800)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            Chip(label: Text('${prof['type'] ?? 'openvpn'}'.toUpperCase(), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800))),
                            if (info['endpoint'] != null) Chip(label: Text('${info['endpoint']}', style: const TextStyle(fontSize: 10.5))),
                            if ((info['keyOk'] as int) > 0) Chip(label: Text('${info['keyOk']} key(s) OK', style: const TextStyle(fontSize: 10.5))),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (!active) OutlinedButton(onPressed: () => _vpnUseProfile('${prof['id']}'), child: const Text('Use')),
                            OutlinedButton(onPressed: () => _testVpnProfile('${prof['id']}'), child: const Text('Test')),
                            OutlinedButton(onPressed: () => _vpnEditProfile(prof), child: const Text('Edit')),
                            OutlinedButton(onPressed: () => _vpnDeleteProfile('${prof['id']}'), child: const Text('Delete', style: TextStyle(color: Color(0xFFEF4444)))),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_vpnEditId == null ? '📥 New profile' : '✏️ Edit profile · ${_vpnProfNameCtrl.text}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 12),
              TextField(controller: _vpnProfNameCtrl, decoration: const InputDecoration(labelText: 'Profile name', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              Row(children: [
                const Text('Protocol: ', style: TextStyle(fontWeight: FontWeight.w700)),
                DropdownButton<String>(
                  value: _vpnProfType,
                  items: const [
                    DropdownMenuItem(value: 'wireguard', child: Text('WireGuard')),
                    DropdownMenuItem(value: 'openvpn', child: Text('OpenVPN')),
                  ],
                  onChanged: (v) => setState(() => _vpnProfType = v ?? 'wireguard'),
                ),
                const SizedBox(width: 12),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Checkbox(value: _vpnSetActive, onChanged: (v) => setState(() => _vpnSetActive = v ?? true)),
                  const Text('Set as active'),
                ]),
              ]),
              const SizedBox(height: 10),
              TextField(
                controller: _vpnCfgCtrl,
                maxLines: 6,
                onChanged: (_) {
                  final t = vpnInspectConfig(_vpnCfgCtrl.text)['type'];
                  setState(() {
                    if (t == 'wireguard' || t == 'openvpn') _vpnProfType = t as String;
                  });
                },
                decoration: const InputDecoration(labelText: 'Paste .ovpn / WireGuard .conf', border: OutlineInputBorder()),
              ),
              if (det['empty'] != true) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Chip(
                      label: Text(
                        det['type'] == 'wireguard' ? 'WireGuard' : (det['type'] == 'openvpn' ? 'OpenVPN' : 'Unrecognized config'),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (det['endpoint'] != null) Chip(label: Text('${det['endpoint']}', style: const TextStyle(fontSize: 11))),
                    if ((det['keyOk'] as int) > 0) Chip(label: Text('${det['keyOk']} key(s) OK', style: const TextStyle(fontSize: 11))),
                    for (final bad in (det['keyBad'] as List)) Chip(label: Text('$bad INVALID', style: const TextStyle(fontSize: 11, color: Color(0xFFEF4444)))),
                  ],
                ),
                ...((det['notes'] as List).map((n) => Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('⚠ $n', style: TextStyle(fontSize: 12, color: '$n'.contains('invalid') ? const Color(0xFFEF4444) : const Color(0xFFD97706), fontWeight: FontWeight.w600)),
                    ))),
                if (det['endpoint'] == null)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text('⚠ No endpoint found in this config — the tunnel cannot connect without one.', style: TextStyle(fontSize: 12, color: Color(0xFFD97706), fontWeight: FontWeight.w600)),
                  ),
              ],
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: TextField(controller: _vpnProfUserCtrl, decoration: const InputDecoration(labelText: 'Username (OpenVPN auth, optional)', border: OutlineInputBorder()))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: _vpnProfPassCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Password (optional)', border: OutlineInputBorder()))),
              ]),
              const SizedBox(height: 10),
              TextField(controller: _vpnProfExtraCtrl, decoration: const InputDecoration(labelText: 'Extra notes (optional)', border: OutlineInputBorder())),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton(onPressed: () => _saveVpnProfile(), child: const Text('Save profile')),
                  OutlinedButton(onPressed: () => _saveVpnProfile(runTestAfter: true), child: const Text('Save & Test')),
                ],
              ),
            ],
          ),
        ),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('📡 Live Test & Tunnel Status', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  OutlinedButton.icon(onPressed: () => _testVpnProfile(_vpnActiveId), icon: const Icon(Icons.play_arrow_rounded, size: 16), label: const Text('Test active')),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: borderCol)),
                child: Row(
                  children: [
                    for (int i = 0; i < steps.length; i++) ...[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: failedStep == i
                                  ? const Color(0xFFEF4444)
                                  : (activeStep > i || failedStep > i)
                                      ? const Color(0xFF10B981)
                                      : (activeStep == i ? gold : borderCol),
                            ),
                            child: Text(
                              failedStep == i ? '✕' : (activeStep > i || failedStep > i ? '✓' : (activeStep == i ? '…' : '${i + 1}')),
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: (failedStep == i || activeStep > i || failedStep > i || activeStep == i) ? Colors.white : null),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            steps[i],
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: failedStep == i
                                  ? const Color(0xFFEF4444)
                                  : (activeStep > i || failedStep > i)
                                      ? const Color(0xFF10B981)
                                      : (activeStep == i ? gold : muted),
                            ),
                          ),
                        ],
                      ),
                      if (i < steps.length - 1) Expanded(child: Container(height: 2, margin: const EdgeInsets.symmetric(horizontal: 6), color: borderCol)),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (rec == null)
                Text('No VPN test or run recorded yet. Save a profile and click Test active.', style: TextStyle(color: muted, fontSize: 13))
              else
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isOk
                        ? const Color(0xFF10B981).withValues(alpha: 0.08)
                        : (isBusy ? const Color(0xFFF59E0B).withValues(alpha: 0.10) : const Color(0xFFEF4444).withValues(alpha: 0.08)),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isOk ? const Color(0xFF10B981) : (isBusy ? const Color(0xFFF59E0B) : const Color(0xFFEF4444)),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: isOk ? const Color(0xFF10B981) : (isBusy ? const Color(0xFFF59E0B) : const Color(0xFFEF4444)),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(isOk ? 'CONNECTED' : (isBusy ? 'RUNNING...' : 'FAILED'), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text('${rec['profileName'] ?? rec['profileId'] ?? rec['mode'] ?? 'VPN'}', style: const TextStyle(fontWeight: FontWeight.w800))),
                          Text(fmtWhen(rec['at']), style: TextStyle(color: muted, fontSize: 11.5)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('${rec['message'] ?? rec['error'] ?? (isOk ? 'Tunnel verified.' : 'Check log below.')}', style: TextStyle(color: muted, fontSize: 12.5)),
                      const SizedBox(height: 10),
                      _vpnKvRow('IP Before', fmtIp(rec['ipBefore']), muted),
                      _vpnKvRow('IP After', fmtIp(ipAfterObj), muted),
                      if (durMs > 0) _vpnKvRow('Duration', '${(durMs / 1000).round()}s', muted),
                      if ('${rec['runUrl'] ?? ''}'.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            children: [
                              SizedBox(width: 88, child: Text('Actions Log', style: TextStyle(color: muted, fontWeight: FontWeight.w700, fontSize: 11.5))),
                              TextButton(
                                onPressed: () => launchUrl(Uri.parse('${rec['runUrl']}')),
                                child: const Text('Open GitHub Run ↗'),
                              ),
                            ],
                          ),
                        ),
                      if ('${rec['logTail'] ?? ''}'.isNotEmpty)
                        ExpansionTile(
                          title: const Text('Show runner log tail', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                          children: [
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(color: const Color(0xFF14110A), borderRadius: BorderRadius.circular(12)),
                              child: Text('${rec['logTail']}', style: const TextStyle(color: Color(0xFFEDE4CC), fontSize: 11, fontFamily: 'monospace')),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🌐 Proxy', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: ['http', 'https', 'socks5'].map((p) => ChoiceChip(
                      label: Text(p.toUpperCase()),
                      selected: _vpnProxyProto == p,
                      onSelected: (_) => setState(() => _vpnProxyProto = p),
                    )).toList(),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(flex: 3, child: TextField(controller: _vpnProxyHostCtrl, decoration: const InputDecoration(labelText: 'Host', border: OutlineInputBorder()))),
                const SizedBox(width: 8),
                Expanded(flex: 1, child: TextField(controller: _vpnProxyPortCtrl, decoration: const InputDecoration(labelText: 'Port', border: OutlineInputBorder()))),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: TextField(controller: _proxyUsrCtrl, decoration: const InputDecoration(labelText: 'Username', border: OutlineInputBorder()))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: _proxyPwdCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()))),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _vpnProxyQuickCtrl,
                    decoration: const InputDecoration(labelText: 'Quick Paste: host:port:user:pass or user:pass@host:port', border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(onPressed: _vpnParseQuickProxy, child: const Text('Parse')),
              ]),
              const SizedBox(height: 8),
              Text('Server: ${_vpnProxyPayload()['server']}', style: TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton(onPressed: () => _saveVpnProxy(), child: const Text('Save Proxy Only')),
                  OutlinedButton(onPressed: () => _saveVpnProxy(activateMode: true), child: const Text('Save & Use Proxy Mode')),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _vpnKvRow(String label, String value, Color muted) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 88, child: Text(label, style: TextStyle(color: muted, fontWeight: FontWeight.w700, fontSize: 11.5))),
            Expanded(child: Text(value, style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace'))),
          ],
        ),
      );

  Widget _buildControl(Color cardBg, Color borderCol, Color gold, Color muted) {
    final ssVecOn = _formatRules['shutterstock_VECTOR'] != false;
    final fpVidOn = _formatRules['freepik_VIDEO'] != false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🔒 Platform Account Locks', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: kPlatforms.map((pl) {
                  final locked = _lockedSites.contains(pl.id);
                  return FilterChip(
                    label: Text('${pl.name} ${locked ? "🔒 Locked" : "🔓 Active"}'),
                    selected: !locked,
                    onSelected: (_) async {
                      setState(() => locked ? _lockedSites.remove(pl.id) : _lockedSites.add(pl.id));
                      final obj = {for (final s in _lockedSites) s: true};
                      await http.put(_fbUri('dashboardSettings/lockedSites'), headers: {'Content-Type': 'application/json'}, body: jsonEncode(obj));
                      _selectedTargets = _allowedTargets(_contentType, _isAi);
                      _toast(locked ? '🔓 Unlocked ${pl.name}' : '🔒 Locked ${pl.name}');
                    },
                  );
                }).toList(),
              ),
              const Divider(height: 24),
              const Text('🎛️ Marketplace Format Toggles', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
              const SizedBox(height: 8),
              Wrap(spacing: 10, children: [
                FilterChip(
                  label: Text('Shutterstock · Vector ${ssVecOn ? "✅ ON" : "⏸ OFF"}'),
                  selected: ssVecOn,
                  onSelected: (_) async {
                    setState(() => _formatRules['shutterstock_VECTOR'] = !ssVecOn);
                    await http.put(_fbUri('dashboardSettings/platformFormatRules'), headers: {'Content-Type': 'application/json'}, body: jsonEncode(_formatRules));
                    _selectedTargets = _allowedTargets(_contentType, _isAi);
                  },
                ),
                FilterChip(
                  label: Text('Freepik · Video & Motion ${fpVidOn ? "✅ ON" : "⏸ OFF"}'),
                  selected: fpVidOn,
                  onSelected: (_) async {
                    setState(() { _formatRules['freepik_VIDEO'] = !fpVidOn; _formatRules['freepik_MOTION'] = !fpVidOn; });
                    await http.put(_fbUri('dashboardSettings/platformFormatRules'), headers: {'Content-Type': 'application/json'}, body: jsonEncode(_formatRules));
                    _selectedTargets = _allowedTargets(_contentType, _isAi);
                  },
                ),
              ]),
            ],
          ),
        ),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🔐 Import Own Session Cookies (Cookie-Editor JSON)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 4),
              Text('Log in on Chrome -> open Cookie-Editor -> Export JSON -> paste below. Bot saves encrypted session in Firebase & skips login.', style: TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: kPlatforms.map((pl) {
                  final rec = _sessionCache[pl.id];
                  String st = 'No session';
                  if (rec is Map) {
                    if ((rec['blob'] ?? '').toString().isNotEmpty) st = '🔐 Encrypted';
                    else if (rec['importedCookies'] is List && (rec['importedCookies'] as List).isNotEmpty) st = '📥 ${(rec['importedCookies'] as List).length} cookies';
                  }
                  return ChoiceChip(label: Text('${pl.name}: $st'), selected: _sessSite == pl.id, onSelected: (_) => setState(() => _sessSite = pl.id));
                }).toList(),
              ),
              const SizedBox(height: 10),
              TextField(controller: _sessJsonCtrl, maxLines: 4, decoration: InputDecoration(labelText: 'Paste Cookie-Editor JSON for ${_sessSite.toUpperCase()}', border: const OutlineInputBorder())),
              const SizedBox(height: 10),
              Row(children: [
                FilledButton(
                  onPressed: () async {
                    final raw = _sessJsonCtrl.text.trim();
                    if (raw.isEmpty) { _toast('Paste Cookie-Editor JSON first!'); return; }
                    try {
                      dynamic dec = jsonDecode(raw);
                      if (dec is Map && dec['cookies'] is List) dec = dec['cookies'];
                      if (dec is! List || dec.isEmpty) throw Exception('Expected JSON array');
                      final cleaned = dec.whereType<Map>().where((c) => c['name'] != null && c['domain'] != null).map((c) => {
                        'name': '${c['name']}', 'value': '${c['value'] ?? ''}', 'domain': '${c['domain']}',
                        'path': '${c['path'] ?? '/'}', 'secure': c['secure'] == true, 'httpOnly': c['httpOnly'] == true, 'sameSite': '${c['sameSite'] ?? ''}',
                      }).toList();
                      if (cleaned.isEmpty) throw Exception('No valid cookies');
                      await http.put(_fbUri('sessionCache/$_sessSite'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'importedCookies': cleaned, 'source': 'cookie_editor_panel', 'updatedAt': DateTime.now().toUtc().toIso8601String()}));
                      _sessJsonCtrl.clear();
                      _toast('✅ Imported ${cleaned.length} cookies for ${_sessSite.toUpperCase()}!');
                      await _refreshAll();
                    } catch (e) { _toast('Invalid Cookie-Editor JSON: $e'); }
                  },
                  child: const Text('💾 Save & Import Session', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 10),
                if (_sessionCache[_sessSite] != null)
                  OutlinedButton(
                    onPressed: () async {
                      await http.delete(_fbUri('sessionCache/$_sessSite'));
                      _toast('🗑️ Cleared ${_sessSite.toUpperCase()} session');
                      await _refreshAll();
                    },
                    child: const Text('Clear Session', style: TextStyle(color: Color(0xFFEF4444))),
                  ),
              ]),
            ],
          ),
        ),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🔑 Push Repository Secrets to GitHub (SealedBox)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 10),
              Row(children: [
                DropdownButton<String>(
                  value: _selectedSecretKey,
                  items: kSecretKeys.map((k) => DropdownMenuItem(value: k, child: Text(k))).toList(),
                  onChanged: (v) => setState(() => _selectedSecretKey = v ?? kSecretKeys.first),
                ),
                const SizedBox(width: 12),
                Expanded(child: TextField(controller: _secretValCtrl, obscureText: true, decoration: InputDecoration(labelText: 'Value for $_selectedSecretKey', border: const OutlineInputBorder()))),
                const SizedBox(width: 10),
                FilledButton(onPressed: _pushingSecret ? null : _pushSecret, child: Text(_pushingSecret ? 'Pushing...' : 'Encrypt & Push')),
                const SizedBox(width: 8),
                OutlinedButton(onPressed: _loadGhSecrets, child: const Text('Load Saved')),
              ]),
              if (_savedSecrets.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _savedSecrets.map((nm) => Chip(
                    label: Text(nm, style: const TextStyle(fontSize: 11)),
                    onDeleted: () async {
                      await http.delete(
                        Uri.parse('https://api.github.com/repos/${_ghRepoCtrl.text.trim()}/actions/secrets/${Uri.encodeComponent(nm)}'),
                        headers: {'Authorization': 'Bearer ${_ghTokenCtrl.text.trim()}', 'Accept': 'application/vnd.github+json'},
                      );
                      await _loadGhSecrets();
                      if (mounted) setState(() {});
                    },
                  )).toList(),
                ),
              ],
            ],
          ),
        ),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('⚡ GitHub Workflow & API Settings', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: TextField(controller: _ghRepoCtrl, decoration: const InputDecoration(labelText: 'GitHub Repo (owner/repo)', border: OutlineInputBorder()))),
                const SizedBox(width: 10),
                SizedBox(width: 120, child: TextField(controller: _ghBranchCtrl, decoration: const InputDecoration(labelText: 'Branch', border: OutlineInputBorder()))),
                const SizedBox(width: 10),
                SizedBox(width: 110, child: TextField(controller: _maxFilesCtrl, decoration: const InputDecoration(labelText: 'Max Files', border: OutlineInputBorder()))),
              ]),
              const SizedBox(height: 10),
              TextField(controller: _ghTokenCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'GitHub PAT Token (repo + workflow)', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: TextField(controller: _fbUrlCtrl, decoration: const InputDecoration(labelText: 'Firebase RTDB URL', border: OutlineInputBorder()))),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: _r2UrlCtrl, decoration: const InputDecoration(labelText: 'Cloudflare R2 Worker URL', border: OutlineInputBorder()))),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: TextField(controller: _r2TokCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'R2 Auth Token', border: OutlineInputBorder()))),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: _gemKeyCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Gemini API Key', border: OutlineInputBorder()))),
              ]),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton(onPressed: _saveLocalPrefs, child: const Text('Save All Settings', style: TextStyle(fontWeight: FontWeight.w800))),
                  DropdownButton<String>(
                    value: _siteFilter,
                    items: const [
                      DropdownMenuItem(value: 'all', child: Text('🌐 All Platforms')),
                      DropdownMenuItem(value: 'adobe', child: Text('Adobe Stock')),
                      DropdownMenuItem(value: 'shutterstock', child: Text('Shutterstock')),
                      DropdownMenuItem(value: 'pond5', child: Text('Pond5')),
                      DropdownMenuItem(value: 'freepik', child: Text('Freepik')),
                      DropdownMenuItem(value: 'vecteezy', child: Text('Vecteezy')),
                      DropdownMenuItem(value: 'istock', child: Text('iStock')),
                    ],
                    onChanged: (v) => setState(() => _siteFilter = v ?? 'all'),
                  ),
                  FilledButton.icon(onPressed: () => _triggerWorkflow('stock-automation.yml', {'max_files': _maxFilesCtrl.text.trim(), 'force_run': 'true', 'site_filter': _siteFilter}), icon: const Icon(Icons.rocket_launch_rounded, size: 16), label: const Text('Run Upload Now')),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF10B981), foregroundColor: Colors.white),
                    onPressed: () => _triggerWorkflow('stock-earnings.yml', {'site_filter': _siteFilter}),
                    icon: const Icon(Icons.sync_rounded, size: 16),
                    label: const Text('Sync Earnings Now'),
                  ),
                ],
              ),
              if (_ghRuns.isNotEmpty) ...[
                const Divider(height: 24),
                const Text('📋 Recent GitHub Runs', style: TextStyle(fontWeight: FontWeight.w800)),
                ..._ghRuns.take(6).map((r) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${r['name'] ?? 'Workflow'} (${r['status']} / ${r['conclusion'] ?? 'running'})'),
                  trailing: (r['status'] == 'in_progress' || r['status'] == 'queued')
                      ? TextButton(
                          onPressed: () async {
                            await http.post(Uri.parse('https://api.github.com/repos/${_ghRepoCtrl.text.trim()}/actions/runs/${r['id']}/cancel'), headers: {'Authorization': 'Bearer ${_ghTokenCtrl.text.trim()}', 'Accept': 'application/vnd.github+json'});
                            await _fetchGhRuns();
                            if (mounted) setState(() {});
                          },
                          child: const Text('Cancel', style: TextStyle(color: Color(0xFFEF4444))),
                        )
                      : null,
                  onTap: () {
                    final u = '${r['html_url'] ?? ''}';
                    if (u.isNotEmpty) launchUrl(Uri.parse(u));
                  },
                )),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

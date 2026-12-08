import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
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
  bool _dark = false;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final sp = await SharedPreferences.getInstance();
    if (mounted) setState(() => _dark = sp.getBool('darkMode') ?? false);
  }

  Future<void> _toggleTheme() async {
    final next = !_dark;
    setState(() => _dark = next);
    final sp = await SharedPreferences.getInstance();
    await sp.setBool('darkMode', next);
  }

  @override
  Widget build(BuildContext context) {
    final bg = _dark ? const Color(0xFF070709) : const Color(0xFFFFFDF5);
    final surface = _dark ? const Color(0xFF111115) : Colors.white;
    final inputBg = _dark ? const Color(0xFF16161C) : const Color(0xFFFFFBF0);
    final border = _dark ? const Color(0xFF26262F) : const Color(0xFFF0E4C4);
    final gold = _dark ? const Color(0xFFFFC928) : const Color(0xFFF5B800);
    final ink = _dark ? const Color(0xFFF5F5F7) : const Color(0xFF18150E);
    final muted = _dark ? const Color(0xFF9A9AA8) : const Color(0xFF6B6352);
    final scheme = _dark
        ? ColorScheme.dark(
            primary: const Color(0xFFFFC928),
            onPrimary: Colors.black,
            secondary: const Color(0xFFFFC928),
            onSecondary: Colors.black,
            secondaryContainer: const Color(0x38FFC928),
            onSecondaryContainer: const Color(0xFFF5F5F7),
            surface: const Color(0xFF121216),
            onSurface: ink,
          )
        : ColorScheme.light(
            primary: const Color(0xFFE5A400),
            onPrimary: Colors.black,
            secondary: const Color(0xFFE5A400),
            onSecondary: Colors.black,
            secondaryContainer: const Color(0x3DF5B800),
            onSecondaryContainer: ink,
            surface: Colors.white,
            onSurface: ink,
          );
    final rad = BorderRadius.circular(12);
    final pillRad = BorderRadius.circular(999);

    return MaterialApp(
      title: 'Automation Hub',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: _dark ? Brightness.dark : Brightness.light,
        colorScheme: scheme,
        scaffoldBackgroundColor: bg,
        cardColor: surface,
        dividerColor: border,
        iconTheme: IconThemeData(color: ink),
        listTileTheme: ListTileThemeData(textColor: ink, iconColor: muted),
        textTheme: ThemeData(brightness: _dark ? Brightness.dark : Brightness.light).textTheme.apply(bodyColor: ink, displayColor: ink),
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
  bool _sidebarCollapsed = false;
  int _schedDayOffset = 0;
  bool _showMultiKeys = false;
  bool _batchPerFileAi = true;
  bool _vpnKeepProxy = false;
  final _vpnProfNameCtrl = TextEditingController();
  Map<String, dynamic> _vpnProfiles = {};
  bool _keepProxyInVpn = false;
  String _proxyProto = 'http';
  final _vpnProfileNameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final Map<String, TextEditingController> _secretCtrls = {for (final k in kSecretKeys) k: TextEditingController()};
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
  String _portfolioFilter = 'all';
  String _queueStatusFilter = 'all';
  final _queueSearchCtrl = TextEditingController();
  int _schedRangeDays = 6;

  List<Map<String, dynamic>> _queue = [];
  Map<String, dynamic> _earningsRaw = {};
  Set<String> _lockedSites = {};
  Map<String, bool> _formatRules = {'shutterstock_VECTOR': false, 'freepik_VIDEO': false, 'freepik_MOTION': false};
  bool _scheduleEnabled = true;
  String _scheduleMode = 'exact';
  final _schedWinStartCtrl = TextEditingController(text: '09:00');
  final _schedWinEndCtrl = TextEditingController(text: '14:00');
  final _schedTimeCtrl = TextEditingController(text: '10:00');
  final _dailyLimitCtrl = TextEditingController(text: '5');
  String _vpnMode = 'direct';
  final _vpnCfgCtrl = TextEditingController();
  final _ovpnUsrCtrl = TextEditingController();
  final _ovpnPwdCtrl = TextEditingController();
  Map<String, dynamic>? _vpnLastTest;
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
  bool _isEditorial = false;
  bool _includesAudio = false;
  bool _seamlessLoop = false;
  bool _autoConvertVector = true;
  final _quickProxyCtrl = TextEditingController();
  Set<String> _selectedTargets = {'adobe', 'pond5', 'freepik'};
  final _titleCtrl = TextEditingController();
  final _kwCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _showWelcome = false);
    });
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
        _scheduleMode = (d['scheduleMode'] ?? 'exact').toString().toLowerCase() == 'random' ? 'random' : 'exact';
        _schedWinStartCtrl.text = (d['scheduleWindowStart'] ?? '09:00').toString();
        _schedWinEndCtrl.text = (d['scheduleWindowEnd'] ?? '14:00').toString();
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
          _vpnProfiles = vpn['profiles'] is Map ? Map<String, dynamic>.from(vpn['profiles'] as Map) : {};
          _vpnCfgCtrl.text = (vpn['config'] ?? '').toString();
          _proxySrvCtrl.text = (vpn['proxyServer'] ?? '').toString();
          _proxyUsrCtrl.text = (vpn['proxyUser'] ?? '').toString();
          _proxyPwdCtrl.text = (vpn['proxyPass'] ?? '').toString();
          _ovpnUsrCtrl.text = (vpn['ovpnUser'] ?? '').toString();
          _ovpnPwdCtrl.text = (vpn['ovpnPass'] ?? '').toString();
          _vpnLastTest = vpn['lastTest'] is Map ? Map<String, dynamic>.from(vpn['lastTest'] as Map) : null;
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

  Future<void> _triggerWorkflow(String wfFile, Map<String, String> inputs) async {
    var repo = _ghRepoCtrl.text.trim().replaceAll(RegExp(r'\.git$'), '');
    if (repo.contains('api.github.com/repos/')) repo = repo.split('api.github.com/repos/').last;
    else if (repo.contains('github.com/')) repo = repo.split('github.com/').last;
    final parts = repo.split('/').where((s) => s.isNotEmpty).toList();
    if (parts.length >= 2) repo = '${parts[0]}/${parts[1]}';
    final tok = _ghTokenCtrl.text.trim();
    if (repo.isEmpty || tok.isEmpty) {
      _toast('Configure GitHub Repo & PAT in GitHub Control first!');
      return;
    }
    final candidates = wfFile == 'stock-automation.yml'
        ? ['stock-automation.yml', 'main.yml']
        : (wfFile == 'stock-earnings.yml' ? ['stock-earnings.yml', 'earnings.yml', 'main.yml'] : [wfFile]);
    for (final wf in candidates) {
      final res = await http.post(
        Uri.parse('https://api.github.com/repos/$repo/actions/workflows/$wf/dispatches'),
        headers: {'Authorization': 'Bearer $tok', 'Accept': 'application/vnd.github+json', 'Content-Type': 'application/json'},
        body: jsonEncode({'ref': _ghBranchCtrl.text.trim().isEmpty ? 'main' : _ghBranchCtrl.text.trim(), 'inputs': inputs}),
      );
      if (res.statusCode == 204 || res.statusCode == 200) {
        _toast('🚀 Triggered $wf!');
        await _fetchGhRuns();
        if (mounted) setState(() {});
        return;
      }
      if (res.statusCode != 404) {
        _toast('GitHub HTTP ${res.statusCode}: ${res.body}');
        return;
      }
    }
    _toast('GitHub HTTP 404: Workflow not found in $repo');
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
            'isEditorial': _isEditorial,
            'includesAudio': _includesAudio,
            'seamlessLoop': _seamlessLoop,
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
            'isEditorial': _isEditorial,
            'includesAudio': _includesAudio,
            'seamlessLoop': _seamlessLoop,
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
    _titleCtrl.clear();
    _kwCtrl.clear();
    setState(() => _uploading = false);
    _toast('✅ Uploaded & queued $done file(s)!');
    await _refreshAll();
  }

  String _dhakaIso(DateTime dt) => '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  Future<void> _setPinDate(Map<String, dynamic> q, bool pin, String isoDate) async {
    await http.patch(
      _fbUri('${q['_node']}/${q['_id']}'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'pinned': pin,
        'scheduledDate': pin ? isoDate : '',
        'pinnedAt': pin ? DateTime.now().millisecondsSinceEpoch : null,
      }),
    );
    _toast(pin ? '📌 Pinned for upload on $isoDate!' : 'Unpinned from schedule');
    await _refreshAll();
  }

  void _openPinDateDialog(Map<String, dynamic> q) {
    const wdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('📌 Pin Content to Upload Date', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...List.generate(6, (i) {
                final d = _nowDhaka.add(Duration(days: i));
                final iso = _dhakaIso(d);
                final lbl = i == 0 ? 'Today ($iso)' : (i == 1 ? 'Tomorrow ($iso)' : '${wdays[d.weekday - 1]} · $iso');
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _setPinDate(q, true, iso);
                    },
                    icon: const Icon(Icons.push_pin_rounded, size: 15),
                    label: Text(lbl),
                  ),
                );
              }),
              const SizedBox(height: 4),
              FilledButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: _nowDhaka,
                    firstDate: _nowDhaka,
                    lastDate: _nowDhaka.add(const Duration(days: 365)),
                  );
                  if (picked != null && ctx.mounted) {
                    Navigator.pop(ctx);
                    await _setPinDate(q, true, _dhakaIso(picked));
                  }
                },
                icon: const Icon(Icons.calendar_month_rounded, size: 16),
                label: const Text('Pick Custom Date'),
              ),
              if (q['pinned'] == true || '${q['scheduledDate'] ?? ''}'.isNotEmpty) ...[
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _setPinDate(q, false, '');
                  },
                  child: const Text('Unpin Item', style: TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.w800)),
                ),
              ],
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel'))],
      ),
    );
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

  String _fmtTimeAgo(dynamic raw) {
    if (raw == null) return 'Live';
    final s = '$raw'.trim();
    if (s.isEmpty || s == 'null') return 'Live';
    DateTime? dt;
    final numVal = num.tryParse(s);
    if (numVal != null) {
      final ms = numVal > 1e12 ? numVal.toInt() : (numVal * 1000).toInt();
      dt = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    } else {
      dt = DateTime.tryParse(s)?.toUtc();
    }
    if (dt == null) return 'Live';
    final diff = DateTime.now().toUtc().difference(dt);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  String _siteAgo(String id) {
    final gTs = _earningsRaw['updatedAt'] ??
        _earningsRaw['syncedAt'] ??
        _earningsRaw['lastUpdated'] ??
        _earningsRaw['timestamp'] ??
        (_earningsRaw['summary'] is Map ? (_earningsRaw['summary'] as Map)['updatedAt'] : null);
    final siteObj = _earningsRaw[id];
    final sTs = siteObj is Map
        ? (siteObj['updatedAt'] ?? siteObj['syncedAt'] ?? siteObj['lastUpdated'] ?? siteObj['timestamp'] ?? gTs)
        : gTs;
    return _fmtTimeAgo(sTs);
  }

  double _siteNum(String id, String field) {
    final m = _earningsRaw[id];
    if (m is! Map) return 0;
    return double.tryParse('${m[field] ?? 0}') ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final cardBg = dark ? const Color(0xFF121216) : Colors.white;
    final borderCol = dark ? const Color(0xFF26262E) : const Color(0xFFF1E6C8);
    final gold = dark ? const Color(0xFFFFC928) : const Color(0xFFE5A400);
    final muted = dark ? const Color(0xFF9A9AA6) : const Color(0xFF6B6352);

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
      body: Stack(
        children: [
          Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: _sidebarCollapsed ? 76 : 236,
            decoration: BoxDecoration(color: cardBg, border: Border(right: BorderSide(color: borderCol))),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(gradient: LinearGradient(colors: [gold, const Color(0xFFFFA000)])),
                  child: Row(
                    children: [
                      ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.asset('assets/icon/app_icon_256.png', width: 38, height: 38)),
                      if (!_sidebarCollapsed) ...[
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Automation Hub', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 15)),
                              Text('MICROSTOCK STUDIO', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.w700, fontSize: 10)),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    itemCount: navItems.length,
                    itemBuilder: (_, i) {
                      final active = _tab == i;
                      final activeBg = dark ? const Color(0xFF1F1C10) : const Color(0xFFFFF3C4);
                      final activeBorder = dark ? const Color(0x55FFC928) : const Color(0x88E5A400);
                      final activeFg = dark ? gold : const Color(0xFF18150E);
                      final inactiveFg = dark ? const Color(0xFFE4E4EA) : const Color(0xFF272216);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => setState(() => _tab = i),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: active ? activeBg : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: active ? activeBorder : Colors.transparent),
                            ),
                            child: Row(
                              children: [
                                Icon(navItems[i].$1, size: 19, color: active ? (dark ? gold : const Color(0xFFD98E00)) : muted),
                                if (!_sidebarCollapsed) ...[
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Text(
                                      navItems[i].$2,
                                      style: TextStyle(
                                        fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                                        color: active ? activeFg : inactiveFg,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  if (i == 1 && _queue.isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(color: gold.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(999)),
                                      child: Text('${_queue.length}', style: TextStyle(color: dark ? gold : const Color(0xFF9A6700), fontSize: 11, fontWeight: FontWeight.w900)),
                                    ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(children: [
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: widget.onToggleTheme,
                        icon: Icon(dark ? Icons.light_mode : Icons.dark_mode, size: 16, color: gold),
                        label: _sidebarCollapsed ? const SizedBox.shrink() : Text(dark ? 'Light Mode' : 'Dark Mode', style: const TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => setState(() => _sidebarCollapsed = !_sidebarCollapsed),
                        icon: Icon(_sidebarCollapsed ? Icons.chevron_right_rounded : Icons.chevron_left_rounded, size: 16, color: muted),
                        label: _sidebarCollapsed ? const SizedBox.shrink() : const Text('Collapse Sidebar', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  ]),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
                  decoration: BoxDecoration(color: cardBg, border: Border(bottom: BorderSide(color: borderCol))),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text(navItems[_tab].$2, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 19)),
                    Row(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                        decoration: BoxDecoration(color: const Color(0xFF10B981).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.45))),
                        child: Row(children: [
                          Container(width: 7, height: 7, decoration: const BoxDecoration(color: Color(0xFF10B981), shape: BoxShape.circle)),
                          const SizedBox(width: 6),
                          const Text('LIVE', style: TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.w900, fontSize: 11)),
                        ]),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Refresh Data',
                        onPressed: _refreshAll,
                        icon: _loading ? SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2, color: gold)) : Icon(Icons.refresh_rounded, color: gold),
                      ),
                    ]),
                  ]),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(22),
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
              ],
            ),
          ),
        ],
      ),
      if (_showWelcome)
        Positioned.fill(
          child: Container(
            color: Colors.black.withValues(alpha: 0.72),
            alignment: Alignment.center,
            child: Container(
              width: 320,
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 30),
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF111115) : Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: gold.withValues(alpha: 0.65), width: 1.5),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 36)],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.asset('assets/icon/app_icon_256.png', width: 76, height: 76),
                  ),
                  const SizedBox(height: 16),
                  const Text('Welcome back', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: 170,
                    child: LinearProgressIndicator(
                      color: gold,
                      backgroundColor: gold.withValues(alpha: 0.2),
                      minHeight: 5,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ],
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

  String _dhakaGreeting() {
    final hr = _nowDhaka.hour;
    if (hr >= 5 && hr < 12) return 'Good morning, Automation Hub';
    if (hr >= 12 && hr < 17) return 'Good afternoon, Automation Hub';
    if (hr >= 17 && hr < 21) return 'Good evening, Automation Hub';
    return 'Good night, Automation Hub';
  }

  String _dhakaCountdownFull() {
    final parts = _schedTimeCtrl.text.trim().split(':');
    final th = int.tryParse(parts.isNotEmpty ? parts[0] : '10') ?? 10;
    final tm = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
    var nextRun = DateTime.utc(_nowDhaka.year, _nowDhaka.month, _nowDhaka.day, th, tm);
    final nowUtcFake = DateTime.utc(_nowDhaka.year, _nowDhaka.month, _nowDhaka.day, _nowDhaka.hour, _nowDhaka.minute, _nowDhaka.second);
    if (!nextRun.isAfter(nowUtcFake)) {
      nextRun = nextRun.add(const Duration(days: 1));
    }
    final diff = nextRun.difference(nowUtcFake);
    final h = diff.inHours;
    final mm = diff.inMinutes % 60;
    final ss = diff.inSeconds % 60;
    return '${h}h ${mm.toString().padLeft(2, '0')}m ${ss.toString().padLeft(2, '0')}s';
  }

  Widget _buildDashboard(Color cardBg, Color borderCol, Color gold, Color muted) {
    final visible = kPlatforms.where((e) => !_lockedSites.contains(e.id)).toList();
    final totalAvail = visible.fold<double>(0, (s, p) => s + _siteAvail(p.id));
    final totalRev = visible.fold<double>(0, (s, p) => s + (_siteNum(p.id, 'totalEarnings') > _siteAvail(p.id) ? _siteNum(p.id, 'totalEarnings') : _siteAvail(p.id)));
    final pendingCnt = _queue.where((q) => q['status'] == 'pending' || q['status'] == 'partial_failed').length;
    final subCnt = _queue.where((q) => q['status'] == 'submitted').length;
    final failCnt = _queue.where((q) => q['status'] == 'failed').length;
    final dailyLim = (int.tryParse(_dailyLimitCtrl.text) ?? 5).clamp(1, 30);
    final schedDays = pendingCnt == 0 ? 0 : (pendingCnt / dailyLim).ceil();
    int countByType(String ct) => _queue.where((q) => '${q['contentType'] ?? ''}'.toUpperCase() == ct).length;
    final tplCount = _queue.where((q) {
      final ct = '${q['contentType'] ?? ''}'.toUpperCase();
      return ct == 'PSD' || ct == 'TEMPLATE';
    }).length;

    const limOptions = [3, 5, 8, 10, 15, 20, 30];
    final curLim = limOptions.contains(dailyLim) ? dailyLim : 5;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: widget.dark
                  ? const [Color(0xFF0E0E0E), Color(0xFF141414), Color(0xFF1B1B1B)]
                  : const [Color(0xFF211D12), Color(0xFF312917), Color(0xFF453717)],
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: widget.dark ? const Color(0xFF282828) : const Color(0x47FFD400)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_dhakaGreeting(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 22)),
                    const SizedBox(height: 5),
                    Text('$pendingCnt pending · $subCnt submitted · $failCnt failed · ${visible.length} target platforms',
                        style: const TextStyle(color: Color(0xFFC8BE9E), fontSize: 13)),
                    const SizedBox(height: 14),
                    Wrap(spacing: 10, runSpacing: 8, children: [
                      FilledButton.icon(onPressed: () => setState(() => _tab = 1), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Upload Files', style: TextStyle(fontWeight: FontWeight.w800))),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: const Color(0x1FFFD400),
                          foregroundColor: const Color(0xFFFFD400),
                          side: const BorderSide(color: Color(0x6BFFD400), width: 1.5),
                        ),
                        onPressed: () => setState(() => _tab = 3),
                        child: const Text('View Earnings', style: TextStyle(color: Color(0xFFFFD400), fontWeight: FontWeight.w800)),
                      ),
                    ]),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 4,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0x18FFFFFF),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0x33FFC928)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        InkWell(
                          onTap: () async {
                            setState(() => _scheduleEnabled = !_scheduleEnabled);
                            await http.patch(_fbUri('dashboardSettings'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'scheduleEnabled': _scheduleEnabled}));
                            _toast(_scheduleEnabled ? '⏰ Auto-Schedule ON' : '⏸ Auto-Schedule OFF');
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: (_scheduleEnabled ? const Color(0xFF10B981) : const Color(0xFFF59E0B)).withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: _scheduleEnabled ? const Color(0xFF10B981) : const Color(0xFFF59E0B)),
                            ),
                            child: Text(_scheduleEnabled ? '⏰ Auto: ON' : '⏸ Auto: OFF', style: TextStyle(color: _scheduleEnabled ? const Color(0xFF34D399) : const Color(0xFFFBBF24), fontWeight: FontWeight.w800, fontSize: 11)),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(color: const Color(0x22FFC928), borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0x55FFC928))),
                          child: Text('⏳ ${_dhakaCountdownFull()}', style: TextStyle(color: gold, fontWeight: FontWeight.w800, fontSize: 11.5)),
                        ),
                      ]),
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final parts = _schedTimeCtrl.text.trim().split(':');
                              final initT = TimeOfDay(hour: int.tryParse(parts.isNotEmpty ? parts[0] : '10') ?? 10, minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0);
                              final picked = await showTimePicker(context: context, initialTime: initT);
                              if (picked != null) {
                                final tStr = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                                setState(() => _schedTimeCtrl.text = tStr);
                                await http.patch(_fbUri('dashboardSettings'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'scheduleTime': tStr}));
                                _toast('✅ Daily run time saved: $tStr BDT');
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                              decoration: BoxDecoration(color: const Color(0xFF14120D), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0x44FFC928))),
                              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                Text(_scheduleMode == 'random' ? '🎲 ${_schedWinStartCtrl.text}–${_schedWinEndCtrl.text}' : '🕒 ${_schedTimeCtrl.text} BDT', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                                Icon(Icons.edit_rounded, size: 13, color: gold),
                              ]),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                          decoration: BoxDecoration(color: const Color(0xFF14120D), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0x44FFC928))),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<int>(
                              value: curLim,
                              dropdownColor: const Color(0xFF181611),
                              isDense: true,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                              items: limOptions.map((n) => DropdownMenuItem(value: n, child: Text('$n / day'))).toList(),
                              onChanged: (v) async {
                                if (v == null) return;
                                setState(() => _dailyLimitCtrl.text = '$v');
                                await http.patch(_fbUri('dashboardSettings'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'dailyLimit': v}));
                                _toast('✅ Daily limit saved: $v / day');
                              },
                            ),
                          ),
                        ),
                      ]),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  DhakaOrbitalClockWidget(nowDhaka: _nowDhaka, gold: gold),
                  const SizedBox(height: 4),
                  Text(
                    '${(_nowDhaka.hour % 12 == 0 ? 12 : _nowDhaka.hour % 12).toString().padLeft(2, '0')}:${_nowDhaka.minute.toString().padLeft(2, '0')}:${_nowDhaka.second.toString().padLeft(2, '0')} ${_nowDhaka.hour >= 12 ? 'PM' : 'AM'} · Dhaka (GMT+6)',
                    style: const TextStyle(color: Color(0xFFE8DEC3), fontSize: 11, fontWeight: FontWeight.w700),
                  ),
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
                  const Text('💰 Stock Earnings', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  TextButton(onPressed: () => setState(() => _tab = 3), child: Text('Full Earnings Report ↗', style: TextStyle(color: gold, fontWeight: FontWeight.w800))),
                ],
              ),
              const SizedBox(height: 10),
              LayoutBuilder(builder: (context, constraints) {
                final cols = constraints.maxWidth >= 920 ? 3 : (constraints.maxWidth >= 560 ? 2 : 1);
                final cw = (constraints.maxWidth - (cols - 1) * 12) / cols;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: visible.map((pl) {
                    final av = _siteAvail(pl.id);
                    final pct = ((av / pl.threshold) * 100).clamp(0, 100).toInt();
                    return Container(
                      width: cw,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: borderCol)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            Row(children: [
                              PlatformLogoIcon(platformId: pl.id, size: 22),
                              const SizedBox(width: 7),
                              Text(pl.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                            ]),
                            Text('$pct%', style: TextStyle(color: pl.color, fontWeight: FontWeight.w900, fontSize: 12)),
                          ]),
                          const SizedBox(height: 6),
                          Text('\$${av.toStringAsFixed(2)}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 6),
                          LinearProgressIndicator(value: (av / pl.threshold).clamp(0.0, 1.0), color: pl.color, backgroundColor: borderCol, minHeight: 5, borderRadius: BorderRadius.circular(4)),
                          const SizedBox(height: 6),
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            Text(
                              pl.harPending
                                  ? '${_siteNum(pl.id, "downloads").toInt()} sales'
                                  : '${_siteNum(pl.id, "downloads").toInt()} sales · ${_siteAgo(pl.id)}',
                              style: TextStyle(color: muted, fontSize: 11),
                            ),
                            Text(pl.harPending ? 'HAR Pending' : '● Live', style: TextStyle(color: pl.harPending ? muted : const Color(0xFF10B981), fontSize: 10.5, fontWeight: FontWeight.w800)),
                          ]),
                        ],
                      ),
                    );
                  }).toList(),
                );
              }),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: gold.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12), border: Border.all(color: gold.withValues(alpha: 0.35))),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('All platforms available balance: \$${totalAvail.toStringAsFixed(2)} · Total tracked revenue: \$${totalRev.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  TextButton(onPressed: () => setState(() => _tab = 3), child: Text('View charts & breakdown ↗', style: TextStyle(color: gold, fontWeight: FontWeight.w800))),
                ]),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: LayoutBuilder(builder: (context, constraints) {
            final cols = constraints.maxWidth >= 1000 ? 5 : (constraints.maxWidth >= 650 ? 3 : 2);
            final sw = (constraints.maxWidth - (cols - 1) * 12) / cols;
            final stats = [
              ('Queued Uploads', '$pendingCnt', Icons.schedule_rounded, gold, 1),
              ('Submitted', '$subCnt', Icons.check_circle_rounded, const Color(0xFF10B981), 1),
              ('Failed Uploads', '$failCnt', Icons.error_rounded, const Color(0xFFEF4444), 1),
              ('Daily Batch Limit', '$dailyLim / day', Icons.bolt_rounded, const Color(0xFFF59E0B), 2),
              ('Scheduled Days', '$schedDays', Icons.calendar_month_rounded, gold, 2),
              ('Vectors Loaded', '${countByType("VECTOR")}', Icons.draw_rounded, gold, 1),
              ('Photos Loaded', '${countByType("PHOTO")}', Icons.photo_rounded, const Color(0xFF10B981), 1),
              ('Videos Loaded', '${countByType("VIDEO")}', Icons.videocam_rounded, const Color(0xFFF59E0B), 1),
              ('Audios Loaded', '${countByType("AUDIO")}', Icons.audiotrack_rounded, const Color(0xFF8B5CF6), 1),
              ('Templates / PSD', '$tplCount', Icons.layers_rounded, gold, 1),
            ];
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: stats.map((st) => InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => setState(() => _tab = st.$5),
                child: Container(
                  width: sw,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(16), border: Border.all(color: borderCol)),
                  child: Row(children: [
                    Container(
                      width: 38, height: 38,
                      decoration: BoxDecoration(color: st.$4.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(11)),
                      child: Icon(st.$3, color: st.$4, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(st.$1, style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 2),
                        Text(st.$2, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900), maxLines: 1),
                      ]),
                    ),
                  ]),
                ),
              )).toList(),
            );
          }),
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
                  const Text('🕘 Recently Added in Queue', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  TextButton(onPressed: () => setState(() => _tab = 1), child: Text('Open queue ↗', style: TextStyle(color: gold, fontWeight: FontWeight.w800))),
                ],
              ),
              const SizedBox(height: 8),
              if (_queue.isEmpty)
                Text('No files uploaded in queue yet. Open Upload Queue to add files.', style: TextStyle(color: muted, fontSize: 13))
              else
                ..._queue.take(4).map((q) {
                  final thumb = '${q['uiThumbUrl'] ?? q['previewUrl'] ?? ''}'.trim();
                  final kws = ((q['keywords'] as List?) ?? []).map((e) => '$e').toList();
                  final st = '${q['status'] ?? 'pending'}';
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: thumb.isNotEmpty
                        ? ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(thumb, width: 42, height: 42, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.image)))
                        : CircleAvatar(radius: 20, child: Text('${q['contentType'] ?? 'IMG'}'.substring(0, 2))),
                    title: Text('${q['title'] ?? q['fileName'] ?? 'Untitled'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Text('${q['contentType'] ?? ''} · ${(q['targets'] as List? ?? []).join(", ")}', style: TextStyle(color: muted, fontSize: 11.5)),
                      SeoScorePill(title: '${q['title'] ?? ''}', keywords: kws),
                    ]),
                    trailing: Text(st.toUpperCase(), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: st == 'submitted' ? const Color(0xFF10B981) : (st == 'failed' ? const Color(0xFFEF4444) : gold))),
                  );
                }),
            ],
          ),
        ),
      ],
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
                Row(children: [
                  const Text('☁️ New Stock Asset', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: gold.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
                    child: Text('AUTO-DETECT · DIRECT R2', style: TextStyle(color: gold, fontSize: 10, fontWeight: FontWeight.w900)),
                  ),
                ]),
                SeoScorePill(title: _titleCtrl.text, keywords: _kwCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()),
              ]),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 18),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: widget.dark ? const Color(0xFF16161C) : const Color(0xFFFFFBF0),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: gold.withValues(alpha: 0.7), width: 1.5),
                    ),
                    child: Column(children: [
                      Container(
                        width: 44, height: 44,
                        decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(12)),
                        child: const Icon(Icons.folder_open_rounded, color: Colors.black, size: 24),
                      ),
                      const SizedBox(height: 10),
                      Text(_pickedFiles.isEmpty ? 'Drop files here or click to browse' : '${_pickedFiles.length} file(s) selected & ready', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                      const SizedBox(height: 4),
                      Text('JPG, PNG, EPS, SVG, AI, PSD, MP4, MOV, WAV, MP3 — auto-routes to supported stock sites', style: TextStyle(color: muted, fontSize: 12)),
                      const SizedBox(height: 12),
                      Wrap(spacing: 10, children: [
                        FilledButton.icon(
                          onPressed: _uploading ? null : () async {
                            final res = await FilePicker.platform.pickFiles(allowMultiple: true, withData: true);
                            if (res != null && res.files.isNotEmpty) {
                              setState(() {
                                _pickedFiles = res.files;
                                _contentType = detectContentType(res.files.first.name);
                                _selectedTargets = _allowedTargets(_contentType, _isAi);
                                if (_titleCtrl.text.isEmpty) {
                                  _titleCtrl.text = p.basenameWithoutExtension(res.files.first.name).replaceAll(RegExp(r'[_-]+'), ' ');
                                }
                              });
                              _toast('⏫ Uploading ${res.files.length} file(s) directly to R2 & Queue...');
                              await _uploadPickedFiles();
                            }
                          },
                          icon: const Icon(Icons.folder_open_rounded, size: 17),
                          label: const Text('Choose Files'),
                        ),

                      ]),
                    ]),
                  ),
                  FilterChip(label: const Text('AI Generated'), selected: _isAi, onSelected: (v) => setState(() { _isAi = v; _selectedTargets = _allowedTargets(_contentType, _isAi); })),
                  FilterChip(label: const Text('Editorial'), selected: _isEditorial, onSelected: (v) => setState(() => _isEditorial = v)),
                  FilterChip(label: const Text('Video Has Audio'), selected: _includesAudio, onSelected: (v) => setState(() => _includesAudio = v)),
                  FilterChip(label: const Text('Seamless Loop'), selected: _seamlessLoop, onSelected: (v) => setState(() => _seamlessLoop = v)),
                  FilterChip(label: const Text('Auto EPS 10 + JPG (AI/SVG/EPS CC)'), selected: _autoConvertVector, onSelected: (v) => setState(() => _autoConvertVector = v)),
                ],
              ),
              const SizedBox(height: 10),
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
                spacing: 10,
                runSpacing: 10,
                children: kPlatforms.map((pl) {
                  final ok = allowed.contains(pl.id);
                  final sel = ok && _selectedTargets.contains(pl.id);
                  final note = ok
                      ? (sel ? 'Selected for upload' : 'Click to include')
                      : (_lockedSites.contains(pl.id)
                          ? '🔒 Account Locked'
                          : (_isFormatPaused(pl.id, _contentType)
                              ? '⏸ Format Paused (Control)'
                              : (pl.harPending ? 'Paused (HAR pending)' : 'Unsupported content')));
                  return InkWell(
                    borderRadius: BorderRadius.circular(13),
                    onTap: ok ? () => setState(() => sel ? _selectedTargets.remove(pl.id) : _selectedTargets.add(pl.id)) : null,
                    child: Container(
                      width: 195,
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: !ok ? cardBg.withValues(alpha: 0.4) : (sel ? gold.withValues(alpha: widget.dark ? 0.18 : 0.16) : cardBg),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: sel ? gold : borderCol, width: sel ? 1.4 : 1),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Row(children: [
                            PlatformLogoIcon(platformId: pl.id, size: 22),
                            const SizedBox(width: 7),
                            Text(pl.name, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: ok ? null : muted)),
                          ]),
                          Text(!ok ? '🔒' : (sel ? '✓' : '○'), style: TextStyle(color: sel ? gold : muted, fontWeight: FontWeight.w900)),
                        ]),
                        const SizedBox(height: 4),
                        Text(note, style: TextStyle(fontSize: 10.5, color: !ok && _isFormatPaused(pl.id, _contentType) ? const Color(0xFFEF4444) : muted)),
                      ]),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                FilledButton.icon(onPressed: _aiBusy ? null : _bulkAiMetadata, icon: const Icon(Icons.auto_awesome, size: 16), label: Text(_aiBusy ? 'Generating...' : '✨ Generate AI Metadata (Gemini)')),
                FilterChip(
                  label: const Text('Per-File Batch AI'),
                  selected: _batchPerFileAi,
                  onSelected: (v) => setState(() => _batchPerFileAi = v),
                ),
                OutlinedButton.icon(onPressed: () => setState(() => _showMultiKeys = !_showMultiKeys), icon: const Icon(Icons.vpn_key_outlined, size: 16), label: Text('🔑 Multi-Key Pool (${_parseGeminiKeys().length} active)')),
              ]),
              const SizedBox(height: 8),
              Text(
                _uploading
                    ? '⏫ Uploading files directly to R2 & Stock Queue...'
                    : '⚡ Choose files above — uploads directly to R2 & Stock Queue (edit metadata anytime in Queue).',
                style: TextStyle(color: _uploading ? gold : muted, fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              if (_showMultiKeys) ...[
                const SizedBox(height: 10),
                TextField(controller: _gemKeyCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Gemini API Keys (one per line or comma-separated for Round-Robin Rotation)')),
                const SizedBox(height: 8),
                Row(children: [
                  FilledButton(onPressed: _saveLocalPrefs, child: const Text('💾 Save All Keys')),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () async {
                      final keys = _parseGeminiKeys();
                      if (keys.isEmpty) { _toast('Paste at least 1 Gemini key first!'); return; }
                      int ok = 0;
                      for (final k in keys) {
                        final r = await http.get(Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash?key=${Uri.encodeComponent(k)}'));
                        if (r.statusCode == 200) ok++;
                      }
                      _toast('✅ $ok/${keys.length} Gemini key(s) valid!');
                    },
                    child: const Text('🧪 Test All Keys'),
                  ),
                ]),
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('📦 Smart Archive Import (ZIP)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: gold.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
                    child: Text('AUTO-PAIR VECTOR + JPG', style: TextStyle(color: gold, fontSize: 10, fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 18),
                decoration: BoxDecoration(
                  color: widget.dark ? const Color(0xFF16161C) : const Color(0xFFFFFBF0),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: gold.withValues(alpha: 0.7), width: 1.5),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 44, height: 44,
                      decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.inventory_2_rounded, color: Colors.black, size: 22),
                    ),
                    const SizedBox(height: 10),
                    const Text('Choose a .ZIP archive to auto-pair & upload', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5)),
                    const SizedBox(height: 4),
                    Text('Auto-pairs EPS/AI/SVG + matching JPG preview, reads CSV/TXT metadata, and routes directly to Queue', style: TextStyle(color: muted, fontSize: 12), textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _uploading ? null : _importSmartArchive,
                      icon: const Icon(Icons.folder_zip_rounded, size: 17),
                      label: Text(_uploading ? 'Importing...' : '📦 Choose Archive'),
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('📋 Queue Assets List (${_queue.length})', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        final key = _gemKeyCtrl.text.trim();
                        if (key.isEmpty) { _toast('Set Gemini API Key first!'); return; }
                        final r = await http.get(Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash?key=${Uri.encodeComponent(key)}'));
                        _toast(r.statusCode == 200 ? '✅ Gemini API Key valid!' : '❌ Gemini HTTP ${r.statusCode}');
                      },
                      icon: const Icon(Icons.science_outlined, size: 16),
                      label: const Text('Test Gemini'),
                    ),
                    OutlinedButton.icon(onPressed: _bulkAiBusy ? null : _bulkAiMetadata, icon: const Icon(Icons.auto_fix_high, size: 16), label: Text(_bulkAiBusy ? 'Running Bulk AI...' : '✨ Bulk AI Metadata')),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final sb = StringBuffer('Filename,Title,Description,Keywords,ContentType,Status\n');
                        String esc(String v) => '"${v.replaceAll('"', '""')}"';
                        for (final q in _queue) {
                          final kws = ((q['keywords'] as List?) ?? []).join(', ');
                          sb.writeln('${esc("${q['fileName'] ?? ''}")},${esc("${q['title'] ?? ''}")},${esc("${q['description'] ?? q['title'] ?? ''}")},${esc(kws)},${esc("${q['contentType'] ?? ''}")},${esc("${q['status'] ?? ''}")}');
                        }
                        final savePath = await FilePicker.platform.saveFile(dialogTitle: 'Export Microstock CSV', fileName: 'automation-hub-queue.csv');
                        if (savePath != null) {
                          await File(savePath).writeAsString(sb.toString());
                          _toast('📥 Exported CSV to $savePath');
                        }
                      },
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text('Export CSV'),
                    ),
                    TextButton(
                      onPressed: _queue.isEmpty ? null : () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            title: Text('Delete all ${_queue.length} items?'),
                            content: const Text('This deletes all queued items from Firebase and Cloudflare R2.'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                              FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete All')),
                            ],
                          ),
                        );
                        if (ok == true) {
                          for (final q in _queue) {
                            final r2k = '${q['r2Key'] ?? ''}';
                            if (r2k.isNotEmpty) {
                              final headers = <String, String>{};
                              if (_r2TokCtrl.text.trim().isNotEmpty) headers['X-Auth-Token'] = _r2TokCtrl.text.trim();
                              await http.delete(Uri.parse('${_r2UrlCtrl.text.trim().replaceAll(RegExp(r'/+$'), '')}/$r2k'), headers: headers);
                            }
                            await http.delete(_fbUri('${q['_node']}/${q['_id']}'));
                          }
                          _toast('🗑️ Deleted all queue items');
                          await _refreshAll();
                        }
                      },
                      child: const Text('🗑 Delete All', style: TextStyle(color: Color(0xFFEF4444))),
                    ),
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
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: TextField(controller: _queueSearchCtrl, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Search queue...', prefixIcon: Icon(Icons.search, size: 18)))),
                const SizedBox(width: 10),
                Wrap(spacing: 6, children: ['all', 'pending', 'submitted', 'failed', 'partial_failed'].map((st) => ChoiceChip(
                  label: Text(st == 'partial_failed' ? 'Partial' : st.toUpperCase(), style: const TextStyle(fontSize: 11)),
                  selected: _queueStatusFilter == st,
                  onSelected: (_) => setState(() => _queueStatusFilter = st),
                )).toList()),
              ]),
              const SizedBox(height: 8),
              if (_queue.isEmpty) Text('Queue is empty.', style: TextStyle(color: muted)),
              ..._queue.where((q) {
                final stOk = _queueStatusFilter == 'all' || '${q['status'] ?? ''}'.toLowerCase() == _queueStatusFilter;
                final sq = _queueSearchCtrl.text.trim().toLowerCase();
                final sqOk = sq.isEmpty || '${q['title'] ?? ''}'.toLowerCase().contains(sq) || '${q['fileName'] ?? ''}'.toLowerCase().contains(sq);
                return stOk && sqOk;
              }).take(50).map((q) {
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
                    if ('${q['scheduledDate'] ?? ''}'.isNotEmpty || q['pinned'] == true)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: gold.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
                        child: Text('📌 ${'${q['scheduledDate'] ?? ''}'.isNotEmpty ? '${q['scheduledDate']}'.substring(0, ('${q['scheduledDate']}'.length).clamp(0, 10)) : 'PINNED'}', style: TextStyle(color: gold, fontSize: 10, fontWeight: FontWeight.w900)),
                      ),
                  ]),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      tooltip: '${q['scheduledDate'] ?? ''}'.isNotEmpty ? 'Pinned: ${q['scheduledDate']}' : 'Pin to Upload Date',
                      icon: Icon(Icons.push_pin_rounded, size: 18, color: (q['pinned'] == true || '${q['scheduledDate'] ?? ''}'.isNotEmpty) ? gold : muted),
                      onPressed: () => _openPinDateDialog(q),
                    ),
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
    final startDt = _nowDhaka.add(Duration(days: _schedDayOffset));
    final endDt = _nowDhaka.add(Duration(days: _schedDayOffset + _schedRangeDays - 1));
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    const wdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    String fmtDt(DateTime d) => '${wdays[d.weekday - 1]}, ${months[d.month - 1]} ${d.day}';
    final rangeLbl = '${fmtDt(startDt)} – ${fmtDt(endDt)} · ${_schedTimeCtrl.text} BDT';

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
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Row(children: [
                    Container(
                      width: 38, height: 38,
                      decoration: BoxDecoration(color: gold.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(11)),
                      child: Icon(Icons.calendar_month_rounded, color: gold, size: 22),
                    ),
                    const SizedBox(width: 10),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Schedule Calendar', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                      Text(rangeLbl, style: TextStyle(color: muted, fontSize: 12)),
                    ]),
                  ]),
                  Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    OutlinedButton(onPressed: () => setState(() => _schedDayOffset -= _schedRangeDays), child: const Text('‹')),
                    FilledButton(onPressed: () => setState(() => _schedDayOffset = 0), child: const Text('Today')),
                    OutlinedButton(onPressed: () => setState(() => _schedDayOffset += _schedRangeDays), child: const Text('›')),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: startDt,
                          firstDate: DateTime(2024),
                          lastDate: DateTime(2030),
                        );
                        if (picked != null) {
                          final base = DateTime(_nowDhaka.year, _nowDhaka.month, _nowDhaka.day);
                          final tgt = DateTime(picked.year, picked.month, picked.day);
                          setState(() => _schedDayOffset = tgt.difference(base).inDays);
                        }
                      },
                      icon: const Icon(Icons.event_rounded, size: 15),
                      label: const Text('Jump to Date'),
                    ),
                    const SizedBox(width: 4),
                    ...[3, 6, 9, 14].map((d) => ChoiceChip(label: Text('${d}D'), selected: _schedRangeDays == d, onSelected: (_) => setState(() => _schedRangeDays = d))),
                  ]),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 6, children: const [
                Chip(label: Text('🎯 UPLOAD EARLY (45–60D LEAD): 🎄 Christmas · Upload Now')),
                Chip(label: Text('🎆 New Year · Upload Now')),
                Chip(label: Text('❤️ Valentine’s Day · Plan Ahead')),
              ]),
              const SizedBox(height: 14),
              LayoutBuilder(builder: (context, constraints) {
                final cols = constraints.maxWidth >= 900 ? 3 : (constraints.maxWidth >= 560 ? 2 : 1);
                final cardW = (constraints.maxWidth - (cols - 1) * 12) / cols;
                final pending = _queue.where((q) => q['status'] == 'pending' || q['status'] == 'partial_failed').toList();
                final perDay = (int.tryParse(_dailyLimitCtrl.text) ?? 5).clamp(1, 30);
                final byDate = <String, List<Map<String, dynamic>>>{};
                final autoPool = <Map<String, dynamic>>[];
                for (final q in pending) {
                  final sd = '${q['scheduledDate'] ?? ''}'.trim();
                  if (sd.length >= 10) {
                    final dk = sd.substring(0, 10);
                    byDate.putIfAbsent(dk, () => []).add(q);
                  } else {
                    autoPool.add(q);
                  }
                }
                int autoCursor = 0;
                final dayBatches = <String, List<Map<String, dynamic>>>{};
                for (int d = 0; d < _schedDayOffset + _schedRangeDays; d++) {
                  final dt = _nowDhaka.add(Duration(days: d));
                  final dk = _dhakaIso(dt);
                  final list = <Map<String, dynamic>>[...(byDate[dk] ?? [])];
                  while (list.length < perDay && autoCursor < autoPool.length) {
                    list.add(autoPool[autoCursor++]);
                  }
                  dayBatches[dk] = list;
                }
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: List.generate(_schedRangeDays, (dayOff) {
                    final dt = _nowDhaka.add(Duration(days: dayOff + _schedDayOffset));
                    final dk = _dhakaIso(dt);
                    final batch = dayBatches[dk] ?? <Map<String, dynamic>>[];
                    final isToday = (dayOff + _schedDayOffset) == 0;
                    return Container(
                      width: cardW,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isToday ? gold.withValues(alpha: 0.12) : Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: isToday ? gold : borderCol, width: isToday ? 1.5 : 1),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            Row(children: [
                              Container(
                                width: 32, height: 32, alignment: Alignment.center,
                                decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(8)),
                                child: Text('${dt.day}', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900)),
                              ),
                              const SizedBox(width: 8),
                              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(isToday ? 'TODAY · ${dt.month}/${dt.day}' : '${wdays[dt.weekday - 1]} · ${dt.month}/${dt.day}/${dt.year}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                                Text('${_schedTimeCtrl.text} BDT', style: TextStyle(color: muted, fontSize: 11)),
                              ]),
                            ]),
                            Text('${batch.length} / $perDay slots', style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 12)),
                          ]),
                          const SizedBox(height: 10),
                          ...List.generate(perDay.clamp(1, 5), (slot) {
                            final q = slot < batch.length ? batch[slot] : null;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                              decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(9), border: Border.all(color: borderCol)),
                              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                Expanded(child: Text(q != null ? 'SLOT #${slot + 1} · ${q['title'] ?? q['fileName']}' : 'SLOT #${slot + 1} · Open', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: q != null ? FontWeight.w700 : FontWeight.w500, color: q != null ? null : muted))),
                                Text(q != null ? '${q['contentType']}' : 'OPEN', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: q != null ? const Color(0xFF10B981) : gold)),
                              ]),
                            );
                          }),
                        ],
                      ),
                    );
                  }),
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
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('⏰ Cloudflare Cron Auto-Schedule (Asia/Dhaka)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                Row(children: [
                  ChoiceChip(label: const Text('🎯 Exact Time'), selected: _scheduleMode == 'exact', onSelected: (_) => setState(() => _scheduleMode = 'exact')),
                  const SizedBox(width: 8),
                  ChoiceChip(label: const Text('🎲 Window Random'), selected: _scheduleMode == 'random', onSelected: (_) => setState(() => _scheduleMode = 'random')),
                  const SizedBox(width: 10),
                  Switch(value: _scheduleEnabled, onChanged: (v) => setState(() => _scheduleEnabled = v)),
                ]),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                if (_scheduleMode == 'exact')
                  Expanded(child: TextField(controller: _schedTimeCtrl, decoration: const InputDecoration(labelText: 'Exact Run Time (24h HH:MM)', border: OutlineInputBorder())))
                else ...[
                  Expanded(child: TextField(controller: _schedWinStartCtrl, decoration: const InputDecoration(labelText: 'Window Start (HH:MM)', border: OutlineInputBorder()))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: _schedWinEndCtrl, decoration: const InputDecoration(labelText: 'Window End (HH:MM)', border: OutlineInputBorder()))),
                ],
                const SizedBox(width: 12),
                Expanded(child: TextField(controller: _dailyLimitCtrl, decoration: const InputDecoration(labelText: 'Daily Batch Limit (1-30)', border: OutlineInputBorder()))),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: () async {
                    final lim = (int.tryParse(_dailyLimitCtrl.text) ?? 5).clamp(1, 30);
                    await http.patch(_fbUri('dashboardSettings'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({
                      'scheduleEnabled': _scheduleEnabled,
                      'scheduleMode': _scheduleMode,
                      'scheduleTime': _schedTimeCtrl.text.trim(),
                      'scheduleWindowStart': _schedWinStartCtrl.text.trim(),
                      'scheduleWindowEnd': _schedWinEndCtrl.text.trim(),
                      'dailyLimit': lim,
                    }));
                    _toast(_scheduleMode == 'random'
                        ? '✅ Saved Random Window (${_schedWinStartCtrl.text}–${_schedWinEndCtrl.text})!'
                        : '✅ Saved Exact Time (${_schedTimeCtrl.text})!');
                  },
                  child: const Text('Save Schedule Settings', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ]),
            ],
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(spacing: 8, runSpacing: 6, children: [
          ChoiceChip(label: const Text('All Platforms'), selected: _earningsFilter == 'all', onSelected: (_) => setState(() => _earningsFilter = 'all')),
          ...visible.map((pl) => ChoiceChip(label: Text(pl.name), selected: _earningsFilter == pl.id, onSelected: (_) => setState(() => _earningsFilter = pl.id))),
        ]),
        const SizedBox(height: 14),
        _card(
          cardBg,
          borderCol,
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('⚡ 1-Click Browser Live Earnings Sync', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text('Shutterstock · Freepik · Adobe · Pond5 · Vecteezy · iStock', style: TextStyle(color: muted, fontSize: 12)),
                ]),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF10B981), foregroundColor: Colors.white),
                onPressed: () => _triggerWorkflow('stock-earnings.yml', {'site_filter': _earningsFilter}),
                icon: const Icon(Icons.sync_rounded, size: 17),
                label: const Text('💰 Sync Live Earnings Now'),
              ),
            ],
          ),
        ),
        Row(children: [
          for (final kpi in [
            ('PAYABLE BALANCE', '\$${totalAvail.toStringAsFixed(2)}', Icons.attach_money_rounded),
            ('THIS MONTH', '\$${totalMonth.toStringAsFixed(2)}', Icons.trending_up_rounded),
            ('TOTAL REVENUE', '\$${(totalAll > totalAvail ? totalAll : totalAvail).toStringAsFixed(2)}', Icons.bar_chart_rounded),
            ('DOWNLOADS', '$totalDl', Icons.download_rounded),
          ]) ...[
            Expanded(
              child: _card(
                cardBg,
                borderCol,
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(kpi.$1, style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(kpi.$2, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
                  ]),
                  Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(11)),
                    child: Icon(kpi.$3, color: Colors.black, size: 22),
                  ),
                ]),
              ),
            ),
            if (kpi.$1 != 'DOWNLOADS') const SizedBox(width: 12),
          ],
        ]),
        _card(cardBg, borderCol, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('📊 Daily Overview (Stacked)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 12),
          DailyStackedBarChart(daily: daily, muted: muted, filterSite: _earningsFilter),
        ])),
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
                      Row(children: [
                        PlatformLogoIcon(platformId: pl.id, size: 20),
                        const SizedBox(width: 8),
                        Text(pl.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                      ]),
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
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: _card(
              cardBg,
              borderCol,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('🌐 Split by Platform', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                const SizedBox(height: 12),
                ...filtered.map((pl) {
                  final rawTot = _siteNum(pl.id, 'totalEarnings');
                  final tot = rawTot > _siteAvail(pl.id) ? rawTot : _siteAvail(pl.id);
                  final denom = totalAll > totalAvail ? totalAll : totalAvail;
                  final frac = denom > 0 ? (tot / denom).clamp(0.0, 1.0) : 0.0;
                  final pct = (frac * 100).toInt();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Row(children: [
                          PlatformLogoIcon(platformId: pl.id, size: 18),
                          const SizedBox(width: 7),
                          Text(pl.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        ]),
                        Text('\$${tot.toStringAsFixed(2)} ($pct%)', style: TextStyle(color: muted, fontWeight: FontWeight.w700)),
                      ]),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(value: frac, color: pl.color, backgroundColor: borderCol, minHeight: 6, borderRadius: BorderRadius.circular(3)),
                    ]),
                  );
                }),
              ]),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _card(
              cardBg,
              borderCol,
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('🎨 Split by Content Type', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                const SizedBox(height: 12),
                if (_earningsRaw['byContentType'] is Map)
                  ...(() {
                    final ctEntries = (_earningsRaw['byContentType'] as Map).entries.toList();
                    double ctTot = 0;
                    for (final e in ctEntries) {
                      final mp = e.value is Map ? e.value as Map : {};
                      ctTot += double.tryParse('${mp['amount'] ?? 0}') ?? 0;
                    }
                    return ctEntries.map((e) {
                      final mp = e.value is Map ? e.value as Map : {};
                      final amt = double.tryParse('${mp['amount'] ?? 0}') ?? 0;
                      final dl = int.tryParse('${mp['downloads'] ?? 0}') ?? 0;
                      final frac = ctTot > 0 ? (amt / ctTot).clamp(0.0, 1.0) : 0.0;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            Text('${e.key}'.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text('\$${amt.toStringAsFixed(2)} · $dl dl', style: TextStyle(color: muted, fontWeight: FontWeight.w700)),
                          ]),
                          const SizedBox(height: 4),
                          LinearProgressIndicator(value: frac, color: gold, backgroundColor: borderCol, minHeight: 6, borderRadius: BorderRadius.circular(3)),
                        ]),
                      );
                    }).toList();
                  })(),
              ]),
            ),
          ),
        ]),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('📂 Live Portfolio Status (Approved · Pending · Rejected)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: ['all', 'approved', 'pending', 'rejected'].map((st) => ChoiceChip(
                label: Text(st.toUpperCase()),
                selected: _portfolioFilter == st,
                onSelected: (_) => setState(() => _portfolioFilter = st),
              )).toList()),
              const SizedBox(height: 8),
              ...(() {
                final portItems = (((_earningsRaw['portfolioStatus'] is Map ? (_earningsRaw['portfolioStatus'] as Map)['items'] : null) as List?) ?? [])
                    .whereType<Map>()
                    .where((it) => _portfolioFilter == 'all' || '${it['status'] ?? ''}'.toLowerCase() == _portfolioFilter)
                    .take(15)
                    .toList();
                if (portItems.isEmpty) {
                  return [Text('No portfolio items synced yet.', style: TextStyle(color: muted))];
                }
                return portItems.map((it) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${it['title'] ?? 'Asset'}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text("${it['platform'] ?? ''} · ${it['mediaType'] ?? ''}${(it['reason'] ?? '').toString().isNotEmpty ? ' · ${it['reason']}' : ''}", style: TextStyle(color: muted, fontSize: 12)),
                  trailing: Text('${it['status'] ?? ''}'.toUpperCase(), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: '${it['status']}'.toLowerCase() == 'approved' ? const Color(0xFF10B981) : ('${it['status']}'.toLowerCase() == 'rejected' ? const Color(0xFFEF4444) : gold))),
                )).toList();
              })(),
            ],
          ),
        ),
        if (daily.isNotEmpty)
          _card(
            cardBg,
            borderCol,
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('📅 Day by Day (Last 7d)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 8),
              ...daily.reversed.take(7).map((pt) {
                double dtot = 0;
                final activePl = _earningsFilter == 'all' ? kPlatforms : kPlatforms.where((p) => p.id == _earningsFilter).toList();
                for (final pl in activePl) {
                  dtot += double.tryParse('${pt[pl.id] ?? 0}') ?? 0;
                }
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text('${pt['label'] ?? pt['date'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                    Text('\$${dtot.toStringAsFixed(2)}', style: TextStyle(color: gold, fontWeight: FontWeight.w900, fontSize: 13)),
                  ]),
                );
              }),
            ]),
          ),
        _card(
          cardBg,
          borderCol,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🧾 Payments History', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 8),
              ...(() {
                final pays = (((_earningsRaw['payouts'] ?? _earningsRaw['payments']) as List?) ?? []).whereType<Map>().take(12).toList();
                if (pays.isEmpty) {
                  return [Text('No payout history synced yet.', style: TextStyle(color: muted))];
                }
                return pays.map((py) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${py['platform'] ?? ''} · ${py['method'] ?? ''}'),
                  subtitle: Text('${py['date'] ?? ''} · ${py['status'] ?? 'Paid'}', style: TextStyle(color: muted, fontSize: 12)),
                  trailing: Text('\$${(double.tryParse('${py['amount'] ?? 0}') ?? 0).toStringAsFixed(2)}', style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.w900)),
                )).toList();
              })(),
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
              const SizedBox(height: 8),
              if (sales.isEmpty) Text('No sales synced yet.', style: TextStyle(color: muted)),
              ...sales.take(25).map((m) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('${m['title'] ?? 'Asset'}', maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${m['platform'] ?? ''} · ${m['date'] ?? ''}', style: TextStyle(color: muted, fontSize: 12)),
                trailing: Text('+\$${(double.tryParse('${m['amount'] ?? 0}') ?? 0).toStringAsFixed(2)}', style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.w900)),
              )),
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
            const Text('🧩 Platform Compatibility Matrix', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: [
                  const DataColumn(label: Text('Content Type')),
                  ...kPlatforms.map((pl) => DataColumn(label: Text(pl.name))),
                ],
                rows: kContentTypes.map((ct) => DataRow(cells: [
                  DataCell(Text(ct.label, style: const TextStyle(fontWeight: FontWeight.w800))),
                  ...kPlatforms.map((pl) {
                    final sup = ct.supported.contains(pl.id);
                    final paused = _isFormatPaused(pl.id, ct.id);
                    final locked = _lockedSites.contains(pl.id);
                    final lbl = !sup ? '—' : (locked ? '🔒 Locked' : (paused ? '⏸ Paused' : (pl.harPending ? 'HAR' : '✅ Ready')));
                    return DataCell(Text(lbl));
                  }),
                ])).toList(),
              ),
            ),
          ],
        ),
      );

  Widget _buildVpn(Color cardBg, Color borderCol, Color gold, Color muted) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 6,
            child: Column(children: [
              _card(
                cardBg,
                borderCol,
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text('🛡️ Profiles · ${_vpnMode.toUpperCase()}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                    Row(children: [
                      OutlinedButton(onPressed: _refreshAll, child: const Text('Refresh')),
                      const SizedBox(width: 6),
                      FilledButton(
                        onPressed: () => setState(() { _vpnProfNameCtrl.clear(); _vpnCfgCtrl.clear(); }),
                        child: const Text('+ New profile'),
                      ),
                    ]),
                  ]),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ...['direct', 'openvpn', 'wireguard', 'proxy'].map((m) => ChoiceChip(label: Text(m.toUpperCase()), selected: _vpnMode == m, onSelected: (_) => setState(() => _vpnMode = m))),
                      FilterChip(
                        label: const Text('Keep proxy inside VPN'),
                        selected: _vpnKeepProxy,
                        onSelected: (v) => setState(() => _vpnKeepProxy = v),
                      ),
                      FilledButton.tonal(
                        onPressed: () async {
                          await http.patch(_fbUri('dashboardSettings/vpn'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'mode': _vpnMode, 'keepProxy': _vpnKeepProxy}));
                          _toast('✅ Saved tunnel mode ($_vpnMode)');
                        },
                        child: const Text('Save mode'),
                      ),
                    ],
                  ),
                  if (_vpnProfiles.isNotEmpty) ...[
                    const Divider(height: 20),
                    ..._vpnProfiles.entries.map((e) {
                      final m = e.value is Map ? Map<String, dynamic>.from(e.value as Map) : <String, dynamic>{};
                      final pName = '${m['name'] ?? e.key}';
                      final proto = '${m['protocol'] ?? 'wireguard'}'.toUpperCase();
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(pName, style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text(proto, style: TextStyle(color: muted, fontSize: 11)),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          OutlinedButton(
                            onPressed: () async {
                              final pm = '${m['protocol'] ?? 'wireguard'}'.toLowerCase();
                              setState(() {
                                _vpnMode = pm;
                                _vpnCfgCtrl.text = '${m['config'] ?? ''}';
                                _vpnProfNameCtrl.text = pName;
                              });
                              await http.patch(_fbUri('dashboardSettings/vpn'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'mode': pm, 'config': _vpnCfgCtrl.text, 'activeProfile': e.key}));
                              _toast('✅ Activated $pName');
                            },
                            child: const Text('Activate'),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Color(0xFFEF4444), size: 18),
                            onPressed: () async {
                              await http.delete(_fbUri('dashboardSettings/vpn/profiles/${e.key}'));
                              await _refreshAll();
                            },
                          ),
                        ]),
                      );
                    }),
                  ],
                ]),
              ),
              _card(
                cardBg,
                borderCol,
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('📥 New Profile (.ovpn / WireGuard .conf)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(flex: 3, child: TextField(controller: _vpnProfNameCtrl, decoration: const InputDecoration(labelText: 'Profile Name (e.g. wg-BD-13 / Proton US)'))),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['ovpn', 'conf', 'txt']);
                        if (res != null && res.files.isNotEmpty && res.files.first.path != null) {
                          final txt = await File(res.files.first.path!).readAsString();
                          setState(() {
                            _vpnCfgCtrl.text = txt;
                            if (_vpnProfNameCtrl.text.isEmpty) _vpnProfNameCtrl.text = p.basenameWithoutExtension(res.files.first.name);
                            if (txt.contains('[Interface]') || txt.contains('[Peer]')) _vpnMode = 'wireguard';
                            else if (txt.contains('remote ') || txt.contains('dev tun')) _vpnMode = 'openvpn';
                          });
                        }
                      },
                      icon: const Icon(Icons.file_open_outlined, size: 16),
                      label: const Text('Browse .ovpn / .conf'),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _vpnCfgCtrl,
                    maxLines: 6,
                    onChanged: (txt) {
                      if (txt.contains('[Interface]') && _vpnMode != 'wireguard') setState(() => _vpnMode = 'wireguard');
                      else if (txt.contains('remote ') && _vpnMode != 'openvpn') setState(() => _vpnMode = 'openvpn');
                    },
                    decoration: const InputDecoration(labelText: 'Paste WireGuard (.conf) or OpenVPN (.ovpn) config content'),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: TextField(controller: _ovpnUsrCtrl, decoration: const InputDecoration(labelText: 'OpenVPN Username (optional)'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: _ovpnPwdCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'OpenVPN Password (optional)'))),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    FilledButton(
                      onPressed: () async {
                        final pName = _vpnProfNameCtrl.text.trim().isEmpty ? 'profile_${DateTime.now().millisecondsSinceEpoch}' : _vpnProfNameCtrl.text.trim();
                        final safeId = pName.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
                        await http.patch(
                          _fbUri('dashboardSettings/vpn'),
                          headers: {'Content-Type': 'application/json'},
                          body: jsonEncode({'mode': _vpnMode, 'keepProxy': _vpnKeepProxy, 'config': _vpnCfgCtrl.text, 'ovpnUser': _ovpnUsrCtrl.text.trim(), 'ovpnPass': _ovpnPwdCtrl.text.trim()}),
                        );
                        await http.put(
                          _fbUri('dashboardSettings/vpn/profiles/$safeId'),
                          headers: {'Content-Type': 'application/json'},
                          body: jsonEncode({'name': pName, 'protocol': _vpnMode, 'config': _vpnCfgCtrl.text, 'updatedAt': DateTime.now().millisecondsSinceEpoch}),
                        );
                        _toast('✅ Saved profile "$pName" ($_vpnMode)');
                        await _refreshAll();
                      },
                      child: const Text('Save Profile'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () async {
                        final pName = _vpnProfNameCtrl.text.trim().isEmpty ? 'profile_${DateTime.now().millisecondsSinceEpoch}' : _vpnProfNameCtrl.text.trim();
                        final safeId = pName.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
                        await http.patch(
                          _fbUri('dashboardSettings/vpn'),
                          headers: {'Content-Type': 'application/json'},
                          body: jsonEncode({'mode': _vpnMode, 'keepProxy': _vpnKeepProxy, 'config': _vpnCfgCtrl.text, 'ovpnUser': _ovpnUsrCtrl.text.trim(), 'ovpnPass': _ovpnPwdCtrl.text.trim()}),
                        );
                        await http.put(
                          _fbUri('dashboardSettings/vpn/profiles/$safeId'),
                          headers: {'Content-Type': 'application/json'},
                          body: jsonEncode({'name': pName, 'protocol': _vpnMode, 'config': _vpnCfgCtrl.text, 'updatedAt': DateTime.now().millisecondsSinceEpoch}),
                        );
                        await _triggerWorkflow('stock-automation.yml', {'run_mode': 'vpn_test', 'force_run': 'true'});
                      },
                      child: const Text('Save & test'),
                    ),
                  ]),
                ]),
              ),
            ]),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: 5,
            child: Column(children: [
              _card(
                cardBg,
                borderCol,
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('🧪 Live Test & Tunnel Status', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => _triggerWorkflow('stock-automation.yml', {'run_mode': 'vpn_test', 'force_run': 'true'}),
                      child: const Text('Test active'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: borderCol)),
                    child: Text(_vpnLastTest != null
                        ? '${_vpnLastTest!['ok'] == true ? "✅ Connected" : "❌ Failed"} · IP ${_vpnLastTest!['ip'] ?? "-"} (${_vpnLastTest!['country'] ?? ""})'
                        : 'No VPN test recorded yet. Save a profile and click Test active.'),
                  ),
                ]),
              ),
              _card(
                cardBg,
                borderCol,
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('🌐 Proxy Configuration (HTTP / HTTPS / SOCKS5)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: TextField(controller: _quickProxyCtrl, decoration: const InputDecoration(labelText: 'Quick Paste (host:port:user:pass)'))),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () {
                        final raw = _quickProxyCtrl.text.trim().replaceFirst(RegExp(r'^(https?|socks5)://'), '');
                        if (raw.contains('@')) {
                          final sp = raw.split('@');
                          final cr = sp[0].split(':');
                          _proxySrvCtrl.text = 'http://${sp[1]}';
                          _proxyUsrCtrl.text = cr.isNotEmpty ? cr[0] : '';
                          _proxyPwdCtrl.text = cr.length > 1 ? cr[1] : '';
                        } else {
                          final parts = raw.split(':');
                          if (parts.length >= 4) {
                            _proxySrvCtrl.text = 'http://${parts[0]}:${parts[1]}';
                            _proxyUsrCtrl.text = parts[2];
                            _proxyPwdCtrl.text = parts[3];
                          } else if (parts.length == 2) {
                            _proxySrvCtrl.text = 'http://${parts[0]}:${parts[1]}';
                          }
                        }
                        _quickProxyCtrl.clear();
                        setState(() {});
                        _toast('✅ Parsed proxy details!');
                      },
                      child: const Text('Parse'),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  TextField(controller: _proxySrvCtrl, decoration: const InputDecoration(labelText: 'Proxy Server (http://host:port)')),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: TextField(controller: _proxyUsrCtrl, decoration: const InputDecoration(labelText: 'Username'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: _proxyPwdCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Password'))),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          await http.patch(_fbUri('dashboardSettings/vpn'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'proxyServer': _proxySrvCtrl.text.trim(), 'proxyUser': _proxyUsrCtrl.text.trim(), 'proxyPass': _proxyPwdCtrl.text.trim()}));
                          _toast('✅ Saved proxy only');
                        },
                        child: const Text('Save Proxy Only'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: () async {
                          setState(() => _vpnMode = 'proxy');
                          await http.patch(_fbUri('dashboardSettings/vpn'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'mode': 'proxy', 'proxyServer': _proxySrvCtrl.text.trim(), 'proxyUser': _proxyUsrCtrl.text.trim(), 'proxyPass': _proxyPwdCtrl.text.trim()}));
                          _toast('✅ Saved & enabled Proxy mode');
                        },
                        child: const Text('Save & Use Proxy'),
                      ),
                    ),
                  ]),
                ]),
              ),
            ]),
          ),
        ],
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
              const Text('🔐 Push Repository Secrets to GitHub (SealedBox Encrypted)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 4),
              Text('Fill only the secrets you want to create or update — encrypted locally and pushed directly to GitHub Actions Secrets.', style: TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: kSecretKeys.map((k) {
                  final isPass = k.contains('PASS') || k.contains('TOKEN') || k.contains('SECRET') || k.contains('KEY');
                  return SizedBox(
                    width: 280,
                    child: TextField(
                      controller: _secretCtrls[k],
                      obscureText: isPass,
                      decoration: InputDecoration(labelText: k),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Row(children: [
                FilledButton(
                  onPressed: _pushingSecret ? null : () async {
                    final repo = _ghRepoCtrl.text.trim();
                    final tok = _ghTokenCtrl.text.trim();
                    if (repo.isEmpty || tok.isEmpty) { _toast('Save GitHub Repo & PAT Token first!'); return; }
                    final filled = <String, String>{};
                    _secretCtrls.forEach((k, c) { if (c.text.trim().isNotEmpty) filled[k] = c.text.trim(); });
                    if (filled.isEmpty) { _toast('Fill at least one secret field first!'); return; }
                    setState(() => _pushingSecret = true);
                    try {
                      final pkRes = await http.get(Uri.parse('https://api.github.com/repos/$repo/actions/secrets/public-key'), headers: {'Authorization': 'Bearer $tok', 'Accept': 'application/vnd.github+json'});
                      if (pkRes.statusCode != 200) throw Exception('Public key HTTP ${pkRes.statusCode}');
                      final pk = jsonDecode(pkRes.body) as Map<String, dynamic>;
                      final pubKey = PublicKey(base64Decode('${pk['key']}'));
                      int pushed = 0;
                      for (final e in filled.entries) {
                        final sealed = SealedBox(pubKey).encrypt(Uint8List.fromList(utf8.encode(e.value)));
                        final putRes = await http.put(
                          Uri.parse('https://api.github.com/repos/$repo/actions/secrets/${e.key}'),
                          headers: {'Authorization': 'Bearer $tok', 'Accept': 'application/vnd.github+json', 'Content-Type': 'application/json'},
                          body: jsonEncode({'encrypted_value': base64Encode(sealed), 'key_id': pk['key_id']}),
                        );
                        if (putRes.statusCode >= 200 && putRes.statusCode < 300) {
                          _secretCtrls[e.key]?.clear();
                          pushed++;
                        }
                      }
                      _toast('🔐 Encrypted & pushed $pushed secret(s) to GitHub!');
                      await _loadGhSecrets();
                    } catch (e) { _toast('Secret push failed: $e'); }
                    if (mounted) setState(() => _pushingSecret = false);
                  },
                  child: Text(_pushingSecret ? 'Pushing...' : '🔐 Encrypt & Push Filled Secrets to GitHub'),
                ),
                const SizedBox(width: 10),
                OutlinedButton(onPressed: _loadGhSecrets, child: const Text('🔄 Load Saved Secrets')),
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
              const Divider(height: 24),
              const Text('📋 Recent GitHub Actions Runs', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              if (_ghRuns.isEmpty)
                Text('No workflow runs loaded yet. Configure GitHub Repo & PAT above and click Refresh.', style: TextStyle(color: muted, fontSize: 12))
              else ...[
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
        _card(
          cardBg,
          borderCol,
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('🔍 Live Backend API Data (Firebase Sync)', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
            subtitle: Text('Queue: ${_queue.length} · Sessions: ${_sessionCache.length} · Earnings Keys: ${_earningsRaw.keys.length}', style: TextStyle(color: muted, fontSize: 12)),
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: widget.dark ? const Color(0xFF0A0A0D) : const Color(0xFFFFFBF0),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderCol),
                ),
                child: SelectableText(
                  const JsonEncoder.withIndent('  ').convert({
                    'earnings': _earningsRaw,
                    'sessionCacheKeys': _sessionCache.keys.toList(),
                    'queueCount': _queue.length,
                    'lockedSites': _lockedSites.toList(),
                    'formatRules': _formatRules,
                  }),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

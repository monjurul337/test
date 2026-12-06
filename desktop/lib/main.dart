import 'dart:io';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'platform_matrix.dart';
import 'services.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final cfg = await StudioConfig.load();
  runApp(StockContentStudioApp(initialCfg: cfg));
}

class StockContentStudioApp extends StatefulWidget {
  final StudioConfig initialCfg;
  const StockContentStudioApp({super.key, required this.initialCfg});

  @override
  State<StockContentStudioApp> createState() => _StockContentStudioAppState();
}

class _StockContentStudioAppState extends State<StockContentStudioApp> {
  late StudioConfig cfg;

  @override
  void initState() {
    super.initState();
    cfg = widget.initialCfg;
  }

  void _toggleTheme() {
    setState(() => cfg.darkMode = !cfg.darkMode);
    cfg.save();
  }

  @override
  Widget build(BuildContext context) {
    final lightTheme = ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xFFFFFDF6),
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFFFFAB00),
        primary: const Color(0xFFFFAB00),
        onPrimary: const Color(0xFF211D12),
        secondary: const Color(0xFFFFD400),
        surface: const Color(0xFFFFFFFF),
        onSurface: const Color(0xFF211D12),
        brightness: Brightness.light,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFFFD400),
        foregroundColor: Color(0xFF211D12),
        elevation: 0,
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: Color(0xFFFFFFFF),
        indicatorColor: Color(0xFF211D12),
        selectedIconTheme: IconThemeData(color: Color(0xFFFFD400)),
        selectedLabelTextStyle: TextStyle(color: Color(0xFF211D12), fontWeight: FontWeight.w800),
      ),
    );
    final darkTheme = ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xFF080808),
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFFFFD400),
        primary: const Color(0xFFFFD400),
        onPrimary: const Color(0xFF080808),
        secondary: const Color(0xFFFFAB00),
        surface: const Color(0xFF111111),
        onSurface: const Color(0xFFF5F5F5),
        brightness: Brightness.dark,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0D0D0D),
        foregroundColor: Color(0xFFFFD400),
        elevation: 0,
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: Color(0xFF0D0D0D),
        indicatorColor: Color(0xFFFFD400),
        selectedIconTheme: IconThemeData(color: Color(0xFF080808)),
        selectedLabelTextStyle: TextStyle(color: Color(0xFFFFD400), fontWeight: FontWeight.w800),
      ),
    );
    return MaterialApp(
      title: 'Automation Hub',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: cfg.darkMode ? ThemeMode.dark : ThemeMode.light,
      home: StudioShell(cfg: cfg, onToggleTheme: _toggleTheme),
    );
  }
}

class StudioShell extends StatefulWidget {
  final StudioConfig cfg;
  final VoidCallback onToggleTheme;
  const StudioShell({super.key, required this.cfg, required this.onToggleTheme});

  @override
  State<StudioShell> createState() => _StudioShellState();
}

class _StudioShellState extends State<StudioShell> {
  int _tab = 0;
  bool _sidebarExpanded = true;
  String _contentType = 'VIDEO';
  bool _isAi = false;
  bool _isEditorial = false;
  bool _includesAudio = false;
  bool _seamlessLoop = false;
  Set<String> _selectedPlatforms = {'adobe', 'shutterstock', 'pond5', 'freepik', 'vecteezy'};
  List<File> _pickedFiles = [];
  bool _uploading = false;
  bool _bulkAiBusy = false;
  String _bulkAiText = '✨ Bulk AI Metadata';
  bool _autoUploadOnSelect = true;

  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _kwCtrl = TextEditingController();
  final Map<String, TextEditingController> _secretCtrls = {
    for (final k in ['FIREBASE_URL', 'FIREBASE_SECRET', 'R2_WORKER_URL', 'R2_AUTH_TOKEN', 'TG_BOT_TOKEN', 'TG_CHAT_ID', 'ADOBE_EMAIL', 'ADOBE_PASSWORD', 'ADOBE_GMAIL_USER', 'ADOBE_GMAIL_PASS', 'SHUTTERSTOCK_USER', 'SHUTTERSTOCK_PASSWORD', 'POND5_USER', 'POND5_PASSWORD', 'FREEPIK_EMAIL', 'FREEPIK_PASSWORD', 'VECTEEZY_EMAIL', 'VECTEEZY_PASSWORD', 'VECTEEZY_GMAIL_USER', 'VECTEEZY_GMAIL_PASS'])
      k: TextEditingController(text: k == 'FIREBASE_URL' ? kFirebaseDatabaseUrl : (k == 'R2_WORKER_URL' ? kR2WorkerUrl : '')),
  };

  Map<String, dynamic> _queue = {};
  Map<String, dynamic> _earnings = {};
  bool _scheduleEnabled = true;
  String _scheduleTime = '10:00';
  List<String> _savedGhSecrets = [];
  String _ghSiteFilter = 'all';

  StudioApi get _api => StudioApi(widget.cfg);

  @override
  void initState() {
    super.initState();
    _refresh();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showOpenPopup());
  }

  void _showOpenPopup() {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.asset('assets/icon/app_icon_256.png', width: 72, height: 72)),
          const SizedBox(height: 14),
          const Text('Automation Hub', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text('Unified Microstock Content Studio · Daily 5-File Auto-Sync', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5)),
          const SizedBox(height: 16),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Open Automation Hub'))),
        ]),
      ),
    );
  }

  Future<void> _refresh() async {
    try {
      final q = await _api.fetchQueue();
      final e = await _api.fetchEarnings();
      final s = await _api.fetchScheduleSettings();
      if (mounted) setState(() {
        _queue = q;
        _earnings = e;
        _scheduleEnabled = s['enabled'] == true;
        _scheduleTime = '${s['time'] ?? '10:00'}';
      });
    } catch (_) {}
  }

  void _syncPlatforms() {
    _selectedPlatforms = allowedPlatformsFor(_contentType, _isAi);
  }

  Future<void> _pickFiles() async {
    final res = await FilePicker.platform.pickFiles(allowMultiple: true);
    if (res != null && res.paths.isNotEmpty) {
      final files = res.paths.whereType<String>().map((p) => File(p)).toList();
      setState(() {
        _pickedFiles = files;
        if (files.isNotEmpty) {
          _contentType = detectContentType(files.first.uri.pathSegments.last);
          _syncPlatforms();
        }
      });
      if (_autoUploadOnSelect && _pickedFiles.isNotEmpty && !_uploading) {
        await _enqueue();
      }
    }
  }

  Future<void> _enqueue() async {
    if (_pickedFiles.isEmpty || _selectedPlatforms.isEmpty) return;
    setState(() => _uploading = true);
    try {
      final kw = _kwCtrl.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
      for (final f in _pickedFiles) {
        await _api.uploadAndEnqueue(
          file: f,
          contentType: _contentType,
          targets: _selectedPlatforms.toList(),
          title: _titleCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          keywords: kw,
          isAi: _isAi,
          isEditorial: _isEditorial,
          includesAudio: _includesAudio,
          seamlessLoop: _seamlessLoop,
        );
      }
      setState(() => _pickedFiles = []);
      await _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Queued in Automation Hub!')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final allowed = allowedPlatformsFor(_contentType, _isAi);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Automation Hub · Unified Microstock Content Studio', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _refresh),
          IconButton(icon: Icon(widget.cfg.darkMode ? Icons.light_mode : Icons.dark_mode), onPressed: widget.onToggleTheme),
        ],
      ),
      body: Row(
        children: [
          NavigationRail(
            extended: _sidebarExpanded,
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            leading: IconButton(
              icon: Icon(_sidebarExpanded ? Icons.menu_open : Icons.menu),
              tooltip: 'Toggle Sidebar',
              onPressed: () => setState(() => _sidebarExpanded = !_sidebarExpanded),
            ),
            destinations: const [
              NavigationRailDestination(icon: Icon(Icons.dashboard), label: Text('Dashboard')),
              NavigationRailDestination(icon: Icon(Icons.cloud_upload), label: Text('Upload Queue')),
              NavigationRailDestination(icon: Icon(Icons.calendar_month), label: Text('Schedule')),
              NavigationRailDestination(icon: Icon(Icons.attach_money), label: Text('Earnings')),
              NavigationRailDestination(icon: Icon(Icons.vpn_lock), label: Text('VPN')),
              NavigationRailDestination(icon: Icon(Icons.bolt), label: Text('GitHub')),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: _tab == 0
                ? _buildDashboardTab()
                : (_tab == 1 ? _buildQueueTab(allowed) : (_tab == 2 ? _buildScheduleTab() : (_tab == 3 ? _buildEarningsTab() : (_tab == 4 ? _buildVpnTab() : (_tab == 5 ? _buildGithubTab() : _buildSettingsTab()))))),
          ),
        ],
      ),
    );
  }

  Widget _buildQueueTab(Set<String> allowed) {
    final entries = _queue.entries.toList().reversed.toList()..sort((a, b) => ((b.value is Map && b.value['pinned'] == true) ? 1 : 0).compareTo((a.value is Map && a.value['pinned'] == true) ? 1 : 0));
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
                DropTarget(
                  onDragDone: (d) {
                    final files = d.files.map((xf) => File(xf.path)).toList();
                    if (files.isNotEmpty) {
                      setState(() {
                        _pickedFiles = files;
                        _contentType = detectContentType(files.first.uri.pathSegments.last);
                        _syncPlatforms();
                      });
                    }
                  },
                  child: InkWell(
                    onTap: _pickFiles,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Theme.of(context).colorScheme.primary, width: 1.5),
                      ),
                      child: Column(
                        children: [
                          const Icon(Icons.cloud_upload_outlined, size: 36),
                          const SizedBox(height: 8),
                          Text(_pickedFiles.isEmpty ? 'Drop stock files or click to browse' : '${_pickedFiles.length} file(s) selected: ${_pickedFiles.map((f) => f.uri.pathSegments.last).join(", ")}'),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Content Type', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8, runSpacing: 8,
                  children: kContentTypes.map((ct) => ChoiceChip(
                    label: Text(ct.label),
                    selected: _contentType == ct.id,
                    onSelected: (_) => setState(() { _contentType = ct.id; _syncPlatforms(); }),
                  )).toList(),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  children: [
                    FilterChip(label: const Text('AI Generated'), selected: _isAi, onSelected: (v) => setState(() { _isAi = v; _syncPlatforms(); })),
                    FilterChip(label: const Text('Editorial'), selected: _isEditorial, onSelected: (v) => setState(() => _isEditorial = v)),
                    FilterChip(label: const Text('Has Audio'), selected: _includesAudio, onSelected: (v) => setState(() => _includesAudio = v)),
                    FilterChip(label: const Text('Seamless Loop'), selected: _seamlessLoop, onSelected: (v) => setState(() => _seamlessLoop = v)),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('Target Platforms (Auto-Routed)', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8, runSpacing: 8,
                  children: kPlatforms.map((p) {
                    final ok = allowed.contains(p.id);
                    final sel = ok && _selectedPlatforms.contains(p.id);
                    return FilterChip(
                      avatar: Icon(ok ? (sel ? Icons.check_circle : Icons.circle_outlined) : Icons.lock, size: 16),
                      label: Text(ok ? p.name : '${p.name} (Locked)'),
                      selected: sel,
                      onSelected: ok ? (v) => setState(() { v ? _selectedPlatforms.add(p.id) : _selectedPlatforms.remove(p.id); }) : null,
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.vpn_key, size: 18),
                      label: const Text('🔑 Gemini Multiple API Keys'),
                      onPressed: () async {
                        final cur = await _api.fetchGeminiKeysRaw();
                        final ctrl = TextEditingController(text: cur);
                        if (!mounted) return;
                        await showDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('🔑 Gemini Multiple API Keys'),
                            content: SizedBox(
                              width: 460,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Paste 1 or more official Google AI Studio keys (one per line or comma-separated). Auto-rotates on 429 quota limits.', style: TextStyle(fontSize: 12)),
                                  const SizedBox(height: 10),
                                  TextField(controller: ctrl, maxLines: 5, decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'AIzaSy...key1\nAIzaSy...key2')),
                                ],
                              ),
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                              FilledButton(
                                onPressed: () async {
                                  await _api.saveGeminiKeysRaw(ctrl.text);
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ Gemini API keys saved & synced!')));
                                },
                                child: const Text('Save Keys'),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.auto_awesome, size: 18),
                      label: const Text('✨ Generate AI Metadata (Gemini Flash-Lite)'),
                    onPressed: _pickedFiles.isEmpty ? null : () async {
                      try {
                        final meta = await _api.generateAiMetadata(_pickedFiles.first, _contentType);
                        setState(() {
                          _titleCtrl.text = '${meta['title'] ?? ''}';
                          _descCtrl.text = '${meta['description'] ?? ''}';
                          _kwCtrl.text = '${meta['keywords'] ?? ''}';
                        });
                        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✨ AI Metadata generated!')));
                      } catch (e) {
                        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('AI Error: $e')));
                      }
                    },
                  ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text('⚡ Direct Auto-Upload enabled: pick or drop files to upload straight to R2 & Queue.', style: TextStyle(fontSize: 12)),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _uploading ? null : _enqueue,
                    icon: const Icon(Icons.upload),
                    label: Text(_uploading ? 'Uploading to R2...' : 'Upload to R2 & Add to Queue'),
                  ),
                ),
          const Divider(height: 36),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Live Stock Queue (${entries.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              FilledButton.icon(
                onPressed: (_bulkAiBusy || entries.isEmpty) ? null : () async {
                  final targets = entries.where((e) => '${(e.value as Map)['status'] ?? 'pending'}' == 'pending').toList();
                  final pool = targets.isNotEmpty ? targets : entries;
                  bool hasMeta(Map m) {
                    final t = '${m['title'] ?? ''}'.trim();
                    final rawKw = m['keywords'];
                    final kws = rawKw is List
                        ? rawKw.map((x) => '$x'.trim()).where((x) => x.isNotEmpty).toList()
                        : '$rawKw'.split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
                    return t.isNotEmpty && kws.length >= 5;
                  }
                  final runList = pool.where((e) => !hasMeta(Map<String, dynamic>.from(e.value as Map))).toList();
                  if (runList.isEmpty) {
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('✅ All ${pool.length} item(s) already have metadata — skipped!')));
                    return;
                  }
                  setState(() { _bulkAiBusy = true; _bulkAiText = '✨ AI 0/${runList.length}...'; });
                  int ok = 0;
                  try {
                    for (int i = 0; i < runList.length; i++) {
                      if (mounted) setState(() => _bulkAiText = '✨ AI ${i + 1}/${runList.length}...');
                      final e = runList[i];
                      final success = await _api.generateAiMetadataForQueueItem(e.key, Map<String, dynamic>.from(e.value as Map));
                      if (success) ok++;
                    }
                    _refresh();
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('✨ Bulk AI Metadata updated $ok/${runList.length} item(s)')));
                  } catch (err) {
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('AI error: $err')));
                  } finally {
                    if (mounted) setState(() { _bulkAiBusy = false; _bulkAiText = '✨ Bulk AI Metadata'; });
                  }
                },
                icon: const Icon(Icons.auto_awesome, size: 16),
                label: Text(_bulkAiText),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (entries.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('No items in queue yet.'))
          else
            ...entries.map((entry) {
              final id = entry.key;
              final item = Map<String, dynamic>.from(entry.value as Map);
              final status = '${item['status'] ?? 'pending'}';
              final isPinned = item['pinned'] == true;
              final targets = (item['targets'] as List?)?.join(', ') ?? '';
              return Card(
                child: ListTile(
                  leading: (() {
                    final thumb = (item['previewUrl']?.toString().isNotEmpty == true)
                        ? item['previewUrl'].toString()
                        : ((item['uiThumbUrl']?.toString().isNotEmpty == true)
                            ? item['uiThumbUrl'].toString()
                            : ((item['fileUrl']?.toString().toLowerCase().endsWith('.jpg') == true || item['fileUrl']?.toString().toLowerCase().endsWith('.png') == true || item['fileUrl']?.toString().toLowerCase().endsWith('.webp') == true) ? item['fileUrl'].toString() : ''));
                    final fLower = (item['fileName']?.toString() ?? item['fileUrl']?.toString() ?? '').toLowerCase();
                    final isVid = fLower.endsWith('.mp4') || fLower.endsWith('.mov') || fLower.endsWith('.webm') || fLower.endsWith('.m4v');
                    final isAud = fLower.endsWith('.mp3') || fLower.endsWith('.wav') || fLower.endsWith('.ogg') || fLower.endsWith('.flac') || fLower.endsWith('.m4a') || fLower.endsWith('.aac');
                    if (thumb.isNotEmpty) {
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(thumb, width: 48, height: 48, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Icon(isVid ? Icons.videocam : (isAud ? Icons.audiotrack : Icons.insert_drive_file))),
                      );
                    }
                    return CircleAvatar(child: Icon(isVid ? Icons.videocam : (isAud ? Icons.audiotrack : Icons.insert_drive_file), size: 20));
                  })(),
                  title: Text('${item['title'] ?? item['fileName'] ?? id}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text((() {
                    final fmt = (item['fileFormat']?.toString().isNotEmpty == true)
                        ? item['fileFormat'].toString()
                        : ((item['fileName']?.toString().contains('.') == true) ? item['fileName'].toString().split('.').last.toUpperCase() : '');
                    final ab = item['artboardSize']?.toString() ?? '';
                    final szRaw = int.tryParse('${item['fileSize'] ?? ''}') ?? 0;
                    final sz = szRaw > 0
                        ? (szRaw >= 1048576 ? '${(szRaw / 1048576).toStringAsFixed(2)} MB' : '${(szRaw / 1024).toStringAsFixed(1)} KB')
                        : '';
                    final details = [if (fmt.isNotEmpty) fmt, if (ab.isNotEmpty) ab, if (sz.isNotEmpty) sz].join(' · ');
                    final baseLine = '${isPinned ? '📌 PINNED · ' : ''}${item['contentType'] ?? ''} · $status · [$targets]';
                    return details.isNotEmpty ? '$baseLine\n$details' : baseLine;
                  })()),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (((item['fileName']?.toString() ?? item['fileUrl']?.toString() ?? '').toLowerCase()).contains(RegExp(r'\.(mp4|mov|webm|m4v|mp3|wav|ogg|flac|m4a|aac)$')) && (item['fileUrl']?.toString().isNotEmpty == true))
                        IconButton(
                          tooltip: 'Play Video / Audio',
                          icon: const Icon(Icons.play_circle_filled, color: Color(0xFFFFAB00)),
                          onPressed: () async {
                            final mediaUrl = item['fileUrl'].toString();
                            try {
                              if (Platform.isWindows) {
                                await Process.run('cmd', ['/c', 'start', '', mediaUrl]);
                              } else if (Platform.isMacOS) {
                                await Process.run('open', [mediaUrl]);
                              } else {
                                await Process.run('xdg-open', [mediaUrl]);
                              }
                            } catch (_) {}
                          },
                        ),
                      if (status == 'pending') IconButton(tooltip: isPinned ? 'Unpin' : 'Pin to next run', icon: Icon(isPinned ? Icons.push_pin : Icons.push_pin_outlined, color: isPinned ? const Color(0xFFFFAB00) : null), onPressed: () async { await _api.togglePinQueueItem(id, !isPinned); _refresh(); }),
                      if (status.contains('fail')) IconButton(icon: const Icon(Icons.replay), onPressed: () async { await _api.retryQueueItem(id); _refresh(); }),
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Delete Permanently?'),
                              content: Text('Delete "${item['title'] ?? item['fileName'] ?? id}" from both Cloudflare R2 Storage and Firebase Queue?'),
                              actions: [
                                TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
                                FilledButton(
                                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white),
                                  onPressed: () => Navigator.of(ctx).pop(true),
                                  child: const Text('Delete from R2 & Firebase'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await _api.deleteQueueItem(
                              id,
                              fileUrl: item['fileUrl']?.toString(),
                              r2Key: item['r2Key']?.toString(),
                              previewUrl: item['previewUrl']?.toString(),
                              uiThumbUrl: item['uiThumbUrl']?.toString(),
                            );
                            _refresh();
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Deleted from R2 & Firebase')));
                          }
                        },
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildDashboardTab() {
    final total = (_earnings['summary']?['totalAvailableBalance'] ?? 0).toDouble();
    final adobe = (_earnings['adobe']?['available'] ?? 0).toDouble();
    final ss = (_earnings['shutterstock']?['unpaid'] ?? 0).toDouble();
    final p5 = (_earnings['pond5']?['balance'] ?? 0).toDouble();
    final fp = (_earnings['freepik']?['balance'] ?? 0).toDouble();
    final vz = (_earnings['vecteezy']?['balance'] ?? 0).toDouble();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(colors: [Color(0xFF211D12), Color(0xFF3A2F15)]),
              border: Border.all(color: const Color(0x48FFD400)),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 18,
              runSpacing: 14,
              children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('TOTAL AVAILABLE BALANCE (ALL PLATFORMS)', style: TextStyle(color: Color(0xFFE8DEC3), fontSize: 11.5, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text('\$${total.toStringAsFixed(2)}', style: const TextStyle(color: Color(0xFFFFD400), fontSize: 34, fontWeight: FontWeight.w900)),
                ]),
                StreamBuilder<DateTime>(
                  stream: Stream.periodic(const Duration(seconds: 1), (_) => DateTime.now().toUtc().add(const Duration(hours: 6))),
                  builder: (_, snap) {
                    final nowBdt = snap.data ?? DateTime.now().toUtc().add(const Duration(hours: 6));
                    final parts = _scheduleTime.split(':');
                    final th = int.tryParse(parts[0]) ?? 10;
                    final tm = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
                    var target = DateTime.utc(nowBdt.year, nowBdt.month, nowBdt.day, th, tm);
                    if (!target.isAfter(nowBdt)) target = target.add(const Duration(days: 1));
                    final diff = target.difference(nowBdt);
                    final hh = diff.inHours.toString().padLeft(2, '0');
                    final mm = (diff.inMinutes % 60).toString().padLeft(2, '0');
                    final ss = (diff.inSeconds % 60).toString().padLeft(2, '0');
                    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                        decoration: BoxDecoration(
                          gradient: _scheduleEnabled ? const LinearGradient(colors: [Color(0xFFFFD400), Color(0xFFFFAB00)]) : null,
                          color: _scheduleEnabled ? null : const Color(0x28FFD400),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          _scheduleEnabled ? '⏳ ${hh}h ${mm}m ${ss}s' : '⏸ Schedule OFF',
                          style: TextStyle(color: _scheduleEnabled ? const Color(0xFF211D12) : const Color(0xFFFFD400), fontWeight: FontWeight.w900, fontSize: 12.5),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Switch(
                          value: _scheduleEnabled,
                          activeColor: const Color(0xFFFFD400),
                          onChanged: (v) async {
                            setState(() => _scheduleEnabled = v);
                            await _api.saveScheduleSettings(enabled: v);
                          },
                        ),
                        TextButton(
                          onPressed: _scheduleEnabled ? () async {
                            final picked = await showTimePicker(context: context, initialTime: TimeOfDay(hour: th, minute: tm));
                            if (picked != null) {
                              final hhmm = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                              setState(() => _scheduleTime = hhmm);
                              await _api.saveScheduleSettings(time: hhmm);
                            }
                          } : null,
                          child: Text('$_scheduleTime BDT', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                        ),
                      ]),
                    ]);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 14, runSpacing: 14,
            children: [
              _statCard('Adobe Stock', '\$${adobe.toStringAsFixed(2)}', accent: const Color(0xFFFFAB00)),
              _statCard('Shutterstock', '\$${ss.toStringAsFixed(2)}', accent: const Color(0xFFEF4444)),
              _statCard('Pond5', '\$${p5.toStringAsFixed(2)}', accent: const Color(0xFFFF8A00)),
              _statCard('Freepik', '\$${fp.toStringAsFixed(2)}', accent: const Color(0xFF0EA5E9)),
              _statCard('Vecteezy', '\$${vz.toStringAsFixed(2)}', accent: const Color(0xFFF59E0B)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildScheduleTab() {
    final pending = _queue.entries.where((e) => '${(e.value as Map)['status'] ?? 'pending'}' == 'pending').toList();
    return ListView.builder(
      padding: const EdgeInsets.all(24),
      itemCount: pending.length + 1,
      itemBuilder: (_, idx) {
        if (idx == 0) {
          return Card(
            margin: const EdgeInsets.only(bottom: 14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_scheduleEnabled ? 'Daily Auto-Schedule: ON ($_scheduleTime BDT)' : 'Daily Auto-Schedule: OFF (Manual runs only)',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(_scheduleEnabled ? 'Scheduled GitHub Actions runs are active with 0-15m natural jitter.' : 'Scheduled runs will be skipped automatically until turned back ON.',
                            style: const TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _scheduleEnabled ? () async {
                      final parts = _scheduleTime.split(':');
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay(hour: int.tryParse(parts[0]) ?? 10, minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0),
                      );
                      if (picked != null) {
                        final hhmm = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                        setState(() => _scheduleTime = hhmm);
                        await _api.saveScheduleSettings(time: hhmm);
                      }
                    } : null,
                    icon: const Icon(Icons.schedule, size: 18),
                    label: Text('$_scheduleTime BDT'),
                  ),
                  const SizedBox(width: 8),
                  Switch(
                    value: _scheduleEnabled,
                    onChanged: (v) async {
                      setState(() => _scheduleEnabled = v);
                      await _api.saveScheduleSettings(enabled: v);
                    },
                  ),
                ],
              ),
            ),
          );
        }
        final entry = pending[idx - 1];
        final item = Map<String, dynamic>.from(entry.value as Map);
        final dayOffset = (idx - 1) ~/ 5;
        final autoDate = DateTime.now().add(Duration(days: dayOffset)).toIso8601String().substring(0, 10);
        final sched = '${item['scheduledDate'] ?? ''}'.isNotEmpty ? '${item['scheduledDate']}'.substring(0, 10) : autoDate;
        return Card(
          child: ListTile(
            leading: const Icon(Icons.event),
            title: Text('${item['title'] ?? item['fileName'] ?? entry.key}'),
            subtitle: Text('$sched · 10:00 AM BDT · ${item['contentType'] ?? ''}'),
          ),
        );
      },
    );
  }

  Widget _buildEarningsTab() {
    final total = (_earnings['summary']?['totalAvailableBalance'] ?? 0).toDouble();
    final siteMap = <String, double>{
      'Adobe Stock': (_earnings['adobe']?['yearlyEarnings'] ?? _earnings['adobe']?['available'] ?? 0).toDouble(),
      'Shutterstock': (_earnings['shutterstock']?['lifetimeTotal'] ?? _earnings['shutterstock']?['unpaid'] ?? 0).toDouble(),
      'Pond5': (_earnings['pond5']?['totalSales'] ?? _earnings['pond5']?['balance'] ?? 0).toDouble(),
      'Freepik': (_earnings['freepik']?['totalEarnings'] ?? 0).toDouble(),
      'Vecteezy': (_earnings['vecteezy']?['totalEarnings'] ?? 0).toDouble(),
    };
    final ctRaw = (_earnings['byContentType'] as Map?) ?? {};
    final ctMap = <String, double>{
      for (final ct in kContentTypes) ct.label: ((ctRaw[ct.id] as Map?)?['amount'] ?? 0).toDouble(),
    };
    final siteSum = siteMap.values.fold(0.0, (a, b) => a + b);
    final ctSum = ctMap.values.fold(0.0, (a, b) => a + b);

    Widget barRow(String label, double val, double sum) {
      final frac = sum > 0 ? (val / sum).clamp(0.0, 1.0) : 0.0;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(label, style: const TextStyle(fontWeight: FontWeight.w600)), Text('\$${val.toStringAsFixed(2)} (${(frac * 100).toStringAsFixed(1)}%)')]),
          const SizedBox(height: 5),
          LinearProgressIndicator(value: frac, minHeight: 8, borderRadius: BorderRadius.circular(8)),
        ]),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 14, runSpacing: 14, children: [
          _statCard('Total Available', '\$${total.toStringAsFixed(2)}'),
          _statCard('Total Site Revenue', '\$${siteSum.toStringAsFixed(2)}'),
        ]),
        const SizedBox(height: 20),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Earnings by Platform', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            ...siteMap.entries.map((e) => barRow(e.key, e.value, siteSum)),
          ])))),
          const SizedBox(width: 16),
          Expanded(child: Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Earnings by Content Type', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            ...ctMap.entries.map((e) => barRow(e.key, e.value, ctSum)),
          ])))),
        ]),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Builder(builder: (_) {
                final ps = (_earnings['portfolioStatus']?['totals'] as Map?) ?? {};
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Wrap(spacing: 10, runSpacing: 6, children: [
                    Chip(label: Text('✅ Approved: ${ps['approved'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.w800))),
                    Chip(label: Text('⏳ Pending: ${ps['pending'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.w800))),
                    Chip(label: Text('❌ Rejected: ${ps['rejected'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.w800))),
                  ]),
                );
              }),
              const Text('🛒 Live Recent Sales (With Thumbnails)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              if (((_earnings['recentSales'] as List?) ?? []).isEmpty)
                const Text('Run Earnings Sync to load live sold items with thumbnails.', style: TextStyle(fontSize: 12))
              else
                ...((_earnings['recentSales'] as List).take(25).map((raw) {
                  final r = Map<String, dynamic>.from(raw as Map);
                  final thumb = '${r['thumbUrl'] ?? ''}'.trim();
                  final amt = (r['amount'] ?? 0).toDouble();
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(vertical: 4),
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: thumb.startsWith('http')
                          ? Image.network(thumb, width: 48, height: 48, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox(width: 48, height: 48, child: Icon(Icons.image)))
                          : const SizedBox(width: 48, height: 48, child: Icon(Icons.shopping_bag_outlined)),
                    ),
                    title: Text('${r['title'] ?? r['itemId'] ?? 'Sold Item'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${r['platform'] ?? ''} · ${r['mediaType'] ?? 'ASSET'} · ${r['date'] ?? ''}${'${r['country'] ?? ''}'.isNotEmpty ? ' · ${r['country']}' : ''}'),
                    trailing: Text('\$${amt.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  );
                })),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _statCard(String label, String val, {Color accent = const Color(0xFFFFAB00)}) => Container(
    width: 220,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [accent.withValues(alpha: 0.14), Theme.of(context).colorScheme.surface],
      ),
      border: Border(top: BorderSide(color: accent, width: 3.5), left: BorderSide(color: accent.withValues(alpha: 0.25)), right: BorderSide(color: accent.withValues(alpha: 0.25)), bottom: BorderSide(color: accent.withValues(alpha: 0.25))),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      Text(val, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: accent)),
    ]),
  );

  Widget _buildVpnTab() {
    String mode = 'none';
    final nameCtrl = TextEditingController();
    final cfgCtrl = TextEditingController();
    final userCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final proxySrvCtrl = TextEditingController();
    final proxyUserCtrl = TextEditingController();
    final proxyPassCtrl = TextEditingController();
    bool keepProxy = false;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('VPN Tunnel (OpenVPN / WireGuard)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: mode,
            decoration: const InputDecoration(labelText: 'Tunnel Mode', border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: 'none', child: Text('Off (Direct)')),
              DropdownMenuItem(value: 'openvpn', child: Text('OpenVPN (.ovpn)')),
              DropdownMenuItem(value: 'wireguard', child: Text('WireGuard (.conf)')),
            ],
            onChanged: (v) { if (v != null) mode = v; },
          ),
          const SizedBox(height: 10),
          TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Profile Name', border: OutlineInputBorder())),
          const SizedBox(height: 10),
          TextField(controller: cfgCtrl, maxLines: 5, decoration: const InputDecoration(labelText: 'Paste .ovpn / .conf Config', border: OutlineInputBorder())),
          const SizedBox(height: 10),
          TextField(controller: userCtrl, decoration: const InputDecoration(labelText: 'Username (OpenVPN optional)', border: OutlineInputBorder())),
          const SizedBox(height: 10),
          TextField(controller: passCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Password (OpenVPN optional)', border: OutlineInputBorder())),
          const Divider(height: 28),
          const Text('HTTP Proxy Settings', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          TextField(controller: proxySrvCtrl, decoration: const InputDecoration(labelText: 'Proxy Server (host:port)', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: proxyUserCtrl, decoration: const InputDecoration(labelText: 'Proxy Username (optional)', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: proxyPassCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Proxy Password (optional)', border: OutlineInputBorder())),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: FilledButton(
              onPressed: () async {
                final pid = 'prof_${DateTime.now().millisecondsSinceEpoch}';
                if (cfgCtrl.text.trim().isNotEmpty) {
                  await _api.saveVpnProfile(pid, {'name': nameCtrl.text.trim().isEmpty ? pid : nameCtrl.text.trim(), 'type': mode == 'wireguard' ? 'wireguard' : 'openvpn', 'config': cfgCtrl.text.trim(), 'username': userCtrl.text.trim(), 'password': passCtrl.text.trim()});
                  await _api.saveVpnMode(mode, pid, keepProxy: keepProxy, proxy: {'server': proxySrvCtrl.text.trim(), 'username': proxyUserCtrl.text.trim(), 'password': proxyPassCtrl.text.trim()});
                } else {
                  await _api.saveVpnMode(mode, null, keepProxy: keepProxy, proxy: {'server': proxySrvCtrl.text.trim(), 'username': proxyUserCtrl.text.trim(), 'password': proxyPassCtrl.text.trim()});
                }
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('VPN saved to Firebase!')));
              },
              child: const Text('Save VPN to Firebase'),
            )),
            const SizedBox(width: 10),
            OutlinedButton(onPressed: () => _api.triggerGithubWorkflow('stock-automation.yml', {'run_mode': 'vpn_test'}), child: const Text('Test VPN')),
          ]),
        ]),
      ),
    );
  }

  Widget _buildGithubTab() {
    final repoCtrl = TextEditingController(text: widget.cfg.ghRepo);
    final tokCtrl = TextEditingController(text: widget.cfg.ghToken);
    Future<void> runWf(String file, Map<String, dynamic> inputs) async {
      try {
        await _api.triggerGithubWorkflow(file, inputs);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Triggered $file!')));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('GitHub Actions Control', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextField(controller: repoCtrl, decoration: const InputDecoration(labelText: 'GitHub Repo (owner/repo)', border: OutlineInputBorder())),
          const SizedBox(height: 10),
          TextField(controller: tokCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'GitHub PAT Token', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: () async { widget.cfg.ghRepo = repoCtrl.text.trim(); widget.cfg.ghToken = tokCtrl.text.trim(); await widget.cfg.save(); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('GitHub config saved!'))); }, child: const Text('Save GitHub Config')),
          const SizedBox(height: 16),
          FilledButton.icon(onPressed: () => runWf('stock-automation.yml', {'max_files': '5', 'force_run': 'true'}), icon: const Icon(Icons.rocket_launch), label: const Text('Run Upload Automation Now (5 Files)')),
          const SizedBox(height: 10),
          FilledButton.icon(onPressed: () => runWf('stock-earnings.yml', {}), icon: const Icon(Icons.attach_money), label: const Text('Sync Live Earnings Now')),
          const Divider(height: 32),
          const Text('Push Repository Secrets to GitHub (SealedBox Encrypted)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          ..._secretCtrls.entries.map((e) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              controller: e.value,
              obscureText: e.key.contains('PASS') || e.key.contains('TOKEN') || e.key.contains('SECRET'),
              decoration: InputDecoration(labelText: e.key, border: const OutlineInputBorder(), isDense: true),
            ),
          )),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () async {
              try {
                final map = {for (final e in _secretCtrls.entries) if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim()};
                if (map.isEmpty) return;
                final count = await _api.pushGithubSecrets(map);
                for (final e in _secretCtrls.entries) {
                  if (e.key.contains('PASS') || e.key.contains('TOKEN') || e.key.contains('SECRET')) e.value.clear();
                }
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Encrypted & pushed $count secret(s) to GitHub!')));
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Secret push error: $e')));
              }
            },
            icon: const Icon(Icons.lock),
            label: const Text('Encrypt & Push Filled Secrets to GitHub'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.cookie_outlined, size: 18),
            label: const Text('🔐 Import Session Cookies (Cookie-Editor JSON)'),
            onPressed: () async {
              String site = 'shutterstock';
              final ctrl = TextEditingController();
              await showDialog(
                context: context,
                builder: (ctx) => StatefulBuilder(
                  builder: (ctx, setS) => AlertDialog(
                    title: const Text('🔐 Import Own Session Cookies'),
                    content: SizedBox(
                      width: 480,
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        DropdownButton<String>(
                          value: site,
                          isExpanded: true,
                          items: const [
                            DropdownMenuItem(value: 'shutterstock', child: Text('Shutterstock')),
                            DropdownMenuItem(value: 'adobe', child: Text('Adobe Stock')),
                            DropdownMenuItem(value: 'freepik', child: Text('Freepik / Magnific')),
                            DropdownMenuItem(value: 'pond5', child: Text('Pond5')),
                            DropdownMenuItem(value: 'vecteezy', child: Text('Vecteezy')),
                          ],
                          onChanged: (v) { if (v != null) setS(() => site = v); },
                        ),
                        const SizedBox(height: 8),
                        TextField(controller: ctrl, maxLines: 6, decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'Paste Cookie-Editor JSON array here...')),
                      ]),
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                      FilledButton(
                        onPressed: () async {
                          try {
                            final n = await _api.saveImportedSession(site, ctrl.text.trim());
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('✅ Imported $n cookies for ${site.toUpperCase()}!')));
                          } catch (e) {
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Import error: $e')));
                          }
                        },
                        child: const Text('Save & Import'),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          Row(children: [
            const Text('Saved Repository Secrets', style: TextStyle(fontWeight: FontWeight.w700)),
            const Spacer(),
            TextButton.icon(
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Load Saved Secrets'),
              onPressed: () async {
                try {
                  final list = await _api.listGithubSecrets();
                  if (mounted) setState(() => _savedGhSecrets = list);
                } catch (e) {
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Load error: $e')));
                }
              },
            ),
          ]),
          if (_savedGhSecrets.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: _savedGhSecrets.map((name) => InputChip(
                label: Text(name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                deleteIcon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
                onDeleted: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text('Delete $name?'),
                      content: Text('Permanently delete GitHub Secret "$name"?'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
                      ],
                    ),
                  );
                  if (ok == true) {
                    try {
                      await _api.deleteGithubSecret(name);
                      if (mounted) {
                        setState(() => _savedGhSecrets.remove(name));
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('🗑️ Deleted secret: $name')));
                      }
                    } catch (e) {
                      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete error: $e')));
                    }
                  }
                },
              )).toList(),
            ),
        ]),
      ),
    );
  }

  Widget _buildSettingsTab() {
    final fbCtrl = TextEditingController(text: widget.cfg.firebaseUrl);
    final secCtrl = TextEditingController(text: widget.cfg.firebaseSecret);
    final r2Ctrl = TextEditingController(text: widget.cfg.r2Url);
    final tokCtrl = TextEditingController(text: widget.cfg.r2Token);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          children: [
            TextField(controller: fbCtrl, decoration: const InputDecoration(labelText: 'Firebase RTDB URL', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: secCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Firebase Secret', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: r2Ctrl, decoration: const InputDecoration(labelText: 'R2 Worker URL', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: tokCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'R2 X-Auth-Token', border: OutlineInputBorder())),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                widget.cfg.firebaseUrl = fbCtrl.text.trim();
                widget.cfg.firebaseSecret = secCtrl.text.trim();
                widget.cfg.r2Url = r2Ctrl.text.trim();
                widget.cfg.r2Token = tokCtrl.text.trim();
                await widget.cfg.save();
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Settings saved!')));
              },
              child: const Text('Save Settings'),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/github_service.dart';
import '../services/r2_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';
import 'compose_panel.dart';
import 'contacts_panel.dart';
import 'file_queue_panel.dart';
import 'logs_panel.dart';
import 'settings_panel.dart';

class HomeShell extends StatefulWidget {
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;

  const HomeShell({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;
  bool _syncing = false;
  EmailQueue _queue = EmailQueue();
  List<SavedContact> _contacts = [];
  List<SendLogEntry> _history = [];
  List<Map<String, dynamic>> _workflowRuns = [];
  String? _syncError;

  static const _navItems = [
    (label: 'Compose Mail', icon: Icons.mail_outline_rounded, section: 'AUTOMATION'),
    (label: 'File Queue', icon: Icons.cloud_upload_outlined, section: 'AUTOMATION'),
    (label: 'Contacts', icon: Icons.group_outlined, section: 'DIRECTORY'),
    (label: 'Logs & Runs', icon: Icons.history_outlined, section: 'DIRECTORY'),
    (label: 'Settings', icon: Icons.settings_outlined, section: 'SYSTEM'),
  ];

  @override
  void initState() {
    super.initState();
    _syncFromGitHub();
  }

  @override
  void didUpdateWidget(covariant HomeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final repoChanged = oldWidget.settings.githubOwner != widget.settings.githubOwner ||
        oldWidget.settings.githubRepo != widget.settings.githubRepo ||
        oldWidget.settings.githubToken != widget.settings.githubToken;
    if (repoChanged && widget.settings.isGitHubConfigured) {
      _syncFromGitHub();
    }
  }

  Future<void> _syncFromGitHub() async {
    setState(() {
      _syncing = true;
      _syncError = null;
    });
    try {
      const r2 = R2Service();
      final ghRunsFuture = widget.settings.isGitHubConfigured
          ? GitHubService(widget.settings).fetchWorkflowRuns().catchError((_) => <Map<String, dynamic>>[])
          : Future.value(<Map<String, dynamic>>[]);
      final results = await Future.wait([
        r2.fetchQueue(),
        r2.fetchContacts(),
        r2.fetchHistory(),
        ghRunsFuture,
      ]);
      if (!mounted) return;
      setState(() {
        _queue = results[0] as EmailQueue;
        _contacts = results[1] as List<SavedContact>;
        _history = results[2] as List<SendLogEntry>;
        _workflowRuns = results[3] as List<Map<String, dynamic>>;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _syncError = e.toString());
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  int get _totalQueuedBytes =>
      _queue.files.fold<int>(0, (sum, f) => sum + f.sizeBytes);

  Widget _buildSidebar(BuildContext context, bool night, {bool inDrawer = false}) {
    final brand = night ? AppColors.brandDark : AppColors.brandLight;
    final muted = night ? AppColors.nightMuted : AppColors.dayMuted;

    Widget sectionLabel(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Text(
            t,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
              color: muted,
            ),
          ),
        );

    Widget navTile(int i) {
      final item = _navItems[i];
      final active = i == _selectedIndex;
      final pillBg = active
          ? (night ? AppColors.nightBrandTint : AppColors.dayBrandTint)
          : Colors.transparent;
      final fg = active
          ? brand
          : (night ? AppColors.nightSideText : AppColors.daySideText);

      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        child: Material(
          color: pillBg,
          borderRadius: BorderRadius.circular(11),
          child: InkWell(
            borderRadius: BorderRadius.circular(11),
            onTap: () {
              setState(() => _selectedIndex = i);
              if (inDrawer) Navigator.pop(context);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                children: [
                  Container(
                    width: 31,
                    height: 31,
                    decoration: BoxDecoration(
                      color: active
                          ? Colors.transparent
                          : (night ? AppColors.nightSide2 : AppColors.daySoft),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(item.icon, size: 15, color: fg),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      item.label,
                      style: TextStyle(
                        color: fg,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  if (i == 1 && _queue.files.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: brand,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${_queue.files.length}',
                        style: const TextStyle(color: Colors.white, fontSize: 11),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: 260,
      color: night ? AppColors.nightSide : AppColors.daySide,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: brand,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Gmail Auto',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'Automated mail manager',
                          style: TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: SizedBox(
                height: 44,
                child: ElevatedButton.icon(
                  onPressed: () {
                    setState(() => _selectedIndex = 1);
                    if (inDrawer) Navigator.pop(context);
                  },
                  icon: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.22),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.add, size: 16),
                  ),
                  label: const Text('Upload Files',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: brand,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  sectionLabel('AUTOMATION'),
                  navTile(0),
                  navTile(1),
                  sectionLabel('DIRECTORY'),
                  navTile(2),
                  navTile(3),
                  sectionLabel('SYSTEM'),
                  navTile(4),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: QueueStatusCard(
                queuedCount: _queue.files.length,
                maxCount: 6,
                totalBytes: _totalQueuedBytes,
                onTap: () {
                  setState(() => _selectedIndex = 1);
                  if (inDrawer) Navigator.pop(context);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Text(
                widget.settings.isGitHubConfigured
                    ? '${widget.settings.githubOwner}/${widget.settings.githubRepo}'
                    : 'Not connected to GitHub',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: muted),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopbar(BuildContext context, bool night) {
    final wide = MediaQuery.of(context).size.width >= 900;
    final narrow = MediaQuery.of(context).size.width < 600;
    final muted = night ? AppColors.nightMuted : AppColors.dayMuted;
    final brand = night ? AppColors.brandDark : AppColors.brandLight;

    return SafeArea(
      bottom: false,
      child: Container(
        height: 68,
        decoration: BoxDecoration(
          color: night ? AppColors.nightPanel : Colors.white,
          border: Border(
            bottom: BorderSide(color: night ? AppColors.nightLine : AppColors.dayLine),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            if (!wide)
              Builder(
                builder: (c) => IconButton(
                  icon: const Icon(Icons.menu),
                  onPressed: () => Scaffold.of(c).openDrawer(),
                ),
              ),
            Expanded(
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: night ? AppColors.nightSide2 : AppColors.daySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(_navItems[_selectedIndex].icon, size: 18, color: brand),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _navItems[_selectedIndex].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                      ),
                    ),
                    if (!narrow)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: night ? AppColors.nightHover : Colors.white,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: night ? AppColors.nightLine : AppColors.dayLine,
                          ),
                        ),
                        child: Text(
                          'External Cron Ready',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: night ? AppColors.okDark : AppColors.okLight,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: night ? 'Day mode' : 'Night mode',
              icon: Icon(night ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
              onPressed: () => widget.onSettingsChanged(
                widget.settings.copyWith(darkMode: !widget.settings.darkMode),
              ),
            ),
            if (_syncing)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              IconButton(
                tooltip: 'Refresh from GitHub',
                icon: const Icon(Icons.refresh_outlined),
                onPressed: _syncFromGitHub,
              ),
            if (!narrow) ...[
              Container(
                width: 1,
                height: 26,
                color: night ? AppColors.nightLine : AppColors.dayLine,
                margin: const EdgeInsets.symmetric(horizontal: 8),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: () => setState(() => _selectedIndex = 4),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(6, 4, 12, 4),
                  decoration: BoxDecoration(
                    color: night ? AppColors.nightSide2 : AppColors.daySoft,
                    border: Border.all(
                      color: night ? AppColors.nightLine : AppColors.dayLine,
                    ),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 15,
                        backgroundColor: brand.withOpacity(0.16),
                        child: Icon(Icons.lock_outline, size: 15, color: brand),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.settings.isGitHubConfigured
                                ? widget.settings.githubRepo
                                : 'Setup Repo',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                          ),
                          Text(
                            'R2 Locked',
                            style: TextStyle(fontSize: 10, color: muted),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildActivePanel() {
    switch (_selectedIndex) {
      case 0:
        return ComposePanel(
          settings: widget.settings,
          queue: _queue,
          contacts: _contacts,
          onQueueUpdated: (q) => setState(() => _queue = q),
          onRefreshRequested: _syncFromGitHub,
          onOpenFileQueue: () => setState(() => _selectedIndex = 1),
        );
      case 1:
        return FileQueuePanel(
          settings: widget.settings,
          queue: _queue,
          onQueueUpdated: (q) => setState(() => _queue = q),
        );
      case 2:
        return ContactsPanel(
          settings: widget.settings,
          contacts: _contacts,
          onContactsUpdated: (c) => setState(() => _contacts = c),
        );
      case 3:
        return LogsPanel(
          history: _history,
          workflowRuns: _workflowRuns,
          onRefresh: _syncFromGitHub,
        );
      default:
        return SettingsPanel(
          settings: widget.settings,
          onSave: widget.onSettingsChanged,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final night = Theme.of(context).brightness == Brightness.dark;
    final wide = MediaQuery.of(context).size.width >= 900;

    return Scaffold(
      drawer: wide
          ? null
          : Drawer(child: _buildSidebar(context, night, inDrawer: true)),
      floatingActionButton: wide
          ? null
          : FloatingActionButton(
              onPressed: () => setState(() => _selectedIndex = 1),
              child: const Icon(Icons.cloud_upload_outlined),
            ),
      body: Row(
        children: [
          if (wide) _buildSidebar(context, night),
          Expanded(
            child: Column(
              children: [
                _buildTopbar(context, night),
                if (_syncError != null)
                  Container(
                    width: double.infinity,
                    color: Theme.of(context).colorScheme.error.withOpacity(0.14),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline,
                            color: Theme.of(context).colorScheme.error, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _syncError!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error, fontSize: 13),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () => setState(() => _syncError = null),
                        ),
                      ],
                    ),
                  ),
                Expanded(child: _buildActivePanel()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

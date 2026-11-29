import 'package:flutter/material.dart';
import '../models/models.dart';

class SettingsPanel extends StatefulWidget {
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSave;

  const SettingsPanel({
    super.key,
    required this.settings,
    required this.onSave,
  });

  @override
  State<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<SettingsPanel> {
  late TextEditingController _ownerCtrl;
  late TextEditingController _repoCtrl;
  late TextEditingController _branchCtrl;
  late TextEditingController _tokenCtrl;
  late bool _darkMode;
  bool _obscureToken = true;

  @override
  void initState() {
    super.initState();
    _ownerCtrl = TextEditingController(text: widget.settings.githubOwner);
    _repoCtrl = TextEditingController(text: widget.settings.githubRepo);
    _branchCtrl = TextEditingController(text: widget.settings.githubBranch);
    _tokenCtrl = TextEditingController(text: widget.settings.githubToken);
    _darkMode = widget.settings.darkMode;
  }

  @override
  void dispose() {
    _ownerCtrl.dispose();
    _repoCtrl.dispose();
    _branchCtrl.dispose();
    _tokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final updated = widget.settings.copyWith(
      githubOwner: _ownerCtrl.text.trim(),
      githubRepo: _repoCtrl.text.trim(),
      githubBranch: _branchCtrl.text.trim().isEmpty ? 'main' : _branchCtrl.text.trim(),
      githubToken: _tokenCtrl.text.trim(),
      darkMode: _darkMode,
    );
    await widget.onSave(updated);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Settings saved locally.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'GitHub Repository Connection',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _ownerCtrl,
                    decoration: const InputDecoration(
                      labelText: 'GitHub Username / Owner',
                      hintText: 'e.g. your-username',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _repoCtrl,
                    decoration: const InputDecoration(
                      labelText: 'GitHub Repository Name',
                      hintText: 'e.g. gmail-automation-suite',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _branchCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Branch',
                      hintText: 'main',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _tokenCtrl,
                    obscureText: _obscureToken,
                    decoration: InputDecoration(
                      labelText: 'GitHub Personal Access Token (repo + workflow scope)',
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureToken ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setState(() => _obscureToken = !_obscureToken),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: cs.outline),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.lock_outline_rounded, size: 18, color: cs.secondary),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Cloud Storage Gateway: Connected & Locked',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Dark Gray Theme'),
                    subtitle: const Text('Toggle between Dark Gray and Light Gray UI'),
                    value: _darkMode,
                    onChanged: (v) => setState(() => _darkMode = v),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _save,
                      icon: const Icon(Icons.check_circle_outline_rounded),
                      label: const Text('Save Settings'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/github_service.dart';
import '../services/r2_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

class ComposePanel extends StatefulWidget {
  final AppSettings settings;
  final EmailQueue queue;
  final List<SavedContact> contacts;
  final ValueChanged<EmailQueue> onQueueUpdated;
  final Future<void> Function() onRefreshRequested;
  final VoidCallback onOpenFileQueue;

  const ComposePanel({
    super.key,
    required this.settings,
    required this.queue,
    required this.contacts,
    required this.onQueueUpdated,
    required this.onRefreshRequested,
    required this.onOpenFileQueue,
  });

  @override
  State<ComposePanel> createState() => _ComposePanelState();
}

class _ComposePanelState extends State<ComposePanel> {
  late TextEditingController _subjectCtrl;
  late TextEditingController _bodyCtrl;
  final TextEditingController _toCtrl = TextEditingController();
  final TextEditingController _ccCtrl = TextEditingController();
  final TextEditingController _bccCtrl = TextEditingController();

  bool _saving = false;
  bool _sendingNow = false;

  @override
  void initState() {
    super.initState();
    _subjectCtrl = TextEditingController(text: widget.queue.subject);
    _bodyCtrl = TextEditingController(text: widget.queue.body);
  }

  @override
  void didUpdateWidget(covariant ComposePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.queue != widget.queue) {
      _subjectCtrl.text = widget.queue.subject;
      _bodyCtrl.text = widget.queue.body;
    }
  }

  @override
  void dispose() {
    _subjectCtrl.dispose();
    _bodyCtrl.dispose();
    _toCtrl.dispose();
    _ccCtrl.dispose();
    _bccCtrl.dispose();
    super.dispose();
  }

  void _addEmail(List<String> target, TextEditingController ctrl) {
    final val = ctrl.text.trim();
    if (val.isEmpty || !val.contains('@')) return;
    if (!target.contains(val)) {
      setState(() => target.add(val));
      widget.onQueueUpdated(widget.queue);
    }
    ctrl.clear();
  }

  Future<void> _pickContactFor(List<String> target, String label) async {
    if (widget.contacts.isEmpty) {
      showMsg(context, 'No saved contacts yet. Add some in the Contacts tab.');
      return;
    }
    await showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Add Saved Contact to $label',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: widget.contacts.length,
                itemBuilder: (_, i) {
                  final c = widget.contacts[i];
                  final already = target.contains(c.email);
                  return ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: Text(c.name.isEmpty ? c.email : c.name),
                    subtitle: Text(c.email),
                    trailing: already
                        ? const Icon(Icons.check, color: Colors.green)
                        : const Icon(Icons.add),
                    onTap: () {
                      if (!already) {
                        setState(() => target.add(c.email));
                        widget.onQueueUpdated(widget.queue);
                      }
                      Navigator.pop(ctx);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool> _saveQueueToGitHub() async {
    widget.queue.subject = _subjectCtrl.text.trim();
    widget.queue.body = _bodyCtrl.text;

    setState(() => _saving = true);
    try {
      await const R2Service().saveQueue(widget.queue);
      if (mounted) showMsg(context, 'Email draft saved to Cloud Storage.');
      return true;
    } catch (e) {
      if (mounted) showMsg(context, 'Save failed: $e', error: true);
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _sendNow() async {
    if (!widget.settings.isGitHubConfigured) {
      showMsg(context, 'Configure GitHub Repo & Token in Settings first.', error: true);
      return;
    }
    final saved = await _saveQueueToGitHub();
    if (!saved) return;

    setState(() => _sendingNow = true);
    try {
      await GitHubService(widget.settings).triggerSendNow();
      if (mounted) {
        showMsg(context, 'GitHub Action triggered! Mail will send in ~30–60s.');
      }
      await widget.onRefreshRequested();
    } catch (e) {
      if (mounted) showMsg(context, 'Trigger failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _sendingNow = false);
    }
  }

  Widget _recipientField({
    required String label,
    required List<String> list,
    required TextEditingController ctrl,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            const Spacer(),
            TextButton.icon(
              onPressed: () => _pickContactFor(list, label),
              icon: const Icon(Icons.person_add_alt_1_outlined, size: 16),
              label: const Text('Contacts', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        if (list.isNotEmpty) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: list
                .map(
                  (email) => InputChip(
                    label: Text(email, style: const TextStyle(fontSize: 12)),
                    onDeleted: () {
                      setState(() => list.remove(email));
                      widget.onQueueUpdated(widget.queue);
                    },
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: ctrl,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  hintText: 'Add $label email...',
                  isDense: true,
                ),
                onSubmitted: (_) => _addEmail(list, ctrl),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () => _addEmail(list, ctrl),
              child: const Text('Add'),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final night = Theme.of(context).brightness == Brightness.dark;
    final muted = night ? AppColors.nightMuted : AppColors.dayMuted;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Email Details & Recipients',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 16),
                      _recipientField(label: 'To', list: widget.queue.to, ctrl: _toCtrl),
                      const SizedBox(height: 12),
                      _recipientField(label: 'CC', list: widget.queue.cc, ctrl: _ccCtrl),
                      const SizedBox(height: 12),
                      _recipientField(label: 'BCC', list: widget.queue.bcc, ctrl: _bccCtrl),
                      const SizedBox(height: 18),
                      const Text('Subject',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _subjectCtrl,
                        decoration: const InputDecoration(hintText: 'Daily Automated Delivery'),
                      ),
                      const SizedBox(height: 14),
                      const Text('Message Body',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _bodyCtrl,
                        maxLines: 5,
                        decoration: const InputDecoration(hintText: 'Write your email body...'),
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
                            Icon(Icons.folder_zip_outlined, color: cs.primary, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${widget.queue.files.length} / 6 file(s) attached in File Queue',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600, fontSize: 13),
                                  ),
                                  Text(
                                    'Manage uploads in the File Queue tab',
                                    style: TextStyle(fontSize: 11.5, color: muted),
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: widget.onOpenFileQueue,
                              child: const Text('Open Queue'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Clear file queue after send',
                            style: TextStyle(fontSize: 13.5)),
                        value: widget.queue.clearQueueAfterSend,
                        onChanged: (v) {
                          setState(() => widget.queue.clearQueueAfterSend = v);
                          widget.onQueueUpdated(widget.queue);
                        },
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Auto-delete cloud files after send',
                            style: TextStyle(fontSize: 13.5)),
                        value: widget.queue.deleteR2AfterSend,
                        onChanged: (v) {
                          setState(() => widget.queue.deleteR2AfterSend = v);
                          widget.onQueueUpdated(widget.queue);
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: (_saving || _sendingNow) ? null : _saveQueueToGitHub,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_outlined),
                      label: const Text('Save Draft'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: (_saving || _sendingNow) ? null : _sendNow,
                      icon: _sendingNow
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send_rounded),
                      label: const Text('Send Now'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

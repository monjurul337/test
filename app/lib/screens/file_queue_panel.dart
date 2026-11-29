import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/r2_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

class FileQueuePanel extends StatefulWidget {
  final AppSettings settings;
  final EmailQueue queue;
  final ValueChanged<EmailQueue> onQueueUpdated;

  const FileQueuePanel({
    super.key,
    required this.settings,
    required this.queue,
    required this.onQueueUpdated,
  });

  @override
  State<FileQueuePanel> createState() => _FileQueuePanelState();
}

class _FileQueuePanelState extends State<FileQueuePanel> {
  static const int maxFiles = 6;
  static const R2Service _r2 = R2Service();

  bool _uploading = false;
  bool _saving = false;

  Future<void> _pickAndUploadFiles() async {
    final remaining = maxFiles - widget.queue.files.length;
    if (remaining <= 0) {
      showMsg(context, 'Queue limit reached (max $maxFiles files).', error: true);
      return;
    }

    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;

    final chosen = result.files.take(remaining).toList();
    setState(() => _uploading = true);

    try {
      for (final file in chosen) {
        final bytes = file.bytes ??
            (file.path != null ? await File(file.path!).readAsBytes() : null);
        if (bytes == null) continue;

        final cleanName = '${DateTime.now().millisecondsSinceEpoch}_${file.name}';
        final uploaded = await _r2.uploadFile(fileName: cleanName, bytes: bytes);
        widget.queue.files.add(
          QueuedFile(
            name: uploaded.key,
            url: uploaded.url,
            sizeBytes: bytes.length,
            uploadedAt: DateTime.now().toUtc().toIso8601String(),
          ),
        );
      }
      widget.onQueueUpdated(widget.queue);
      if (mounted) {
        showMsg(context, 'Uploaded ${chosen.length} file(s) to cloud storage.');
      }
    } catch (e) {
      if (mounted) showMsg(context, 'Upload error: $e', error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _removeFile(QueuedFile file) async {
    try {
      await _r2.deleteFile(fileName: file.name, url: file.url);
      setState(() => widget.queue.files.remove(file));
      widget.onQueueUpdated(widget.queue);
      if (mounted) showMsg(context, 'Removed & verified deletion for ${file.name}.');
    } catch (e) {
      if (mounted) showMsg(context, 'Delete failed: $e', error: true);
    }
  }

  Future<void> _saveQueue() async {
    setState(() => _saving = true);
    try {
      await _r2.saveQueue(widget.queue);
      if (mounted) showMsg(context, 'File queue saved to Cloud Storage.');
    } catch (e) {
      if (mounted) showMsg(context, 'Save failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final night = Theme.of(context).brightness == Brightness.dark;
    final muted = night ? AppColors.nightMuted : AppColors.dayMuted;
    final totalBytes = widget.queue.files.fold<int>(0, (s, f) => s + f.sizeBytes);
    final totalMB = (totalBytes / (1024 * 1024)).toStringAsFixed(2);
    final driveCount = widget.queue.files.where((f) => f.isDriveLink).length;
    final attachCount = widget.queue.files.length - driveCount;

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
                      Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Cloud Storage File Queue',
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Files ≤ 18 MB attach directly to Gmail. Files > 18 MB auto-upload to Google Drive with public link.',
                                  style: TextStyle(fontSize: 12.5, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Chip(
                            label: Text(
                              '${widget.queue.files.length} / $maxFiles',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          Chip(label: Text('Total: $totalMB MB')),
                          Chip(label: Text('Gmail Attach: $attachCount')),
                          Chip(label: Text('Drive Link: $driveCount')),
                        ],
                      ),
                      const SizedBox(height: 18),
                      InkWell(
                        onTap: _uploading ? null : _pickAndUploadFiles,
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: cs.outline),
                          ),
                          child: Column(
                            children: [
                              if (_uploading)
                                const CircularProgressIndicator()
                              else
                                Icon(Icons.cloud_upload_outlined, size: 36, color: cs.primary),
                              const SizedBox(height: 10),
                              Text(
                                _uploading
                                    ? 'Uploading to Cloud Storage...'
                                    : 'Select Files to Upload',
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Up to $maxFiles files queued • Storage locked & auto-routed',
                                style: TextStyle(fontSize: 12, color: muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Queued Files',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                            ),
                          ),
                          ElevatedButton.icon(
                            onPressed: _saving ? null : _saveQueue,
                            icon: _saving
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.save_outlined, size: 17),
                            label: const Text('Sync Queue'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (widget.queue.files.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Center(
                            child: Text(
                              'No files queued yet. Upload files above.',
                              style: TextStyle(color: muted),
                            ),
                          ),
                        )
                      else
                        ...widget.queue.files.map((f) {
                          final badgeColor = f.isDriveLink
                              ? (night ? AppColors.okDark : AppColors.okLight)
                              : cs.primary;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(color: cs.outline),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: badgeColor.withOpacity(0.14),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    f.isDriveLink
                                        ? Icons.add_to_drive_rounded
                                        : Icons.attach_file_rounded,
                                    size: 20,
                                    color: badgeColor,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        f.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      Text(
                                        '${f.formattedSize} · ${f.isDriveLink ? "Google Drive Link" : "Gmail Attachment"}',
                                        style: TextStyle(fontSize: 11.5, color: muted),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Remove from storage',
                                  icon: Icon(Icons.delete_outline, color: cs.error, size: 20),
                                  onPressed: () => _removeFile(f),
                                ),
                              ],
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

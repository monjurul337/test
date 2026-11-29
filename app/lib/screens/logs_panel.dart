import 'package:flutter/material.dart';
import '../models/models.dart';

class LogsPanel extends StatelessWidget {
  final List<SendLogEntry> history;
  final List<Map<String, dynamic>> workflowRuns;
  final Future<void> Function() onRefresh;

  const LogsPanel({
    super.key,
    required this.history,
    required this.workflowRuns,
    required this.onRefresh,
  });

  Color _statusColor(BuildContext context, String status) {
    final cs = Theme.of(context).colorScheme;
    switch (status.toLowerCase()) {
      case 'success':
      case 'completed':
        return cs.secondary;
      case 'failed':
      case 'failure':
        return cs.error;
      default:
        return Colors.amber;
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Email Delivery History',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  if (history.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('No email logs yet.', style: TextStyle(color: Colors.grey)),
                    )
                  else
                    ...history.map((entry) {
                      final color = _statusColor(context, entry.status);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Theme.of(context).colorScheme.outline),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: color.withOpacity(0.16),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      entry.status.toUpperCase(),
                                      style: TextStyle(
                                        color: color,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    entry.trigger,
                                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                                  ),
                                  const Spacer(),
                                  Text(
                                    entry.timestamp.replaceFirst('T', ' ').split('.').first,
                                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                entry.subject.isEmpty ? '(No Subject)' : entry.subject,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 4),
                              Text(entry.message, style: const TextStyle(fontSize: 13)),
                            ],
                          ),
                        ),
                      );
                    }),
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
                  const Text(
                    'Recent GitHub Actions Runs (gmail-automation.yml)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  if (workflowRuns.isEmpty)
                    const Text('No workflow runs fetched yet.',
                        style: TextStyle(color: Colors.grey))
                  else
                    ...workflowRuns.map((run) {
                      final status = (run['conclusion'] ?? run['status'] ?? 'queued').toString();
                      final color = _statusColor(context, status);
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.play_circle_outline_rounded, color: color),
                        title: Text(
                          'Run #${run['run_number'] ?? '-'} • ${run['event'] ?? ''}',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        subtitle: Text(
                          (run['created_at'] ?? '').toString().replaceFirst('T', ' '),
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: Text(
                          status.toUpperCase(),
                          style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';
import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/r2_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';

class SchedulePanel extends StatefulWidget {
  final AppSettings settings;
  final String userId;
  final UserSchedule schedule;
  final List<SavedContact> contacts;
  final EmailQueue queue;
  final List<SavedCampaign> campaigns;
  final ValueChanged<UserSchedule> onScheduleUpdated;

  const SchedulePanel({
    super.key,
    required this.settings,
    required this.userId,
    required this.schedule,
    required this.contacts,
    required this.queue,
    required this.campaigns,
    required this.onScheduleUpdated,
  });

  @override
  State<SchedulePanel> createState() => _SchedulePanelState();
}

class _SchedulePanelState extends State<SchedulePanel> {
  bool _saving = false;
  Timer? _countdownTimer;
  DateTime _now = DateTime.now();

  static const _timezoneLabels = <String, String>{
    'Asia/Dhaka': 'Asia/Dhaka (Bangladesh · +06:00)',
    'UTC': 'UTC (Universal · +00:00)',
    'Asia/Kolkata': 'Asia/Kolkata (India · +05:30)',
    'Asia/Dubai': 'Asia/Dubai (UAE · +04:00)',
    'Europe/London': 'Europe/London (UK)',
    'America/New_York': 'America/New_York (US Eastern)',
  };

  static const _dayLabels = <int, String>{
    1: 'Mon',
    2: 'Tue',
    3: 'Wed',
    4: 'Thu',
    5: 'Fri',
    6: 'Sat',
    7: 'Sun',
  };

  @override
  void initState() {
    super.initState();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  String _cleanFileName(String raw) {
    final base = raw.split('/').last;
    return base.replaceFirst(RegExp(r'^\d{10,}_'), '');
  }

  bool get _isHolidayPaused {
    if (widget.schedule.pauseUntil.isEmpty) return false;
    final now = _now;
    final todayStr =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    return todayStr.compareTo(widget.schedule.pauseUntil) <= 0;
  }

  String _nextSendCountdown() {
    if (!widget.schedule.enabled) return 'Auto Schedule is turned off';
    if (_isHolidayPaused) {
      return 'Paused until ${widget.schedule.pauseUntil}';
    }

    final now = _now;
    DateTime? nearest;
    String label = '';

    for (final ot in widget.schedule.oneTimeSchedules) {
      if (ot.sent) continue;
      final dParts = ot.date.split('-');
      final tParts = ot.time.split(':');
      if (dParts.length == 3 && tParts.length == 2) {
        final dt = DateTime(
          int.parse(dParts[0]),
          int.parse(dParts[1]),
          int.parse(dParts[2]),
          int.parse(tParts[0]),
          int.parse(tParts[1]),
        );
        if (dt.isAfter(now) && (nearest == null || dt.isBefore(nearest))) {
          nearest = dt;
          label = '${ot.date} · ${ot.time}';
        }
      }
    }

    if (widget.schedule.times.isNotEmpty && widget.schedule.days.isNotEmpty) {
      for (int offset = 0; offset <= 7; offset++) {
        final day = DateTime(now.year, now.month, now.day)
            .add(Duration(days: offset));
        if (!widget.schedule.days.contains(day.weekday)) continue;
        for (final slot in widget.schedule.times) {
          final parts = slot.split(':');
          if (parts.length != 2) continue;
          final cand = DateTime(
            day.year,
            day.month,
            day.day,
            int.parse(parts[0]),
            int.parse(parts[1]),
          );
          if (cand.isAfter(now) && (nearest == null || cand.isBefore(nearest))) {
            nearest = cand;
            label = slot;
          }
        }
        if (nearest != null) break;
      }
    }

    if (nearest == null) return 'No upcoming send scheduled';
    final diff = nearest.difference(now);
    final d = diff.inDays;
    final h = diff.inHours % 24;
    final m = diff.inMinutes % 60;
    final s = diff.inSeconds % 60;
    final hh = h.toString().padLeft(2, '0');
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return d > 0
        ? 'Next send ($label) in ${d}d ${hh}h ${mm}m ${ss}s'
        : 'Next send ($label) in ${hh}h ${mm}m ${ss}s';
  }

  Future<void> _persistScheduleChange({String? toastMessage}) async {
    widget.onScheduleUpdated(widget.schedule);
    if (widget.settings.isGitHubConfigured) {
      widget.schedule.githubOwner = widget.settings.githubOwner.trim();
      widget.schedule.githubRepo = widget.settings.githubRepo.trim();
      widget.schedule.githubBranch = widget.settings.githubBranch.trim();
      widget.schedule.githubToken = widget.settings.githubToken.trim();
    }
    try {
      await R2Service(userId: widget.userId).saveSchedule(widget.schedule);
      if (toastMessage != null && mounted) {
        showMsg(context, toastMessage);
      }
    } catch (e) {
      if (mounted) {
        showMsg(context, 'Auto-save failed: $e', error: true);
      }
    }
  }

  Future<void> _addTimeSlot() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked == null) return;
    final hh = picked.hour.toString().padLeft(2, '0');
    final mm = picked.minute.toString().padLeft(2, '0');
    final slot = '$hh:$mm';
    if (widget.schedule.times.contains(slot)) {
      if (mounted) showMsg(context, '$slot is already added.');
      return;
    }
    setState(() {
      widget.schedule.times.add(slot);
      widget.schedule.times.sort();
    });
    _persistScheduleChange();
  }

  void _removeTimeSlot(String slot) {
    if (widget.schedule.times.length <= 1) {
      showMsg(
        context,
        'Keep at least 1 time slot (or switch Auto Schedule off).',
        error: true,
      );
      return;
    }
    setState(() {
      widget.schedule.times.remove(slot);
      widget.schedule.slotTargets.remove(slot);
      widget.schedule.slotMessages.remove(slot);
      widget.schedule.slotFiles.remove(slot);
    });
    _persistScheduleChange();
  }

  Future<void> _editSlotConfig(String slot) async {
    final existingEmails =
        widget.schedule.slotTargets[slot] ?? const <String>[];
    final existingMsg =
        widget.schedule.slotMessages[slot] ?? const SlotMessage();
    final existingFiles =
        Set<String>.from(widget.schedule.slotFiles[slot] ?? const <String>[]);
    final emailCtrl = TextEditingController(text: existingEmails.join(', '));
    final subjCtrl = TextEditingController(text: existingMsg.subject);
    final bodyCtrl = TextEditingController(text: existingMsg.body);

    final applied = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.tune_rounded,
                  size: 20, color: Theme.of(ctx).colorScheme.primary),
              const SizedBox(width: 8),
              Text('Customize Slot · $slot',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700)),
            ],
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 480,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.campaigns.isNotEmpty) ...[
                    const Text('Quick-Load Saved Preset',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: widget.campaigns.map((c) {
                        return ActionChip(
                          avatar: const Icon(Icons.folder_special_outlined,
                              size: 15),
                          label:
                              Text(c.name, style: const TextStyle(fontSize: 11.5)),
                          onPressed: () {
                            setDlg(() {
                              if (c.to.isNotEmpty) {
                                emailCtrl.text = c.to.join(', ');
                              }
                              if (c.subject.isNotEmpty) {
                                subjCtrl.text = c.subject;
                              }
                              if (c.body.isNotEmpty) bodyCtrl.text = c.body;
                              existingFiles
                                ..clear()
                                ..addAll(c.fileNames);
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                  ],
                  TextField(
                    controller: emailCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Recipient email(s) (blank = default To)',
                      hintText: 'client1@gmail.com, client2@gmail.com',
                    ),
                  ),
                  if (widget.contacts.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: widget.contacts.take(12).map((ct) {
                        final curList = emailCtrl.text
                            .split(RegExp(r'[,;\n]+'))
                            .map((e) => e.trim())
                            .where((e) => e.isNotEmpty)
                            .toList();
                        final picked = curList.contains(ct.email);
                        return FilterChip(
                          label: Text(
                            ct.name.isNotEmpty ? ct.name : ct.email,
                            style: const TextStyle(fontSize: 11),
                          ),
                          selected: picked,
                          visualDensity: VisualDensity.compact,
                          onSelected: (v) {
                            setDlg(() {
                              if (v && !curList.contains(ct.email)) {
                                curList.add(ct.email);
                              } else if (!v) {
                                curList.remove(ct.email);
                              }
                              emailCtrl.text = curList.join(', ');
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: subjCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Custom Subject (optional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: bodyCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Custom Message Body (optional)',
                    ),
                  ),
                  if (widget.queue.files.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      existingFiles.isEmpty
                          ? 'Files: Using default selected File Queue items'
                          : 'Files for $slot (${existingFiles.length} chosen)',
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: widget.queue.files.take(25).map((f) {
                        final fname = _cleanFileName(f.name);
                        final sel = existingFiles.contains(f.name);
                        return FilterChip(
                          label: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 200),
                            child: Text(
                              fname,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                          selected: sel,
                          visualDensity: VisualDensity.compact,
                          onSelected: (v) {
                            setDlg(() {
                              if (v) {
                                existingFiles.add(f.name);
                              } else {
                                existingFiles.remove(f.name);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );

    if (applied == true && mounted) {
      final list = emailCtrl.text
          .split(RegExp(r'[,;\n]+'))
          .map((e) => e.trim())
          .where((e) => e.contains('@'))
          .toList();
      final msg = SlotMessage(
        subject: subjCtrl.text.trim(),
        body: bodyCtrl.text.trim(),
      );
      setState(() {
        if (list.isEmpty) {
          widget.schedule.slotTargets.remove(slot);
        } else {
          widget.schedule.slotTargets[slot] = list;
        }
        if (msg.isNotEmpty) {
          widget.schedule.slotMessages[slot] = msg;
        } else {
          widget.schedule.slotMessages.remove(slot);
        }
        if (existingFiles.isEmpty) {
          widget.schedule.slotFiles.remove(slot);
        } else {
          widget.schedule.slotFiles[slot] = existingFiles.toList();
        }
      });
      _persistScheduleChange();
    }
    emailCtrl.dispose();
    subjCtrl.dispose();
    bodyCtrl.dispose();
  }

  Future<void> _addOneTimeSchedule() async {
    final now = DateTime.now();
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 3),
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(minutes: 30))),
    );
    if (pickedTime == null || !mounted) return;

    final dateStr =
        '${pickedDate.year.toString().padLeft(4, '0')}-${pickedDate.month.toString().padLeft(2, '0')}-${pickedDate.day.toString().padLeft(2, '0')}';
    final timeStr =
        '${pickedTime.hour.toString().padLeft(2, '0')}:${pickedTime.minute.toString().padLeft(2, '0')}';

    final emailCtrl = TextEditingController();
    final subjCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('One-Time Schedule ($dateStr · $timeStr)',
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: emailCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Recipient email(s) (optional)',
                    hintText: 'Leave blank for default "To" list',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: subjCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Custom Subject (optional)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bodyCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Custom Message Body (optional)',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add Date'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final recips = emailCtrl.text
          .split(RegExp(r'[,;\n]+'))
          .map((e) => e.trim())
          .where((e) => e.contains('@'))
          .toList();
      setState(() {
        widget.schedule.oneTimeSchedules.add(
          OneTimeSchedule(
            id: '${dateStr}_${timeStr}_${DateTime.now().millisecondsSinceEpoch}',
            date: dateStr,
            time: timeStr,
            recipients: recips,
            subject: subjCtrl.text.trim(),
            body: bodyCtrl.text.trim(),
          ),
        );
        widget.schedule.oneTimeSchedules.sort(
          (a, b) => '${a.date} ${a.time}'.compareTo('${b.date} ${b.time}'),
        );
      });
      _persistScheduleChange();
    }
    emailCtrl.dispose();
    subjCtrl.dispose();
    bodyCtrl.dispose();
  }

  Future<void> _pickPauseUntil() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2),
      helpText: 'Pause all schedules until (inclusive)',
    );
    if (picked == null || !mounted) return;
    final dateStr =
        '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    setState(() => widget.schedule.pauseUntil = dateStr);
    _persistScheduleChange();
  }

  Future<void> _saveSchedule() async {
    if (!widget.settings.isGitHubConfigured) {
      showMsg(
        context,
        'Connect & Verify your GitHub Repo in Settings first so Auto Scheduler can trigger it.',
        error: true,
      );
      return;
    }
    if (widget.schedule.times.isEmpty &&
        widget.schedule.oneTimeSchedules.isEmpty) {
      showMsg(context, 'Add at least one daily or one-time schedule.',
          error: true);
      return;
    }

    widget.schedule.githubOwner = widget.settings.githubOwner.trim();
    widget.schedule.githubRepo = widget.settings.githubRepo.trim();
    widget.schedule.githubBranch = widget.settings.githubBranch.trim();
    widget.schedule.githubToken = widget.settings.githubToken.trim();

    setState(() => _saving = true);
    try {
      await R2Service(userId: widget.userId).saveSchedule(widget.schedule);
      widget.onScheduleUpdated(widget.schedule);
      if (mounted) {
        showMsg(
          context,
          widget.schedule.enabled
              ? 'Schedule synced (${widget.schedule.times.length} daily slot(s) · ${widget.schedule.timezone})!'
              : 'Schedule saved (currently paused).',
        );
      }
    } catch (e) {
      if (mounted) {
        showMsg(context, 'Failed to save schedule: $e', error: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _sectionHeader({
    required IconData icon,
    required Color iconColor,
    required String title,
    String? subtitle,
    String? badge,
    Widget? trailing,
  }) {
    final cs = Theme.of(context).colorScheme;
    final night = Theme.of(context).brightness == Brightness.dark;
    final muted = night ? AppColors.nightMuted : AppColors.dayMuted;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: iconColor.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 19, color: iconColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: cs.primary.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: cs.primary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: muted),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 10),
          trailing,
        ],
      ],
    );
  }

  Widget _miniTag(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.32)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final night = Theme.of(context).brightness == Brightness.dark;
    final muted = night ? AppColors.nightMuted : AppColors.dayMuted;
    final okColor = night ? AppColors.okDark : AppColors.okLight;
    final tzValue = _timezoneLabels.containsKey(widget.schedule.timezone)
        ? widget.schedule.timezone
        : 'Asia/Dhaka';

    final bool isActive = widget.schedule.enabled && !_isHolidayPaused;
    final Color statusColor = !widget.schedule.enabled
        ? muted
        : (_isHolidayPaused ? Colors.amber : okColor);
    final String statusLabel = !widget.schedule.enabled
        ? 'OFF'
        : (_isHolidayPaused ? 'PAUSED' : 'ACTIVE');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. HERO STATUS & LIVE COUNTDOWN CARD
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final narrow = constraints.maxWidth < 520;
                          final titleBlock = Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: statusColor.withOpacity(0.14),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  isActive
                                      ? Icons.schedule_send_rounded
                                      : Icons.pause_circle_outline_rounded,
                                  color: statusColor,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Flexible(
                                          child: Text(
                                            'Auto-Send Schedule',
                                            style: TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color:
                                                statusColor.withOpacity(0.15),
                                            borderRadius:
                                                BorderRadius.circular(20),
                                            border: Border.all(
                                                color: statusColor
                                                    .withOpacity(0.45)),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 6,
                                                height: 6,
                                                decoration: BoxDecoration(
                                                  color: statusColor,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                statusLabel,
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: 0.4,
                                                  color: statusColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${widget.schedule.times.length} daily slot(s) · ${widget.schedule.oneTimeSchedules.where((e) => !e.sent).length} upcoming date(s) · Last sent: ${widget.schedule.lastSentDate.isEmpty ? "Never" : widget.schedule.lastSentDate}',
                                      style:
                                          TextStyle(fontSize: 12, color: muted),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );

                          final controlsBlock = Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Switch(
                                value: widget.schedule.enabled,
                                onChanged: (v) {
                                  setState(() => widget.schedule.enabled = v);
                                  _persistScheduleChange(
                                    toastMessage: v
                                        ? 'Auto Schedule turned ON & saved.'
                                        : 'Auto Schedule turned OFF & saved.',
                                  );
                                },
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton.icon(
                                onPressed: _saving ? null : _saveSchedule,
                                icon: _saving
                                    ? const SizedBox(
                                        width: 15,
                                        height: 15,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white),
                                      )
                                    : const Icon(Icons.cloud_done_outlined,
                                        size: 18),
                                label: const Text('Save'),
                              ),
                            ],
                          );

                          if (narrow) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                titleBlock,
                                const SizedBox(height: 12),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [controlsBlock],
                                ),
                              ],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(child: titleBlock),
                              const SizedBox(width: 12),
                              controlsBlock,
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: statusColor.withOpacity(0.10),
                          borderRadius: BorderRadius.circular(12),
                          border:
                              Border.all(color: statusColor.withOpacity(0.35)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.timer_outlined,
                                color: statusColor, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _nextSendCountdown(),
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                  color: statusColor,
                                ),
                              ),
                            ),
                            Text(
                              tzValue,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // 2. RECURRING DAILY SCHEDULE CARD
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionHeader(
                        icon: Icons.access_time_filled_rounded,
                        iconColor: cs.primary,
                        title: 'Daily Send Times',
                        subtitle:
                            'Tap customize to set per-slot recipients, message, or specific files',
                        badge: '${widget.schedule.times.length}',
                        trailing: OutlinedButton.icon(
                          onPressed: _addTimeSlot,
                          icon: const Icon(Icons.add_alarm_rounded, size: 17),
                          label: const Text('Add Time'),
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (widget.schedule.times.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest.withOpacity(0.4),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: cs.outline.withOpacity(0.35)),
                          ),
                          child: Text(
                            'No daily time slots added yet. Tap "Add Time" to create one.',
                            style: TextStyle(fontSize: 12.5, color: muted),
                          ),
                        )
                      else
                        Column(
                          children: widget.schedule.times.map((slot) {
                            final targets = widget.schedule.slotTargets[slot] ??
                                const <String>[];
                            final customMsg =
                                widget.schedule.slotMessages[slot];
                            final hasCustomMsg =
                                customMsg != null && customMsg.isNotEmpty;
                            final slotFiles = widget.schedule.slotFiles[slot] ??
                                const <String>[];
                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 11),
                              decoration: BoxDecoration(
                                color:
                                    cs.surfaceContainerHighest.withOpacity(0.5),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: cs.outline.withOpacity(0.45)),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 11, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: cs.primary.withOpacity(0.14),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      slot,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                        color: cs.primary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          targets.isEmpty
                                              ? 'All default "To" recipients'
                                              : targets.join(', '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        if (hasCustomMsg ||
                                            slotFiles.isNotEmpty) ...[
                                          const SizedBox(height: 5),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            children: [
                                              if (hasCustomMsg)
                                                _miniTag(
                                                  customMsg.subject.isNotEmpty
                                                      ? 'Subj: ${customMsg.subject}'
                                                      : 'Custom Body',
                                                  cs.primary,
                                                ),
                                              if (slotFiles.isNotEmpty)
                                                _miniTag(
                                                  '${slotFiles.length} file(s)',
                                                  okColor,
                                                ),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Customize slot $slot',
                                    icon: Icon(Icons.tune_rounded,
                                        size: 19, color: cs.primary),
                                    onPressed: () => _editSlotConfig(slot),
                                  ),
                                  IconButton(
                                    tooltip: 'Remove slot',
                                    icon: Icon(Icons.delete_outline_rounded,
                                        size: 19, color: cs.error),
                                    onPressed: () => _removeTimeSlot(slot),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      const Divider(height: 28),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final wide = constraints.maxWidth >= 560;
                          final daysSection = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'Active Days',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13),
                                    ),
                                  ),
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 2),
                                      minimumSize: Size.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        widget.schedule.days
                                          ..clear()
                                          ..addAll([1, 2, 3, 4, 5, 6, 7]);
                                      });
                                      _persistScheduleChange();
                                    },
                                    child: const Text('Every Day',
                                        style: TextStyle(fontSize: 11.5)),
                                  ),
                                  const SizedBox(width: 4),
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 2),
                                      minimumSize: Size.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        widget.schedule.days
                                          ..clear()
                                          ..addAll([1, 2, 3, 4, 5]);
                                      });
                                      _persistScheduleChange();
                                    },
                                    child: const Text('Weekdays',
                                        style: TextStyle(fontSize: 11.5)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: _dayLabels.entries.map((entry) {
                                  final selected =
                                      widget.schedule.days.contains(entry.key);
                                  return FilterChip(
                                    label: Text(entry.value,
                                        style: const TextStyle(fontSize: 12)),
                                    selected: selected,
                                    visualDensity: VisualDensity.compact,
                                    onSelected: (v) {
                                      setState(() {
                                        if (v &&
                                            !widget.schedule.days
                                                .contains(entry.key)) {
                                          widget.schedule.days.add(entry.key);
                                          widget.schedule.days.sort();
                                        } else if (!v) {
                                          widget.schedule.days
                                              .remove(entry.key);
                                        }
                                      });
                                      _persistScheduleChange();
                                    },
                                  );
                                }).toList(),
                              ),
                            ],
                          );

                          final tzSection = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Timezone',
                                style: TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                              const SizedBox(height: 8),
                              DropdownButtonFormField<String>(
                                value: tzValue,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  prefixIcon:
                                      Icon(Icons.public_rounded, size: 18),
                                  contentPadding: EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 10),
                                ),
                                items: _timezoneLabels.entries
                                    .map((e) => DropdownMenuItem(
                                          value: e.key,
                                          child: Text(
                                            e.value,
                                            overflow: TextOverflow.ellipsis,
                                            style:
                                                const TextStyle(fontSize: 13),
                                          ),
                                        ))
                                    .toList(),
                                onChanged: (v) {
                                  if (v == null) return;
                                  setState(
                                      () => widget.schedule.timezone = v);
                                  _persistScheduleChange();
                                },
                              ),
                            ],
                          );

                          if (wide) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(flex: 6, child: daysSection),
                                const SizedBox(width: 20),
                                Expanded(flex: 5, child: tzSection),
                              ],
                            );
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              daysSection,
                              const SizedBox(height: 16),
                              tzSection,
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // 3. ONE-TIME DATE SCHEDULES CARD
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionHeader(
                        icon: Icons.event_available_rounded,
                        iconColor: cs.primary,
                        title: 'One-Time Date Schedules',
                        subtitle:
                            'Send once on a specific calendar date & time',
                        badge: '${widget.schedule.oneTimeSchedules.length}',
                        trailing: OutlinedButton.icon(
                          onPressed: _addOneTimeSchedule,
                          icon: const Icon(Icons.add_rounded, size: 17),
                          label: const Text('Add Date'),
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (widget.schedule.oneTimeSchedules.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 14),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest.withOpacity(0.35),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: cs.outline.withOpacity(0.35)),
                          ),
                          child: Text(
                            'No one-time dates scheduled. Use "Add Date" for special campaigns or reminders.',
                            style: TextStyle(fontSize: 12.5, color: muted),
                          ),
                        )
                      else
                        Column(
                          children: widget.schedule.oneTimeSchedules.map((ot) {
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest
                                    .withOpacity(0.45),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: cs.outline.withOpacity(0.45)),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: (ot.sent ? okColor : cs.primary)
                                          .withOpacity(0.14),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '${ot.date} · ${ot.time}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12.5,
                                        color: ot.sent ? okColor : cs.primary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                ot.recipients.isEmpty
                                                    ? 'Default "To" list'
                                                    : ot.recipients.join(', '),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                            if (ot.sent)
                                              _miniTag('Sent', okColor),
                                          ],
                                        ),
                                        if (ot.subject.isNotEmpty)
                                          Text(
                                            ot.subject,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontSize: 11.5, color: muted),
                                          ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Remove date schedule',
                                    icon: Icon(Icons.delete_outline_rounded,
                                        size: 18, color: cs.error),
                                    onPressed: () {
                                      setState(() => widget
                                          .schedule.oneTimeSchedules
                                          .remove(ot));
                                      _persistScheduleChange();
                                    },
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // 4. AUTOMATION CONTROLS CARD
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionHeader(
                        icon: Icons.tune_rounded,
                        iconColor: cs.primary,
                        title: 'Automation Controls',
                        subtitle:
                            'Holiday pause and file reuse preferences across slots',
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: _isHolidayPaused
                              ? Colors.amber.withOpacity(0.12)
                              : cs.surfaceContainerHighest.withOpacity(0.4),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _isHolidayPaused
                                ? Colors.amber
                                : cs.outline.withOpacity(0.45),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.beach_access_rounded,
                              size: 20,
                              color: _isHolidayPaused ? Colors.amber : muted,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Holiday / Pause Mode',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13.5),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    widget.schedule.pauseUntil.isNotEmpty
                                        ? 'Paused until ${widget.schedule.pauseUntil} (auto-resumes next day)'
                                        : 'Pause all schedules until a chosen date without deleting slots',
                                    style:
                                        TextStyle(fontSize: 12, color: muted),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            if (widget.schedule.pauseUntil.isNotEmpty)
                              TextButton(
                                onPressed: () {
                                  setState(
                                      () => widget.schedule.pauseUntil = '');
                                  _persistScheduleChange();
                                },
                                child: const Text('Resume'),
                              )
                            else
                              OutlinedButton(
                                onPressed: _pickPauseUntil,
                                child: const Text('Pause Until'),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest.withOpacity(0.4),
                          borderRadius: BorderRadius.circular(12),
                          border:
                              Border.all(color: cs.outline.withOpacity(0.45)),
                        ),
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: Icon(Icons.repeat_rounded,
                              size: 20, color: cs.primary),
                          title: const Text(
                            'Keep files for reuse across schedules',
                            style: TextStyle(
                                fontSize: 13.5, fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            'Retain queued files after sending so other slots can reuse them',
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                          value: widget.schedule.keepFilesForReuse,
                          onChanged: (v) {
                            setState(
                                () => widget.schedule.keepFilesForReuse = v);
                            _persistScheduleChange();
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Bottom Save CTA for convenience after scrolling
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _saving ? null : _saveSchedule,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.save_rounded),
                  label: const Text('Save Auto-Schedule'),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

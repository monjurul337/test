import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../animation/animation_cover.dart';
import '../animation/animation_models.dart';
import '../animation/animation_service.dart';
import '../animation/animation_spec.dart';
import '../animation/gallery_save.dart';
import '../app_theme.dart';
import '../widgets/ui_kit.dart';

/// Animation Studio working screen: Account + Create + Gallery.
///
/// Session route, no API key: generation runs on the signed-in Gemini
/// web session of THE single account — the Gmail in Settings
/// (`CloudSync.email`). Portrait 9:16 is locked and every finished
/// video is post-processed to exactly 1620x2880. Veo generates at
/// 24fps, so the final file targets 60fps through frame
/// interpolation - a file that missed the conversion says so on its
/// card, it never claims 60fps.
///
/// v1.24.11: the section is back after its v1.24.5 removal. The
/// driver now picks the Gemini chat model in the page before typing
/// (Neon default — the user reports live that the Neon task shows no
/// visible watermark). Bulk has a one-message switch ("Ek message-e
/// shob prompt"); cards show a locally captured preview frame until
/// the cover arrives, and a failed line keeps only the red error
/// icon (the reason stays in the Generation log). Each card also
/// carries its Panel-type chips (Charging Animation / Live
/// Wallpaper, locked once queued), a manual cover picker (3-4s
/// window frames; a pick is honoured at upload with no luminance
/// gate), and the Gallery has Upload-all — each video with its own
/// panel type. Re-upload re-captures a fresh cover; a coverless
/// record is never pushed.
///
/// v1.24.12: the 5-slot Gemini accounts card is gone — the Settings
/// Gmail is the only account. Generation stays disabled until the
/// user is logged into the app; one account means its daily quota
/// is the day's limit, there is no second account to switch to.
///
/// Layout mirrors RingtoneScreen: settings summary on top, Generate
/// pinned to the bottom bar, results (Gallery) right under Create.
class AnimationScreen extends StatefulWidget {
  const AnimationScreen({super.key, this.service});
  final AnimationService? service;
  @override
  State<AnimationScreen> createState() => _AnimationScreenState();
}

class _AnimationScreenState extends State<AnimationScreen> {
  late final AnimationService s;
  final prompts = TextEditingController();

  /// v1.24.11 — local preview frames (one real frame per video,
  /// captured from the local file). Requested once per video, one at
  /// a time; a failed capture just leaves the play mark.
  final Map<String, Uint8List> _localPreview = {};
  final Set<String> _localPreviewRequested = {};
  Future<void> _localPreviewQueue = Future<void>.value();

  /// v1.24.11 — manual cover picker: candidate frames (3-4s
  /// window) per video, loaded lazily once, one video at a time.
  /// A dark candidate (luma < 10) is dimmed, never hidden — the
  /// user may still pick it.
  final Map<String, List<CoverCandidate>> _coverThumbs = {};
  final Set<String> _coverCandidatesRequested = {};
  Future<void> _coverCandidatesQueue = Future<void>.value();

  @override
  void initState() {
    super.initState();
    s = widget.service ?? AnimationService.instance;
    s.addListener(changed);
    s.init().then((_) {
      if (!mounted) return;
      prompts.text = s.promptsText;
      setState(() {});
    }).catchError((Object e) {
      snack('Could not initialize: $e');
    });
  }

  @override
  void dispose() {
    s.removeListener(changed);
    if (s.ready) unawaited(s.saveConfig());
    prompts.dispose();
    super.dispose();
  }

  void changed() {
    if (mounted) setState(() {});
  }

  void snack(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> act(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      snack('$e');
    }
  }

  List<String> get accounts => [
        for (final a in s.dist.accounts)
          if (a.name.trim().isNotEmpty && a.dbUrl.trim().isNotEmpty) a.name
      ];

  Widget card(IconData icon, String title, List<Widget> children,
          {String? subtitle}) =>
      Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: SectionCard(
              icon: icon,
              title: title,
              subtitle: subtitle,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final w in children)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 10), child: w)
                  ])));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Animation Studio')),
      bottomNavigationBar: !s.ready ? null : _generateBar(context),
      body: !s.ready
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: screenScrollPadding(context, 16, 980),
              children: [
                _accountCard(),
                card(Icons.movie_outlined, 'Create animation', [
                  TextField(
                    controller: prompts,
                    enabled: !s.running,
                    maxLines: 5,
                    minLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Prompts — one per line',
                      hintText: 'A neon jellyfish drifting over a dark city…',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) {
                      s.promptsText = v;
                      // Rebuild so the one-message switch appears as
                      // soon as a second line is typed.
                      setState(() {});
                    },
                  ),
                  Text('Style / mood',
                      style: Theme.of(context).textTheme.labelLarge),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final style in animationStyles)
                      ChoiceChip(
                        label: Text(style.label),
                        selected: s.styleId == style.id,
                        onSelected: s.running
                            ? null
                            : (_) => setState(() => s.styleId = style.id),
                      ),
                  ]),
                  Text('Gemini model',
                      style: Theme.of(context).textTheme.labelLarge),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final model in kAnimationChatModels)
                      ChoiceChip(
                        label: Text(
                            '${model.label} — ${model.subtitle}'),
                        selected: s.modelId == model.id,
                        onSelected: (model.locked || s.running)
                            ? null
                            : (_) => setState(() => s.setModel(model.id)),
                      ),
                  ]),
                  const HintText(
                      'Neon is the default: the model is picked in the '
                      'Gemini page before the prompt is typed. Carbon is '
                      'locked in the picker.'),
                  Text('Duration',
                      style: Theme.of(context).textTheme.labelLarge),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final d in animationDurations)
                      ChoiceChip(
                        label: Text('${d}s'),
                        selected: s.durationSeconds == d,
                        onSelected: s.running
                            ? null
                            : (_) =>
                                setState(() => s.durationSeconds = d),
                      ),
                  ]),
                  SwitchListTile(
                    title: const Text('Seamless loop'),
                    value: s.seamlessLoop,
                    onChanged: s.running
                        ? null
                        : (v) => setState(() => s.seamlessLoop = v),
                    contentPadding: EdgeInsets.zero,
                  ),
                  // v1.24.11 — bulk one-message mode (Zedge v169):
                  // ONE Gemini message for every line. Off (default,
                  // safe) = one message per line. Only offered when
                  // there is more than one line.
                  if (animationPromptList(prompts.text).length > 1)
                    SwitchListTile(
                      key: const ValueKey('animBulkOneMessage'),
                      title: const Text('Ek message-e shob prompt',
                          style: TextStyle(fontSize: 13)),
                      subtitle: const Text(
                          'Gemini-ke ekbar-e shob video banate bolbe. '
                          'Off = prottek line alada (nirapod).',
                          style: TextStyle(fontSize: 11)),
                      value: s.bulkOneMessage,
                      onChanged: s.running
                          ? null
                          : (v) =>
                              setState(() => s.bulkOneMessage = v),
                      contentPadding: EdgeInsets.zero,
                    ),
                  const HintText(
                      'Portrait 9:16 locked, final size exactly 1620x2880, '
                      '60fps target. Veo clips are at most 8s and generate '
                      'at 24fps / 1080p - the size and frame rate are '
                      'reached by post-processing. No API key: generation '
                      'uses the Settings Gmail account\u2019s signed-in '
                      'Gemini session.'),
                ]),
                _galleryCard(),
                if (s.logs.isNotEmpty)
                  card(Icons.terminal_outlined, 'Generation log', [
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                          onPressed: s.clearLogs,
                          child: const Text('Clear log')),
                    ),
                    SelectableText(s.logs.reversed.take(25).join('\n'),
                        style: Theme.of(context).textTheme.bodySmall),
                  ]),
              ],
            ),
    );
  }

  /// Generate / Stop + live progress, pinned to the bottom of the
  /// screen so it is reachable without scrolling on any device.
  Widget _generateBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (s.running && s.total > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: LinearProgressIndicator(
                    value: (s.completed / s.total).clamp(0, 1)),
              ),
            Row(children: [
              Expanded(
                child: Text(
                    s.task.isNotEmpty
                        ? s.task
                        : !s.loggedIn
                            ? 'Settings-e age login koro'
                            : '${s.settingsEmail}: '
                                '${s.account.hasSession ? 'Signed in' : 'Not signed in'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 12),
              if (s.running)
                OutlinedButton.icon(
                    onPressed: s.stop,
                    icon: const Icon(Icons.stop),
                    label: const Text('Stop')),
              if (s.running) const SizedBox(width: 8),
              FilledButton.icon(
                  onPressed: (s.running || !s.loggedIn)
                      ? null
                      : () => act(() async {
                            await s.saveConfig();
                            final list =
                                animationPromptList(prompts.text);
                            if (list.isEmpty) {
                              snack('Write at least one prompt first.');
                              return;
                            }
                            // v1.24.11 — one message for every line
                            // when the switch is on and there is more
                            // than one line; otherwise one per line.
                            if (list.length > 1 && s.bulkOneMessage) {
                              await s.runBulkOneMessage(list);
                            } else {
                              await s.run(list);
                            }
                          }),
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('Generate')),
            ]),
          ]),
        ),
      ),
    );
  }

  /// v1.24.12 — ONE account card: the Gmail in Settings is the
  /// account. No slot chips, no per-slot email field, no per-slot
  /// plan dropdowns. Sign in / Save session / Test session / Clear
  /// stay (one row group): a fresh sign-in overwrites the saved
  /// session, Save session captures an already-signed-in browser
  /// session without a new window, Clear recovers a corrupt one.
  Widget _accountCard() {
    final account = s.account;
    final email = s.settingsEmail?.trim() ?? '';
    return card(
      Icons.manage_accounts_outlined,
      'Gemini account',
      [
        Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(email.isEmpty ? 'Not logged in' : email,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                    email.isEmpty
                        ? 'Settings-e age login koro — login chara '
                            'animation banano jabe na.'
                        : account.hasSession
                            ? 'Signed in — generation ei account-e cholbe.'
                            : 'Not signed in — niche Sign in chapho.',
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          StatusPill(
            label: account.plan.label,
            color: account.plan == AnimationPlan.pro
                ? Colors.amber.shade700
                : account.plan == AnimationPlan.free
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outline,
            icon: account.plan == AnimationPlan.unknown
                ? Icons.help_outline
                : Icons.verified_outlined,
          ),
        ]),
        if (email.isNotEmpty) Text(animationDailyEstimate(account.plan),
            style: Theme.of(context).textTheme.bodySmall),
        DropdownButtonFormField<AnimationPlan>(
          value: account.plan,
          decoration: const InputDecoration(
              labelText: 'Google AI plan for this account'),
          items: const [
            DropdownMenuItem(
                value: AnimationPlan.unknown, child: Text('Not set')),
            DropdownMenuItem(value: AnimationPlan.pro, child: Text('Pro')),
            DropdownMenuItem(
                value: AnimationPlan.free, child: Text('Free')),
          ],
          onChanged: s.running
              ? null
              : (v) {
                  if (v != null) act(() => s.setPlan(v));
                },
        ),
        const HintText(
            'The plan tag is yours to set - it is never guessed '
            'from the email. Generation always uses this account\u2019s '
            'session only.'),
        ButtonGroup(minItemWidth: 150, children: [
          AppButton(
            label: 'Sign in',
            icon: Icons.login_outlined,
            kind: AppButtonKind.tonal,
            onPressed:
                s.running ? null : () => act(() => s.signIn()),
          ),
          AppButton(
            label: 'Save session',
            icon: Icons.save_outlined,
            kind: AppButtonKind.outline,
            onPressed: s.running
                ? null
                : () => act(() => s.saveBrowserSession()),
          ),
          AppButton(
            label: 'Test session',
            icon: Icons.check_circle_outline,
            kind: AppButtonKind.outline,
            onPressed:
                s.running ? null : () => act(() => s.testSession()),
          ),
          AppButton(
            label: 'Clear',
            icon: Icons.delete_outline,
            kind: AppButtonKind.danger,
            onPressed: s.running
                ? null
                : () => act(() async {
                      final yes = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                                  title:
                                      const Text('Clear the account?'),
                                  content: const Text(
                                      'This deletes the saved session '
                                      'and plan tag. Sign in again to '
                                      'generate.'),
                                  actions: [
                                    TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: const Text('Cancel')),
                                    FilledButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: const Text('Clear'))
                                  ]));
                      if (yes == true) await s.clearAccount();
                    }),
          ),
        ]),
        if (!account.hasSession)
          const HintText(
              'This account has no saved session yet. Sign in here '
              'first - you sign in yourself in the app browser, no '
              'password is ever asked for or stored.',
              icon: Icons.key_off_outlined),
      ],
      subtitle: 'Settings-er Gmail diyei cholbe — alada account '
          'lagbe na.',
    );
  }

  Widget _galleryCard() {
    final items = s.library;
    // v1.24.11 — Upload-all: every ready, not-yet-queued video,
    // each with its OWN panel type (Charging Animation by default,
    // Live Wallpaper when picked on the card).
    final pending =
        items.where((v) => v.status == 'ready' && !v.published).toList();
    return card(Icons.video_library_outlined, 'Gallery', [
      if (items.isEmpty)
        const Text(
            'No videos yet. Write a prompt and hit Generate - each line '
            'becomes one video.'),
      if (pending.isNotEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(
            label: 'Upload all to Panel (${pending.length})',
            icon: Icons.cloud_upload_outlined,
            kind: AppButtonKind.tonal,
            onPressed: s.running ? null : () => _publishAll(),
          ),
        ),
      for (final v in items) _videoCard(v),
    ]);
  }

  Widget _videoCard(AnimationVideo v) {
    final theme = Theme.of(context);
    final style = animationStyleById(v.styleId);
    final coverFile =
        v.coverPath.isNotEmpty ? File(v.coverPath) : null;
    final coverExists = coverFile != null && coverFile.existsSync();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 76,
                height: 135,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                clipBehavior: Clip.antiAlias,
                child: coverExists
                    ? Image.file(coverFile, fit: BoxFit.cover)
                    : _localPreviewOrPlayMark(v, theme),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        v.title.isNotEmpty ? v.title : v.prompt,
                        style: theme.textTheme.titleMedium,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 4),
                    Wrap(spacing: 6, runSpacing: 4, children: [
                      for (final chip in [
                        '${v.durationSeconds}s',
                        style.label,
                        '${v.width}x${v.height}',
                        v.fpsLabel,
                        'Account ${v.accountSlot}',
                        v.status,
                        if (v.published) 'Queued: ${v.dbName}',
                      ])
                        Chip(
                          label: Text(chip),
                          visualDensity: VisualDensity.compact,
                          labelStyle: theme.textTheme.labelSmall,
                        ),
                    ]),
                    // v1.24.11 — a failed line keeps only the red
                    // error icon; the reason stays in the Generation
                    // log (never pasted on the card).
                    if (v.status == 'failed')
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Tooltip(
                          message: 'Failed — see Generation log',
                          child: Icon(Icons.error_outline,
                              size: 18,
                              color: theme.colorScheme.error),
                        ),
                      ),
                    if (v.fpsNote.isNotEmpty && v.isReady)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(v.fpsNote,
                            style: theme.textTheme.bodySmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis),
                      ),
                  ],
                ),
              ),
            ]),
            // v1.24.11 — per-video panel type: Charging Animation by
            // default, Live Wallpaper when picked here. Locked once
            // the video is queued (published) — the panel record is
            // already filed by then. Upload-all uses each video's
            // own choice.
            if (v.isReady)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Panel:',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.7))),
                    _panelTypeChip(v, kVideoPanelTypeCharging),
                    _panelTypeChip(v, kVideoPanelTypeLive),
                  ],
                ),
              ),
            // v1.24.11 — manual cover picker: the 3-4s window frames
            // for this video; tap one to make it the upload cover
            // (honoured with NO luminance gate), 'Auto' clears the
            // pick. Dark candidates are dimmed, never hidden.
            if (v.isReady && !v.published) _coverPickerRow(v),
            const Divider(height: 16),
            Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  IconButton(
                      tooltip: 'Play',
                      icon: const Icon(Icons.play_arrow),
                      onPressed: v.localPath.isEmpty
                          ? null
                          : () => _playVideo(v)),
                  // v1.24.11 — Save to Gallery (Android only; the
                  // button is disabled elsewhere with the reason).
                  IconButton(
                      tooltip: GallerySave.supported
                          ? 'Save to Gallery'
                          : 'Save to Gallery is Android only',
                      icon: const Icon(Icons.photo_library_outlined),
                      onPressed: (v.localPath.isEmpty ||
                              !GallerySave.supported)
                          ? null
                          : () => _saveToGallery(v)),
                  IconButton(
                      tooltip: 'Edit metadata',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _editItem(v)),
                  if (v.status == 'failed')
                    IconButton(
                        tooltip: 'Retry post-processing',
                        icon: const Icon(Icons.refresh_outlined),
                        onPressed: s.running
                            ? null
                            : () => act(() async {
                                  v.status = 'generating';
                                  v.error = '';
                                  changed();
                                  await s.finishProcessing(v);
                                  snack(v.status == 'ready'
                                      ? 'Video finished.'
                                      : 'Still failing: ${v.error}');
                                })),
                  if (v.isReady && !v.published)
                    IconButton(
                        tooltip: 'Upload to panel',
                        icon: const Icon(Icons.cloud_upload_outlined),
                        onPressed: () => _publishItem(v)),
                  IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _deleteItem(v)),
                ]),
          ],
        ),
      ),
    );
  }

  Future<void> _playVideo(AnimationVideo v) async {
    final uri = Uri.file(v.localPath);
    final ok = await launchUrl(uri,
        mode: LaunchMode.externalApplication);
    if (!ok) snack('Could not open the video player for this file.');
  }

  /// v1.24.11 — local preview frame for a video card: one real frame
  /// captured from the local file (see animation_cover.dart), shown
  /// while the video has no cover yet. Requested once per video, one
  /// at a time; a failed capture leaves the play mark.
  void _requestLocalPreview(AnimationVideo v) {
    if (_localPreviewRequested.contains(v.id)) return;
    if (v.localPath.isEmpty || !File(v.localPath).existsSync()) return;
    _localPreviewRequested.add(v.id);
    _localPreviewQueue = _localPreviewQueue.then((_) async {
      if (!mounted) return;
      try {
        final bytes = await captureLocalPreviewFrame(v.localPath);
        if (!mounted || bytes == null || bytes.isEmpty) return;
        setState(() => _localPreview[v.id] = bytes);
      } catch (_) {
        // The play mark stays; nothing else to do.
      }
    });
  }

  Widget _localPreviewOrPlayMark(AnimationVideo v, ThemeData theme) {
    final bytes = _localPreview[v.id];
    if (bytes != null) {
      return Image.memory(bytes,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Icon(Icons.movie_outlined,
              size: 32, color: theme.colorScheme.outline));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _requestLocalPreview(v);
    });
    return Icon(Icons.movie_outlined,
        size: 32, color: theme.colorScheme.outline);
  }

  /// v1.24.11 — one panel-type chip: the choice is persisted on
  /// the video (service.setVideoPanelType) so the next upload —
  /// single or Upload-all — sends it as the record's contentType,
  /// which is the section the panel files it under. Disabled once
  /// the video is queued or a job is running.
  Widget _panelTypeChip(AnimationVideo v, String type) {
    final selected = v.panelType == type;
    final locked = s.running || v.published;
    return ChoiceChip(
      key: ValueKey(
          'animPanelType-${type == kVideoPanelTypeLive ? 'live' : 'charging'}-${v.id}'),
      label: Text(videoPanelTypeLabel(type),
          style: const TextStyle(fontSize: 11)),
      selected: selected,
      onSelected:
          locked ? null : (_) => act(() => s.setVideoPanelType(v, type)),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(horizontal: 6),
    );
  }

  /// v1.24.11 — the manual cover picker row (under the split,
  /// above the spec line): the candidate frames for this video,
  /// each tappable (picked one gets a check), 'Auto' clears the
  /// pick. Dark candidates are dimmed, never hidden — the user may
  /// still pick one.
  Widget _coverPickerRow(AnimationVideo v) {
    final thumbs = _coverThumbs[v.id];
    if (thumbs == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadCoverCandidates(v);
      });
      return const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Text('Cover frames load hocche…',
            style: TextStyle(fontSize: 11)),
      );
    }
    if (thumbs.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Text('Cover frame pawa jayni — upload-e auto capture '
            'cholbe.',
            style: TextStyle(fontSize: 11)),
      );
    }
    final picked = v.pickedCoverTimeMs;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Text('Cover frame:',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
            const SizedBox(width: 6),
            ChoiceChip(
              key: ValueKey('animCoverAuto-${v.id}'),
              label: const Text('Auto', style: TextStyle(fontSize: 11)),
              selected: picked < 0,
              onSelected: (_) => _pickCover(v, -1),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              labelPadding: const EdgeInsets.symmetric(horizontal: 4),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            if (picked >= 0)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text('Picked: ${(picked / 1000).toStringAsFixed(2)}s',
                    style: const TextStyle(fontSize: 11)),
              ),
          ]),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in thumbs)
                GestureDetector(
                  key: ValueKey('animCover-${v.id}-${c.timeMs}'),
                  onTap: () => _pickCover(v, c.timeMs),
                  child: Stack(
                    children: [
                      Opacity(
                        opacity: (c.luma != null &&
                                c.luma! < kCoverMinLuminance)
                            ? 0.45
                            : 1.0,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.memory(c.bytes,
                              width: 44,
                              height: 78,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const SizedBox(width: 44, height: 78)),
                        ),
                      ),
                      if (picked == c.timeMs)
                        const Positioned(
                          right: 2,
                          top: 2,
                          child: Icon(Icons.check_circle,
                              size: 16, color: Colors.green),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// v1.24.11 — captures the candidate frames for one video (the
  /// 3-4s window), one video at a time. A failure leaves the row
  /// empty with the fallback note; the upload's own capture still
  /// runs.
  Future<void> _loadCoverCandidates(AnimationVideo v) async {
    if (_coverCandidatesRequested.contains(v.id)) return;
    if (v.localPath.isEmpty || !File(v.localPath).existsSync()) return;
    _coverCandidatesRequested.add(v.id);
    _coverCandidatesQueue = _coverCandidatesQueue.then((_) async {
      if (!mounted) return;
      try {
        final thumbs =
            await captureCoverCandidates(v.localPath, v.durationSeconds);
        if (!mounted) return;
        setState(() => _coverThumbs[v.id] = thumbs);
      } catch (_) {
        if (mounted) setState(() => _coverThumbs[v.id] = const []);
      }
    });
  }

  /// v1.24.11 — the user tapped a candidate: persist the pick on
  /// the video (service.pickCoverFrame); the upload honours it
  /// with NO luminance gate.
  Future<void> _pickCover(AnimationVideo v, int timeMs) async {
    await act(() => s.pickCoverFrame(v, timeMs));
  }

  /// v1.24.11 — Upload-all: one account pick, then every ready,
  /// not-yet-queued video goes up with its own panel type.
  Future<void> _publishAll() async {
    if (accounts.isEmpty) {
      snack('Configure a distribution account in Settings first.');
      return;
    }
    final name = await showDialog<String>(
        context: context,
        builder: (ctx) =>
            SimpleDialog(title: const Text('Upload all to account'), children: [
              for (final a in accounts)
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx, a), child: Text(a))
            ]));
    if (name != null) {
      await act(() async {
        final done = await s.uploadAllToPanel(name);
        snack(done > 0
            ? '$done video Panel-e upload hoyeche.'
            : 'Kono video upload hoyni — Generation log dekho.');
      });
    }
  }

  Future<void> _saveToGallery(AnimationVideo v) async {
    if (v.localPath.isEmpty) return;
    await act(() async {
      final ok = await GallerySave.saveVideo(
          v.localPath, 'mj_animation_${v.id}.mp4');
      snack(ok
          ? 'Saved to Gallery (Movies/MJ STUDIO).'
          : 'Save to Gallery failed.');
    });
  }

  Future<void> _editItem(AnimationVideo v) async {
    final title = TextEditingController(text: v.title),
        tags = TextEditingController(text: v.tags),
        desc = TextEditingController(text: v.description);
    String panelType = v.panelType == 'LIVE_WALLPAPER'
        ? 'LIVE_WALLPAPER'
        : 'CHARGING_ANIMATION';
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialog) => AlertDialog(
                    title: const Text('Edit listing'),
                    content: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      TextField(
                          controller: title,
                          decoration:
                              const InputDecoration(labelText: 'Title')),
                      TextField(
                          controller: tags,
                          decoration:
                              const InputDecoration(labelText: 'Tags')),
                      DropdownButtonFormField<String>(
                          value: panelType,
                          isExpanded: true,
                          decoration: const InputDecoration(
                              labelText: 'Panel type'),
                          items: const [
                            DropdownMenuItem(
                                value: 'CHARGING_ANIMATION',
                                child: Text('Charging Animation')),
                            DropdownMenuItem(
                                value: 'LIVE_WALLPAPER',
                                child: Text('Live Wallpaper')),
                          ],
                          onChanged: (x) =>
                              setDialog(() => panelType = x ?? panelType)),
                      TextField(
                          controller: desc,
                          maxLines: 3,
                          decoration: const InputDecoration(
                              labelText: 'Description'))
                    ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Save'))
                    ])));
    if (ok == true) {
      await act(() async {
        await s.updateMeta(v,
            title: title.text,
            tags: tags.text,
            description: desc.text,
            panelType: panelType);
        snack('Listing saved.');
      });
    }
    title.dispose();
    tags.dispose();
    desc.dispose();
  }

  Future<void> _publishItem(AnimationVideo v) async {
    if (accounts.isEmpty) {
      snack('Configure a distribution account in Settings first.');
      return;
    }
    final name = await showDialog<String>(
        context: context,
        builder: (ctx) =>
            SimpleDialog(title: const Text('Upload to account'), children: [
              for (final a in accounts)
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx, a), child: Text(a))
            ]));
    if (name != null) {
      await act(() async {
        await s.publish(v, name);
        snack('Published to $name.');
      });
    }
  }

  Future<void> _deleteItem(AnimationVideo v) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Delete video?'),
                content: Text(v.published
                    ? 'This also deletes its queue entry and R2 files.'
                    : 'This deletes the local video file.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Delete'))
                ]));
    if (yes == true) {
      await act(() => s.delete(v));
    }
  }
}

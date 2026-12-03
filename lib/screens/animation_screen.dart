import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../animation/animation_cover.dart';
import '../animation/animation_models.dart';
import '../animation/animation_playback.dart';
import '../animation/animation_service.dart';
import '../animation/animation_spec.dart';
import '../animation/gallery_save.dart';
import '../app_theme.dart';
import '../keep_awake.dart';
import '../widgets/ui_kit.dart';

/// Animation Studio working screen: Create + Gallery.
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
/// visible watermark). Bulk has a one-message switch ("Send all
/// prompts in one message", directly under the prompts box);
/// cards show a locally captured preview frame until
/// the cover arrives, and a failed line shows its reason on the
/// card. Each card also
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
/// v1.24.13: the account card itself is gone too — sign-in lives in
/// Settings (the "Gemini web session" card there already owns the
/// one Google sign-in). Only the Pro/Free pill stays, in the Create
/// card header (tap it to change the plan tag). With no saved
/// session, Generate refuses with "Settings-e giye Sign in koro".
/// Style / mood, Gemini model and Duration are compact dropdowns
/// now (chips and full-width model rows were too big).
///
/// v1.24.14: the prompts box gets a small Clear button (empties
/// only the prompts text, disabled when the box is empty, no
/// confirm). The bulk one-message switch is now in English
/// ("Send all prompts in one message") and sits directly under
/// the prompts box it belongs to; behaviour unchanged.
///
/// v1.24.15: the session is the SHARED Gemini session Settings
/// writes (`gemini_web_session`) — a Settings sign-in now really
/// signs Animation in. The bottom bar NEVER shows an email: the
/// session JSON carries cookies only, so the app cannot prove
/// which Google account it belongs to. It shows status + plan
/// only ("Gemini: Signed in · Pro" / "Gemini: Not signed in").
/// The Settings Gmail stays visible only in Settings.
///
/// v1.24.16: a generation that proved the saved session dead
/// (Google refused it, browser jar could not renew) is remembered
/// by the service ([AnimationService.sessionExpired]) — the bottom
/// bar then says the session expired and points at Settings >
/// Renew sign in, instead of claiming "Signed in" while every
/// generation fails. A failed video card shows no fps chip (no
/// conversion is pending when generation failed) and no "Account
/// 1" chip (there is only one account).
///
/// v1.24.20: battery-exemption card above the Create card (Zedge v77
/// pattern) — the foreground service alone does not stop HiOS from
/// throttling the run when the screen goes off; the card shows only
/// when the app is battery-Optimized, with an "Allow koro" button
/// that opens the system background-running dialog. Generation start
/// also logs the battery state, so a screen-off stall can be pinned
/// on the phone vs the page.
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

  /// v1.24.20 — battery-exemption state, re-checked every time the
  /// screen opens (Zedge v77 pattern): HiOS kills background work
  /// even with the foreground service unless the app is
  /// battery-Unrestricted. null = not checked yet (no card shows).
  bool? _batteryOk;
  bool _batteryDismissed = false;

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
    _checkBattery();
  }

  /// v1.24.20 — one cheap platform-channel call; no card, no block
  /// when the app is already Unrestricted or the platform is not
  /// Android (KeepAwake.supported is false there).
  Future<void> _checkBattery() async {
    if (!KeepAwake.supported) return;
    final ok = await KeepAwake.batteryUnrestricted();
    if (mounted) setState(() => _batteryOk = ok);
  }

  Future<void> _askBattery() async {
    await KeepAwake.askBatteryUnrestricted();
    // The system dialog returns to the app; re-check a moment later.
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    setState(() => _batteryDismissed = false);
    await _checkBattery();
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
          {String? subtitle, Widget? trailing}) =>
      Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: SectionCard(
              icon: icon,
              title: title,
              subtitle: subtitle,
              trailing: trailing,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final w in children)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 10), child: w)
                  ])));

  /// v1.24.20 — battery-exemption card: shown only when the app is
  /// battery-Optimized (restricted), so a screen-off stall is caught
  /// BEFORE the user starts a generation instead of after it. The
  /// Allow button opens the system "Let app always run in
  /// background?" dialog; the X hides the card for this visit only.
  Widget _batteryCard() => card(
        Icons.battery_alert,
        'Screen off-e generation',
        [
          const HintText(
            'Phone battery save chalu ache — screen off thakle '
            'generation thamte pare. Unrestricted korle lock '
            'screen-eo generation cholbe.',
          ),
          AppButton(
            key: const ValueKey('animBatteryAllow'),
            label: 'Allow koro',
            icon: Icons.battery_full,
            onPressed: _askBattery,
          ),
        ],
        trailing: IconButton(
          key: const ValueKey('animBatteryDismiss'),
          icon: const Icon(Icons.close),
          tooltip: 'Hide',
          onPressed: () => setState(() => _batteryDismissed = true),
        ),
      );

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
                // v1.24.20 — battery-exemption card, only when the
                // app is battery-Optimized on Android.
                if (KeepAwake.supported &&
                    _batteryOk == false &&
                    !_batteryDismissed)
                  _batteryCard(),
                card(Icons.movie_outlined, 'Create animation', [
                  // v1.24.14 — Clear button for the prompts box only.
                  // It empties the prompts text and nothing else
                  // (Style / model / Duration / switches / gallery /
                  // log are untouched). Disabled while the box is
                  // empty or a generation is running; no confirm.
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Prompts — one per line',
                            style:
                                TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      TextButton.icon(
                        key: const ValueKey('animClearPrompts'),
                        onPressed: (prompts.text.isEmpty || s.running)
                            ? null
                            : () {
                                prompts.clear();
                                s.promptsText = '';
                                setState(() {});
                              },
                        icon: const Icon(Icons.clear, size: 18),
                        label: const Text('Clear'),
                      ),
                    ],
                  ),
                  TextField(
                    controller: prompts,
                    enabled: !s.running,
                    maxLines: 5,
                    minLines: 3,
                    decoration: const InputDecoration(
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
                  // v1.24.14 — bulk one-message switch, in English,
                  // directly under the prompts box it belongs to.
                  // ONE Gemini message for every line. Off (default,
                  // safe) = one message per line. Only offered when
                  // there is more than one line.
                  if (animationPromptList(prompts.text).length > 1)
                    SwitchListTile(
                      key: const ValueKey('animBulkOneMessage'),
                      title: const Text('Send all prompts in one message',
                          style: TextStyle(fontSize: 13)),
                      subtitle: const Text(
                          'Gemini creates every video in one task. '
                          'Off = one message per line (safer).',
                          style: TextStyle(fontSize: 11)),
                      value: s.bulkOneMessage,
                      onChanged: s.running
                          ? null
                          : (v) =>
                              setState(() => s.bulkOneMessage = v),
                      contentPadding: EdgeInsets.zero,
                    ),
                  DropdownButtonFormField<String>(
                    initialValue: s.styleId,
                    decoration:
                        const InputDecoration(labelText: 'Style / mood'),
                    items: [
                      for (final style in animationStyles)
                        DropdownMenuItem(
                            value: style.id,
                            child: Text(style.label)),
                    ],
                    onChanged: s.running
                        ? null
                        : (v) {
                            if (v != null) {
                              setState(() => s.styleId = v);
                            }
                          },
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: s.modelId,
                    decoration:
                        const InputDecoration(labelText: 'Gemini model'),
                    items: [
                      for (final model in kAnimationChatModels)
                        DropdownMenuItem(
                            value: model.id,
                            enabled: !model.locked,
                            child: Text(
                                '${model.label} — ${model.subtitle}')),
                    ],
                    onChanged: s.running
                        ? null
                        : (v) {
                            if (v != null) setState(() => s.setModel(v));
                          },
                  ),
                  const HintText(
                      'Neon is the default: the model is picked in the '
                      'Gemini page before the prompt is typed. Carbon is '
                      'locked in the picker.'),
                  DropdownButtonFormField<int>(
                    initialValue: s.durationSeconds,
                    decoration:
                        const InputDecoration(labelText: 'Duration'),
                    items: [
                      for (final d in animationDurations)
                        DropdownMenuItem(
                            value: d, child: Text('${d}s')),
                    ],
                    onChanged: s.running
                        ? null
                        : (v) {
                            if (v != null) {
                              setState(() => s.durationSeconds = v);
                            }
                          },
                  ),
                  SwitchListTile(
                    title: const Text('Seamless loop'),
                    value: s.seamlessLoop,
                    onChanged: s.running
                        ? null
                        : (v) => setState(() => s.seamlessLoop = v),
                    contentPadding: EdgeInsets.zero,
                  ),
                  // v1.24.30 — Task mode row (Zedge v168 reference,
                  // same position and look as Zedge's row under the
                  // Seamless loop switch). Unlike Zedge, Task mode is
                  // MANDATORY in MJ — there is no Chat fallback (Chat
                  // mode is what put the watermark on his videos), so
                  // the switch is locked ON: tapping it off only shows
                  // the note and stays ON. Disabled while running.
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Task mode',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.7))),
                            Text('Background-e banbe, sesh hole janabe',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.54))),
                          ],
                        ),
                      ),
                      Switch(
                        key: const ValueKey('animTaskSwitch'),
                        value: true,
                        onChanged: s.running
                            ? null
                            : (v) {
                                if (!v) {
                                  snack('Task mode off kora jabe na — Chat '
                                      'mode-e video banale watermark ashe, '
                                      'tai Task mode sob somoy ON thakbe');
                                }
                              },
                      ),
                    ],
                  ),
                  const HintText(
                      'Portrait 9:16 locked, final size exactly 1620x2880, '
                      '60fps target, no audio. Task mode-e 10s / 60fps '
                      'backend-ei set thake; Task mode confirm holei video '
                      'oi duration/fps-e banabe — Cloudinary loop lage na; '
                      'size, frame rate and silence are set by '
                      'post-processing. No API key: generation uses the '
                      'Gemini session signed in from Settings.'),
                ], trailing: _planPill()),
                _galleryCard(),
              ],
            ),
    );
  }

  /// v1.24.15 — bottom-bar status, status + plan only, NEVER an
  /// email (the session JSON carries cookies only — see the
  /// identity rule in the file doc comment).
  ///
  /// v1.24.16 — a session the last generation PROVED dead is not
  /// "Signed in": the store still holds the dead JSON, so
  /// hasSession is true, but the bar says expired and points at
  /// Settings > Renew sign in.
  String _statusLine() {
    if (s.sessionExpired) {
      return 'Gemini session expired — Settings-e Renew sign in koro';
    }
    final signed = s.account.hasSession ? 'Signed in' : 'Not signed in';
    final plan = s.account.plan;
    return plan == AnimationPlan.unknown
        ? 'Gemini: $signed'
        : 'Gemini: $signed · ${plan.label}';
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
                // v1.24.15 — NEVER an email here: the session JSON
                // carries cookies only, so the app cannot prove
                // which Google account it belongs to. Status + the
                // user's own plan tag only.
                child: Text(
                    s.task.isNotEmpty
                        ? s.task
                        : !s.loggedIn
                            ? 'Settings-e age login koro'
                            : _statusLine(),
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

  /// v1.24.13 — the ONLY account-related control left on this screen:
  /// a small Pro/Free pill (the stored plan tag, the user's own pick
  /// — never guessed from the email). Tap it to change Pro / Free /
  /// Not set; the choice persists in the same stored key. No email
  /// line, no sign-in buttons, no estimate — those live in Settings.
  Widget _planPill() {
    final plan = s.account.plan;
    return InkWell(
      key: const ValueKey('animPlanPill'),
      borderRadius: BorderRadius.circular(20),
      onTap: s.running
          ? null
          : () async {
              final picked = await showDialog<AnimationPlan>(
                context: context,
                builder: (ctx) => SimpleDialog(
                  title: const Text('Google AI plan'),
                  children: [
                    for (final p in AnimationPlan.values)
                      SimpleDialogOption(
                        onPressed: () => Navigator.pop(ctx, p),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(p.label),
                        ),
                      ),
                  ],
                ),
              );
              if (picked != null) await act(() => s.setPlan(picked));
            },
      child: StatusPill(
        label: plan.label,
        color: plan == AnimationPlan.pro
            ? Colors.amber.shade700
            : plan == AnimationPlan.free
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outline,
        icon: plan == AnimationPlan.unknown
            ? Icons.help_outline
            : Icons.verified_outlined,
      ),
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
      // v1.24.14 — Clear all sits next to Upload-all in the Gallery
      // header. It asks once, then clears the LOCAL gallery only
      // (panel records are never touched). Hidden while the gallery
      // is empty, so it is never tappable with nothing to clear.
      if (items.isNotEmpty)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (pending.isNotEmpty)
              AppButton(
                label: 'Upload all to Panel (${pending.length})',
                icon: Icons.cloud_upload_outlined,
                kind: AppButtonKind.tonal,
                expand: false,
                onPressed: s.running ? null : () => _publishAll(),
              ),
            AppButton(
              key: const ValueKey('animClearAllGallery'),
              label: 'Clear all',
              icon: Icons.delete_sweep_outlined,
              kind: AppButtonKind.danger,
              expand: false,
              onPressed: s.running ? null : () => _confirmClearGallery(),
            ),
          ],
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
            // v1.24.25 — TOP of the card: title → description →
            // tags, in that order. The specs moved out of the
            // scattered Wrap into one grouped box beside the cover.
            Text(
                v.title.isNotEmpty ? v.title : v.prompt,
                key: ValueKey('animCardTitle-${v.id}'),
                style: theme.textTheme.titleMedium,
                maxLines: 2,
                overflow: TextOverflow.ellipsis),
            if (v.description.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(v.description.trim(),
                    key: ValueKey('animCardDescription-${v.id}'),
                    style: theme.textTheme.bodySmall,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis),
              ),
            if (v.tags.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(v.tags.trim(),
                    key: ValueKey('animCardTags-${v.id}'),
                    style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.6)),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
              ),
            const SizedBox(height: 8),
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
                    // v1.24.25 — ONE SIDE: all specs grouped in one
                    // dedicated spec box beside the cover (was a
                    // Wrap scattering across 4 rows).
                    Container(
                      key: ValueKey('animCardSpecs-${v.id}'),
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final spec in <(String, String)>[
                            ('Duration', '${v.durationSeconds}s'),
                            ('Style', style.label),
                            ('Size', '${v.width}x${v.height}'),
                            // v1.24.16 — a FAILED video has no file,
                            // so no conversion is pending: never show
                            // the "24fps — 60fps pending" line on it.
                            if (v.status != 'failed') ('FPS', v.fpsLabel),
                            ('Status', v.status),
                            if (v.published) ('Queued', v.dbName),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Text('${spec.$1}: ${spec.$2}',
                                  style: theme.textTheme.bodySmall),
                            ),
                        ],
                      ),
                    ),
                    // v1.24.31 — the Generation log card is hidden,
                    // so a failed video's reason shows ON its own
                    // card (the log was the only place it appeared).
                    // The internal log still records the same line.
                    if (v.status == 'failed')
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.error_outline,
                                size: 18,
                                color: theme.colorScheme.error),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                v.error.isNotEmpty ? v.error : 'Failed',
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.error),
                              ),
                            ),
                          ],
                        ),
                      ),
                    // v1.24.18 — AUTO AI metadata state: while the
                    // fetch runs the card shows a small spinner +
                    // note; a failed fetch shows the Banglish note +
                    // manual retry. The video itself stays ready
                    // either way — a failed fetch never blocks it.
                    if (s.isMetadataGenerating(v))
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2),
                            ),
                            const SizedBox(width: 6),
                            Text('AI Metadata banacche…',
                                style: theme.textTheme.bodySmall),
                          ],
                        ),
                      ),
                    if (v.metadataFailed && v.isReady)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                  'AI Metadata hoyni — abar try koro.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.error)),
                            ),
                            TextButton(
                              onPressed: () async {
                                await act(
                                    () => s.generateMetadataForVideo(v));
                              },
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ]),
            // v1.24.25 — fps note FULL WIDTH below the cover/spec
            // row, shown in full: the old maxLines: 2 cut it off
            // mid-word on his phone ("Install ffpme…").
            if (v.fpsNote.isNotEmpty && v.isReady)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(v.fpsNote,
                    key: ValueKey('animCardFpsNote-${v.id}'),
                    style: theme.textTheme.bodySmall),
              ),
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

  /// v1.24.25 — play IN the app: on Android the MP4 opens in the
  /// built-in Gecko browser (Gecko bundles its own decoders, so it
  /// plays what the phone's hardware decoder rejects); the old
  /// launchUrl path opened a local file in an EXTERNAL browser,
  /// which plays nothing on Android. A missing file shows a note
  /// and opens nothing.
  Future<void> _playVideo(AnimationVideo v) async {
    if (v.localPath.isEmpty || !File(v.localPath).existsSync()) {
      snack('Video file-ta pawa jayni — abar generate koro.');
      return;
    }
    final ok = await openVideoFile(v.localPath);
    if (!ok) {
      snack('Video-ta app-e khola jayni — phone-er player ei file-ta '
          'support kore na mone hocche.');
    }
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
            : 'Kono video upload hoyni.');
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

  /// v1.24.14 — Clear all (Gallery header): asks ONCE, then removes
  /// every video from the local gallery. Panel records, prompts,
  /// settings and the log are untouched — see
  /// [AnimationService.clearGalleryLocal].
  Future<void> _confirmClearGallery() async {
    final n = s.library.length;
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Clear all videos?'),
                content: Text(
                    'This removes all $n video${n == 1 ? '' : 's'} from '
                    'the gallery on this phone. Already-uploaded panel '
                    'records are NOT deleted.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Clear all'))
                ]));
    if (yes == true) {
      await act(() async {
        await s.clearGalleryLocal();
        snack('Gallery cleared.');
      });
    }
  }
}

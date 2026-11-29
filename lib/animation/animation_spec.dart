/// Animation Studio spec (v1.24.4): the fixed deliverable for every
/// generated video. Portrait 9:16 is LOCKED - there is no landscape
/// option anywhere in this section.
///
/// HONEST LIMITS (see ANIMATION_FIX.md):
/// * Veo / the Gemini page generates at most 1080p, 24fps per clip.
///   The 1620x2880 size and the 60fps target are reached by
///   post-processing (Cloudinary upscale + frame interpolation), not by
///   the generation itself. The duration is whatever Task mode was
///   asked for (default 10s) — v1.24.28: Task mode generates the
///   requested length natively, so there is no 8s cap and no cloud
///   loop; a delivered file is measured and labelled by its real
///   length, never extended silently.
/// * The session driver (Task mode in the signed-in Gemini page) is
///   experimental and unproven live until the user runs it.
library;

import '../ringtone/ringtone_policy.dart';

/// Final deliverable size: exactly 1620 x 2880 (portrait 9:16).
const animationTargetWidth = 1620;
const animationTargetHeight = 2880;

/// The only aspect ratio this section ever requests or delivers.
const animationAspectRatio = '9:16';

/// Size the generation itself arrives at (9:16, 1080p) before the
/// upscale step brings it to 1620x2880.
const animationGeneratedWidth = 1080;
const animationGeneratedHeight = 1920;

/// Frame rates. Veo natively outputs 24fps; the section targets 60fps
/// in the final file via frame interpolation (see
/// AnimationPostprocess). A file that did not go through the
/// conversion MUST be labelled 24fps, never 60fps.
const animationFpsTarget = 60;
const animationFpsNative = 24;

/// Clip lengths the user can pick in the Duration dropdown, in
/// seconds. Task mode generates the requested length natively —
/// the prompt asks for it directly (v1.24.28, user live report:
/// "task mode on thakle ... 20 second-o dao seta banabe") — so
/// there is no generation cap and no cloud loop. The 20s in that
/// report was him explaining Task-mode capability, NOT a request:
/// the picker stays [4, 6, 8, 10] with 10s default.
const animationDurations = <int>[4, 6, 8, 10];

/// The default clip length: 10s (v1.24.27, user order).
const animationDefaultDuration = 10;

/// One style of the Animation Studio style/mood picker. The phrase is
/// the exact text appended to the master prompt (same six styles as
/// the Zedge animation master prompt).
class AnimationStyle {
  const AnimationStyle(this.id, this.label, this.phrase);
  final String id;
  final String label;
  final String phrase;
}

const animationStyles = <AnimationStyle>[
  AnimationStyle('cinematic', 'Cinematic',
      'cinematic lighting, editorial photography, dramatic depth'),
  AnimationStyle('neon', 'Neon Glow',
      'vibrant neon glow, high contrast, electric colors'),
  AnimationStyle('golden', 'Golden Luxury',
      'warm golden luxury, premium product photography, rich gold tones'),
  AnimationStyle('calm', 'Calm',
      'calm serene mood, soft diffused light, peaceful atmosphere'),
  AnimationStyle('energetic', 'Energetic',
      'dynamic energetic motion, bold vivid colors, high energy'),
  AnimationStyle('dark', 'Dark Moody',
      'dark moody atmosphere, dramatic rim light, deep shadows'),
];

AnimationStyle animationStyleById(String id) {
  for (final s in animationStyles) {
    if (s.id == id) return s;
  }
  return animationStyles[1]; // Neon Glow is the default style.
}

/// Clamps [seconds] to the nearest allowed delivery duration
/// (4, 6, 8 or 10). This is the length the DELIVERED file must be.
/// v1.24.28 — the v1.24.27 generation cap (Veo makes at most 8s,
/// `generationDurationFor` mapping 10→8) is GONE on the user's
/// order: Task mode generates the requested duration natively, so
/// the prompt asks for it directly and the cloud loop is removed.
/// This clamp against [animationDurations] (maximum 10s) is the
/// only clamp left.
int clampAnimationDuration(int seconds) {
  var best = animationDurations.first;
  var bestDiff = (seconds - best).abs();
  for (final d in animationDurations) {
    final diff = (seconds - d).abs();
    if (diff < bestDiff) {
      best = d;
      bestDiff = diff;
    }
  }
  return best;
}

/// v1.24.11 — chat-model picker for the Gemini page (ported from
/// Zedge v168 `windows_video_driver_script.dart` / `content.js`).
/// The "model" here is the Gemini chat model, NOT the animation
/// style: the driver picks it in the page's model chip before typing
/// the Task prompt (Task mode AND the chosen model, both). Neon is
/// the default: the user reports live that selecting the Neon task
/// shows NO visible watermark on the finished video. Carbon is
/// locked (his screenshot shows it with a padlock), so the picker
/// shows it disabled and the driver falls back to Neon.
class AnimationChatModel {
  const AnimationChatModel({
    required this.id,
    required this.label,
    required this.subtitle,
    this.locked = false,
  });
  final String id;
  final String label;
  final String subtitle;
  final bool locked;

  /// Texts the in-page driver matches against the picker option.
  List<String> get matchTexts {
    switch (id) {
      case 'auto':
        return const ['Auto'];
      case 'hydrogen':
        return const ['Everyday help', 'Hydrogen'];
      case 'neon':
        return const ['Deeper analysis', 'Neon'];
      case 'carbon':
        return const ['Code & complex work', 'Carbon'];
      default:
        return [label];
    }
  }
}

const List<AnimationChatModel> kAnimationChatModels = [
  AnimationChatModel(id: 'auto', label: 'Auto', subtitle: 'Adapts to your needs'),
  AnimationChatModel(
      id: 'hydrogen', label: 'Everyday help', subtitle: '4 Hydrogen'),
  AnimationChatModel(
      id: 'neon', label: 'Deeper analysis', subtitle: '4 Neon'),
  AnimationChatModel(
      id: 'carbon',
      label: 'Code & complex work',
      subtitle: '4 Carbon',
      locked: true),
];

/// The model the section starts on: Neon.
const String kDefaultAnimationChatModel = 'neon';

AnimationChatModel animationChatModelById(String id) {
  for (final m in kAnimationChatModels) {
    if (m.id == id) return m;
  }
  return kAnimationChatModels[2]; // Neon default.
}

/// Short originality clause appended to EVERY built prompt.
///
/// v1.24.18 — strengthened (second layer under the input-side
/// Copyright Guard, which already blocks flagged prompts before
/// sending): the common-copy traps are now named explicitly, so a
/// prompt that slips past the guard still cannot ask for a
/// character, a likeness, a logo, a trademarked design, a film
/// scene or a song.
///
/// v1.24.22 — strengthened again: "not a copy" was not enough —
/// a video can be a fresh render yet still LOOK like a popular
/// work. The clause now also bans resemblance and derivation,
/// bans imitating any known artist/creator/studio style, bans
/// recreating any famous scene, location or moment, and tells
/// the model to reinterpret a lookalike prompt into something
/// entirely new and unrecognizable as that work.
const animationOriginalityClause =
    'Make it fully original — an entirely new invention, not a copy, '
    'not a resemblance, and not a derivative of any existing artwork, '
    'video, character, brand or franchise: a new composition, viewpoint '
    'and palette that could not be mistaken for any existing or popular '
    'work. Do not imitate any known artist, creator or studio style. '
    'Do not recreate any famous scene, location or moment. If the prompt '
    'resembles something that already exists, reinterpret it into '
    'something completely new and unrecognizable as that work — no existing '
    'character, no celebrity likeness, no logo, no trademarked design, '
    'no film scene, no song.';

/// Builds the master prompt sent to the Gemini page, exactly in this
/// order: video-first lead + user prompt + style phrase + duration +
/// 'seamless loop' + spec suffix + originality clause.
String buildAnimationMasterPrompt({
  required String userPrompt,
  required AnimationStyle style,
  required int durationSeconds,
  required bool seamlessLoop,
}) {
  final prompt = userPrompt.trim();
  // v1.24.28 — the prompt asks for the requested duration
  // DIRECTLY: Task mode generates it natively (user live report),
  // so there is no 8s generation cap and no cloud loop. The only
  // clamp is the 10s picker maximum.
  final seconds = clampAnimationDuration(durationSeconds);
  final loop = seamlessLoop ? ', seamless loop' : '';
  return 'Create a vertical video animation: $prompt. '
      '${style.phrase}. Duration $seconds seconds$loop. '
      '1620x2880 vertical 9:16, 60fps, realistic, sharp detailed, '
      'high production value, smooth natural motion, stable framing, '
      'clean cinematic lighting, rich detailed layered background '
      'with depth, background in sharp focus, full environment '
      'matching the scene, no plain or empty background, no text, '
      'no logo, no watermark, no audio, completely silent, no sound, '
      'no music, no voice. $animationOriginalityClause';
}

/// One line per prompt, like the Batch Sets / Ringtone prompts box.
List<String> animationPromptList(String text) => [
      for (final line in text.split('\n'))
        if (line.trim().isNotEmpty) line.trim()
    ];

/// v1.24.11 — bulk one-message master prompt (ported from Zedge v169
/// `_batchTaskPrompt`): ONE Task message asking Gemini for [n]
/// separate videos, one per numbered prompt, in order, prompts kept
/// separate. Each numbered video is built with the same master
/// prompt a single generation would send.
String buildAnimationBulkMasterPrompt(
  List<String> userPrompts, {
  required AnimationStyle style,
  required int durationSeconds,
  required bool seamlessLoop,
}) {
  final n = userPrompts.length;
  final b = StringBuffer()
    ..write('Create $n separate animation videos now — one animated MP4 '
        'file for EACH of the $n prompts below ($n videos in total), '
        'not images and not keyframes. Every video: size 1620x2880, '
        '9:16 vertical, 60 frames per second. Make each one fully original '
        'and unique — an entirely new invention, not a copy, not a '
        'resemblance, and not a derivative of any existing video, artwork, '
        'character, brand or franchise, that could not be mistaken for '
        'any existing or popular work; do not imitate any known artist, '
        'creator or studio style, and do not recreate any famous scene, '
        'location or moment. If a prompt resembles something that already '
        'exists, reinterpret it into something completely new and '
        'unrecognizable as that work. No copyrighted element — no existing '
        'character, no celebrity likeness, no logo, no trademarked '
        'design, no film scene, no song. Make all $n '
        'videos in this one task, in order, and keep the prompts '
        'separate.\n\n');
  for (var i = 0; i < n; i++) {
    final built = buildAnimationMasterPrompt(
      userPrompt: userPrompts[i],
      style: style,
      durationSeconds: durationSeconds,
      seamlessLoop: seamlessLoop,
    );
    b.write('Video ${i + 1}: $built\n\n');
  }
  return b.toString().trim();
}

/// v1.24.11 — Copyright Guard for animation prompts: a line naming a
/// protected brand / character / celebrity never reaches Gemini.
/// Reuses the ringtone metadata guard (the IP regex plus the ~340
/// protected-names list). Returns the flagged terms ([] = clean).
/// The bulk runner skips flagged lines; the single runner refuses
/// with the reason.
List<String> checkAnimationPromptSafety(String prompt) {
  if (prompt.trim().isEmpty) return const [];
  final issues = RingtonePolicy.issues(prompt: prompt);
  // RingtonePolicy reports "prompt: protected name X" — the bulk
  // runner only needs the matched terms.
  return [
    for (final i in issues)
      i.replaceFirst(RegExp(r'^prompt: '), ''),
  ];
}

/// Daily generation estimate for the one Animation account, from the
/// Flow credit figures the user quoted (daily 50 credits; Veo Lite 8s clip
/// = 10 credits). Pro adds 1,000 monthly credits = ~100 Lite 8s
/// clips a month, roughly 3 extra per day. These are ESTIMATES:
/// Google's credit costs change, so the UI must label them as such.
String animationDailyEstimate(AnimationPlan plan) {
  switch (plan) {
    case AnimationPlan.pro:
      return 'Estimate: ~5 clips/day from the daily 50 credits, plus '
          '~3/day extra from the 1,000 monthly Pro credits.';
    case AnimationPlan.free:
      return 'Estimate: ~5 Veo Lite 8s clips/day from the daily '
          '50 credits.';
    case AnimationPlan.unknown:
      return 'Estimate: pick Pro or Free for this account to see its '
          'daily estimate (Free: ~5 Veo Lite 8s clips/day).';
  }
}

/// Google AI plan tag of the Animation account. NEVER inferred from
/// the email or from any other account: it starts [unknown] and the
/// tag is set only by the user picking it for the account (the
/// account itself is the source of truth, and the user updates it
/// himself).
enum AnimationPlan { unknown, pro, free }

extension AnimationPlanLabel on AnimationPlan {
  String get label => switch (this) {
        AnimationPlan.unknown => 'Not set',
        AnimationPlan.pro => 'Pro',
        AnimationPlan.free => 'Free',
      };

  static AnimationPlan fromId(String id) => switch (id) {
        'pro' => AnimationPlan.pro,
        'free' => AnimationPlan.free,
        _ => AnimationPlan.unknown,
      };
}

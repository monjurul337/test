import 'package:flutter_test/flutter_test.dart';
import 'package:mj_studio/animation/animation_spec.dart';

void main() {
  test('spec constants: portrait 9:16 locked at exactly 1620x2880', () {
    expect(animationTargetWidth, 1620);
    expect(animationTargetHeight, 2880);
    expect(animationAspectRatio, '9:16');
    expect(animationTargetWidth < animationTargetHeight, isTrue,
        reason: 'portrait: height must exceed width');
    expect(animationGeneratedWidth, 1080);
    expect(animationGeneratedHeight, 1920);
  });

  test('spec constants: 60fps target, 24fps native', () {
    expect(animationFpsTarget, 60);
    expect(animationFpsNative, 24);
  });

  test('durations are 4/6/8/10 with 10s default', () {
    // v1.24.28 — 15/20 were NOT added: the user's 20s was him
    // explaining Task-mode capability, not a request. Default
    // stays 10s / 60fps in the backend.
    expect(animationDurations, [4, 6, 8, 10]);
    expect(animationDefaultDuration, 10);
  });

  test('duration clamp snaps to the nearest allowed value', () {
    expect(clampAnimationDuration(8), 8);
    expect(clampAnimationDuration(6), 6);
    expect(clampAnimationDuration(4), 4);
    expect(clampAnimationDuration(10), 10);
    expect(clampAnimationDuration(9), 8,
        reason: 'ties go to the shorter clip');
    expect(clampAnimationDuration(7), 6,
        reason: 'ties go to the shorter clip');
    expect(clampAnimationDuration(5), 4,
        reason: 'ties go to the shorter clip');
    expect(clampAnimationDuration(3), 4);
    expect(clampAnimationDuration(0), 4);
  });

  test('v1.24.28: the prompt asks for the requested duration '
      'directly — no 8s generation cap, no cloud loop', () {
    // The v1.24.27 generationDurationFor(10) == 8 mapping is GONE:
    // Task mode generates the requested duration natively (user
    // live report), so the prompt says "Duration 10 seconds" and
    // the cloud loop is removed. The only clamp is the 10s picker
    // maximum (nearest allowed value).
    final ten = buildAnimationMasterPrompt(
      userPrompt: 'neon city rain',
      style: animationStyleById('neon'),
      durationSeconds: 10,
      seamlessLoop: true,
    );
    expect(ten, contains('Duration 10 seconds'));
    final eight = buildAnimationMasterPrompt(
      userPrompt: 'neon city rain',
      style: animationStyleById('neon'),
      durationSeconds: 8,
      seamlessLoop: true,
    );
    expect(eight, contains('Duration 8 seconds'));
    final bulk = buildAnimationBulkMasterPrompt(
      ['neon city rain', 'Golden dunes at dusk'],
      style: animationStyleById('neon'),
      durationSeconds: 10,
      seamlessLoop: true,
    );
    expect('Duration 10 seconds'.allMatches(bulk).length, 2,
        reason: 'one per numbered video');
  });

  test('six styles, Neon Glow is the default', () {
    expect(animationStyles.length, 6);
    expect(
        animationStyles.map((s) => s.label),
        containsAll([
          'Cinematic',
          'Neon Glow',
          'Golden Luxury',
          'Calm',
          'Energetic',
          'Dark Moody',
        ]));
    expect(animationStyleById('neon').label, 'Neon Glow');
    expect(animationStyleById('no-such-style').label, 'Neon Glow');
  });

  test('master prompt order: lead + prompt + style + duration + loop + spec + originality',
      () {
    final built = buildAnimationMasterPrompt(
      userPrompt: 'A neon jellyfish drifting over a dark city',
      style: animationStyleById('neon'),
      durationSeconds: 8,
      seamlessLoop: true,
    );
    expect(built.startsWith('Create a vertical video animation: '), isTrue);
    expect(built, contains('A neon jellyfish drifting over a dark city'));
    expect(built, contains('vibrant neon glow, high contrast, electric colors'));
    expect(built, contains('Duration 8 seconds, seamless loop.'));
    expect(
        built,
        contains(
            '1620x2880 vertical 9:16, 60fps, realistic, sharp detailed, '
            'high production value, smooth natural motion, stable framing, '
            'clean cinematic lighting, rich detailed layered background '
            'with depth, background in sharp focus, full environment '
            'matching the scene, no plain or empty background, no text, '
            'no logo, no watermark, no audio, completely silent, no '
            'sound, no music, no voice.'));
    expect(built, contains(animationOriginalityClause));
    // Spec suffix comes before the originality clause.
    expect(
        built.indexOf('1620x2880 vertical 9:16'),
        lessThan(built.indexOf(animationOriginalityClause)));
  });

  test('v1.24.18: quality phrase and strengthened originality clause '
      'in single and bulk prompts', () {
    const quality =
        'sharp detailed, high production value, smooth natural motion, '
        'stable framing, clean cinematic lighting';
    const traps =
        'no existing character, no celebrity likeness, no logo, '
        'no trademarked design, no film scene, no song';
    final single = buildAnimationMasterPrompt(
      userPrompt: 'A neon jellyfish drifting over a dark city',
      style: animationStyleById('neon'),
      durationSeconds: 8,
      seamlessLoop: true,
    );
    expect(single, contains(quality));
    expect(single, contains(traps));
    expect(single, contains(animationOriginalityClause));
    final bulk = buildAnimationBulkMasterPrompt(
      ['A neon jellyfish', 'Golden dunes at dusk'],
      style: animationStyleById('neon'),
      durationSeconds: 8,
      seamlessLoop: true,
    );
    expect(bulk, contains(quality));
    expect(bulk, contains(traps));
    // Each numbered video carries the full single prompt.
    expect(bulk, contains('Video 1: Create a vertical video animation:'));
    expect(bulk, contains('Video 2: Create a vertical video animation:'));
  });

  test('v1.24.21: rich background wording in single and bulk prompts',
      () {
    // The master prompt never mentioned the background, so a
    // subject-only prompt ("a glowing butterfly") let Veo invent
    // one — often plain, empty or blurry. The wording now asks for
    // a rich, detailed, layered background in sharp focus, and
    // explicitly rules out a plain or empty one.
    const background =
        'rich detailed layered background with depth, background in '
        'sharp focus, full environment matching the scene, no plain '
        'or empty background';
    final single = buildAnimationMasterPrompt(
      userPrompt: 'a glowing butterfly',
      style: animationStyleById('neon'),
      durationSeconds: 8,
      seamlessLoop: true,
    );
    expect(single, contains(background));
    // Background wording sits in the spec suffix: after the
    // lighting phrase, before "no text".
    expect(single.indexOf('clean cinematic lighting'),
        lessThan(single.indexOf(background)));
    expect(single.indexOf(background),
        lessThan(single.indexOf('no text, no logo, no watermark')));
    final bulk = buildAnimationBulkMasterPrompt(
      ['a glowing butterfly', 'Golden dunes at dusk'],
      style: animationStyleById('neon'),
      durationSeconds: 8,
      seamlessLoop: true,
    );
    // Each numbered video carries the same wording.
    expect(bulk, contains('Video 1: Create a vertical video animation:'));
    expect(bulk, contains('Video 2: Create a vertical video animation:'));
    expect(background.allMatches(bulk).length, 2);
  });

  test('v1.24.22: strengthened originality clause — no resemblance, '
      'no style imitation, no famous-scene recreation, reinterpret '
      'lookalikes — in single and bulk prompts', () {
    // "Not a copy" was not enough: a fresh render can still LOOK
    // like a popular work. The clause now also bans resemblance
    // and derivation, bans imitating any known artist/creator/
    // studio style, bans recreating any famous scene, location or
    // moment, and tells the model to reinterpret a lookalike
    // prompt into something entirely new and unrecognizable.
    const strengthened = [
      'not a copy, not a resemblance, and not a derivative',
      'could not be mistaken for any existing or popular work',
      'Do not imitate any known artist, creator or studio style',
      'Do not recreate any famous scene, location or moment',
      'If the prompt resembles something that already exists, '
          'reinterpret it into something completely new and '
          'unrecognizable as that work',
      // The v1.24.18 named prohibitions stay.
      'no existing character, no celebrity likeness, no logo, '
          'no trademarked design, no film scene, no song',
    ];
    final single = buildAnimationMasterPrompt(
      userPrompt: 'neon city rain',
      style: animationStyleById('neon'),
      durationSeconds: 8,
      seamlessLoop: true,
    );
    for (final phrase in strengthened) {
      expect(single, contains(phrase));
    }
    expect(single, contains(animationOriginalityClause));
    final bulk = buildAnimationBulkMasterPrompt(
      ['neon city rain', 'Golden dunes at dusk'],
      style: animationStyleById('neon'),
      durationSeconds: 8,
      seamlessLoop: true,
    );
    // The bulk header mirrors the strengthened list...
    for (final phrase in strengthened) {
      expect(bulk, contains(phrase));
    }
    // ...and each numbered video carries the full clause via reuse.
    expect('not a copy, not a resemblance, and not a derivative'
        .allMatches(bulk)
        .length, 3,
        reason: 'header + one per numbered video');
    expect(animationOriginalityClause.allMatches(bulk).length, 2);
  });

  test('master prompt without seamless loop omits the loop phrase', () {
    final built = buildAnimationMasterPrompt(
      userPrompt: 'Golden dunes at dusk',
      style: animationStyleById('golden'),
      durationSeconds: 6,
      seamlessLoop: false,
    );
    expect(built, isNot(contains('seamless loop')));
    expect(built, contains('Duration 6 seconds.'));
    expect(built, contains('warm golden luxury'));
  });

  test('master prompt clamps an out-of-range duration', () {
    // v1.24.28 — 10s is asked for directly now: Task mode
    // generates it natively, no 8s cap, no cloud loop. Above the
    // picker maximum the prompt clamps to the nearest allowed
    // value (10s).
    final built = buildAnimationMasterPrompt(
      userPrompt: 'Calm lake',
      style: animationStyleById('calm'),
      durationSeconds: 10,
      seamlessLoop: true,
    );
    expect(built, contains('Duration 10 seconds'));
    final over = buildAnimationMasterPrompt(
      userPrompt: 'Calm lake',
      style: animationStyleById('calm'),
      durationSeconds: 20,
      seamlessLoop: true,
    );
    expect(over, contains('Duration 10 seconds'),
        reason: '20s is above the picker maximum — the prompt '
            'clamps to 10s, it never asks for a length the app '
            'does not offer');
  });

  test('prompt list: one per line, blanks dropped', () {
    expect(animationPromptList('one\n\ntwo\n  \nthree\n'), ['one', 'two', 'three']);
    expect(animationPromptList(''), isEmpty);
  });

  test('plan tags are never inferred: unknown is the only default', () {
    expect(AnimationPlan.unknown.label, 'Not set');
    expect(AnimationPlan.pro.label, 'Pro');
    expect(AnimationPlan.free.label, 'Free');
    expect(AnimationPlanLabel.fromId('pro'), AnimationPlan.pro);
    expect(AnimationPlanLabel.fromId('free'), AnimationPlan.free);
    expect(AnimationPlanLabel.fromId(''), AnimationPlan.unknown);
    expect(AnimationPlanLabel.fromId('borer.jazmin@gmail.com'),
        AnimationPlan.unknown,
        reason: 'a plan tag must never be derived from an email');
  });

  test('daily estimates are labelled as estimates', () {
    expect(animationDailyEstimate(AnimationPlan.free),
        contains('Estimate:'));
    expect(animationDailyEstimate(AnimationPlan.free),
        contains('~5 Veo Lite 8s clips/day'));
    expect(animationDailyEstimate(AnimationPlan.pro), contains('Estimate:'));
    expect(animationDailyEstimate(AnimationPlan.pro),
        contains('1,000 monthly Pro credits'));
    expect(animationDailyEstimate(AnimationPlan.unknown),
        contains('Estimate:'));
  });

  test('v1.24.27: silent wording in single and bulk prompts', () {
    // Veo 3 bakes an audio track into the file; the prompt asks it
    // not to (the ac_none strip in the Cloudinary delivery is the
    // guarantee — this is the second layer).
    const silent = 'no audio, completely silent, no sound, no music, '
        'no voice';
    final single = buildAnimationMasterPrompt(
      userPrompt: 'a glowing butterfly',
      style: animationStyleById('neon'),
      durationSeconds: 10,
      seamlessLoop: true,
    );
    expect(single, contains(silent));
    // Silent wording sits in the spec suffix: after "no watermark",
    // before the originality clause.
    expect(single.indexOf('no watermark'), lessThan(single.indexOf(silent)));
    expect(single.indexOf(silent),
        lessThan(single.indexOf(animationOriginalityClause)));
    final bulk = buildAnimationBulkMasterPrompt(
      ['a glowing butterfly', 'Golden dunes at dusk'],
      style: animationStyleById('neon'),
      durationSeconds: 10,
      seamlessLoop: true,
    );
    expect(bulk, contains(silent));
  });
}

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

  test('durations are 4/6/8 with 8s default', () {
    expect(animationDurations, [4, 6, 8]);
    expect(animationDefaultDuration, 8);
  });

  test('duration clamp snaps to the nearest allowed value', () {
    expect(clampAnimationDuration(8), 8);
    expect(clampAnimationDuration(6), 6);
    expect(clampAnimationDuration(4), 4);
    expect(clampAnimationDuration(10), 8, reason: 'Veo max is 8s');
    expect(clampAnimationDuration(7), 6,
        reason: 'ties go to the shorter clip');
    expect(clampAnimationDuration(5), 4,
        reason: 'ties go to the shorter clip');
    expect(clampAnimationDuration(3), 4);
    expect(clampAnimationDuration(0), 4);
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
            '1620x2880 vertical 9:16, 60fps, realistic, no text, no logo, no watermark.'));
    expect(built, contains(animationOriginalityClause));
    // Spec suffix comes before the originality clause.
    expect(
        built.indexOf('1620x2880 vertical 9:16'),
        lessThan(built.indexOf(animationOriginalityClause)));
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
    final built = buildAnimationMasterPrompt(
      userPrompt: 'Calm lake',
      style: animationStyleById('calm'),
      durationSeconds: 10,
      seamlessLoop: true,
    );
    expect(built, contains('Duration 8 seconds'));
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
}

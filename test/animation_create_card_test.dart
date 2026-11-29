import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mj_studio/animation/animation_accounts.dart';
import 'package:mj_studio/animation/animation_service.dart';
import 'package:mj_studio/animation/animation_spec.dart';
import 'package:mj_studio/app_theme.dart';
import 'package:mj_studio/screens/animation_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    // Same channel mocks as the screenshot rig / single-account
    // tests: secure storage answers empty, path_provider answers
    // nothing (init falls back to its defaults instead of hanging).
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final ch in [
      'plugins.it_nomads.com/flutter_secure_storage',
      'plugins.flutter.io/path_provider',
    ]) {
      m.setMockMethodCallHandler(MethodChannel(ch), (c) async {
        if (c.method == 'readAll') return <String, String>{};
        return null;
      });
    }
  });

  Future<AnimationService> serviceWith({
    String? settingsEmail = 'test@example.com',
    bool signedIn = true,
    AnimationPlan plan = AnimationPlan.free,
  }) async {
    final storage = MemoryAnimationAccountStorage();
    if (signedIn) {
      await storage.write('anim_acct_1_session', '{"cookies":[]}');
    }
    await storage.write('anim_acct_1_plan', plan.name);
    final s = AnimationService(
      accountStore: AnimationAccountStore(storage: storage),
      settingsEmailProvider: () async => settingsEmail,
    );
    s.ready = true;
    return s;
  }

  Future<void> pumpScreen(WidgetTester t, AnimationService s,
      {ThemeData? theme}) async {
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme ?? AppTheme.dark(),
      home: AnimationScreen(service: s),
    ));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  const twoLines = 'neon city rain over a dark skyline\n'
      'golden desert dunes at sunrise';

  Future<void> enterPrompts(WidgetTester t) async {
    await t.enterText(find.byType(TextField).first, twoLines);
    await t.pump();
  }

  testWidgets('v1.24.14: Clear button empties only the prompts box',
      (t) async {
    final s = await serviceWith();
    await pumpScreen(t, s);
    await enterPrompts(t);
    expect(s.promptsText, twoLines);
    // The switch only shows with 2+ lines.
    expect(find.byKey(const ValueKey('animBulkOneMessage')),
        findsOneWidget);

    await t.tap(find.byKey(const ValueKey('animClearPrompts')));
    await t.pump();

    // Prompts are gone, from the field and from the service.
    expect(find.byType(TextField).first,
        findsOneWidget); // field itself stays
    expect(
        (t.widget(find.byType(TextField).first) as TextField)
            .controller
            ?.text,
        isEmpty);
    expect(s.promptsText, isEmpty);
    // Everything else is untouched: style / model / duration still
    // the defaults, the bulk switch is gone (no lines left).
    expect(find.text('Neon Glow'), findsOneWidget);
    expect(find.text('Deeper analysis — 4 Neon'), findsOneWidget);
    expect(find.text('10s'), findsOneWidget);
    expect(find.byKey(const ValueKey('animBulkOneMessage')),
        findsNothing);
  });

  testWidgets('v1.24.14: Clear button is disabled when the box is empty',
      (t) async {
    final s = await serviceWith();
    await pumpScreen(t, s);
    final clear =
        t.widget<TextButton>(find.byKey(const ValueKey('animClearPrompts')));
    expect(clear.onPressed, isNull);
    // And enabled once there is text.
    await enterPrompts(t);
    final clearAfter =
        t.widget<TextButton>(find.byKey(const ValueKey('animClearPrompts')));
    expect(clearAfter.onPressed, isNotNull);
  });

  testWidgets(
      'v1.24.14: bulk switch is English, directly under the prompts box',
      (t) async {
    final s = await serviceWith();
    await pumpScreen(t, s);
    await enterPrompts(t);

    // Exact English text, and the old Banglish label is gone.
    expect(find.text('Send all prompts in one message'), findsOneWidget);
    expect(
        find.text(
            'Gemini creates every video in one task. Off = one message per line (safer).'),
        findsOneWidget);
    expect(find.text('Ek message-e shob prompt'), findsNothing);
    expect(find.textContaining('Gemini-ke ekbar-e'), findsNothing);

    // Order on screen: prompts field, then the switch, then the
    // Style dropdown — the switch belongs to the prompts box.
    final fieldY =
        t.getTopLeft(find.byType(TextField).first).dy;
    final switchY = t
        .getTopLeft(find.byKey(const ValueKey('animBulkOneMessage')))
        .dy;
    final styleY = t.getTopLeft(find.text('Style / mood')).dy;
    expect(switchY, greaterThan(fieldY));
    expect(switchY, lessThan(styleY));

    // Behaviour is unchanged: tapping it flips the service flag.
    expect(s.bulkOneMessage, isFalse);
    await t.tap(find.byKey(const ValueKey('animBulkOneMessage')));
    await t.pump();
    expect(s.bulkOneMessage, isTrue);
  });
}

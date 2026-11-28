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
    // Same channel mocks as the screenshot rig: secure storage
    // answers empty, path_provider answers nothing (init falls back
    // to its defaults instead of hanging).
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
    String? settingsEmail,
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

  Future<void> pumpScreen(WidgetTester t, AnimationService s) async {
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: AnimationScreen(service: s),
    ));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('the screen shows the Settings Gmail, not slot chips',
      (t) async {
    final s = await serviceWith(settingsEmail: 'test@example.com');
    await pumpScreen(t, s);
    expect(find.text('test@example.com'), findsOneWidget);
    expect(find.text('Gemini account'), findsOneWidget);
    expect(find.text('Gemini accounts'), findsNothing);
    expect(find.text('Account 1'), findsNothing);
    expect(find.text('Account 2'), findsNothing);
    expect(find.text('Account 5'), findsNothing);
    expect(find.widgetWithText(AppBar, 'Animation Studio'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Test session'), findsOneWidget);
    // Free plan estimate from the single plan tag.
    expect(find.textContaining('~5 Veo Lite 8s clips/day'), findsOneWidget);
    // Bottom bar carries the Settings Gmail.
    expect(find.textContaining('test@example.com'), findsWidgets);
  });

  testWidgets('no app login: plain message, Generate disabled',
      (t) async {
    final s = await serviceWith(settingsEmail: null, signedIn: false);
    await pumpScreen(t, s);
    expect(find.text('Settings-e age login koro'), findsWidgets);
    expect(find.text('Not logged in'), findsOneWidget);
    // NOTE (AGENTS.md): find.byType(FilledButton) returns 0 for
    // buttons built via the .icon factory in this Flutter version —
    // match with a byWidgetPredicate instead.
    final generate = t.widget<FilledButton>(find.ancestor(
      of: find.text('Generate'),
      matching: find.byWidgetPredicate((w) => w is FilledButton),
    ));
    expect(generate.onPressed, isNull);
  });

  testWidgets('generation uses the single stored session', (t) async {
    final s = await serviceWith(settingsEmail: 'test@example.com');
    await pumpScreen(t, s);
    // The service exposes exactly one account; its session is the
    // slot-1 session saved by v1.24.11.
    expect(s.account.index, 1);
    expect(s.account.hasSession, isTrue);
    expect(s.loggedIn, isTrue);
  });
}

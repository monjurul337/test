import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mj_studio/animation/animation_accounts.dart';
import 'package:mj_studio/animation/animation_service.dart';
import 'package:mj_studio/animation/animation_spec.dart';
import 'package:mj_studio/app_theme.dart';
import 'package:mj_studio/screens/animation_screen.dart';
import 'package:mj_studio/screens/settings_screen.dart';

/// In-memory stand-in for the SHARED Gemini session (the key
/// Settings writes). Shared with the service helper below.
class _SharedSession {
  String value = '';
  Future<String> load() async => value;
  Future<void> save(String v) async {
    value = v;
  }

  Future<void> clear() async {
    value = '';
  }
}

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

  /// In-memory stand-in for the SHARED Gemini session (the key
  /// Settings writes). v1.24.15: this is the path that signs
  /// Animation in — the legacy slot-1 key is only a fallback.
  Future<AnimationService> serviceWith({
    String? settingsEmail,
    bool signedIn = true,
    bool legacySignedIn = false,
    AnimationPlan plan = AnimationPlan.free,
  }) async {
    final storage = MemoryAnimationAccountStorage();
    final shared = _SharedSession();
    if (signedIn) shared.value = '{"cookies":[]}';
    if (legacySignedIn) {
      await storage.write('anim_acct_1_session', '{"cookies":[]}');
    }
    await storage.write('anim_acct_1_plan', plan.name);
    final s = AnimationService(
      accountStore: AnimationAccountStore(
        storage: storage,
        sharedSessionLoader: shared.load,
        sharedSessionSaver: shared.save,
        sharedSessionClearer: shared.clear,
      ),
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

  Future<FilledButton> generateButton(WidgetTester t) async {
    // NOTE (AGENTS.md): find.byType(FilledButton) returns 0 for
    // buttons built via the .icon factory in this Flutter version —
    // match with a byWidgetPredicate instead.
    return t.widget<FilledButton>(find.ancestor(
      of: find.text('Generate'),
      matching: find.byWidgetPredicate((w) => w is FilledButton),
    ));
  }

  testWidgets('v1.24.13: no account card, only the Pro/Free pill stays',
      (t) async {
    final s = await serviceWith(settingsEmail: 'test@example.com');
    await pumpScreen(t, s);
    // The card is gone entirely.
    expect(find.text('Gemini account'), findsNothing);
    expect(find.text('Gemini accounts'), findsNothing);
    expect(find.text('Sign in'), findsNothing);
    expect(find.text('Save session'), findsNothing);
    expect(find.text('Test session'), findsNothing);
    expect(find.text('Google AI plan for this account'), findsNothing);
    expect(find.text('Account 1'), findsNothing);
    expect(find.text('Account 2'), findsNothing);
    expect(find.text('Account 5'), findsNothing);
    // The pill shows the stored plan tag.
    expect(find.text('Free'), findsOneWidget);
    expect(find.byKey(const ValueKey('animPlanPill')), findsOneWidget);
    // The compact pickers are dropdowns now.
    expect(find.text('Neon Glow'), findsOneWidget);
    expect(find.text('Deeper analysis — 4 Neon'), findsOneWidget);
    expect(find.text('10s'), findsOneWidget);
    // v1.24.15 — the bottom bar NEVER shows an email: the session
    // JSON carries cookies only, so no email can be proven. Status
    // + the user's own plan tag only.
    expect(find.textContaining('test@example.com'), findsNothing);
    expect(find.text('Gemini: Signed in · Free'), findsOneWidget);
  });

  testWidgets('a Settings-saved session signs Animation in (no '
      'legacy key)', (t) async {
    final s = await serviceWith(settingsEmail: 'test@example.com');
    await pumpScreen(t, s);
    // The session came from the SHARED key only — no legacy
    // slot-1 key was ever written.
    expect(s.account.hasSession, isTrue);
    expect(s.loggedIn, isTrue);
    expect(find.text('Gemini: Signed in · Free'), findsOneWidget);
  });

  testWidgets('a legacy slot-1 session still signs in when the '
      'shared key is empty', (t) async {
    final s = await serviceWith(
        settingsEmail: 'test@example.com',
        signedIn: false,
        legacySignedIn: true);
    await pumpScreen(t, s);
    expect(s.account.hasSession, isTrue);
    expect(find.text('Gemini: Signed in · Free'), findsOneWidget);
  });

  testWidgets('no app login: plain message, Generate disabled',
      (t) async {
    final s = await serviceWith(settingsEmail: null, signedIn: false);
    await pumpScreen(t, s);
    expect(find.text('Settings-e age login koro'), findsWidgets);
    expect((await generateButton(t)).onPressed, isNull);
  });

  testWidgets('generation uses the single stored session', (t) async {
    final s = await serviceWith(settingsEmail: 'test@example.com');
    await pumpScreen(t, s);
    // The service exposes exactly one account; its session is the
    // shared session Settings writes (v1.24.15).
    expect(s.account.index, 1);
    expect(s.account.hasSession, isTrue);
    expect(s.loggedIn, isTrue);
  });

  testWidgets('tapping the plan pill changes the stored plan',
      (t) async {
    final s = await serviceWith(settingsEmail: 'test@example.com');
    await pumpScreen(t, s);
    expect(s.account.plan, AnimationPlan.free);
    await t.tap(find.byKey(const ValueKey('animPlanPill')));
    await t.pump(const Duration(milliseconds: 200));
    // The dialog lists all three values.
    expect(find.text('Not set'), findsOneWidget);
    expect(find.text('Pro'), findsOneWidget);
    await t.tap(find.text('Pro'));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(s.account.plan, AnimationPlan.pro);
    expect(find.text('Pro'), findsOneWidget);
  });

  testWidgets('style / model / duration change through the dropdowns',
      (t) async {
    final s = await serviceWith(settingsEmail: 'test@example.com');
    await pumpScreen(t, s);
    // Defaults: Neon Glow, Neon model, 10s.
    expect(s.styleId, 'neon');
    expect(s.modelId, 'neon');
    expect(s.durationSeconds, 10);
    // Style -> Cinematic.
    await t.tap(find.text('Neon Glow'));
    await t.pump(const Duration(milliseconds: 200));
    await t.tap(find.text('Cinematic'));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(s.styleId, 'cinematic');
    // Model -> Hydrogen.
    await t.tap(find.text('Deeper analysis — 4 Neon'));
    await t.pump(const Duration(milliseconds: 200));
    await t.tap(find.text('Everyday help — 4 Hydrogen'));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(s.modelId, 'hydrogen');
    // Duration -> 6s.
    await t.tap(find.text('10s'));
    await t.pump(const Duration(milliseconds: 200));
    await t.tap(find.text('6s'));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(s.durationSeconds, 6);
    // The same values reach the master prompt builder.
    final built = buildAnimationMasterPrompt(
      userPrompt: 'a neon jellyfish',
      style: animationStyleById(s.styleId),
      durationSeconds: s.durationSeconds,
      seamlessLoop: s.seamlessLoop,
    );
    expect(built, contains('cinematic lighting'));
    expect(built, contains('Duration 6 seconds'));
    expect(built, contains('1620x2880'));
  });

  testWidgets('Carbon stays locked in the model dropdown', (t) async {
    final s = await serviceWith(settingsEmail: 'test@example.com');
    await pumpScreen(t, s);
    await t.tap(find.text('Deeper analysis — 4 Neon'));
    await t.pump(const Duration(milliseconds: 200));
    final carbonItem = t.widget<DropdownMenuItem<String>>(find.ancestor(
      of: find.text('Code & complex work — 4 Carbon'),
      matching: find.byType(DropdownMenuItem<String>),
    ));
    expect(carbonItem.enabled, isFalse);
    expect(s.modelId, 'neon');
  });

  testWidgets('Generate without a session points at Settings',
      (t) async {
    final s =
        await serviceWith(settingsEmail: 'test@example.com', signedIn: false);
    await pumpScreen(t, s);
    expect(find.byType(TextField), findsOneWidget);
    await t.enterText(find.byType(TextField), 'a neon jellyfish');
    await t.pump(const Duration(milliseconds: 100));
    expect((await generateButton(t)).onPressed, isNotNull);
    await t.tap(find.ancestor(
      of: find.text('Generate'),
      matching: find.byWidgetPredicate((w) => w is FilledButton),
    ));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Settings-e giye Sign in koro'), findsOneWidget);
  });

  testWidgets('Settings keeps its Gemini web session card', (t) async {
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: const SettingsScreen(),
    ));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Gemini web session'), findsOneWidget);
    expect(find.text('Gemini account'), findsNothing);
    expect(find.text('Gemini (Animation)'), findsNothing);
  });
}

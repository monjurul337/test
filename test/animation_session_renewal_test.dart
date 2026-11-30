import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mj_studio/animation/animation_accounts.dart';
import 'package:mj_studio/animation/animation_driver.dart';
import 'package:mj_studio/animation/animation_models.dart';
import 'package:mj_studio/animation/animation_service.dart';
import 'package:mj_studio/animation/animation_spec.dart';
import 'package:mj_studio/app_theme.dart';
import 'package:mj_studio/gemini_web.dart';
import 'package:mj_studio/screens/animation_screen.dart';

/// v1.24.16 — the bug the user reported live on 2026-11-29: his
/// generation "Christmas 2027 charging animation" FAILED at the
/// session check ("The Gemini session expired and could not be
/// renewed automatically. Refresh the cookies in the Windows app
/// ...") even though the app browser was still signed in — and the
/// message told an Android user to use the Windows app.
///
/// Root cause: the animation driver built a BARE GeminiWebClient
/// (no refreshSession, no browserFallback), so a dead saved
/// session failed at once instead of renewing from the app
/// browser's live cookie jar (the same profile Settings sign-in /
/// "Renew sign in" uses). The 5-slot era's "no browser fallback"
/// rule no longer applies: with one account the browser profile IS
/// that account.

GeminiWebSession session(String value) => GeminiWebSession.fromCookieList([
      {'name': '__Secure-1PSID', 'value': value, 'domain': '.google.com'}
    ]);
const appPage = '<script>{"SNlM0e":"token","cfb2h":"build"}</script>';
String stream(String text) {
  final inner = jsonEncode([
    null,
    ['c_id', 'r_id'],
    null,
    null,
    [
      ['rc_id', [text]]
    ]
  ]);
  return ")]}'\n\n123\n${jsonEncode([
        ['wrb.fr', null, inner]
      ])}\n";
}

/// In-memory stand-in for the SHARED Gemini session (the key
/// Settings writes).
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

/// A driver whose generation either fails with session-expired or
/// returns bytes, so the service's expired-flag behaviour can be
/// driven without a real Gemini session.
class _SessionDriver extends AnimationDriver {
  bool failSession = true;
  @override
  Future<Uint8List> generate({
    required String masterPrompt,
    required String sessionJson,
    required int slotIndex,
    String modelId = 'neon',
    void Function(String line)? onLog,
  }) async {
    if (failSession) {
      throw AnimationDriverException(
          'session-expired', 'The Gemini session expired.',
          expired: true);
    }
    return Uint8List.fromList([1, 2, 3]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docsDir;

  setUp(() {
    docsDir = Directory.systemTemp.createTempSync('anim_renewal_test_');
  });

  tearDown(() {
    try {
      docsDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  setUpAll(() {
    // Secure storage answers empty, path_provider answers a fresh
    // temp dir per test (same mocks as the other animation tests).
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final ch in [
      'plugins.it_nomads.com/flutter_secure_storage',
      'plugins.flutter.io/path_provider',
    ]) {
      m.setMockMethodCallHandler(MethodChannel(ch), (c) async {
        if (c.method == 'readAll') return <String, String>{};
        if (c.method == 'getApplicationDocumentsDirectory') {
          return docsDir.path;
        }
        return null;
      });
    }
  });

  Future<AnimationService> serviceWith({
    AnimationDriver? driver,
    String sharedSession = '{"cookies":[]}',
  }) async {
    final storage = MemoryAnimationAccountStorage();
    final shared = _SharedSession()..value = sharedSession;
    await storage.write('anim_acct_1_plan', AnimationPlan.pro.name);
    final s = AnimationService(
      accountStore: AnimationAccountStore(
        storage: storage,
        sharedSessionLoader: shared.load,
        sharedSessionSaver: shared.save,
        sharedSessionClearer: shared.clear,
      ),
      driver: driver,
      settingsEmailProvider: () async => 'test@example.com',
    );
    s.ready = true;
    // run() reads settingsEmail directly (not the provider): the
    // screen loads it via init(), plain service tests do not.
    s.settingsEmail = 'test@example.com';
    return s;
  }

  Future<void> pumpScreen(WidgetTester t, AnimationService s) async {
    // Tall viewport: the Gallery card sits below the Create card in
    // a ListView, and off-screen children are never built.
    t.view.physicalSize = const Size(1600, 5200);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: AnimationScreen(service: s),
    ));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    // The screen's init() reloads the library from disk with REAL
    // file I/O, which never resolves inside testWidgets' fake-async
    // zone — without this drain init() stalls before its final
    // notifyListeners() and the bottom bar stays on its first
    // build (same trap as the v1.24.15 gallery-clear fix).
    await t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await t.pump();
    await t.pump();
  }

  AnimationVideo failedVideo(String id) => AnimationVideo(
        id: id,
        prompt: 'Christmas 2027 charging animation',
        masterPrompt: 'Create a vertical video animation: Christmas 2027.',
        styleId: 'neon-glow',
        durationSeconds: 8,
        seamlessLoop: true,
        accountSlot: 1,
        status: 'failed',
        error: 'The Gemini session expired.',
        createdAt: DateTime(2026, 11, 29).millisecondsSinceEpoch,
      );

  group('expired-session message', () {
    test('Android never mentions the Windows app', () {
      final m =
          GeminiWebClient.expiredNoRenewalMessage(isAndroid: true);
      expect(m, contains('Renew sign in'));
      expect(m, contains('Settings'));
      expect(m, isNot(contains('Windows')));
      expect(m, isNot(contains('Copy session')));
    });

    test('desktop keeps the Copy-session hint', () {
      final m =
          GeminiWebClient.expiredNoRenewalMessage(isAndroid: false);
      expect(m, contains('Windows app'));
      expect(m, contains('Copy session'));
    });
  });

  group('driver renewal', () {
    test('expired saved session renews from the browser jar and '
        'proceeds', () async {
      var refreshes = 0;
      final dead = session('old').toStorageJson();
      final fresh = session('fresh');
      final driver = AnimationDriver(
        clientFactory: (s) => GeminiWebClient(s,
            refreshSession: () async {
              refreshes++;
              return fresh;
            }),
      );
      final result = await http.runWithClient(
          () => driver.checkSession(dead),
          () => MockClient((r) async {
                if (r.url.path == '/app') {
                  // The saved cookies are dead; the renewed ones work.
                  if ((r.headers['Cookie'] ?? '').contains('old')) {
                    return http.Response('', 401);
                  }
                  return http.Response(appPage, 200);
                }
                return http.Response(stream('OK'), 200);
              }));
      expect(result.ok, isTrue);
      expect(result.expired, isFalse);
      // The renewal actually ran, and the check ends on the FRESH
      // session — callers must use it, not the stale input.
      expect(refreshes, 1);
      expect(result.sessionJson, contains('fresh'));
    });

    test('browser jar also signed out: the failure names Settings '
        'renewal, never Windows', () async {
      final dead = session('old').toStorageJson();
      final driver = AnimationDriver(
        clientFactory: (s) => GeminiWebClient(s,
            refreshSession: () async => null),
      );
      final result = await http.runWithClient(
          () => driver.checkSession(dead),
          () => MockClient((r) async {
                if (r.url.path == '/app') {
                  return http.Response('', 401);
                }
                return http.Response(stream('OK'), 200);
              }));
      expect(result.ok, isFalse);
      expect(result.expired, isTrue);
      expect(result.message, contains('Settings'));
      expect(result.message, isNot(contains('Windows')));
    });

    // Note: the driver calling the injected factory (not a bare
    // constructor) is proven by the test above — the fake refresh
    // hook only runs if the driver used the factory's client.
  });

  group('service session-expired flag', () {
    test('a session-expired generation marks the session expired '
        'and points at Settings renewal', () async {
      final s = await serviceWith(driver: _SessionDriver());
      await s.run(['Christmas 2027 charging animation']);
      expect(s.sessionExpired, isTrue);
      expect(s.library.single.status, 'failed');
      expect(s.logs.join('\n'), contains('Renew sign in'));
      // The FAILED line keeps the driver's message; the way out is
      // its own line after it.
      expect(
          s.logs.any((l) =>
              l.contains('FAILED') && l.contains('session expired')),
          isTrue);
    });

    test('a later successful generation clears the flag', () async {
      final driver = _SessionDriver();
      final s = await serviceWith(driver: driver);
      await s.run(['Christmas 2027 charging animation']);
      expect(s.sessionExpired, isTrue);
      // The session is alive again (generation returns bytes — the
      // video itself then fails at post-processing for lack of
      // Cloudinary credentials, which must NOT re-set the flag).
      driver.failSession = false;
      await s.run(['a neon jellyfish']);
      expect(s.sessionExpired, isFalse);
    });
  });

  group('screen', () {
    // v1.24.25 — the specs moved from Chips into one grouped spec
    // box: the FPS/status lines are now "FPS: …" / "Status: …".
    testWidgets('a failed video card shows no 60fps-pending line '
        'and no Account chip', (t) async {
      final s = await serviceWith();
      s.library.add(failedVideo('v1'));
      await pumpScreen(t, s);
      // The failure state only: no conversion is pending when
      // generation failed, and there is only one account.
      expect(find.text('FPS: 24fps — 60fps pending'), findsNothing);
      expect(find.text('Account 1'), findsNothing);
      expect(find.text('Status: failed'), findsOneWidget);
      expect(find.text('Christmas 2027 charging animation'),
          findsOneWidget);
    });

    testWidgets('a ready video card still shows its fps line',
        (t) async {
      final s = await serviceWith();
      s.library.add(AnimationVideo(
        id: 'v2',
        prompt: 'neon city rain',
        masterPrompt: 'Create a vertical video animation: neon city.',
        styleId: 'neon-glow',
        durationSeconds: 8,
        seamlessLoop: true,
        accountSlot: 1,
        status: 'ready',
        localPath: '',
        createdAt: DateTime(2026, 11, 29).millisecondsSinceEpoch,
      ));
      await pumpScreen(t, s);
      expect(find.text('FPS: 24fps — 60fps pending'), findsOneWidget);
      expect(find.text('Account 1'), findsNothing);
    });

    testWidgets('after a session-expired failure the bottom bar '
        'stops claiming Signed in', (t) async {
      final s = await serviceWith();
      s.sessionExpired = true;
      await pumpScreen(t, s);
      expect(
          find.text('Gemini session expired — Settings-e Renew sign in koro'),
          findsOneWidget);
      expect(find.text('Gemini: Signed in · Pro'), findsNothing);
    });
  });
}

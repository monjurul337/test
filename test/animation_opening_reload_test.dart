import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mj_studio/android_gecko.dart';
import 'package:mj_studio/animation/android_gecko_video_driver.dart';
import 'package:mj_studio/animation/animation_accounts.dart';
import 'package:mj_studio/animation/animation_driver.dart';
import 'package:mj_studio/animation/animation_models.dart';
import 'package:mj_studio/animation/animation_service.dart';
import 'package:mj_studio/animation/animation_spec.dart';
import 'package:mj_studio/app_theme.dart';
import 'package:mj_studio/gemini_web.dart';
import 'package:mj_studio/screens/animation_screen.dart';

/// v1.24.33 — the user reported live on 2026-12-03: a video failed
/// with "Video Task stopped at step \"opening\": Gemini-te sign in
/// kora nei — age Login tab thek…" while the bottom bar said
/// "Gemini: Signed in · Pro".
///
/// Two stores, not one: the stored session was ALIVE (it passed the
/// driver's liveness check), but the hidden Gecko tab's cookie jar
/// was unsigned-in — the tab was opened before the sign-in/renewal
/// and `ensureGeminiTab` reuses it without reloading, so the page
/// was still the login screen. Two fixes: (1) reload the tab once
/// and re-post the job on an 'opening' sign-in failure; (2) the
/// message pointed at a "Login tab" MJ does not have — sign-in
/// lives in Settings > Gemini web session. A failed opening also
/// surfaces the session warning bar instead of leaving the bottom
/// bar on "Signed in · Pro".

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

const openingMessage =
    'Gemini-te sign in kora nei — Settings > Gemini web session theke sign in koro.';

/// Fake headless driver with a scriptable tab reload, mirroring the
/// fake in animation_android_driver_test.dart.
class _ReloadFakeVideoDriver implements AndroidVideoDriver {
  final _events = StreamController<GeckoVideoEvent>.broadcast();
  final List<Map<String, dynamic>> starts = [];
  int reloadCalls = 0;
  bool reloadResult = true;
  bool posted = true;

  @override
  Stream<GeckoVideoEvent> get events => _events.stream;

  @override
  Future<bool> startVideoHeadless({
    required String prompt,
    required String modelId,
    required String jobId,
    required int count,
    required int waitMs,
  }) async {
    starts.add({
      'prompt': prompt,
      'model': modelId,
      'jobId': jobId,
      'count': count,
      'waitMs': waitMs,
    });
    return posted;
  }

  @override
  Future<bool> reloadGeminiTab() async {
    reloadCalls++;
    return reloadResult;
  }

  @override
  Future<void> cancelVideo(String jobId) async {}

  void emit(String action, Map<String, dynamic> data) {
    _events.add(GeckoVideoEvent(
      action,
      (data['jobId'] ?? '').toString(),
      data,
    ));
  }

  Future<void> close() async => _events.close();
}

/// A driver whose generation always fails at step 'opening' with
/// the sign-in wall, so the service's warning-bar behaviour can be
/// driven without a real Gemini session.
class _OpeningDriver extends AnimationDriver {
  @override
  Future<Uint8List> generate({
    required String masterPrompt,
    required String sessionJson,
    required int slotIndex,
    String modelId = 'neon',
    void Function(String line)? onLog,
  }) async {
    throw AnimationDriverException(
        'task-opening', 'Video Task stopped at step "opening": $openingMessage');
  }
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docsDir;

  setUp(() {
    docsDir = Directory.systemTemp.createTempSync('anim_opening_test_');
  });

  tearDown(() {
    try {
      docsDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  setUpAll(() {
    // Secure storage answers empty, path_provider answers a fresh
    // temp dir per test (same mocks as the other animation tests).
    final m = TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;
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

  AnimationDriver driverWith({
    required _ReloadFakeVideoDriver fake,
    http.Client? httpClient,
  }) =>
      AnimationDriver(
        httpClient: httpClient,
        androidVideoDriver: fake,
        isAndroid: () => true,
        androidWaitFor: (count) => const Duration(milliseconds: 200),
        androidTimeoutSlack: Duration.zero,
      );

  String liveSession() => session('fresh').toStorageJson();

  Future<T> withSessionCheck<T>(Future<T> Function() run) =>
      http.runWithClient(
          run,
          () => MockClient((r) async {
                if (r.url.path == '/app') {
                  return http.Response(appPage, 200);
                }
                return http.Response(stream('OK'), 200);
              }));

  /// Waits until the fake has [n] job starts, then returns.
  Future<void> waitForStarts(_ReloadFakeVideoDriver fake, int n) async {
    for (var i = 0; i < 200 && fake.starts.length < n; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(fake.starts.length, greaterThanOrEqualTo(n),
        reason: 'video job attempt $n never started');
  }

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
    s.settingsEmail = 'test@example.com';
    return s;
  }

  Future<void> pumpScreen(WidgetTester t, AnimationService s) async {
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
    // notifyListeners() and the bottom bar stays on its first build
    // (same trap as the v1.24.15 gallery-clear fix).
    await t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await t.pump();
    await t.pump();
  }

  group('opening sign-in failure: reload once and retry', () {
    test('stale tab fails at opening -> reload once -> retry '
        'succeeds', () async {
      final fake = _ReloadFakeVideoDriver();
      addTearDown(fake.close);
      final downloads = MockClient((r) async {
        if (r.url.toString() == 'https://googlevideo.com/v1.mp4') {
          return http.Response.bytes([9, 9, 9], 200);
        }
        return http.Response('', 404);
      });
      final driver = driverWith(fake: fake, httpClient: downloads);
      final logs = <String>[];
      final future = withSessionCheck(() => driver.generateBatch(
            masterPrompt: 'Create a vertical video animation: neon rain.',
            sessionJson: liveSession(),
            slotIndex: 1,
            modelId: 'neon',
            count: 1,
            onLog: logs.add,
          ));
      await waitForStarts(fake, 1);
      final jobId1 = fake.starts[0]['jobId'] as String;
      fake.emit('video_error', {
        'jobId': jobId1,
        'step': 'opening',
        'message': openingMessage,
        'buttons': '',
      });
      await waitForStarts(fake, 2);
      expect(fake.reloadCalls, 1,
          reason: 'the tab must be reloaded exactly once');
      final jobId2 = fake.starts[1]['jobId'] as String;
      expect(jobId2, isNot(jobId1),
          reason: 'the retry posts a fresh jobId');
      expect(logs.join('\n'), contains('tab reload kore abar try korchi'));
      fake.emit('video_ready', {
        'jobId': jobId2,
        'url': 'https://googlevideo.com/v1.mp4',
        'dataUrl': '',
        'index': 0,
      });
      final bytes = await future;
      expect(bytes.single, [9, 9, 9]);
    });

    test('reloaded page still unsigned-in -> job fails with the '
        'corrected message, after exactly one reload', () async {
      final fake = _ReloadFakeVideoDriver();
      addTearDown(fake.close);
      final driver = driverWith(fake: fake);
      final future = withSessionCheck(() => driver.generateBatch(
            masterPrompt: 'Create a vertical video animation: dunes.',
            sessionJson: liveSession(),
            slotIndex: 1,
            count: 1,
          ));
      await waitForStarts(fake, 1);
      final jobId1 = fake.starts[0]['jobId'] as String;
      fake.emit('video_error', {
        'jobId': jobId1,
        'step': 'opening',
        'message': openingMessage,
        'buttons': '',
      });
      await waitForStarts(fake, 2);
      final jobId2 = fake.starts[1]['jobId'] as String;
      fake.emit('video_error', {
        'jobId': jobId2,
        'step': 'opening',
        'message': openingMessage,
        'buttons': '',
      });
      await expectLater(
          future,
          throwsA(isA<AnimationDriverException>()
              .having((e) => e.code, 'code', 'task-opening')
              .having((e) => e.message, 'message',
                  contains('Settings > Gemini web session'))
              .having((e) => e.message, 'message',
                  isNot(contains('Login tab')))));
      expect(fake.reloadCalls, 1);
      expect(fake.starts.length, 2,
          reason: 'no second retry after the reloaded page fails too');
    });

    test('tab reload itself fails -> no retry, original error '
        'stands', () async {
      final fake = _ReloadFakeVideoDriver()..reloadResult = false;
      addTearDown(fake.close);
      final driver = driverWith(fake: fake);
      final future = withSessionCheck(() => driver.generateBatch(
            masterPrompt: 'Create a vertical video animation: dunes.',
            sessionJson: liveSession(),
            slotIndex: 1,
            count: 1,
          ));
      await waitForStarts(fake, 1);
      final jobId1 = fake.starts[0]['jobId'] as String;
      fake.emit('video_error', {
        'jobId': jobId1,
        'step': 'opening',
        'message': openingMessage,
        'buttons': '',
      });
      await expectLater(
          future,
          throwsA(isA<AnimationDriverException>().having(
              (e) => e.code, 'code', 'task-opening')));
      expect(fake.reloadCalls, 1);
      expect(fake.starts.length, 1,
          reason: 'a failed reload must not re-post the job');
    });

    test('a non-opening failure is NOT retried', () async {
      final fake = _ReloadFakeVideoDriver();
      addTearDown(fake.close);
      final driver = driverWith(fake: fake);
      final future = withSessionCheck(() => driver.generateBatch(
            masterPrompt: 'Create a vertical video animation: dunes.',
            sessionJson: liveSession(),
            slotIndex: 1,
            count: 1,
          ));
      await waitForStarts(fake, 1);
      final jobId1 = fake.starts[0]['jobId'] as String;
      fake.emit('video_error', {
        'jobId': jobId1,
        'step': 'task_mode',
        'message': 'Task mode pelam na',
        'buttons': '',
      });
      await expectLater(
          future,
          throwsA(isA<AnimationDriverException>().having(
              (e) => e.code, 'code', 'task-task_mode')));
      expect(fake.reloadCalls, 0);
      expect(fake.starts.length, 1);
    });
  });

  group('bridge wording', () {
    test('the in-page sign-in message points at Settings, never '
        'a Login tab', () async {
      final bridge = await File(
              'android_native/assets/ais_cookies/gemini_bridge.js')
          .readAsString();
      expect(bridge, contains('Settings > Gemini web session'));
      expect(bridge, isNot(contains('Login tab')));
    });
  });

  group('bridge opening race (node harness)', () {
    /// Runs the real gemini_bridge.js under node with a stubbed DOM
    /// (test/gemini_bridge_opening_harness.js). Skips when node is
    /// not installed instead of failing the suite.
    Future<Map<String, dynamic>?> runHarness(String scenario) async {
      try {
        await Process.run('node', ['--version']);
      } catch (_) {
        return null;
      }
      final result = await Process.run(
        'node',
        [
          'test/gemini_bridge_opening_harness.js',
          scenario,
          'android_native/assets/ais_cookies/gemini_bridge.js',
        ],
      ).timeout(const Duration(seconds: 60));
      expect(result.exitCode, 0,
          reason: 'harness failed: ${result.stderr}\n${result.stdout}');
      final line = (result.stdout as String).trim().split('\n').last;
      return jsonDecode(line) as Map<String, dynamic>;
    }

    test('transient Sign in, then composer -> job proceeds, no '
        'opening error', () async {
      final out = await runHarness('transient-signin');
      if (out == null) {
        markTestSkipped('node is not available');
        return;
      }
      // The pre-hydration Sign in button must not kill the job:
      // it reached Task mode and finished a video.
      expect(out['errors'], isEmpty);
      expect(out['outcome'], 'batch-done');
      expect(out['ready'], 1);
      expect(out['progress'], contains('task_mode'));
    });

    test('page never shows the composer and keeps Sign in -> job '
        'fails with the corrected message', () async {
      final out = await runHarness('signed-out');
      if (out == null) {
        markTestSkipped('node is not available');
        return;
      }
      expect(out['outcome'], 'error');
      final errors = out['errors'] as List;
      expect(errors, hasLength(1));
      expect(errors.single['step'], 'opening');
      expect(errors.single['message'],
          contains('Settings > Gemini web session'));
      expect(errors.single['message'], isNot(contains('Login tab')));
    });
  });

  group('service warning bar', () {
    test('an opening sign-in failure marks the session expired '
        'and the card shows the corrected message', () async {
      final s = await serviceWith(driver: _OpeningDriver());
      await s.run(['chrismas bettary animation not nature']);
      expect(s.sessionExpired, isTrue);
      expect(s.library.single.status, 'failed');
      expect(s.library.single.error,
          contains('Settings > Gemini web session'));
      expect(s.library.single.error, isNot(contains('Login tab')));
      expect(s.logs.join('\n'), contains('Renew sign in'));
    });

    testWidgets('after an opening sign-in failure the bottom bar '
        'stops claiming Signed in', (t) async {
      // The run() -> sessionExpired wiring is proven by the plain
      // test above; a widget test cannot await s.run() itself (its
      // real file I/O never resolves inside testWidgets' fake-async
      // zone — the same trap as the v1.24.15 gallery-clear fix), so
      // the failed state is seeded here, as the renewal test does.
      final s = await serviceWith(driver: _OpeningDriver());
      s.sessionExpired = true;
      s.library.add(AnimationVideo(
        id: 'v-opening',
        prompt: 'chrismas bettary animation not nature',
        masterPrompt: 'Create a vertical video animation: christmas.',
        styleId: 'cinematic',
        durationSeconds: 10,
        seamlessLoop: true,
        accountSlot: 1,
        status: 'failed',
        error:
            'Video Task stopped at step "opening": $openingMessage',
        createdAt: DateTime(2026, 12, 3).millisecondsSinceEpoch,
      ));
      await pumpScreen(t, s);
      expect(
          find.text('Gemini session expired — Settings-e Renew sign in koro'),
          findsOneWidget);
      expect(find.text('Gemini: Signed in · Pro'), findsNothing);
      expect(find.textContaining('Settings > Gemini web session'),
          findsOneWidget);
    });
  });
}

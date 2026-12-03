import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mj_studio/android_gecko.dart';
import 'package:mj_studio/animation/android_gecko_video_driver.dart';
import 'package:mj_studio/animation/animation_driver.dart';
import 'package:mj_studio/browser/gecko_prompt_browser.dart';
import 'package:mj_studio/gemini_web.dart';

/// v1.24.17 — the Android headless Gecko Task driver: videos
/// generate ON the phone (before it, generateBatch threw
/// 'driver-unavailable-android' after the session check passed).
///
/// The port: Zedge Studio v2.5.102+168's headless Gecko driver
/// (proven live there 2026-11-22) — Kotlin browserVideoHeadless +
/// sendVideoJob queue, background.js video routing, and the in-page
/// Task driver in gemini_bridge.js — with MJ's extensions: the job
/// carries [count] (bulk one-message mode collects N videos in one
/// Task turn, ending with video_batch_done) and [waitMs] (the soft
/// deadline, so the in-page wait and the app's wait agree).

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

/// Fake headless driver: the app posts a job, the test answers with
/// scripted video events on the stream.
class _FakeVideoDriver implements AndroidVideoDriver {
  final _events = StreamController<GeckoVideoEvent>.broadcast();
  Map<String, dynamic>? started;
  bool posted = true;
  final List<String> cancelled = [];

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
    started = {
      'prompt': prompt,
      'model': modelId,
      'jobId': jobId,
      'count': count,
      'waitMs': waitMs,
    };
    return posted;
  }

  @override
  Future<bool> reloadGeminiTab() async => true;

  @override
  Future<void> cancelVideo(String jobId) async {
    cancelled.add(jobId);
  }

  void emit(String action, Map<String, dynamic> data) {
    _events.add(GeckoVideoEvent(
      action,
      (data['jobId'] ?? '').toString(),
      data,
    ));
  }

  Future<void> close() async => _events.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  AnimationDriver driverWith({
    required _FakeVideoDriver fake,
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

  /// The zone client answers the session liveness check (/app);
  /// downloads go through the driver's injected [_http].
  Future<T> withSessionCheck<T>(Future<T> Function() run) =>
      http.runWithClient(
          run,
          () => MockClient((r) async {
                if (r.url.path == '/app') {
                  return http.Response(appPage, 200);
                }
                return http.Response(stream('OK'), 200);
              }));

  /// Waits until the fake has the job, then returns its jobId.
  Future<String> waitForStart(_FakeVideoDriver fake) async {
    for (var i = 0; i < 100 && fake.started == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(fake.started, isNotNull, reason: 'video job never started');
    return (fake.started!['jobId'] as String);
  }

  group('Android driver branch', () {
    test('single video: session check -> driver runs -> URL -> bytes',
        () async {
      final fake = _FakeVideoDriver();
      addTearDown(fake.close);
      final downloads = MockClient((r) async {
        if (r.url.toString() == 'https://googlevideo.com/v1.mp4') {
          return http.Response.bytes([9, 9, 9], 200);
        }
        return http.Response('', 404);
      });
      final driver = driverWith(fake: fake, httpClient: downloads);
      final future = withSessionCheck(() => driver.generateBatch(
            masterPrompt: 'Create a vertical video animation: neon rain.',
            sessionJson: liveSession(),
            slotIndex: 1,
            modelId: 'neon',
            count: 1,
          ));
      final jobId = await waitForStart(fake);
      expect(fake.started!['count'], 1);
      expect(fake.started!['model'], 'neon');
      expect(fake.started!['prompt'],
          contains('neon rain'));
      expect(fake.started!['waitMs'], 200);
      fake.emit('video_progress',
          {'jobId': jobId, 'phase': 'creating', 'message': ''});
      fake.emit('video_ready', {
        'jobId': jobId,
        'url': 'https://googlevideo.com/v1.mp4',
        'dataUrl': '',
        'index': 0,
      });
      fake.emit('video_batch_done',
          {'jobId': jobId, 'found': 1, 'want': 1});
      final bytes = await future;
      expect(bytes, hasLength(1));
      expect(bytes.single, [9, 9, 9]);
    });

    test('events for another jobId are ignored', () async {
      final fake = _FakeVideoDriver();
      addTearDown(fake.close);
      final downloads = MockClient((r) async =>
          http.Response.bytes([5], 200));
      final driver = driverWith(fake: fake, httpClient: downloads);
      final future = withSessionCheck(() => driver.generateBatch(
            masterPrompt: 'Create a vertical video animation: dunes.',
            sessionJson: liveSession(),
            slotIndex: 1,
            count: 1,
          ));
      final jobId = await waitForStart(fake);
      // A stale event from an earlier job must not complete this one.
      fake.emit('video_ready', {
        'jobId': 'someone-elses-job',
        'url': 'https://googlevideo.com/wrong.mp4',
        'index': 0,
      });
      fake.emit('video_ready', {
        'jobId': jobId,
        'url': 'https://googlevideo.com/right.mp4',
        'index': 0,
      });
      final bytes = await future;
      expect(bytes.single, [5]);
    });

    test('driver reports video_error -> task-<step> is thrown',
        () async {
      final fake = _FakeVideoDriver();
      addTearDown(fake.close);
      final driver = driverWith(fake: fake);
      final future = withSessionCheck(() => driver.generateBatch(
            masterPrompt: 'Create a vertical video animation: dunes.',
            sessionJson: liveSession(),
            slotIndex: 1,
            count: 1,
          ));
      final jobId = await waitForStart(fake);
      fake.emit('video_error', {
        'jobId': jobId,
        'step': 'task_mode',
        'message': 'Task mode pelam na',
        'buttons': '',
      });
      await expectLater(
          future,
          throwsA(isA<AnimationDriverException>().having(
              (e) => e.code, 'code', 'task-task_mode')));
    });

    test('bulk count=2: two ready events + batch_done -> two '
        'results in order', () async {
      final fake = _FakeVideoDriver();
      addTearDown(fake.close);
      final downloads = MockClient((r) async {
        if (r.url.toString() == 'https://googlevideo.com/a.mp4') {
          return http.Response.bytes([1], 200);
        }
        if (r.url.toString() == 'https://googlevideo.com/b.mp4') {
          return http.Response.bytes([2, 2], 200);
        }
        return http.Response('', 404);
      });
      final driver = driverWith(fake: fake, httpClient: downloads);
      final future = withSessionCheck(() => driver.generateBatch(
            masterPrompt: 'Create TWO vertical video animations.',
            sessionJson: liveSession(),
            slotIndex: 1,
            count: 2,
          ));
      final jobId = await waitForStart(fake);
      expect(fake.started!['count'], 2);
      fake.emit('video_ready', {
        'jobId': jobId,
        'url': 'https://googlevideo.com/a.mp4',
        'index': 0,
      });
      fake.emit('video_ready', {
        'jobId': jobId,
        'url': 'https://googlevideo.com/b.mp4',
        'index': 1,
      });
      fake.emit('video_batch_done',
          {'jobId': jobId, 'found': 2, 'want': 2});
      final bytes = await future;
      expect(bytes, hasLength(2));
      expect(bytes[0], [1]);
      expect(bytes[1], [2, 2]);
    });

    test('partial batch: batch_done with 1 of 2 -> one video, one '
        'null', () async {
      final fake = _FakeVideoDriver();
      addTearDown(fake.close);
      final downloads = MockClient((r) async =>
          http.Response.bytes([1], 200));
      final driver = driverWith(fake: fake, httpClient: downloads);
      final future = withSessionCheck(() => driver.generateBatch(
            masterPrompt: 'Create TWO vertical video animations.',
            sessionJson: liveSession(),
            slotIndex: 1,
            count: 2,
          ));
      final jobId = await waitForStart(fake);
      fake.emit('video_ready', {
        'jobId': jobId,
        'url': 'https://googlevideo.com/a.mp4',
        'index': 0,
      });
      fake.emit('video_batch_done',
          {'jobId': jobId, 'found': 1, 'want': 2});
      final bytes = await future;
      expect(bytes, hasLength(2));
      expect(bytes[0], [1]);
      expect(bytes[1], isNull);
    });

    test('no video within the wait -> timeout, and the job is '
        'cancelled', () async {
      final fake = _FakeVideoDriver();
      addTearDown(fake.close);
      final driver = driverWith(fake: fake);
      final future = withSessionCheck(() => driver.generateBatch(
            masterPrompt: 'Create a vertical video animation: dunes.',
            sessionJson: liveSession(),
            slotIndex: 1,
            count: 1,
          ));
      final jobId = await waitForStart(fake);
      await expectLater(
          future,
          throwsA(isA<AnimationDriverException>().having(
              (e) => e.code, 'code', 'task-timeout')));
      // The timeout cancels the in-page job so the next Generate
      // does not hit the driver's busy guard.
      expect(fake.cancelled, contains(jobId));
    });

    test('blob video arrives as a data: URL -> decoded, no HTTP '
        'fetch', () async {
      final fake = _FakeVideoDriver();
      addTearDown(fake.close);
      // Any HTTP download here is a failure: the bytes ride in the
      // event itself.
      final downloads = MockClient((r) async =>
          throw Exception('unexpected HTTP download: ${r.url}'));
      final driver = driverWith(fake: fake, httpClient: downloads);
      final future = withSessionCheck(() => driver.generateBatch(
            masterPrompt: 'Create a vertical video animation: dunes.',
            sessionJson: liveSession(),
            slotIndex: 1,
            count: 1,
          ));
      final jobId = await waitForStart(fake);
      fake.emit('video_ready', {
        'jobId': jobId,
        'url': '',
        'dataUrl':
            'data:video/mp4;base64,${base64Encode([7, 7, 7])}',
        'index': 0,
      });
      final bytes = await future;
      expect(bytes.single, [7, 7, 7]);
    });

    test('posted==false (tab still loading) still completes on '
        'ready', () async {
      final fake = _FakeVideoDriver()..posted = false;
      addTearDown(fake.close);
      final downloads = MockClient((r) async =>
          http.Response.bytes([3], 200));
      final driver = driverWith(fake: fake, httpClient: downloads);
      final future = withSessionCheck(() => driver.generateBatch(
            masterPrompt: 'Create a vertical video animation: dunes.',
            sessionJson: liveSession(),
            slotIndex: 1,
            count: 1,
          ));
      final jobId = await waitForStart(fake);
      fake.emit('video_ready', {
        'jobId': jobId,
        'url': 'https://googlevideo.com/v1.mp4',
        'index': 0,
      });
      final bytes = await future;
      expect(bytes.single, [3]);
    });

    test('cancelCurrentVideoJob cancels the running job', () async {
      final fake = _FakeVideoDriver();
      addTearDown(fake.close);
      final driver = driverWith(fake: fake);
      final future = withSessionCheck(() => driver.generateBatch(
            masterPrompt: 'Create a vertical video animation: dunes.',
            sessionJson: liveSession(),
            slotIndex: 1,
            count: 1,
          ));
      final jobId = await waitForStart(fake);
      await driver.cancelCurrentVideoJob();
      expect(fake.cancelled, contains(jobId));
      fake.emit('video_error', {
        'jobId': jobId,
        'step': 'cancelled',
        'message': 'Stopped.',
        'buttons': '',
      });
      await expectLater(
          future,
          throwsA(isA<AnimationDriverException>().having(
              (e) => e.code, 'code', 'task-cancelled')));
    });
  });

  group('video event parsing', () {
    test('GeckoVideoEvent.fromEntry reads action, jobId, data', () {
      final ev = GeckoVideoEvent.fromEntry({
        'action': 'video_ready',
        'data': {'jobId': 'j1', 'url': 'https://x.mp4', 'index': 0},
      });
      expect(ev, isNotNull);
      expect(ev!.action, 'video_ready');
      expect(ev.jobId, 'j1');
      expect(ev.data['url'], 'https://x.mp4');
    });

    test('non-video entries are not video events', () {
      expect(
          GeckoVideoEvent.fromEntry({
            'action': 'single',
            'images': [],
          }),
          isNull);
      expect(GeckoVideoEvent.fromEntry({'action': 'select'}), isNull);
    });

    // Plain test (not testWidgets): the platform-message round trip
    // is real async, and testWidgets' fake-async zone never delivers
    // it — the test hung there instead of completing.
    test('a video browserRequest reaches videoEvents, never '
        'the picture stream', () async {
      final browser = GeckoPromptBrowser.instance;
      final videos = <GeckoVideoEvent>[];
      final pictures = [];
      final vSub = browser.videoEvents.listen(videos.add);
      final pSub = browser.requests.listen(pictures.add);
      addTearDown(() async {
        await vSub.cancel();
        await pSub.cancel();
      });
      const codec = StandardMethodCodec();
      final data = codec.encodeMethodCall(MethodCall(
          'browserRequest',
          jsonEncode({
            'type': 'q',
            'q': [
              jsonEncode({
                'action': 'video_ready',
                'data': {
                  'jobId': 'j9',
                  'url': 'https://googlevideo.com/v.mp4',
                  'index': 0,
                },
              }),
            ],
            'page': 'https://gemini.google.com/app',
            'title': 'Gemini',
          })));
      await TestDefaultBinaryMessengerBinding.instance
          .defaultBinaryMessenger
          .handlePlatformMessage('ais/gecko', data, (_) {});
      await Future<void>.delayed(Duration.zero);
      expect(videos, hasLength(1));
      expect(videos.single.action, 'video_ready');
      expect(videos.single.jobId, 'j9');
      expect(pictures, isEmpty);
    });
  });
}

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mj_studio/animation/animation_accounts.dart';
import 'package:mj_studio/animation/animation_models.dart';
import 'package:mj_studio/animation/animation_postprocess.dart';
import 'package:mj_studio/animation/animation_service.dart';
import 'package:mj_studio/animation/animation_spec.dart';
import 'package:mj_studio/animation/mp4_info.dart';
import 'package:mj_studio/cloudinary_api.dart';
import 'package:mj_studio/gemini_api.dart';

/// v1.24.25 — REAL 60fps, server-side: the Cloudinary upscale
/// delivery URL asks for fps_60, and finishProcessing only claims
/// 60fps when the downloaded bytes MEASURE 60fps (readMp4Info).
/// The on-device ffmpeg attempt stays as the fallback, then the
/// honest 24fps label.

// ------------------------------------------------------------------
// Minimal MP4 builder (ftyp + moov with one video trak). Not a
// playable video (no mdat) — enough for isMp4Bytes / readMp4Info.
// [fps] drives the stts delta; [durationSec] drives mvhd/mdhd.
// ------------------------------------------------------------------
Uint8List _u32(int v) => Uint8List.fromList(
    [(v >> 24) & 0xff, (v >> 16) & 0xff, (v >> 8) & 0xff, v & 0xff]);

Uint8List _box(String type, List<int> payload) {
  final out = BytesBuilder();
  out.add(_u32(8 + payload.length));
  out.add(type.codeUnits);
  out.add(payload);
  return out.toBytes();
}

Uint8List _minimalMp4({
  int timescale = 600,
  int fps = 60,
  double durationSec = 8,
  int sampleCount = 480,
}) {
  final delta = timescale ~/ fps;
  final duration = (durationSec * timescale).round();
  final ftyp = _box('ftyp', [
    ...'isom'.codeUnits,
    ..._u32(0),
    ...'isom'.codeUnits,
    ...'iso2'.codeUnits,
  ]);
  final mvhdBody = BytesBuilder()
    ..add(_u32(0))
    ..add(_u32(0))
    ..add(_u32(0))
    ..add(_u32(timescale))
    ..add(_u32(duration))
    ..add(_u32(0x00010000))
    ..add([0, 0])
    ..add(List.filled(10, 0))
    ..add(List.filled(36, 0))
    ..add(List.filled(24, 0))
    ..add(_u32(2));
  final mvhd = _box('mvhd', mvhdBody.toBytes());
  final mdhdBody = BytesBuilder()
    ..add(_u32(0))
    ..add(_u32(0))
    ..add(_u32(0))
    ..add(_u32(timescale))
    ..add(_u32(duration))
    ..add([0, 0])
    ..add([0, 0]);
  final mdhd = _box('mdhd', mdhdBody.toBytes());
  final hdlrBody = BytesBuilder()
    ..add(_u32(0))
    ..add(_u32(0))
    ..add('vide'.codeUnits)
    ..add(List.filled(12, 0))
    ..add([...'VideoHandler'.codeUnits, 0]);
  final hdlr = _box('hdlr', hdlrBody.toBytes());
  final sttsBody = BytesBuilder()
    ..add(_u32(0))
    ..add(_u32(1))
    ..add(_u32(sampleCount))
    ..add(_u32(delta));
  final stts = _box('stts', sttsBody.toBytes());
  final stbl = _box('stbl', stts);
  final minf = _box('minf', stbl);
  final mdia = _box('mdia', [...mdhd, ...hdlr, ...minf]);
  final trak = _box('trak', mdia);
  final moov = _box('moov', [...mvhd, ...trak]);
  return Uint8List.fromList([...ftyp, ...moov]);
}

/// Fake http client: answers the Cloudinary upload with a fixed
/// secure_url and the delivery GET with [deliveryBytes], capturing
/// every URL the postprocessor asked for.
class _CapturingHttpClient extends http.BaseClient {
  _CapturingHttpClient(this.deliveryBytes);

  final Uint8List deliveryBytes;
  final List<Uri> gets = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final url = request.url;
    if (request.method == 'POST') {
      final body = utf8.encode(jsonEncode({
        'secure_url':
            'https://res.cloudinary.com/demo/video/upload/v1/anim.mp4',
      }));
      return http.StreamedResponse(Stream.value(body), 200,
          headers: {'content-type': 'application/json'});
    }
    gets.add(url);
    if (url.toString().contains('f_jpg')) {
      // Poster frame: Cloudinary has none in this test.
      return http.StreamedResponse(Stream.value(<int>[]), 404);
    }
    return http.StreamedResponse(Stream.value(deliveryBytes), 200,
        headers: {'content-type': 'video/mp4'});
  }
}

/// Postprocess that returns scripted upscale bytes and records
/// whether the on-device ffmpeg step was even attempted.
class _ScriptedPostprocess extends AnimationPostprocess {
  _ScriptedPostprocess(this.upscaleBytes);

  final Uint8List upscaleBytes;
  bool convertCalled = false;

  @override
  Future<UpscaledVideo> upscaleToSpec(Uint8List mp4,
      CloudinaryCredentials creds,
      {void Function(String line)? onLog,
      Duration pollDelay = const Duration(seconds: 3),
      int maxAttempts = 25}) async =>
      UpscaledVideo(bytes: upscaleBytes, coverBytes: null, sourceUrl: '');

  @override
  Future<File?> captureCoverWithFfmpeg(File input,
          {int second = 2}) async =>
      null;

  @override
  Future<FpsConversion> convertTo60Fps(File input,
      {void Function(String line)? onLog}) async {
    convertCalled = true;
    return FpsConversion(
        file: input, converted: false, note: 'ffmpeg nei');
  }
}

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

AnimationVideo _sampleVideo(String id) => AnimationVideo(
      id: id,
      prompt: 'neon city rain',
      masterPrompt: 'Create a vertical video animation: neon city rain.',
      styleId: 'neon-glow',
      durationSeconds: 8,
      seamlessLoop: true,
      accountSlot: 1,
      status: 'generating',
      createdAt: DateTime(2026, 11, 29).millisecondsSinceEpoch,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docsDir;

  setUp(() {
    docsDir = Directory.systemTemp.createTempSync('anim_fps60_test_');
  });

  tearDown(() {
    try {
      docsDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  setUpAll(() {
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
    AnimationPostprocess? postprocess,
  }) async {
    final storage = MemoryAnimationAccountStorage();
    final shared = _SharedSession()..value = '{"cookies":[]}';
    await storage.write('anim_acct_1_plan', AnimationPlan.pro.name);
    final s = AnimationService(
      accountStore: AnimationAccountStore(
        storage: storage,
        sharedSessionLoader: shared.load,
        sharedSessionSaver: shared.save,
        sharedSessionClearer: shared.clear,
      ),
      postprocess: postprocess,
      metadataGenerator: ({
        required String type,
        required String concept,
        required String prompt,
        required String file,
      }) async =>
          const GeneratedMetadata(
        metadata: SetMetadata(
            file: 'v1',
            title: 'Neon Pine Charge Loop',
            tags: ['christmas', 'neon'],
            category: '',
            description: 'Bright neon holiday lights.'),
        model: 'test',
      ),
      settingsEmailProvider: () async => 'test@example.com',
    );
    s.ready = true;
    s.settingsEmail = 'test@example.com';
    return s;
  }

  group('mp4 info reader', () {
    test('60fps synthetic file reads 60fps + 8s', () {
      final bytes = _minimalMp4(fps: 60, sampleCount: 480);
      expect(isMp4Bytes(bytes), isTrue);
      final info = readMp4Info(bytes);
      expect(info, isNotNull);
      expect(info!.fps, 60);
      expect(info.durationSec, closeTo(8, 0.01));
    });

    test('24fps synthetic file reads 24fps', () {
      final bytes = _minimalMp4(fps: 24, sampleCount: 192);
      expect(readMp4Info(bytes)?.fps, 24);
    });

    test('garbage and HTML are not MP4 and read null', () {
      final garbage = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]);
      expect(isMp4Bytes(garbage), isFalse);
      expect(readMp4Info(garbage), isNull);
      final html = Uint8List.fromList(
          '<html><body>error</body></html>'.codeUnits);
      expect(isMp4Bytes(html), isFalse);
      expect(readMp4Info(html), isNull);
    });

    test('truncated moov reads null, never throws', () {
      final full = _minimalMp4(fps: 60);
      final cut = Uint8List.sublistView(full, 0, 40);
      expect(readMp4Info(cut), isNull);
    });
  });

  group('Cloudinary fps_60 delivery', () {
    test('upscaleToSpec requests fps_60 in the delivery URL', () async {
      final delivered = _minimalMp4(fps: 24, sampleCount: 192);
      final client = _CapturingHttpClient(delivered);
      final pp = AnimationPostprocess(httpClient: client);
      final up = await pp.upscaleToSpec(
        _minimalMp4(fps: 24, sampleCount: 192),
        const CloudinaryCredentials(
            cloudName: 'demo', apiKey: 'k', apiSecret: 's'),
      );
      expect(up.bytes, delivered);
      final delivery =
          client.gets.firstWhere((u) => u.toString().contains('f_mp4'));
      expect(delivery.toString(), contains('fps_60'));
      expect(delivery.toString(), contains('w_1620,h_2880,c_fill'));
    });

    test('v1.24.27: delivery URL strips audio (ac_none)', () async {
      // Veo 3 bakes an audio track into the file; ac_none removes
      // the audio track entirely — the delivered file has NO audio
      // stream at all.
      final delivered = _minimalMp4(fps: 24, sampleCount: 192);
      final client = _CapturingHttpClient(delivered);
      final pp = AnimationPostprocess(httpClient: client);
      await pp.upscaleToSpec(
        _minimalMp4(fps: 24, sampleCount: 192),
        const CloudinaryCredentials(
            cloudName: 'demo', apiKey: 'k', apiSecret: 's'),
      );
      final delivery =
          client.gets.firstWhere((u) => u.toString().contains('f_mp4'));
      expect(delivery.toString(), contains('ac_none'));
    });

    test('v1.24.28: NO cloud loop — a 10s delivery from an 8s clip '
        'asks for the plain transformation only', () async {
      // The v1.24.27 e_loop:1/du_10 extension is REMOVED on the
      // user's order: Task mode generates the requested duration
      // natively, so the 2-second extension is not needed.
      final delivered = _minimalMp4(fps: 24, sampleCount: 192);
      final client = _CapturingHttpClient(delivered);
      final pp = AnimationPostprocess(httpClient: client);
      await pp.upscaleToSpec(
        _minimalMp4(fps: 24, sampleCount: 192),
        const CloudinaryCredentials(
            cloudName: 'demo', apiKey: 'k', apiSecret: 's'),
      );
      final delivery =
          client.gets.firstWhere((u) => u.toString().contains('f_mp4'));
      final url = delivery.toString();
      expect(url, contains('ac_none'));
      expect(url, contains('fps_60'));
      expect(url, isNot(contains('e_loop')));
      expect(url, isNot(contains('du_')));
    });

    test('v1.24.28: NO cloud loop — a 10s delivery from a 4s clip '
        'either', () async {
      final delivered = _minimalMp4(fps: 24, sampleCount: 96, durationSec: 4);
      final client = _CapturingHttpClient(delivered);
      final pp = AnimationPostprocess(httpClient: client);
      await pp.upscaleToSpec(
        _minimalMp4(fps: 24, sampleCount: 96, durationSec: 4),
        const CloudinaryCredentials(
            cloudName: 'demo', apiKey: 'k', apiSecret: 's'),
      );
      final delivery =
          client.gets.firstWhere((u) => u.toString().contains('f_mp4'));
      final url = delivery.toString();
      expect(url, isNot(contains('e_loop')));
      expect(url, isNot(contains('du_')));
    });

    test('v1.24.28: delivery transformation is fixed — upscale, '
        '60fps, silent, never a loop', () {
      expect(AnimationPostprocess.deliveryTransformation(),
          'w_1620,h_2880,c_fill,fps_60,ac_none/f_mp4');
      expect(AnimationPostprocess.deliveryTransformation(),
          isNot(contains('e_loop')));
      expect(AnimationPostprocess.deliveryTransformation(),
          isNot(contains('du_')));
    });
  });

  group('finishProcessing fps wiring', () {
    test('upscaled bytes measuring 60fps: chip is 60fps, '
        'no on-device ffmpeg attempt', () async {
      final pp = _ScriptedPostprocess(_minimalMp4(fps: 60));
      final s = await serviceWith(postprocess: pp);
      final dir = Directory('${docsDir.path}/animation_videos')
        ..createSync(recursive: true);
      final file = File('${dir.path}/v1.mp4')
        ..writeAsBytesSync([1, 2, 3, 4]);
      final v = _sampleVideo('v1')..localPath = file.path;
      s.library.add(v);

      await s.finishProcessing(v);

      expect(v.status, 'ready');
      expect(v.fps, 60);
      expect(v.fpsConverted, isTrue);
      expect(v.fpsNote, isEmpty);
      expect(v.fpsLabel, '60fps');
      expect(pp.convertCalled, isFalse);
    });

    test('upscaled bytes still 24fps: ffmpeg fallback runs, '
        'honest 24fps label kept', () async {
      final pp = _ScriptedPostprocess(_minimalMp4(fps: 24, sampleCount: 192));
      final s = await serviceWith(postprocess: pp);
      final dir = Directory('${docsDir.path}/animation_videos')
        ..createSync(recursive: true);
      final file = File('${dir.path}/v1.mp4')
        ..writeAsBytesSync([1, 2, 3, 4]);
      final v = _sampleVideo('v1')..localPath = file.path;
      s.library.add(v);

      await s.finishProcessing(v);

      expect(v.status, 'ready');
      expect(v.fps, animationFpsNative);
      expect(v.fpsConverted, isFalse);
      expect(v.fpsNote, 'ffmpeg nei');
      expect(v.fpsLabel, '24fps — 60fps pending');
      expect(pp.convertCalled, isTrue);
    });

    test('unreadable upscale bytes: ffmpeg fallback runs, '
        'never a faked 60fps', () async {
      final pp =
          _ScriptedPostprocess(Uint8List.fromList([1, 2, 3, 4]));
      final s = await serviceWith(postprocess: pp);
      final dir = Directory('${docsDir.path}/animation_videos')
        ..createSync(recursive: true);
      final file = File('${dir.path}/v1.mp4')
        ..writeAsBytesSync([1, 2, 3, 4]);
      final v = _sampleVideo('v1')..localPath = file.path;
      s.library.add(v);

      await s.finishProcessing(v);

      expect(v.fpsConverted, isFalse);
      expect(v.fps, animationFpsNative);
      expect(pp.convertCalled, isTrue);
    });
  });

  group('finishProcessing duration wiring', () {
    test('v1.24.27: delivered file measures 10s -> card stays 10s',
        () async {
      final pp = _ScriptedPostprocess(
          _minimalMp4(fps: 60, durationSec: 10, sampleCount: 600));
      final s = await serviceWith(postprocess: pp);
      final dir = Directory('${docsDir.path}/animation_videos')
        ..createSync(recursive: true);
      final file = File('${dir.path}/v1.mp4')
        ..writeAsBytesSync([1, 2, 3, 4]);
      final v = _sampleVideo('v1')
        ..localPath = file.path
        ..durationSeconds = 10;
      s.library.add(v);

      await s.finishProcessing(v);

      expect(v.status, 'ready');
      expect(v.fps, 60);
      expect(v.durationSeconds, 10);
    });

    test('v1.24.27: delivered file measures only 8s -> card shows '
        'the real 8s, never a labelled 10s', () async {
      final pp =
          _ScriptedPostprocess(_minimalMp4(fps: 60, sampleCount: 480));
      final s = await serviceWith(postprocess: pp);
      final dir = Directory('${docsDir.path}/animation_videos')
        ..createSync(recursive: true);
      final file = File('${dir.path}/v1.mp4')
        ..writeAsBytesSync([1, 2, 3, 4]);
      final v = _sampleVideo('v1')
        ..localPath = file.path
        ..durationSeconds = 10;
      s.library.add(v);

      await s.finishProcessing(v);

      expect(v.status, 'ready');
      expect(v.fps, 60);
      expect(v.durationSeconds, 8,
          reason: 'Task mode delivered 8s — the card must show the '
              'measured length, never a labelled 10s, and never a '
              'silent extension');
    });
  });
}

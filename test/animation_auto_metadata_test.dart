import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mj_studio/animation/animation_accounts.dart';
import 'package:mj_studio/animation/animation_models.dart';
import 'package:mj_studio/animation/animation_postprocess.dart';
import 'package:mj_studio/animation/animation_service.dart';
import 'package:mj_studio/animation/animation_spec.dart';
import 'package:mj_studio/app_theme.dart';
import 'package:mj_studio/cloudinary_api.dart';
import 'package:mj_studio/gemini_api.dart';
import 'package:mj_studio/screens/animation_screen.dart';

/// v1.24.18 — AUTO AI metadata for animation videos (Zedge v161
/// pattern): a finished video fetches its own title/tags/description
/// from the shared Gemini session; a failure never blocks the video
/// (metadataFailed is recorded, the card offers a retry); user-edited
/// fields are never overwritten; the copyright guard runs on the AI
/// output before it is saved.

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

GeneratedMetadata _meta({
  String title = 'Neon Rain City',
  List<String> tags = const ['neon', 'rain', 'city'],
  String description = 'A neon-lit rainy city animation.',
}) =>
    GeneratedMetadata(
      metadata: SetMetadata(
          file: 'v1',
          title: title,
          tags: tags,
          category: '',
          description: description),
      model: 'test',
    );

/// Scripted metadata generator: returns [next]'s value (or throws)
/// and records every call, so the tests can prove what was (and was
/// not) asked for.
class _FakeMetadataGenerator {
  int calls = 0;
  GeneratedMetadata Function()? next;
  Exception? error;
  final List<Map<String, String>> seenArgs = [];

  Future<GeneratedMetadata> call({
    required String type,
    required String concept,
    required String prompt,
    required String file,
  }) async {
    calls++;
    seenArgs.add(
        {'type': type, 'concept': concept, 'prompt': prompt, 'file': file});
    if (error != null) throw error!;
    final n = next;
    if (n == null) throw Exception('no fake metadata configured');
    return n();
  }
}

/// Postprocess that skips the real Cloudinary/ffmpeg work, so the
/// finishProcessing → auto-metadata wiring can be driven in a test.
class _FakePostprocess extends AnimationPostprocess {
  @override
  Future<UpscaledVideo> upscaleToSpec(Uint8List mp4,
      CloudinaryCredentials creds,
      {void Function(String line)? onLog,
      Duration pollDelay = const Duration(seconds: 3),
      int maxAttempts = 25}) async =>
      UpscaledVideo(bytes: mp4, coverBytes: null, sourceUrl: '');

  @override
  Future<File?> captureCoverWithFfmpeg(File input,
          {int second = 2}) async =>
      null;

  @override
  Future<FpsConversion> convertTo60Fps(File input,
          {void Function(String line)? onLog}) async =>
      FpsConversion(file: input, converted: false, note: 'ffmpeg nei');
}

AnimationVideo sampleVideo(String id, {String status = 'ready'}) =>
    AnimationVideo(
      id: id,
      prompt: 'neon city rain',
      masterPrompt: 'Create a vertical video animation: neon city rain.',
      styleId: 'neon-glow',
      durationSeconds: 8,
      seamlessLoop: true,
      accountSlot: 1,
      status: status,
      createdAt: DateTime(2026, 11, 29).millisecondsSinceEpoch,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docsDir;

  setUp(() {
    docsDir = Directory.systemTemp.createTempSync('anim_meta_test_');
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
    AnimationPostprocess? postprocess,
    VideoMetadataGenerator? metadataGenerator,
    List<AnimationVideo> videos = const [],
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
      metadataGenerator: metadataGenerator,
      settingsEmailProvider: () async => 'test@example.com',
    );
    s.ready = true;
    s.settingsEmail = 'test@example.com';
    s.library.addAll(videos);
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
    // zone — drain it in the real zone (same trap as v1.24.15).
    await t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await t.pump();
    await t.pump();
  }

  group('auto metadata generation', () {
    test('success fills title, tags and description', () async {
      final gen = _FakeMetadataGenerator()..next = _meta;
      final s = await serviceWith(metadataGenerator: gen.call);
      final v = sampleVideo('v1');
      s.library.add(v);

      final ok = await s.generateMetadataForVideo(v);

      expect(ok, isTrue);
      expect(gen.calls, 1);
      expect(gen.seenArgs.single['type'], 'Charging Animation video');
      expect(gen.seenArgs.single['concept'], 'neon city rain');
      expect(gen.seenArgs.single['file'], 'v1');
      expect(v.title, 'Neon Rain City');
      expect(v.tags, 'neon, rain, city');
      expect(v.description, 'A neon-lit rainy city animation.');
      expect(v.metadataFailed, isFalse);
    });

    test('failure keeps the video ready and marks metadataFailed; '
        'retry succeeds', () async {
      final gen = _FakeMetadataGenerator()
        ..error = Exception('Gemini web failed');
      final s = await serviceWith(metadataGenerator: gen.call);
      final v = sampleVideo('v1');
      s.library.add(v);

      final ok = await s.generateMetadataForVideo(v);

      expect(ok, isFalse);
      expect(v.status, 'ready');
      expect(v.title, isEmpty);
      expect(v.metadataFailed, isTrue);

      gen.error = null;
      gen.next = _meta;
      final retried = await s.generateMetadataForVideo(v);

      expect(retried, isTrue);
      expect(v.title, 'Neon Rain City');
      expect(v.metadataFailed, isFalse);
    });

    test('user-edited fields are never overwritten', () async {
      final gen = _FakeMetadataGenerator()..next = _meta;
      final s = await serviceWith(metadataGenerator: gen.call);
      final v = sampleVideo('v1')
        ..title = 'Amar Title'
        ..description = 'Amar description.';
      s.library.add(v);

      final ok = await s.generateMetadataForVideo(v);

      expect(ok, isTrue);
      expect(gen.calls, 1);
      expect(v.title, 'Amar Title');
      expect(v.description, 'Amar description.');
      expect(v.tags, 'neon, rain, city');
    });

    test('all fields filled: the generator is not called at all',
        () async {
      final gen = _FakeMetadataGenerator()..next = _meta;
      final s = await serviceWith(metadataGenerator: gen.call);
      final v = sampleVideo('v1')
        ..title = 'Amar Title'
        ..tags = 'amar, tags'
        ..description = 'Amar description.';
      s.library.add(v);

      final ok = await s.generateMetadataForVideo(v);

      expect(ok, isTrue);
      expect(gen.calls, 0);
      expect(v.title, 'Amar Title');
    });

    test('protected names in AI output are blocked by the guard',
        () async {
      final gen = _FakeMetadataGenerator()
        ..next = () => _meta(
              title: 'Mickey Mouse Christmas Lights',
              tags: const ['disney', 'neon', 'christmas'],
              description: 'A Disney-style festive glow.',
            );
      final s = await serviceWith(metadataGenerator: gen.call);
      final v = sampleVideo('v1');
      s.library.add(v);

      final ok = await s.generateMetadataForVideo(v);

      expect(ok, isTrue);
      expect(v.title.toLowerCase(), isNot(contains('mickey')));
      expect(v.title, 'Mouse Christmas Lights');
      expect(v.tags, 'neon, christmas');
      expect(v.description.toLowerCase(), isNot(contains('disney')));
      expect(v.metadataFailed, isFalse);
    });

    test('generating flag is set while the fetch runs', () async {
      final started = Completer<GeneratedMetadata>();
      final gen = _FakeMetadataGenerator()
        ..next = () => throw UnimplementedError();
      // A generator that waits on the completer: the flag must be
      // visible while it is pending.
      Future<GeneratedMetadata> waiting({
        required String type,
        required String concept,
        required String prompt,
        required String file,
      }) =>
          started.future;
      final s = await serviceWith(metadataGenerator: waiting);
      final v = sampleVideo('v1');
      s.library.add(v);
      expect(gen.calls, 0);

      final pending = s.generateMetadataForVideo(v);
      expect(s.isMetadataGenerating(v), isTrue);
      started.complete(_meta());
      expect(await pending, isTrue);
      expect(s.isMetadataGenerating(v), isFalse);
      expect(v.title, 'Neon Rain City');
    });

    test('metadataFailed round-trips through JSON', () {
      final v = sampleVideo('v1')..metadataFailed = true;
      final back = AnimationVideo.fromJson(v.toJson());
      expect(back.metadataFailed, isTrue);
      expect(sampleVideo('v2').metadataFailed, isFalse);
    });

    test('finishProcessing auto-runs metadata after ready', () async {
      final gen = _FakeMetadataGenerator()..next = _meta;
      final s = await serviceWith(
        postprocess: _FakePostprocess(),
        metadataGenerator: gen.call,
      );
      final dir = Directory('${docsDir.path}/animation_videos')
        ..createSync(recursive: true);
      final file = File('${dir.path}/v1.mp4')
        ..writeAsBytesSync([1, 2, 3, 4]);
      final v = sampleVideo('v1', status: 'generating')
        ..localPath = file.path;
      s.library.add(v);

      await s.finishProcessing(v);

      expect(v.status, 'ready');
      expect(gen.calls, 1);
      expect(v.title, 'Neon Rain City');
      expect(v.metadataFailed, isFalse);
    });
  });

  group('metadata card UI', () {
    testWidgets('failed card shows the Banglish note + Retry; '
        'tapping Retry fills the AI title', (t) async {
      final gen = _FakeMetadataGenerator()..next = _meta;
      final s = await serviceWith(metadataGenerator: gen.call);
      final v = sampleVideo('v1')..metadataFailed = true;
      s.library.add(v);
      await pumpScreen(t, s);

      expect(find.text('AI Metadata hoyni — abar try koro.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await t.tap(find.text('Retry'));
      await t.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await t.pump();
      await t.pump();

      expect(v.title, 'Neon Rain City');
      expect(find.text('Neon Rain City'), findsOneWidget);
      expect(find.text('AI Metadata hoyni — abar try koro.'), findsNothing);
    });

    testWidgets('ready card with AI metadata shows the AI title',
        (t) async {
      final s = await serviceWith();
      final v = sampleVideo('v1')
        ..title = 'Neon Rain City'
        ..tags = 'neon, rain, city'
        ..description = 'A neon-lit rainy city animation.';
      s.library.add(v);
      await pumpScreen(t, s);

      expect(find.text('Neon Rain City'), findsOneWidget);
      expect(find.text('AI Metadata hoyni — abar try koro.'), findsNothing);
    });
  });
}

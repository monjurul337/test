import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mj_studio/animation/animation_accounts.dart';
import 'package:mj_studio/animation/animation_models.dart';
import 'package:mj_studio/animation/animation_service.dart';
import 'package:mj_studio/animation/animation_spec.dart';
import 'package:mj_studio/app_theme.dart';
import 'package:mj_studio/screens/animation_screen.dart';

/// v1.24.25 — the Gallery card, redesigned from the user's live
/// screenshot (2026-11-29 ~10:52, "Neon Pine Charge Loop"): title →
/// description → tags on TOP; all specs grouped in ONE box on one
/// side (no more Wrap scattering across 4 rows); the fps note shown
/// in FULL (the old maxLines: 2 cut it off mid-word). And Play
/// opens the video IN the app — Android: the in-app Gecko browser;
/// desktop: the external browser. A missing file shows a note and
/// opens nothing.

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

/// The user's live card, verbatim from his screenshot.
const _liveTitle = 'Neon Pine Charge Loop';
const _liveDescription =
    'Bright neon holiday lights pulse over a dark layered winter scene';
const _liveTags =
    'christmas, neon, charging, dark, glow, festive, evergreen, electric';
const _liveFpsNote =
    'ffmpeg not found on this device, so the file stays 24fps. '
    'Install ffmpeg to enable the 60fps conversion.';

AnimationVideo liveVideo(
  String id, {
  String status = 'ready',
  String title = _liveTitle,
  String tags = _liveTags,
  String description = _liveDescription,
  String fpsNote = _liveFpsNote,
  String localPath = '',
  bool metadataFailed = false,
}) =>
    AnimationVideo(
      id: id,
      prompt: 'neon pine christmas charging animation',
      masterPrompt: 'Create a vertical video animation: neon pine.',
      styleId: 'neon-glow',
      durationSeconds: 8,
      seamlessLoop: true,
      accountSlot: 1,
      status: status,
      title: title,
      tags: tags,
      description: description,
      fpsNote: fpsNote,
      localPath: localPath,
      metadataFailed: metadataFailed,
      createdAt: DateTime(2026, 11, 29).millisecondsSinceEpoch,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docsDir;

  setUp(() {
    docsDir = Directory.systemTemp.createTempSync('anim_card_v25_test_');
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    try {
      docsDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  setUpAll(() {
    // Secure storage answers empty, path_provider answers a fresh
    // temp dir per test (same mocks as the other animation tests).
    final m =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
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

  Future<AnimationService> serviceWith(List<AnimationVideo> videos) async {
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

  group('redesigned video card', () {
    testWidgets('order is title, then description, then tags, '
        'then the spec box', (t) async {
      final s = await serviceWith([liveVideo('v1')]);
      await pumpScreen(t, s);
      final titleY = t.getTopLeft(find.text(_liveTitle)).dy;
      final descY = t.getTopLeft(find.text(_liveDescription)).dy;
      final tagsY = t.getTopLeft(find.text(_liveTags)).dy;
      final specsY = t
          .getTopLeft(find.byKey(const ValueKey('animCardSpecs-v1')))
          .dy;
      expect(titleY < descY, isTrue);
      expect(descY < tagsY, isTrue);
      expect(tagsY < specsY, isTrue);
    });

    testWidgets('all specs live inside the one spec box', (t) async {
      final s = await serviceWith([liveVideo('v1')]);
      await pumpScreen(t, s);
      final box = find.byKey(const ValueKey('animCardSpecs-v1'));
      expect(box, findsOneWidget);
      for (final spec in [
        'Duration: 8s',
        'Style: Neon Glow',
        'Size: 1620x2880',
        'FPS: 24fps — 60fps pending',
        'Status: ready',
      ]) {
        expect(find.descendant(of: box, matching: find.text(spec)),
            findsOneWidget);
      }
    });

    testWidgets('fps note is shown in full, never cut off mid-word',
        (t) async {
      final s = await serviceWith([liveVideo('v1')]);
      await pumpScreen(t, s);
      expect(find.text(_liveFpsNote), findsOneWidget);
      final text = t.widget<Text>(find.text(_liveFpsNote));
      expect(text.maxLines, isNull);
      expect(text.overflow, isNull);
    });

    testWidgets('failed video shows no FPS line in the spec box',
        (t) async {
      final s = await serviceWith([
        liveVideo('v1', status: 'failed', title: '', fpsNote: ''),
      ]);
      await pumpScreen(t, s);
      final box = find.byKey(const ValueKey('animCardSpecs-v1'));
      expect(
          find.descendant(
              of: box, matching: find.textContaining('24fps')),
          findsNothing);
      expect(find.descendant(of: box, matching: find.text('Status: failed')),
          findsOneWidget);
    });

    testWidgets('metadata block hidden when description and tags '
        'are empty', (t) async {
      final s = await serviceWith([
        liveVideo('v1', title: _liveTitle, tags: '', description: ''),
      ]);
      await pumpScreen(t, s);
      expect(find.text(_liveTitle), findsOneWidget);
      expect(find.text(_liveDescription), findsNothing);
      expect(find.text(_liveTags), findsNothing);
    });

    testWidgets('failed-metadata Retry still shows next to the '
        'shown metadata', (t) async {
      final s = await serviceWith([
        liveVideo('v1', metadataFailed: true),
      ]);
      await pumpScreen(t, s);
      expect(find.text(_liveDescription), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  });

  group('play opens the video in the app', () {
    testWidgets('missing file shows a note and opens nothing',
        (t) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var geckoCalls = 0;
      messenger.setMockMethodCallHandler(
          const MethodChannel('ais/gecko'), (c) async {
        geckoCalls++;
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(
          const MethodChannel('ais/gecko'), null));
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final s = await serviceWith([
        liveVideo('v1',
            localPath: '${docsDir.path}/nope.mp4'),
      ]);
      await pumpScreen(t, s);
      await t.tap(find.byTooltip('Play'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('pawa jayni'), findsOneWidget);
      expect(geckoCalls, 0);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('Android play opens the wrapper in the in-app '
        'Gecko browser', (t) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final videoFile = File('${docsDir.path}/neon_pine.mp4')
        ..writeAsBytesSync([0, 1, 2, 3]);
      String? openedUrl;
      messenger.setMockMethodCallHandler(
          const MethodChannel('ais/gecko'), (c) async {
        if (c.method == 'browserOpen') {
          openedUrl = (c.arguments as Map)['url'] as String?;
        }
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(
          const MethodChannel('ais/gecko'), null));
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final s = await serviceWith([
        liveVideo('v1', localPath: videoFile.path),
      ]);
      await pumpScreen(t, s);
      await t.tap(find.byTooltip('Play'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(openedUrl, isNotNull);
      expect(openedUrl, startsWith('file://'));
      expect(openedUrl, endsWith('neon_pine.mp4.preview.html'));
      expect(find.textContaining('pawa jayni'), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('desktop play opens the file in the external browser',
        (t) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final videoFile = File('${docsDir.path}/neon_pine.mp4')
        ..writeAsBytesSync([0, 1, 2, 3]);
      String? launchedMethod;
      String? launchedUrl;
      messenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/url_launcher'),
          (c) async {
        launchedMethod = c.method;
        launchedUrl =
            (c.arguments as Map)['url'] as String?;
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/url_launcher'), null));
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final s = await serviceWith([
        liveVideo('v1', localPath: videoFile.path),
      ]);
      await pumpScreen(t, s);
      await t.tap(find.byTooltip('Play'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(launchedMethod, 'launch');
      expect(launchedUrl, endsWith('neon_pine.mp4'));
      debugDefaultTargetPlatformOverride = null;
    });
  });
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mj_studio/animation/animation_accounts.dart';
import 'package:mj_studio/animation/animation_models.dart';
import 'package:mj_studio/animation/animation_service.dart';
import 'package:mj_studio/animation/animation_spec.dart';
import 'package:mj_studio/app_theme.dart';
import 'package:mj_studio/screens/animation_screen.dart';

/// v1.24.19 — the AI metadata shows ON the video card itself
/// (description + tags under the chips), not only in the "Edit
/// listing" dialog. The block appears only when the video actually
/// has metadata; an empty-metadata card looks exactly as before.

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

const _aiTitle = 'Neon Rain City';
const _aiTags = 'neon city, rain, night, cyberpunk, vertical video';
const _aiDescription =
    'A neon-lit rainy city animation under glowing signs. Rain '
    'streaks through electric light as the city hums below.';

AnimationVideo sampleVideo(
  String id, {
  String status = 'ready',
  String title = '',
  String tags = '',
  String description = '',
  bool metadataFailed = false,
}) =>
    AnimationVideo(
      id: id,
      prompt: 'neon city rain',
      masterPrompt: 'Create a vertical video animation: neon city rain.',
      styleId: 'neon-glow',
      durationSeconds: 8,
      seamlessLoop: true,
      accountSlot: 1,
      status: status,
      title: title,
      tags: tags,
      description: description,
      metadataFailed: metadataFailed,
      createdAt: DateTime(2026, 11, 29).millisecondsSinceEpoch,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docsDir;

  setUp(() {
    docsDir = Directory.systemTemp.createTempSync('anim_card_meta_test_');
  });

  tearDown(() {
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

  Future<AnimationService> serviceWith(
      List<AnimationVideo> videos) async {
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

  group('metadata on the video card', () {
    testWidgets('card shows AI title + description + tags',
        (t) async {
      final s = await serviceWith([
        sampleVideo('v1',
            title: _aiTitle, tags: _aiTags, description: _aiDescription),
      ]);
      await pumpScreen(t, s);
      expect(find.text(_aiTitle), findsOneWidget);
      expect(find.text(_aiDescription), findsOneWidget);
      expect(find.text(_aiTags), findsOneWidget);
    });

    testWidgets('block hidden when description and tags are empty',
        (t) async {
      final s = await serviceWith([
        sampleVideo('v1', title: _aiTitle),
      ]);
      await pumpScreen(t, s);
      // Title still shows; no description/tags block anywhere.
      expect(find.text(_aiTitle), findsOneWidget);
      expect(find.text(_aiDescription), findsNothing);
      expect(find.text(_aiTags), findsNothing);
    });

    // v1.24.25 — the description moved to the TOP of the card and
    // now gets 4 lines (was 2): the user's live card cut it off
    // mid-sentence at 2 lines.
    testWidgets('long description is ellipsized to 4 lines', (t) async {
      final longDesc =
          'Word. ' * 60; // far longer than any card can show
      final s = await serviceWith([
        sampleVideo('v1',
            title: _aiTitle, tags: _aiTags, description: longDesc.trim()),
      ]);
      await pumpScreen(t, s);
      final text = t.widget<Text>(find.text(longDesc.trim()));
      expect(text.maxLines, 4);
      expect(text.overflow, TextOverflow.ellipsis);
    });

    testWidgets('failed-metadata Retry stays next to shown metadata',
        (t) async {
      final s = await serviceWith([
        sampleVideo('v1',
            title: _aiTitle,
            tags: _aiTags,
            description: _aiDescription,
            metadataFailed: true),
      ]);
      await pumpScreen(t, s);
      expect(find.text(_aiDescription), findsOneWidget);
      expect(find.text(_aiTags), findsOneWidget);
      expect(find.text('AI Metadata hoyni — abar try koro.'),
          findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  });
}

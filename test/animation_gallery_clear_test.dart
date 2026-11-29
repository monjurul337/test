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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // v1.24.15 — each test gets its OWN fresh docs dir (created
  // synchronously, so no zone is involved). The old mock returned
  // the shared system temp dir, so animation_library.json survived
  // across runs and test files: whether the file already existed
  // changed init()'s load path, and the readAsString branch stalls
  // inside testWidgets' fake-async zone — the test then passed or
  // failed on ambient /tmp state. A fresh dir per test removes that
  // dependency; the assertions below are unchanged.
  late Directory docsDir;

  setUp(() {
    docsDir = Directory.systemTemp.createTempSync('anim_gallery_test_');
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
        // A real temp dir: AnimationService.init() reloads the
        // library from disk, and a null docs dir would wipe the
        // seeded videos (the load falls back to library = []).
        if (c.method == 'getApplicationDocumentsDirectory') {
          return docsDir.path;
        }
        return null;
      });
    }
  });

  AnimationVideo sampleVideo(String id,
      {bool published = false, String status = 'ready'}) =>
      AnimationVideo(
        id: id,
        prompt: 'neon city rain',
        masterPrompt: 'Create a vertical video animation: neon city rain.',
        styleId: 'neon-glow',
        durationSeconds: 8,
        seamlessLoop: true,
        accountSlot: 1,
        status: status,
        published: published,
        // A published video HAS a panel record — Clear all must never
        // touch it (unlike the per-video Delete, which removes the
        // queue entry + R2 files).
        firebaseKey: published ? 'panel-key-$id' : '',
        dbName: published ? 'Account 1' : '',
        createdAt: DateTime(2026, 11, 28).millisecondsSinceEpoch,
      );

  Future<AnimationService> serviceWith(
      {List<AnimationVideo> videos = const []}) async {
    final storage = MemoryAnimationAccountStorage();
    await storage.write('anim_acct_1_session', '{"cookies":[]}');
    await storage.write('anim_acct_1_plan', AnimationPlan.free.name);
    final s = AnimationService(
      accountStore: AnimationAccountStore(storage: storage),
      settingsEmailProvider: () async => 'test@example.com',
    );
    s.ready = true;
    s.library.addAll(videos);
    return s;
  }

  Future<void> pumpScreen(WidgetTester t, AnimationService s) async {
    // Tall viewport: the Gallery card sits below the Create card in
    // a ListView, and off-screen children are never built — without
    // this the gallery widgets are not found at all. Wide (800
    // logical) so the test font never overflows the model dropdown.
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
  }

  testWidgets('v1.24.14: Clear all asks once, then empties the gallery',
      (t) async {
    final s = await serviceWith(videos: [
      sampleVideo('v1'),
      sampleVideo('v2', published: true),
    ]);
    s.promptsText = 'keep this prompt';
    await pumpScreen(t, s);
    expect(find.byKey(const ValueKey('animClearAllGallery')),
        findsOneWidget);
    expect(find.text('Upload all to Panel (1)'), findsOneWidget);

    // Cancel first: nothing is removed.
    await t.tap(find.byKey(const ValueKey('animClearAllGallery')));
    await t.pump();
    expect(find.text('Clear all videos?'), findsOneWidget);
    expect(find.textContaining('NOT deleted'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pump();
    expect(s.library.length, 2);

    // Confirm: the whole local gallery goes.
    await t.tap(find.byKey(const ValueKey('animClearAllGallery')));
    await t.pump();
    await t.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Clear all')));
    await t.pump();
    // The clear's _saveLibrary does REAL file I/O, which never
    // resolves inside testWidgets' fake-async zone (notifyListeners
    // sits after that await) — let it finish in the real zone.
    await t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await t.pump();
    await t.pump();
    expect(s.library, isEmpty);
    expect(find.textContaining('No videos yet'), findsOneWidget);
    // Prompts, settings and the log are untouched.
    expect(s.promptsText, 'keep this prompt');
    expect(find.text('Neon Glow'), findsOneWidget);
  });

  testWidgets('v1.24.14: Clear all is hidden when the gallery is empty',
      (t) async {
    final s = await serviceWith();
    await pumpScreen(t, s);
    expect(find.byKey(const ValueKey('animClearAllGallery')), findsNothing);
    expect(find.textContaining('No videos yet'), findsOneWidget);
  });

  // Service-level only: no widget is pumped, so this is a plain
  // test — testWidgets would run it in the fake-async zone, where
  // the real file I/O in _saveLibrary never resolves.
  test('v1.24.14: clearGalleryLocal drops local rows, never the panel',
      () async {
    final s = await serviceWith(videos: [
      sampleVideo('v1', published: true),
    ]);
    // The service method itself never calls the publisher: the
    // published video's firebaseKey is still recorded on the object
    // (the record stays in the panel), only the local row goes.
    final v = s.library.single;
    await s.clearGalleryLocal();
    expect(s.library, isEmpty);
    expect(v.firebaseKey, 'panel-key-v1');
    expect(v.published, isTrue);
  });
}

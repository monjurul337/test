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

/// v1.24.31 — the Generation log card is HIDDEN on the Animation
/// screen (user order: "Generation log hide rako"). The log itself
/// stays internal (service still collects lines, capped at the
/// newest 100, including the version-stamped task_mode failure
/// from v1.24.29), and a failed video's reason now shows ON its
/// own card — the log was the only place it appeared.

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

AnimationVideo _failedVideo(String error) => AnimationVideo(
      id: 'v-failed-1',
      prompt: 'neon pine christmas charging animation',
      masterPrompt: 'Create a vertical video animation: neon pine.',
      styleId: 'neon-glow',
      durationSeconds: 10,
      seamlessLoop: true,
      accountSlot: 1,
      status: 'failed',
      error: error,
      createdAt: DateTime(2026, 11, 30).millisecondsSinceEpoch,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docsDir;

  setUp(() {
    docsDir = Directory.systemTemp.createTempSync('anim_log_hide_test_');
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
      {List<AnimationVideo> videos = const []}) async {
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

  group('Generation log hidden (v1.24.31)', () {
    testWidgets('log card never renders, even with logs seeded',
        (t) async {
      final s = await serviceWith();
      s.log('seeded log line one');
      s.log('seeded log line two');
      s.log('FAILED: Task mode confirm hoyni (MJ STUDIO v1.24.31+93)');
      await pumpScreen(t, s);
      expect(find.text('Generation log'), findsNothing);
      expect(find.textContaining('seeded log line'), findsNothing);
      expect(find.textContaining('Task mode confirm hoyni'),
          findsNothing);
    });

    test('internal logging still records entries and caps at 100',
        () async {
      final s = await serviceWith();
      for (var i = 0; i < 105; i++) {
        s.log('line $i');
      }
      expect(s.logs.length, 100);
      expect(s.logs.last, contains('line 104'));
      expect(s.logs.first, contains('line 5'));
      s.clearLogs();
      expect(s.logs, isEmpty);
    });

    testWidgets('failed card shows its own failure reason', (t) async {
      final s = await serviceWith(
          videos: [_failedVideo('Task mode confirm hoyni')]);
      await pumpScreen(t, s);
      expect(find.text('Task mode confirm hoyni'), findsOneWidget);
      expect(find.text('Failed — see Generation log'), findsNothing);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
    });
  });
}

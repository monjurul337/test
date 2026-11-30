import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mj_studio/animation/animation_accounts.dart';
import 'package:mj_studio/animation/animation_service.dart';
import 'package:mj_studio/animation/animation_spec.dart';
import 'package:mj_studio/app_theme.dart';
import 'package:mj_studio/screens/animation_screen.dart';

/// v1.24.30 — the Task mode ON button on the Animation screen
/// (Zedge v168 reference: same row under the Seamless loop switch).
/// Unlike Zedge, Task mode is MANDATORY in MJ — there is no Chat
/// fallback (Chat mode is what put the watermark on his videos) —
/// so the switch is locked ON: tapping it off only shows the note
/// and stays ON. Disabled while a generation is running.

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

const _lockedNote = 'Task mode off kora jabe na — Chat mode-e video '
    'banale watermark ashe, tai Task mode sob somoy ON thakbe';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docsDir;

  setUp(() {
    docsDir = Directory.systemTemp.createTempSync('anim_task_sw_test_');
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

  Future<AnimationService> serviceWith({bool running = false}) async {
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
    s.running = running;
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

  Switch taskSwitch(WidgetTester t) => t.widget<Switch>(
      find.byKey(const ValueKey('animTaskSwitch')));

  group('Task mode switch (v1.24.30)', () {
    testWidgets('switch is present and ON by default', (t) async {
      final s = await serviceWith();
      await pumpScreen(t, s);
      expect(find.byKey(const ValueKey('animTaskSwitch')), findsOneWidget);
      expect(find.text('Task mode'), findsOneWidget);
      expect(find.text('Background-e banbe, sesh hole janabe'),
          findsOneWidget);
      expect(taskSwitch(t).value, isTrue);
      expect(taskSwitch(t).onChanged, isNotNull);
    });

    testWidgets('tapping it off keeps it ON and shows the note',
        (t) async {
      final s = await serviceWith();
      await pumpScreen(t, s);
      await t.tap(find.byKey(const ValueKey('animTaskSwitch')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(taskSwitch(t).value, isTrue);
      expect(find.text(_lockedNote), findsOneWidget);
    });

    testWidgets('switch is disabled while a generation is running',
        (t) async {
      final s = await serviceWith(running: true);
      await pumpScreen(t, s);
      expect(find.byKey(const ValueKey('animTaskSwitch')), findsOneWidget);
      expect(taskSwitch(t).value, isTrue);
      expect(taskSwitch(t).onChanged, isNull);
    });
  });
}

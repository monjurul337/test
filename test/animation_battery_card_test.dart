import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mj_studio/animation/animation_accounts.dart';
import 'package:mj_studio/animation/animation_driver.dart';
import 'package:mj_studio/animation/animation_service.dart';
import 'package:mj_studio/animation/animation_spec.dart';
import 'package:mj_studio/app_theme.dart';
import 'package:mj_studio/platform_ui.dart';
import 'package:mj_studio/screens/animation_screen.dart';

/// v1.24.20 — the battery-exemption card (Zedge v77 pattern): HiOS
/// throttles background work even with the foreground service unless
/// the app is battery-Unrestricted, so the Animation screen shows a
/// card with an "Allow koro" button when restricted — and generation
/// start logs the battery state, so a screen-off stall can be pinned
/// on the phone vs the page.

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

/// A driver whose generation always fails at the session check, so
/// run() ends quickly — the battery log line is written before any
/// driver call, so the failure does not matter here.
class _FailingDriver extends AnimationDriver {
  @override
  Future<Uint8List> generate({
    required String masterPrompt,
    required String sessionJson,
    required int slotIndex,
    String modelId = 'neon',
    void Function(String line)? onLog,
  }) async {
    throw AnimationDriverException(
        'session-expired', 'The Gemini session expired.',
        expired: true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docsDir;

  /// What the mocked 'ais/keepawake' channel answers for batteryOk,
  /// flipped per test. Recorded 'askBattery' calls prove the Allow
  /// button really asked the system.
  var batteryOk = false;
  final keepAwakeCalls = <String>[];

  setUp(() {
    docsDir = Directory.systemTemp.createTempSync('anim_battery_test_');
    batteryOk = false;
    keepAwakeCalls.clear();
    // Force the Android UI on the desktop host (platform_ui hook).
    debugForceAndroid = true;
  });

  tearDown(() {
    debugForceAndroid = null;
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
      'ais/keepawake',
    ]) {
      m.setMockMethodCallHandler(MethodChannel(ch), (c) async {
        if (c.method == 'readAll') return <String, String>{};
        if (c.method == 'getApplicationDocumentsDirectory') {
          return docsDir.path;
        }
        if (c.method == 'batteryOk') return batteryOk;
        if (c.method == 'askBattery') {
          keepAwakeCalls.add('askBattery');
          return null;
        }
        return null;
      });
    }
  });

  Future<AnimationService> serviceWith({AnimationDriver? driver}) async {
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
    // zone — drain it in the real zone (same trap as v1.24.15).
    await t.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await t.pump();
    await t.pump();
  }

  group('battery-exemption card', () {
    testWidgets('card shows when restricted', (t) async {
      batteryOk = false;
      final s = await serviceWith();
      await pumpScreen(t, s);
      expect(find.text('Screen off-e generation'), findsOneWidget);
      expect(find.text('Allow koro'), findsOneWidget);
      expect(find.textContaining('battery save'), findsOneWidget);
    });

    testWidgets('card hides when unrestricted', (t) async {
      batteryOk = true;
      final s = await serviceWith();
      await pumpScreen(t, s);
      expect(find.text('Screen off-e generation'), findsNothing);
      expect(find.text('Allow koro'), findsNothing);
    });

    testWidgets('Allow asks the system and the card goes away once '
        'unrestricted', (t) async {
      batteryOk = false;
      final s = await serviceWith();
      await pumpScreen(t, s);
      expect(find.text('Allow koro'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('animBatteryAllow')));
      expect(keepAwakeCalls, contains('askBattery'));
      // The user allowed it in the system dialog: the re-check
      // (2s later) now sees Unrestricted and the card goes away.
      batteryOk = true;
      await t.pump(const Duration(seconds: 3));
      await t.pump();
      await t.pump();
      expect(find.text('Screen off-e generation'), findsNothing);
      expect(find.text('Allow koro'), findsNothing);
    });

    testWidgets('dismiss hides the card for this visit', (t) async {
      batteryOk = false;
      final s = await serviceWith();
      await pumpScreen(t, s);
      expect(find.text('Screen off-e generation'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('animBatteryDismiss')));
      await t.pump();
      expect(find.text('Screen off-e generation'), findsNothing);
    });
  });

  group('generation-start battery log', () {
    test('restricted run logs the Optimized warning', () async {
      batteryOk = false;
      final s = await serviceWith(driver: _FailingDriver());
      await s.run(['neon city rain']);
      expect(
          s.logs.any((l) =>
              l.contains('Battery: Optimized') &&
              l.contains('thamte pare')),
          isTrue);
    });

    test('unrestricted run logs Unrestricted', () async {
      batteryOk = true;
      final s = await serviceWith(driver: _FailingDriver());
      await s.run(['neon city rain']);
      expect(s.logs.any((l) => l.contains('Battery: Unrestricted')),
          isTrue);
    });
  });
}

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mj_studio/animation/animation_accounts.dart';
import 'package:mj_studio/animation/animation_driver.dart';
import 'package:mj_studio/animation/animation_service.dart';
import 'package:mj_studio/animation/animation_spec.dart';
import 'package:mj_studio/app_version.dart';

/// v1.24.29 — Task-mode failure names the installed build.
///
/// Live symptom 2026-11-29 ~20:06: the user generated after
/// installing, but the job RAN in text/Chat mode instead of failing
/// with task_mode. Root cause (code-verified, see
/// ANIMATION_V12429.md): the installed APK was STALE — it predates
/// v1.24.27's strict confirmation. The old trusting code typed the
/// prompt in Chat mode after a silently-failed Task-pill click; the
/// strict code fails the job instead. A stale install is only
/// diagnosable if the failure log names the build, so the task_mode
/// FAILED line carries "(MJ STUDIO v<version>)" — and the version
/// const must match pubspec.yaml, enforced by the first test here.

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

/// Driver that fails every generation exactly like the bridge does
/// when Task mode cannot be confirmed: the prompt is never typed,
/// the job fails with step task_mode.
class _TaskModeFailingDriver extends AnimationDriver {
  @override
  Future<Uint8List> generate({
    required String masterPrompt,
    required String sessionJson,
    required int slotIndex,
    String modelId = 'neon',
    void Function(String line)? onLog,
  }) async {
    throw AnimationDriverException('task-task_mode',
        'Video Task stopped at step "task_mode": Task mode pelam na.');
  }

  @override
  Future<List<Uint8List?>> generateBatch({
    required String masterPrompt,
    required String sessionJson,
    required int slotIndex,
    String modelId = 'neon',
    required int count,
    void Function(String line)? onLog,
  }) async {
    throw AnimationDriverException('task-task_mode',
        'Video Task stopped at step "task_mode": Task mode pelam na.');
  }
}

/// Driver that fails with a NON-task_mode reason, so the tests can
/// prove the version stamp is task_mode-only.
class _OtherFailingDriver extends AnimationDriver {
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

  setUp(() {
    docsDir = Directory.systemTemp.createTempSync('anim_taskmode_test_');
  });

  tearDown(() {
    try {
      docsDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  setUpAll(() {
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

  test('kAppVersion matches pubspec.yaml version', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final m = RegExp(r'^version:\s*(.+)$', multiLine: true).firstMatch(pubspec);
    expect(m, isNotNull);
    expect(kAppVersion, m!.group(1)!.trim());
  });

  test('single run: task_mode failure logs the installed version',
      () async {
    final s = await serviceWith(driver: _TaskModeFailingDriver());
    await s.run(['neon city rain']);
    expect(s.library.single.status, 'failed');
    expect(
        s.logs.any((l) =>
            l.contains('task_mode') &&
            l.contains('(MJ STUDIO v$kAppVersion)')),
        isTrue);
  });

  test('bulk one-message: task_mode failure logs the installed version',
      () async {
    final s = await serviceWith(driver: _TaskModeFailingDriver());
    await s.runBulkOneMessage(['neon city rain', 'golden desert dusk']);
    expect(s.library.length, 2);
    expect(s.library.every((v) => v.status == 'failed'), isTrue);
    expect(
        s.logs.any((l) =>
            l.contains('task_mode') &&
            l.contains('(MJ STUDIO v$kAppVersion)')),
        isTrue);
  });

  test('other driver failures do NOT carry the version stamp', () async {
    final s = await serviceWith(driver: _OtherFailingDriver());
    await s.run(['neon city rain']);
    expect(s.library.single.status, 'failed');
    expect(s.logs.any((l) => l.contains('(MJ STUDIO v')), isFalse);
  });
}

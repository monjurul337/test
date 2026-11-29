import 'package:flutter_test/flutter_test.dart';
import 'package:mj_studio/animation/animation_accounts.dart';
import 'package:mj_studio/animation/animation_spec.dart';

/// v1.24.15 — the ONE shared Gemini session (the key Settings
/// writes, `gemini_web_session`) is Animation's source of truth.
/// These tests prove the bug the user reported live on 2026-11-28:
/// a sign-in from Settings never reached Animation, because
/// Animation read ONLY its own `anim_acct_1_session` key.
///
/// In-memory stand-in for the shared session. The store's shared
/// loader/saver/clearer point here in tests so no platform channel
/// is touched.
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

AnimationAccountStore _storeWith({
  MemoryAnimationAccountStorage? storage,
  _SharedSession? shared,
}) {
  final s = shared ?? _SharedSession();
  return AnimationAccountStore(
    storage: storage ?? MemoryAnimationAccountStorage(),
    sharedSessionLoader: s.load,
    sharedSessionSaver: s.save,
    sharedSessionClearer: s.clear,
  );
}

void main() {
  test('a session saved via the shared key (Settings path) signs '
      'Animation in', () async {
    final shared = _SharedSession()
      ..value = '{"cookies":[{"name":"__Secure-1PSID"}]}';
    final store = _storeWith(shared: shared);
    expect(await store.loadSession(),
        '{"cookies":[{"name":"__Secure-1PSID"}]}');
    final account = await store.loadAccount();
    expect(account.hasSession, isTrue);
  });

  test('the shared key wins when both keys hold a session', () async {
    final shared = _SharedSession()..value = '{"cookies":["shared"]}';
    final storage = MemoryAnimationAccountStorage();
    await storage.write('anim_acct_1_session', '{"cookies":["legacy"]}');
    final store = _storeWith(storage: storage, shared: shared);
    expect(await store.loadSession(), '{"cookies":["shared"]}');
  });

  test('the legacy slot-1 key still works when the shared key is '
      'empty', () async {
    final storage = MemoryAnimationAccountStorage();
    await storage.write('anim_acct_1_session', '{"cookies":["legacy"]}');
    final store = _storeWith(storage: storage);
    expect(await store.loadSession(), '{"cookies":["legacy"]}');
    expect((await store.loadAccount()).hasSession, isTrue);
  });

  test('saveSession writes ONLY to the shared key', () async {
    final shared = _SharedSession();
    final storage = MemoryAnimationAccountStorage();
    // A stale legacy value from v1.24.11 is still there.
    await storage.write('anim_acct_1_session', '{"cookies":["legacy"]}');
    final store = _storeWith(storage: storage, shared: shared);
    await store.saveSession('{"cookies":["fresh"]}');
    // The shared key holds the fresh session...
    expect(shared.value, '{"cookies":["fresh"]}');
    // ...and the legacy key is gone, so the shared key is
    // unambiguously the one in force. No second copy exists.
    expect(await storage.read('anim_acct_1_session'), isNull);
    expect(await store.loadSession(), '{"cookies":["fresh"]}');
  });

  test('clearing the account removes the shared session too', () async {
    final shared = _SharedSession()..value = '{"cookies":["shared"]}';
    final storage = MemoryAnimationAccountStorage();
    await storage.write('anim_acct_1_session', '{"cookies":["legacy"]}');
    final store = _storeWith(storage: storage, shared: shared);
    await store.setPlan(AnimationPlan.pro);
    await store.clearAccount();
    expect(shared.value, isEmpty);
    expect(await storage.read('anim_acct_1_session'), isNull);
    expect(await store.loadSession(), isEmpty);
    final account = await store.loadAccount();
    expect(account.hasSession, isFalse);
    expect(account.plan, AnimationPlan.unknown);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:mj_studio/animation/animation_accounts.dart';
import 'package:mj_studio/animation/animation_models.dart';
import 'package:mj_studio/animation/animation_spec.dart';

/// In-memory stand-in for the SHARED Gemini session (the key
/// Settings writes). The store's shared loader/saver/clearer point
/// here in tests so no platform channel is touched.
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
  test('the account starts empty: no session, no plan', () async {
    final store = _storeWith();
    final account = await store.loadAccount();
    expect(account.index, 1);
    expect(account.label, 'Account 1');
    expect(account.hasSession, isFalse);
    expect(account.plan, AnimationPlan.unknown);
    expect(await store.loadSession(), isEmpty);
  });

  test('there is ONE account: no slots, no switching', () async {
    final storage = MemoryAnimationAccountStorage();
    // A session saved under an old slot-2 key is never read again —
    // the store has no slot concept left to look it up with.
    await storage.write('anim_acct_2_session', '{"cookies":[]}');
    final store = _storeWith(storage: storage);
    expect(await store.loadSession(), isEmpty);
    expect((await store.loadAccount()).hasSession, isFalse);
  });

  test('a slot-1 session saved by v1.24.11 is still THE session',
      () async {
    final storage = MemoryAnimationAccountStorage();
    // Written directly under the old slot-1 key, as v1.24.11 did.
    // The shared key is empty here, so the legacy fallback answers.
    await storage.write('anim_acct_1_session', '{"cookies":[]}');
    await storage.write('anim_acct_1_plan', 'pro');
    final store = _storeWith(storage: storage);
    expect(await store.loadSession(), '{"cookies":[]}');
    final account = await store.loadAccount();
    expect(account.hasSession, isTrue);
    expect(account.plan, AnimationPlan.pro);
  });

  test('plan tag is user-picked only', () async {
    final store = _storeWith();
    await store.setPlan(AnimationPlan.pro);
    expect((await store.loadAccount()).plan, AnimationPlan.pro);
    // Clearing the tag goes back to "Not set".
    await store.setPlan(AnimationPlan.unknown);
    expect((await store.loadAccount()).plan, AnimationPlan.unknown);
  });

  test('clearing the account removes session and plan', () async {
    final shared = _SharedSession();
    final store = _storeWith(shared: shared);
    // v1.24.15: saveSession writes the SHARED key only.
    await store.saveSession('{"cookies":[]}');
    expect(shared.value, '{"cookies":[]}');
    await store.setPlan(AnimationPlan.pro);
    await store.clearAccount();
    expect(shared.value, isEmpty);
    expect(await store.loadSession(), isEmpty);
    final account = await store.loadAccount();
    expect(account.hasSession, isFalse);
    expect(account.plan, AnimationPlan.unknown);
  });

  test('account JSON round-trips without inventing a plan', () {
    final slot = AnimationAccountSlot.fromJson({
      'index': 1,
      'plan': 'unknown',
      'hasSession': false,
    });
    expect(slot.index, 1);
    expect(slot.plan, AnimationPlan.unknown);
    final back = AnimationAccountSlot.fromJson(slot.toJson());
    expect(back.plan, AnimationPlan.unknown);
    expect(back.hasSession, isFalse);
  });
}

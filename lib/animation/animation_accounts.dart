import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../secure_store.dart';
import 'animation_models.dart';
import 'animation_spec.dart';

/// Storage behind the single account. The production backend is the
/// OS secure storage (Keychain / Keystore / Windows Credential
/// Manager), the same place GeminiWebStore keeps the single Gemini
/// session - the account stores a session JSON, never a password. Tests
/// inject [MemoryAnimationAccountStorage].
abstract class AnimationAccountStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureAnimationAccountStorage implements AnimationAccountStorage {
  const SecureAnimationAccountStorage([this.storage = const FlutterSecureStorage()]);
  final FlutterSecureStorage storage;

  @override
  Future<String?> read(String key) => storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => storage.delete(key: key);
}

class MemoryAnimationAccountStorage implements AnimationAccountStorage {
  final Map<String, String> _map = {};
  @override
  Future<String?> read(String key) async => _map[key];
  @override
  Future<void> write(String key, String value) async {
    _map[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _map.remove(key);
  }
}

/// THE single Gemini account for Animation Studio (v1.24.12).
///
/// The 5 slots are gone: the user said the Gmail already in Settings
/// is enough. The account's identity is that Gmail
/// (`CloudSync.email`); this store keeps ONLY the Gemini web session
/// JSON (the same Playwright storageState shape GeminiWebStore
/// keeps) plus the plan tag the user picked himself. Generation
/// always uses this one session and nothing else.
///
/// v1.24.15 — ONE shared session, one source of truth: the session
/// lives under the key Settings writes (`gemini_web_session`, read
/// through `GeminiWebStore.load()`). Before this, Animation read
/// ONLY its own `anim_acct_1_session` key while Settings saved to
/// `gemini_web_session` — so a user who signed in from Settings
/// still showed "Not signed in" on the Animation screen, and since
/// v1.24.13 removed the account card there was NO button left that
/// could ever write the old key. The old key survives ONLY as a
/// legacy fallback (a slot-1 session saved by v1.24.11 keeps working
/// with no migration); the shared key wins whenever both exist.
/// Sessions are never written to two keys: [saveSession] writes
/// the shared key only. Sessions saved under the old slots 2-5 keys
/// are left orphaned in storage and never read again.
class AnimationAccountStore {
  AnimationAccountStore({
    AnimationAccountStorage? storage,
    Future<String> Function()? sharedSessionLoader,
    Future<void> Function(String)? sharedSessionSaver,
    Future<void> Function()? sharedSessionClearer,
  })  : _storage = storage ?? const SecureAnimationAccountStorage(),
        _sharedSessionLoader =
            sharedSessionLoader ?? GeminiWebStore.load,
        _sharedSessionSaver = sharedSessionSaver ?? GeminiWebStore.save,
        _sharedSessionClearer =
            sharedSessionClearer ?? GeminiWebStore.clear;

  final AnimationAccountStorage _storage;

  /// The shared Gemini session — the one Settings writes and
  /// "Renew sign in" refreshes. Injected in tests so the store can
  /// be exercised without the secure-storage platform channel.
  final Future<String> Function() _sharedSessionLoader;
  final Future<void> Function(String) _sharedSessionSaver;
  final Future<void> Function() _sharedSessionClearer;

  /// The old slot-1 keys, kept ONLY as a legacy fallback so an
  /// already-saved session survives, plus the plan tag (which is
  /// Animation's own pick and still lives here).
  static const _sessionKey = 'anim_acct_1_session';
  static const _planKey = 'anim_acct_1_plan';

  /// The session, resolved in order: (1) the shared key Settings
  /// writes; (2) the legacy slot-1 key, for a session saved by
  /// v1.24.11. '' when neither holds a session.
  Future<String> loadSession() async {
    final shared = await _sharedSessionLoader();
    if (shared.trim().isNotEmpty) return shared;
    return (await _storage.read(_sessionKey)) ?? '';
  }

  Future<AnimationAccountSlot> loadAccount() async {
    final session = await loadSession();
    final plan = AnimationPlanLabel.fromId(
        await _storage.read(_planKey) ?? '');
    return AnimationAccountSlot(
      index: 1,
      plan: plan,
      hasSession: session.trim().isNotEmpty,
    );
  }

  /// Saves a freshly signed-in session JSON to the SHARED key only
  /// (the key Settings writes). Never writes a second key. A stale
  /// legacy slot-1 value is removed afterwards, so the shared key
  /// is unambiguously the one in force.
  Future<void> saveSession(String sessionJson) async {
    await _sharedSessionSaver(sessionJson.trim());
    try {
      await _storage.delete(_sessionKey);
    } catch (_) {}
  }

  /// The plan tag is the user's own pick. Passing
  /// [AnimationPlan.unknown] clears it back to "Not set".
  Future<void> setPlan(AnimationPlan plan) async {
    await _storage.write(_planKey, plan.name);
  }

  /// Clears the account completely: the shared session (this also
  /// signs out the Settings session — there is only one session
  /// now), a legacy slot-1 session if one survives, and the plan
  /// tag.
  Future<void> clearAccount() async {
    await _sharedSessionClearer();
    try {
      await _storage.delete(_sessionKey);
    } catch (_) {}
    await _storage.delete(_planKey);
  }
}

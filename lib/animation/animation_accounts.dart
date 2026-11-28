import 'package:flutter_secure_storage/flutter_secure_storage.dart';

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
/// Backward compatibility: the session and plan live under the OLD
/// slot-1 keys (`anim_acct_1_session` / `anim_acct_1_plan`), so a
/// slot-1 session saved by v1.24.11 keeps working with no migration.
/// Sessions saved under the old slots 2-5 keys are left orphaned in
/// storage and never read again.
class AnimationAccountStore {
  AnimationAccountStore({AnimationAccountStorage? storage})
      : _storage = storage ?? const SecureAnimationAccountStorage();

  final AnimationAccountStorage _storage;

  /// The old slot-1 keys, kept so an already-saved session survives.
  static const _sessionKey = 'anim_acct_1_session';
  static const _planKey = 'anim_acct_1_plan';

  Future<AnimationAccountSlot> loadAccount() async {
    final session = await _storage.read(_sessionKey);
    final plan = AnimationPlanLabel.fromId(
        await _storage.read(_planKey) ?? '');
    return AnimationAccountSlot(
      index: 1,
      plan: plan,
      hasSession: session != null && session.trim().isNotEmpty,
    );
  }

  /// The stored session JSON, or '' when there is none.
  Future<String> loadSession() async =>
      (await _storage.read(_sessionKey)) ?? '';

  /// Saves a freshly signed-in session JSON.
  Future<void> saveSession(String sessionJson) async {
    await _storage.write(_sessionKey, sessionJson.trim());
  }

  /// The plan tag is the user's own pick. Passing
  /// [AnimationPlan.unknown] clears it back to "Not set".
  Future<void> setPlan(AnimationPlan plan) async {
    await _storage.write(_planKey, plan.name);
  }

  /// Clears the account completely: session and plan tag.
  Future<void> clearAccount() async {
    await _storage.delete(_sessionKey);
    await _storage.delete(_planKey);
  }
}

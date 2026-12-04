import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';
import '../models/models.dart';
import '../utils/config.dart';

/// Holds the session: API client, logged-in user, and a cached DriveData
/// snapshot (refreshed by screens). Persists token + worker URL on device.
class SessionProvider extends ChangeNotifier {
  final ApiClient api = ApiClient();
  SessionUser? _user;
  DriveData? _drive;
  bool _ready = false;

  /// Admin session parked while impersonating a member. Kept in memory
  /// only — never written to storage, so an app restart always lands
  /// back on the admin account, never on the impersonated member.
  SessionUser? _adminUser;
  String? _adminToken;

  SessionUser? get user => _user;
  DriveData? get drive => _drive;
  bool get isLoggedIn => _user != null;
  bool get ready => _ready;
  bool get isAdmin => _user?.isAdmin ?? false;

  /// True while the admin is using the app as a member (no member
  /// password was used). The parked admin account's username, for the
  /// "Back to Admin" banner.
  bool get isImpersonating => _adminUser != null;
  String? get impersonatedBy => _adminUser?.username;

  SessionProvider() {
    api.onUnauthorized = () {
      if (isImpersonating) {
        // Impersonated (short-lived) token died — fall back to the
        // parked admin session instead of signing the admin out.
        // The in-flight call still reports its 401 once to the caller.
        unawaited(stopImpersonating());
      } else {
        // Session died server-side — drop it locally.
        logout(silent: true);
      }
    };
  }

  /// Restore a saved session (token + worker URL) and validate it with /api/me.
  Future<bool> restore() async {
    final prefs = await SharedPreferences.getInstance();
    var url = prefs.getString('worker_url');
    // Self-heal: if the saved URL is truncated/invalid, fall back to default.
    // (An old build saved a truncated URL the user typed by mistake.)
    if (url == null ||
        url.isEmpty ||
        !url.contains('jonchristiangarcia.workers.dev')) {
      url = AppConfig.workerBaseUrl;
      await prefs.setString('worker_url', url);
    }
    api.baseUrl = url;
    final token = prefs.getString('session_token');
    if (token == null || token.isEmpty) {
      _ready = true;
      notifyListeners();
      return false;
    }
    api.token = token;
    try {
      final me = await api.me();
      _user = me;
      _ready = true;
      notifyListeners();
      return true;
    } catch (_) {
      await logout(silent: true);
      _ready = true;
      notifyListeners();
      return false;
    }
  }

  Future<SessionUser> login({
    required String role,
    String? username,
    required String password,
    String? workerUrl,
    bool persist = true,
  }) async {
    if (workerUrl != null && workerUrl.trim().isNotEmpty) {
      api.baseUrl = workerUrl.trim();
    }
    final u = await api.login(role: role, username: username, password: password);
    _user = u;
    _adminUser = null;
    _adminToken = null;
    _drive = null;
    final prefs = await SharedPreferences.getInstance();
    if (persist) {
      await prefs.setString('session_token', u.token);
    } else {
      await prefs.remove('session_token');
    }
    await prefs.setString('worker_url', api.baseUrl);
    await prefs.setString('username', u.username);
    await prefs.setString('role', u.role);
    notifyListeners();
    return u;
  }

  /// Admin only: start using the app as [username] WITHOUT their
  /// password. The worker mints a short-lived member token (1h per the
  /// worker patch); the member's password is unchanged and their own
  /// sessions stay valid. The admin token is parked in memory and the
  /// saved session on disk is NOT overwritten, so a restart returns
  /// to the admin account. Callers should refreshDrive() afterwards.
  Future<SessionUser> impersonate(String username) async {
    if (!isAdmin) {
      throw ApiException(403, 'Only admin can use an account as a member.');
    }
    if (isImpersonating) {
      throw ApiException(400,
          'Already using as "${_user?.username}". Go back to Admin first.');
    }
    final member = await api.impersonate(username: username);
    _adminUser = _user;
    _adminToken = api.token;
    api.token = member.token;
    _user = member;
    _drive = null; // stale admin drive data must never leak into member view
    notifyListeners();
    return member;
  }

  /// Return to the parked admin session — no admin password re-entry.
  /// If the admin token has also died server-side, this falls through
  /// to a full sign-out via the refresh failing with 401.
  Future<void> stopImpersonating() async {
    if (!isImpersonating) return;
    final adminUser = _adminUser!;
    final adminToken = _adminToken!;
    _adminUser = null;
    _adminToken = null;
    api.token = adminToken;
    _user = adminUser;
    _drive = null;
    notifyListeners();
    try {
      await refreshDrive();
    } catch (_) {
      // Admin token dead too — onUnauthorized already signed us out.
    }
  }

  Future<void> logout({bool silent = false}) async {
    _user = null;
    _drive = null;
    _adminUser = null;
    _adminToken = null;
    api.token = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('session_token');
    if (!silent) notifyListeners(); else notifyListeners();
  }

  Future<void> setWorkerUrl(String url) async {
    api.baseUrl = url.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('worker_url', api.baseUrl);
    notifyListeners();
  }

  /// Refresh the shared drive snapshot (folders/files/stats/announcements).
  Future<void> refreshDrive() async {
    _drive = await api.getData();
    notifyListeners();
  }

  void setDrive(DriveData d) {
    _drive = d;
    notifyListeners();
  }
}

/// Night (dark gray) vs day (off-white glassy) theme mode. Persisted.
class ThemeProvider extends ChangeNotifier {
  bool _night = true;
  bool get night => _night;

  ThemeProvider() {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _night = prefs.getBool('theme_night') ?? true;
    notifyListeners();
  }

  Future<void> setNight(bool v) async {
    _night = v;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('theme_night', v);
    notifyListeners();
  }

  Future<void> toggle() => setNight(!_night);
}

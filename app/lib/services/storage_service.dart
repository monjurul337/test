import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

class StorageService {
  static const _kOwner = 'github_owner';
  static const _kRepo = 'github_repo';
  static const _kBranch = 'github_branch';
  static const _kToken = 'github_token';
  static const _kDarkMode = 'dark_mode';

  Future<AppSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return AppSettings(
      githubOwner: prefs.getString(_kOwner) ?? '',
      githubRepo: prefs.getString(_kRepo) ?? '',
      githubBranch: prefs.getString(_kBranch) ?? 'main',
      githubToken: prefs.getString(_kToken) ?? '',
      darkMode: prefs.getBool(_kDarkMode) ?? true,
    );
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kOwner, settings.githubOwner.trim());
    await prefs.setString(_kRepo, settings.githubRepo.trim());
    await prefs.setString(_kBranch, settings.githubBranch.trim());
    await prefs.setString(_kToken, settings.githubToken.trim());
    await prefs.setBool(_kDarkMode, settings.darkMode);
  }
}

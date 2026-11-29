import 'package:flutter/material.dart';
import 'models/models.dart';
import 'screens/home_shell.dart';
import 'services/storage_service.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GmailAutomationApp());
}

class GmailAutomationApp extends StatefulWidget {
  const GmailAutomationApp({super.key});

  @override
  State<GmailAutomationApp> createState() => _GmailAutomationAppState();
}

class _GmailAutomationAppState extends State<GmailAutomationApp> {
  final StorageService _storage = StorageService();
  AppSettings _settings = AppSettings();
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final loaded = await _storage.loadSettings();
    if (!mounted) return;
    setState(() {
      _settings = loaded;
      _loaded = true;
    });
  }

  Future<void> _updateSettings(AppSettings updated) async {
    await _storage.saveSettings(updated);
    if (!mounted) return;
    setState(() => _settings = updated);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gmail Automation Panel',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.day(),
      darkTheme: AppTheme.night(),
      themeMode: _settings.darkMode ? ThemeMode.dark : ThemeMode.light,
      home: _loaded
          ? HomeShell(
              settings: _settings,
              onSettingsChanged: _updateSettings,
            )
          : const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            ),
    );
  }
}

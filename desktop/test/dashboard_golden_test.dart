import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stock_content_studio_desktop/main.dart';

Future<void> _loadFonts() async {
  final outfit = FontLoader('Outfit')
    ..addFont(rootBundle.load('assets/fonts/Outfit-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Outfit-ExtraBold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Outfit-Black.ttf'));
  final inter = FontLoader('Inter')
    ..addFont(rootBundle.load('assets/fonts/Inter-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Inter-SemiBold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Inter-Bold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Inter-ExtraBold.ttf'));
  // Test-only fonts (kept in test/fonts, not shipped in the app bundle):
  // MaterialIcons (icons render as tofu in widget tests otherwise) and a
  // monospace face for the hero countdown pill (system 'monospace' on Windows).
  Future<ByteData> fileBytes(String p) async {
    final b = await File(p).readAsBytes();
    return ByteData.view(b.buffer);
  }

  final icons = FontLoader('MaterialIcons')..addFont(fileBytes('test/fonts/MaterialIcons-Regular.otf'));
  final mono = FontLoader('monospace')..addFont(fileBytes('test/fonts/RobotoMono-Bold.ttf'));
  await Future.wait([outfit.load(), inter.load(), icons.load(), mono.load()]);
}

void main() {
  testWidgets('dashboard dark golden (empty Firebase state)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(1400, 880);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Inter', scaffoldBackgroundColor: const Color(0xFF080808)),
        home: const HubDesktopShell(dark: true, onToggleTheme: _noop),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(find.byType(HubDesktopShell), matchesGoldenFile('goldens/dashboard_dark.png'));
  });

  testWidgets('dashboard light golden (empty Firebase state)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(1400, 880);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Inter', scaffoldBackgroundColor: const Color(0xFFFFFDF6)),
        home: const HubDesktopShell(dark: false, onToggleTheme: _noop),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(find.byType(HubDesktopShell), matchesGoldenFile('goldens/dashboard_light.png'));
  });
}

void _noop() {}

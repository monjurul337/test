// v1.24.32 — NEW FINAL logo (neon glassy MJ): icon assets exist at
// all required densities/sizes, the squircle + neon gradient are
// present, the adaptive background is #090C1E, and the login tile
// uses the new icon. Logo1 (white background) must be gone from the
// applied assets.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mj_studio/app_theme.dart';
import 'package:mj_studio/cloud_sync.dart';

Future<ui.Image> _decode(String path) async {
  final bytes = await File(path).readAsBytes();
  final codec = await ui.instantiateImageCodec(bytes);
  return (await codec.getNextFrame()).image;
}

Future<List<List<int>>> _pixels(String path) async {
  final img = await _decode(path);
  final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  final raw = data!.buffer.asUint8List();
  final out = <List<int>>[];
  for (var i = 0; i < raw.length; i += 4) {
    out.add([raw[i], raw[i + 1], raw[i + 2], raw[i + 3]]);
  }
  return out;
}

void main() {
  const root = 'assets/icon';
  // Real Inter (the test font Ahem renders wider and overflows the
  // login screen's toggle row — a harness artifact, not a layout bug).
  setUpAll(() async {
    final loader = FontLoader('Inter');
    for (final f in [
      'assets/fonts/Inter-Regular.ttf',
      'assets/fonts/Inter-Medium.ttf',
      'assets/fonts/Inter-SemiBold.ttf',
      'assets/fonts/Inter-Bold.ttf',
    ]) {
      loader.addFont(Future.value(
          ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await loader.load();
  });
  const mipmap = {
    'mdpi': 48,
    'hdpi': 72,
    'xhdpi': 96,
    'xxhdpi': 144,
    'xxxhdpi': 192,
  };

  test('app_icon.png is the 1024 neon glassy squircle, transparent corners',
      () async {
    final img = await _decode('$root/app_icon.png');
    expect(img.width, 1024);
    expect(img.height, 1024);
    final px = await _pixels('$root/app_icon.png');
    int at(int x, int y) => y * 1024 + x;
    // Corners outside the squircle are transparent (the icon IS a
    // squircle — no opaque dark canvas).
    expect(px[at(0, 0)][3], 0);
    expect(px[at(1023, 1023)][3], 0);
    // Squircle body is opaque.
    expect(px[at(512, 512)][3], 255);
    // Neon gradient present: cyan and magenta families.
    var cyan = 0, magenta = 0;
    for (final p in px) {
      final dCyan = math.sqrt(
          math.pow(p[0] - 0, 2) + math.pow(p[1] - 245, 2) + math.pow(p[2] - 255, 2));
      final dMag = math.sqrt(math.pow(p[0] - 255, 2) +
          math.pow(p[1] - 46, 2) +
          math.pow(p[2] - 245, 2));
      if (dCyan < 40) cyan++;
      if (dMag < 80) magenta++;
    }
    expect(cyan, greaterThan(2000));
    expect(magenta, greaterThan(2000));
    // No white TILE anywhere (Logo1's white background is gone). A few
    // hundred near-white pixels are the design's own specular
    // highlights: the two star glints + the letter rim stroke.
    final white = px.where((p) => p[0] > 250 && p[1] > 250 && p[2] > 250).length;
    expect(white, lessThan(5000));
  });

  test('mipmap launchers + adaptive foregrounds exist at every density',
      () async {
    for (final e in mipmap.entries) {
      for (final name in ['ic_launcher.png', 'ic_launcher_foreground.png']) {
        final img = await _decode('$root/android/mipmap-${e.key}/$name');
        expect(img.width, e.value,
            reason: 'mipmap-${e.key}/$name width');
        expect(img.height, e.value,
            reason: 'mipmap-${e.key}/$name height');
      }
    }
  });

  test('adaptive background is the measured dark navy #090C1E', () {
    final xml = File('$root/android/values/ai_studio_colors.xml').readAsStringSync();
    expect(xml, contains('#090C1E'));
    expect(xml, isNot(contains('#FFFFFF')));
  });

  test('Windows .ico exists', () {
    final ico = File('$root/app_icon.ico');
    expect(ico.existsSync(), isTrue);
    expect(ico.lengthSync(), greaterThan(10000));
  });

  testWidgets('login tile uses the new icon', (t) async {
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.dark,
      home: const LoginScreen(),
    ));
    await t.pump(const Duration(milliseconds: 100));
    final image = find.byWidgetPredicate((w) =>
        w is Image &&
        w.image is AssetImage &&
        (w.image as AssetImage).assetName == 'assets/icon/app_icon.png');
    expect(image, findsOneWidget);
    expect(find.text('MJ STUDIO'), findsNothing,
        reason: 'login shows only the mark, no app name');
  });
}

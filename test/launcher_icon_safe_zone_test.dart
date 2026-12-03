// v1.24.34 — LAUNCHER FIT: his HiOS launcher crops the adaptive
// foreground to a tight ~58-60% window and sliced the M's left stem
// and the J. The applier now renders launcher tiles (legacy +
// adaptive foreground, all densities) with the squircle at 58% of
// the tile, letters at ~29%..71% — inside even that window.
// These tests pin the safe zone by measurement, at the largest and
// the smallest density, plus the 58% crop simulation.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

Future<List<List<int>>> _pixels(String path) async {
  final bytes = await File(path).readAsBytes();
  final codec = await ui.instantiateImageCodec(bytes);
  final img = (await codec.getNextFrame()).image;
  final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  final raw = data!.buffer.asUint8List();
  final out = <List<int>>[];
  for (var i = 0; i < raw.length; i += 4) {
    out.add([raw[i], raw[i + 1], raw[i + 2], raw[i + 3]]);
  }
  return out;
}

/// Bounding box (minX, maxX) of pixels matching [pred], as fractions
/// of [size]. Returns null when no pixel matches.
({double min, double max})? _bboxX(
    List<List<int>> px, int size, bool Function(List<int> p) pred) {
  var minX = size;
  var maxX = -1;
  for (var i = 0; i < px.length; i++) {
    if (pred(px[i])) {
      final x = i % size;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
    }
  }
  if (maxX < 0) return null;
  return (min: minX / size, max: maxX / size);
}

bool _isNeon(List<int> p) {
  final dCyan = math.sqrt(math.pow(p[0] - 0, 2) +
      math.pow(p[1] - 245, 2) +
      math.pow(p[2] - 255, 2));
  final dMag = math.sqrt(math.pow(p[0] - 255, 2) +
      math.pow(p[1] - 46, 2) +
      math.pow(p[2] - 245, 2));
  return dCyan < 40 || dMag < 80;
}

void main() {
  const root = 'assets/icon/android';

  test('foreground letters sit inside the central 55% safe zone',
      () async {
    for (final e in {'xxxhdpi': 192, 'mdpi': 48}.entries) {
      final px = await _pixels(
          '$root/mipmap-${e.key}/ic_launcher_foreground.png');
      final letters = _bboxX(px, e.value, _isNeon);
      expect(letters, isNotNull,
          reason: 'mipmap-${e.key} foreground has no neon letters');
      // Central 55% is 22.5%..77.5%; the fit puts letters at
      // ~29%..71% (measured 29.7%..69.8% at xxxhdpi).
      expect(letters!.min, greaterThanOrEqualTo(0.225),
          reason: 'mipmap-${e.key} letters start too far left');
      expect(letters.max, lessThanOrEqualTo(0.775),
          reason: 'mipmap-${e.key} letters end too far right');
    }
  });

  test('legacy launcher letters sit inside the central 55% safe zone',
      () async {
    for (final e in {'xxxhdpi': 192, 'mdpi': 48}.entries) {
      final px =
          await _pixels('$root/mipmap-${e.key}/ic_launcher.png');
      final letters = _bboxX(px, e.value, _isNeon);
      expect(letters, isNotNull,
          reason: 'mipmap-${e.key} legacy icon has no neon letters');
      expect(letters!.min, greaterThanOrEqualTo(0.225),
          reason: 'mipmap-${e.key} legacy letters start too far left');
      expect(letters.max, lessThanOrEqualTo(0.775),
          reason: 'mipmap-${e.key} legacy letters end too far right');
    }
  });

  test('launcher squircle spans ~58% of the tile, centred', () async {
    for (final name in ['ic_launcher.png', 'ic_launcher_foreground.png']) {
      final px = await _pixels('$root/mipmap-xxxhdpi/$name');
      final body = _bboxX(px, 192, (p) => p[3] >= 200);
      expect(body, isNotNull, reason: 'xxxhdpi $name has no opaque body');
      // 58% of the tile is 21%..79%; allow 2% for rounding/AA.
      expect(body!.min, greaterThanOrEqualTo(0.19),
          reason: 'xxxhdpi $name squircle starts too far left');
      expect(body.max, lessThanOrEqualTo(0.81),
          reason: 'xxxhdpi $name squircle ends too far right');
      expect(body.max - body.min, lessThanOrEqualTo(0.62),
          reason: 'xxxhdpi $name squircle is wider than the 58% fit');
    }
  });

  test('58% crop simulation: full MJ + rim visible, nothing sliced',
      () async {
    // Composite the xxxhdpi foreground over #090C1E (the adaptive
    // background), then crop the central 58% window — exactly what
    // his tight launcher shows.
    final px = await _pixels('$root/mipmap-xxxhdpi/ic_launcher_foreground.png');
    const size = 192;
    const bg = [9, 12, 30];
    // Composite each pixel over the background.
    final comp = px.map((p) {
      final a = p[3] / 255.0;
      return [
        (p[0] * a + bg[0] * (1 - a)).round(),
        (p[1] * a + bg[1] * (1 - a)).round(),
        (p[2] * a + bg[2] * (1 - a)).round(),
        255,
      ];
    }).toList();
    final lo = (size * (1 - 0.58) / 2).round(); // 40
    final hi = (size * (1 + 0.58) / 2).round(); // 152
    final w = hi - lo;
    // Neon glow inside the window, rim band excluded (the rim sits
    // on the window edge by design). Letters + bloom must end
    // strictly inside, with margin.
    var glowMin = w;
    var glowMax = -1;
    for (var y = 0; y < size; y++) {
      for (var x = lo + 4; x < hi - 4; x++) {
        if (_isNeon(comp[y * size + x])) {
          final cx = x - lo;
          if (cx < glowMin) glowMin = cx;
          if (cx > glowMax) glowMax = cx;
        }
      }
    }
    expect(glowMax, greaterThanOrEqualTo(0),
        reason: 'no letter glow visible in the 58% window');
    expect(glowMin, greaterThanOrEqualTo(2),
        reason: 'letter glow touches the left window edge');
    expect(glowMax, lessThanOrEqualTo(w - 3),
        reason: 'letter glow touches the right window edge');
    // Squircle alpha must reach both window edges (rim visible).
    var aMin = w;
    var aMax = -1;
    for (var y = 0; y < size; y++) {
      for (var x = lo; x < hi; x++) {
        if (px[y * size + x][3] >= 200) {
          final cx = x - lo;
          if (cx < aMin) aMin = cx;
          if (cx > aMax) aMax = cx;
        }
      }
    }
    expect(aMin, lessThanOrEqualTo(2),
        reason: 'squircle rim does not reach the left window edge');
    expect(aMax, greaterThanOrEqualTo(w - 3),
        reason: 'squircle rim does not reach the right window edge');
  });

  test('app_icon.png stays full-bleed (in-app + login tile)', () async {
    final px = await _pixels('assets/icon/app_icon.png');
    final body = _bboxX(px, 1024, (p) => p[3] >= 200);
    expect(body, isNotNull);
    // Full-bleed squircle is 6.25%..93.75%; the v1.24.34 fit must
    // NOT have shrunk the in-app icon.
    expect(body!.min, lessThanOrEqualTo(0.07));
    expect(body.max, greaterThanOrEqualTo(0.93));
  });
}

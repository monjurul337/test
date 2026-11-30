import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mj_studio/animation/animation_playback.dart';

/// v1.24.25 — Play opens the video IN the app: on Android the in-app
/// Gecko browser (its software decoders play what the phone's
/// hardware decoder rejects); elsewhere the user's own browser.
/// A missing file opens nothing and returns false.
void main() {
  group('videoPlayTargetFor', () {
    test('Android plays in the in-app Gecko browser', () {
      expect(videoPlayTargetFor(TargetPlatform.android),
          VideoPlaybackTarget.gecko);
    });

    test('desktop and iOS play in the external browser', () {
      for (final p in [
        TargetPlatform.windows,
        TargetPlatform.macOS,
        TargetPlatform.linux,
        TargetPlatform.iOS,
      ]) {
        expect(videoPlayTargetFor(p), VideoPlaybackTarget.external);
      }
    });
  });

  group('preview wrapper', () {
    test('wrapper is a clean cover-fit autoplay video page', () {
      final html = buildVideoPreviewWrapperHtml(
          videoFileName: 'neon_pine.mp4');
      expect(html, contains('<video src="neon_pine.mp4"'));
      expect(html, contains('autoplay'));
      expect(html, contains('muted'));
      expect(html, contains('loop'));
      expect(html, contains('playsinline'));
      expect(html, contains('object-fit:cover'));
      expect(html, isNot(contains('controls')));
    });

    test('file name is HTML-escaped in the wrapper', () {
      final html = buildVideoPreviewWrapperHtml(
          videoFileName: 'a"b&c.mp4');
      expect(html, contains('a&quot;b&amp;c.mp4'));
    });

    test('wrapper is written beside the MP4 and returns its URL', () {
      final dir =
          Directory.systemTemp.createTempSync('anim_play_wrap_test_');
      addTearDown(() {
        try {
          dir.deleteSync(recursive: true);
        } catch (_) {}
      });
      final video = File('${dir.path}/neon_pine.mp4')
        ..writeAsBytesSync([0, 1, 2, 3]);
      final url = writeVideoPreviewWrapper(video.path);
      expect(url, isNotNull);
      expect(url, startsWith('file://'));
      expect(url, endsWith('neon_pine.mp4.preview.html'));
      expect(File.fromUri(Uri.parse(url!)).existsSync(), isTrue);
    });
  });

  group('openVideoFile', () {
    late Directory dir;
    late File video;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('anim_play_open_test_');
      video = File('${dir.path}/neon_pine.mp4')
        ..writeAsBytesSync([0, 1, 2, 3]);
    });

    tearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    });

    test('missing file opens nothing and returns false', () async {
      var geckoCalls = 0;
      var externalCalls = 0;
      final ok = await openVideoFile(
        '${dir.path}/nope.mp4',
        platformOverride: TargetPlatform.android,
        openGecko: (_) async => geckoCalls++,
        openExternal: (_) async {
          externalCalls++;
          return true;
        },
      );
      expect(ok, isFalse);
      expect(geckoCalls, 0);
      expect(externalCalls, 0);
    });

    test('Android opens the wrapper URL in the Gecko browser', () async {
      String? opened;
      final ok = await openVideoFile(
        video.path,
        platformOverride: TargetPlatform.android,
        openGecko: (url) async => opened = url,
        openExternal: (_) async => throw StateError('must not run'),
      );
      expect(ok, isTrue);
      expect(opened, isNotNull);
      expect(opened, startsWith('file://'));
      expect(opened, endsWith('neon_pine.mp4.preview.html'));
    });

    test('Android falls back to the raw file URL when the wrapper '
        'cannot be written', () async {
      String? opened;
      final ok = await openVideoFile(
        video.path,
        platformOverride: TargetPlatform.android,
        openGecko: (url) async => opened = url,
        writeWrapper: (_) => null,
      );
      expect(ok, isTrue);
      expect(opened, video.uri.toString());
    });

    test('desktop opens the file in the external browser', () async {
      Uri? opened;
      final ok = await openVideoFile(
        video.path,
        platformOverride: TargetPlatform.windows,
        openGecko: (_) async => throw StateError('must not run'),
        openExternal: (uri) async {
          opened = uri;
          return true;
        },
      );
      expect(ok, isTrue);
      expect(opened, video.uri);
    });

    test('a throwing opener returns false instead of crashing', () async {
      final ok = await openVideoFile(
        video.path,
        platformOverride: TargetPlatform.android,
        openGecko: (_) async => throw Exception('no browser'),
      );
      expect(ok, isFalse);
    });

    test('external open returning false returns false', () async {
      final ok = await openVideoFile(
        video.path,
        platformOverride: TargetPlatform.windows,
        openExternal: (_) async => false,
      );
      expect(ok, isFalse);
    });
  });
}

/// v1.24.25 — in-app playback for finished animation videos.
///
/// Live 2026-11-29: tapping Play on his phone played NOTHING.
/// `_playVideo` did `launchUrl(Uri.file(...))` — it opens the local
/// MP4 in an EXTERNAL browser, and on Android no player handles a
/// local file that way (blank tab / nothing at all).
///
/// The fix follows the proven Zedge pattern (video_playback.dart
/// v153/v156): on Android the MP4 opens in the app's OWN built-in
/// browser (GeckoView, `ais/gecko` `browserOpen`), because Gecko
/// bundles its own software decoders and plays what the phone's
/// hardware decoder rejects — live on his TECNO CAMON 30S, Gemini's
/// H.264 High @ 5.2 1620x2880 file fails ExoPlayer with a
/// MediaCodecVideoRenderer error while Chrome plays it. There is
/// deliberately NO video_player primary here: video_player is not
/// in pubspec, and it would use exactly the ExoPlayer path that
/// rejects these files on his phone — a hop that always fails
/// before the Gecko route that works. On desktop the user's own
/// browser plays MP4s fine, so the old launchUrl path stays there.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

enum VideoPlaybackTarget { gecko, external }

/// Pure dispatch, so the platform rule is unit-testable.
VideoPlaybackTarget videoPlayTargetFor(TargetPlatform platform) =>
    platform == TargetPlatform.android
        ? VideoPlaybackTarget.gecko
        : VideoPlaybackTarget.external;

/// v159 second pass (ported from Zedge
/// `video_preview_wrapper.dart`) — minimal HTML wrapper for the
/// browser playback: a plain `<video>` styled cover-fit (autoplay
/// + muted + loop + playsinline, NO controls), so the 1620x2880
/// video fills the browser area edge-to-edge with no black bars,
/// instead of Gecko's built-in media viewer chrome.
String buildVideoPreviewWrapperHtml({required String videoFileName}) {
  final src = _escapeHtml(videoFileName);
  return '''<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
html,body{margin:0;padding:0;width:100%;height:100%;background:#000;overflow:hidden}
video{width:100%;height:100%;object-fit:cover;display:block;background:#000}
</style>
</head>
<body>
<video src="$src" autoplay muted loop playsinline></video>
</body>
</html>
''';
}

String _escapeHtml(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

/// Writes the wrapper beside the MP4 at [videoPath] (same
/// directory, `<name>.preview.html`) and returns its file:// URL,
/// or null when it cannot be written. A file:// document in the
/// SAME directory CAN load its sibling MP4 (relative `src`, just
/// the file name) — a data: document could not. The caller loads
/// the raw MP4 URL when this returns null, never a broken preview.
/// The sidecar is tiny and left beside the video (the browser
/// Activity gives no close callback to delete it against).
String? writeVideoPreviewWrapper(String videoPath) {
  try {
    final file = File(videoPath);
    final base = file.path.split(Platform.pathSeparator).last;
    if (base.isEmpty) return null;
    final wrapper = File(
        '${file.parent.path}${Platform.pathSeparator}$base.preview.html');
    wrapper.writeAsStringSync(buildVideoPreviewWrapperHtml(
        videoFileName: Uri.encodeComponent(base)));
    return wrapper.uri.toString();
  } catch (_) {
    return null;
  }
}

/// Opens [path] in the app on Android (in-app Gecko browser) or in
/// the user's browser elsewhere. Returns false instead of throwing
/// when nothing could open it (missing file included), so the
/// caller can say so instead of crashing. The open functions are
/// injectable so tests can prove the dispatch without a device.
Future<bool> openVideoFile(
  String path, {
  TargetPlatform? platformOverride,
  Future<void> Function(String url)? openGecko,
  Future<bool> Function(Uri uri)? openExternal,
  String? Function(String path)? writeWrapper,
}) async {
  final file = File(path);
  if (!file.existsSync()) return false;
  final target = videoPlayTargetFor(platformOverride ?? defaultTargetPlatform);
  try {
    if (target == VideoPlaybackTarget.gecko) {
      final write = writeWrapper ?? writeVideoPreviewWrapper;
      final wrapperUrl = write(path);
      final url = wrapperUrl ?? file.uri.toString();
      final open = openGecko ?? _openInGeckoBrowser;
      await open(url);
      return true;
    }
    final open = openExternal ?? _openExternal;
    return await open(file.uri);
  } catch (_) {
    return false;
  }
}

Future<void> _openInGeckoBrowser(String url) async {
  const ch = MethodChannel('ais/gecko');
  await ch.invokeMethod('browserOpen', {'url': url});
}

Future<bool> _openExternal(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

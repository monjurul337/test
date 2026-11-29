// v1.24.11 — local preview frame for a video card: one real frame
// captured from the LOCAL mp4 file, shown in the card's 9:16 pane
// before any panel upload gives it a thumbUrl. Requested once per
// video, one at a time (the screen serialises requests); any failure
// returns null and the card keeps its play mark.
//
// Paths (same order as Zedge's cover capture, adapted to MJ):
// 1. Android: the native MediaMetadataRetriever bridge on the media
//    channel (MainActivity) — it decodes Gemini's H.264 files on
//    this phone where a plain frame grab fails.
// 2. Desktop: the ffmpeg frame grab MJ already ships
//    ([AnimationPostprocess.captureCoverWithFfmpeg]) — works when
//    ffmpeg exists on the device, null otherwise (normal on
//    Windows without ffmpeg; the Cloudinary cover still arrives
//    after post-processing).
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

import 'animation_postprocess.dart';

/// Captures one preview frame for the local MP4 at [path], downscaled
/// to a pane-sized JPEG (168x299, quality 80). Returns null when no
/// frame could be captured on this device.
Future<Uint8List?> captureLocalPreviewFrame(String path,
    {int second = 2}) async {
  Uint8List? bytes;
  if (!kIsWeb && Platform.isAndroid) {
    bytes = await _captureViaRetriever(path, second);
  }
  bytes ??= await _captureViaFfmpeg(path, second);
  if (bytes == null || bytes.isEmpty) return null;
  return _previewBytes(bytes);
}

Future<Uint8List?> _captureViaRetriever(String path, int second) async {
  try {
    final raw = await const MethodChannel('com.mjstudio.mj_studio/media')
        .invokeMethod<Uint8List>('captureCoverFrame', {
      'path': path,
      'timeMs': second * 1000,
    });
    if (raw != null && raw.isNotEmpty) return raw;
  } catch (_) {}
  return null;
}

Future<Uint8List?> _captureViaFfmpeg(String path, int second) async {
  try {
    final file = File(path);
    if (!await file.exists()) return null;
    final grabbed = await AnimationPostprocess()
        .captureCoverWithFfmpeg(file, second: second);
    if (grabbed == null) return null;
    return grabbed.readAsBytes();
  } catch (_) {
    return null;
  }
}

/// Pane-sized (2x of the 84px preview) JPEG of a full-res frame.
Uint8List _previewBytes(Uint8List bytes) {
  try {
    final decoded = img.decodeJpg(bytes);
    if (decoded == null) return bytes;
    final small = img.copyResize(decoded, width: 168, height: 299);
    return Uint8List.fromList(img.encodeJpg(small, quality: 80));
  } catch (_) {
    return bytes;
  }
}

// ---------------------------------------------------------------------------
// v1.24.11 — upload cover system, ported from Zedge v168 (studio_engine
// uploadVideoToPanel + video_cover.dart), adapted to MJ's two capture
// paths (native retriever on Android, ffmpeg elsewhere). The panel
// record NEVER goes out without a thumbnail (user order 2026-11-22,
// "ki hoy hok thumbnail jeno jay").
//
// Order at upload (see [resolveUploadCover]):
//   1. the user's PICKED frame (no luminance gate — they saw it);
//   2. a FRESH capture: the brightest gate-passing frame sampled
//      in the 3-4s window (a stored black thumb is never silently
//      reused when a good frame is now available);
//   3. the STORED thumbUrl, only as a last resort;
//   4. FAIL CLOSED — no cover bytes at all means the upload stops
//      and says why; a coverless record is never pushed.
// ---------------------------------------------------------------------------

/// v162 — a captured BLACK frame is as useless as no frame (Dark
/// Moody opens with a fade from black; the old code accepted the
/// first non-empty frame without ever looking at the pixels). A
/// frame below this Rec. 601 mean luma (0-255) is rejected.
const double kCoverMinLuminance = 10.0;

/// v168 — the cover window: the automatic cover is the BEST frame
/// sampled between 3s and 4s of the clip (user order 2026-11-23:
/// "2-4 second er modde jeta valo hou"). 3s is well past the usual
/// fade-in from black; 4s keeps the cover representative of the
/// opening. The manual picker offers the same points.
const List<int> kCoverWindowTimesMs = [3000, 3250, 3500, 3750, 4000];

/// The timestamps (ms) sampled for the cover of a clip of
/// [durationSeconds] (0 = unknown, the fixed window). Each point is
/// coerced inside the clip (duration - 40ms); a clip shorter than
/// the window collapses the clamped points (deduped, order kept). A
/// clip under 3s has no 3-4s window at all, so five points are
/// spread across its middle instead.
List<int> coverWindowTimesMs(int durationSeconds) {
  if (durationSeconds <= 0) return List<int>.of(kCoverWindowTimesMs);
  final totalMs = durationSeconds * 1000;
  final maxMs = totalMs - 40 > 0 ? totalMs - 40 : totalMs;
  if (maxMs < kCoverWindowTimesMs.first) {
    return [
      for (final f in const [0.3, 0.4, 0.5, 0.6, 0.7])
        (totalMs * f).round().clamp(0, maxMs),
    ];
  }
  final out = <int>[];
  for (final t in kCoverWindowTimesMs) {
    final c = t > maxMs ? maxMs : t;
    if (!out.contains(c)) out.add(c);
  }
  return out;
}

/// Candidate timestamps (ms) for the manual cover picker: the same
/// 3-4s window the automatic cover samples.
List<int> coverCandidateTimesMs(int durationSeconds) =>
    coverWindowTimesMs(durationSeconds);

/// Rec. 601 mean luma (0-255) of a JPEG frame, measured on a 32x32
/// downscale. Null when the bytes are not a decodable image.
double? coverFrameLuminance(Uint8List jpegBytes) {
  try {
    final decoded = img.decodeJpg(jpegBytes);
    if (decoded == null) return null;
    final small = img.copyResize(decoded, width: 32, height: 32);
    var sum = 0.0;
    var n = 0;
    for (var y = 0; y < small.height; y++) {
      for (var x = 0; x < small.width; x++) {
        final p = small.getPixel(x, y);
        sum += 0.2126 * p.r + 0.7152 * p.g + 0.0722 * p.b;
        n++;
      }
    }
    if (n == 0) return null;
    return sum / n;
  } catch (_) {
    return null;
  }
}

/// One full-res cover frame at [timeMs]: native retriever first
/// (Android), then the ffmpeg frame grab. Null on any failure.
Future<Uint8List?> captureCoverAt(String path, {required int timeMs}) async {
  Uint8List? bytes;
  if (!kIsWeb && Platform.isAndroid) {
    bytes = await _captureViaRetrieverMs(path, timeMs);
  }
  bytes ??= await _captureViaFfmpegMs(path, timeMs);
  return bytes;
}

Future<Uint8List?> _captureViaRetrieverMs(String path, int timeMs) async {
  try {
    final raw = await const MethodChannel('com.mjstudio.mj_studio/media')
        .invokeMethod<Uint8List>('captureCoverFrame', {
      'path': path,
      'timeMs': timeMs,
    });
    if (raw != null && raw.isNotEmpty) return raw;
  } catch (_) {}
  return null;
}

Future<Uint8List?> _captureViaFfmpegMs(String path, int timeMs) async {
  try {
    final file = File(path);
    if (!await file.exists()) return null;
    final outPath = path.replaceFirst(
        RegExp(r'\.[^.\\/]+$'), '_cover_$timeMs.jpg');
    final out = File(outPath);
    final r = await Process.run('ffmpeg', [
      '-y',
      '-ss',
      (timeMs / 1000).toStringAsFixed(2),
      '-i',
      path,
      '-frames:v',
      '1',
      '-q:v',
      '3',
      out.path,
    ]).timeout(const Duration(seconds: 60));
    if (r.exitCode == 0 && await out.exists()) return out.readAsBytes();
  } catch (_) {}
  return null;
}

/// Samples the 3-4s window and returns the brightest frame at/above
/// the luminance gate. When NO sampled frame passes the gate, the
/// BRIGHTEST sampled frame is returned instead — darkness alone
/// never blocks the upload; only "no frame bytes at all" does (see
/// [resolveUploadCover]). Unmeasurable bytes (not a decodable
/// image) are accepted rather than blocking on a meter failure.
Future<({Uint8List? bytes, String? error})> captureBestCover(
    String path, int durationSeconds) async {
  final times = coverWindowTimesMs(durationSeconds);
  Uint8List? brightestBytes;
  var brightestLuma = -1.0;
  Uint8List? best;
  var bestLuma = -1.0;
  final failures = <String>[];
  for (final t in times) {
    Uint8List? frame;
    try {
      frame = await captureCoverAt(path, timeMs: t);
    } catch (e) {
      failures.add('$t ms capture threw: $e');
      continue;
    }
    if (frame == null || frame.isEmpty) continue;
    final luma = coverFrameLuminance(frame);
    if (luma == null) return (bytes: frame, error: null);
    if (luma > brightestLuma) {
      brightestLuma = luma;
      brightestBytes = frame;
    }
    if (luma >= kCoverMinLuminance && luma > bestLuma) {
      bestLuma = luma;
      best = frame;
    }
  }
  final bytes = best ?? brightestBytes;
  if (bytes == null || bytes.isEmpty) {
    final stamps = times.map((t) => '${t}ms').join(' + ');
    final reason = failures.isEmpty
        ? 'retriever + ffmpeg capture returned no frame ($stamps each)'
        : '${failures.join('; ')}; no frame from any path';
    return (bytes: null, error: 'cover capture failed: $reason');
  }
  return (bytes: bytes, error: null);
}

/// The user's picked cover frame: capture at exactly [timeMs].
/// NO luminance gate here — the user SAW this frame in the picker
/// and chose it, so a dark pick is their choice. Returns null when
/// the picked timestamp yields no frame anywhere; the caller then
/// falls through to the normal capture run.
Future<Uint8List?> capturePickedCover(String path, int timeMs) async =>
    captureCoverAt(path, timeMs: timeMs);

/// One candidate cover frame for the manual picker: the timestamp
/// it was captured at, the full-res JPEG bytes, and its measured
/// luma (null when unmeasurable).
class CoverCandidate {
  const CoverCandidate({
    required this.timeMs,
    required this.bytes,
    required this.luma,
  });

  final int timeMs;
  final Uint8List bytes;
  final double? luma;
}

/// Candidate frames for the manual picker, one per point of the
/// 3-4s window. Returns an empty list when the file is gone or
/// nothing could be captured anywhere.
Future<List<CoverCandidate>> captureCoverCandidates(
    String path, int durationSeconds) async {
  final file = File(path);
  if (!await file.exists()) return const [];
  final out = <CoverCandidate>[];
  for (final t in coverCandidateTimesMs(durationSeconds)) {
    final frame = await captureCoverAt(path, timeMs: t);
    if (frame == null || frame.isEmpty) continue;
    out.add(CoverCandidate(
        timeMs: t, bytes: frame, luma: coverFrameLuminance(frame)));
  }
  return out;
}

/// Resolves the cover URL for one panel upload, in the order the
/// user ordered: picked frame first (no gate), then a FRESH
/// gate-passing capture (beats the stored thumbUrl), then the
/// stored thumbUrl as a last resort, then fail-closed
/// ([thumbUrl] null + [error] naming the reason — the caller must
/// throw before pushing the Firebase record).
///
/// [captureAt] / [captureBest] are injectable so the order can be
/// unit-tested with fake captures; they default to the real
/// capture paths.
Future<({String? thumbUrl, String? error})> resolveUploadCover({
  required String videoPath,
  required int durationSeconds,
  required int pickedCoverTimeMs,
  required String storedThumbUrl,
  required Future<String> Function(Uint8List bytes) uploadCover,
  Future<Uint8List?> Function(String path, int timeMs)? captureAt,
  Future<({Uint8List? bytes, String? error})> Function(
          String path, int durationSeconds)?
      captureBest,
}) async {
  String? pickedError;
  if (pickedCoverTimeMs >= 0) {
    final picked = await (captureAt ?? capturePickedCover)(
        videoPath, pickedCoverTimeMs);
    if (picked != null && picked.isNotEmpty) {
      return (thumbUrl: await uploadCover(picked), error: null);
    }
    pickedError =
        'picked cover (${pickedCoverTimeMs}ms) returned no frame';
  }
  final fresh = await (captureBest ?? captureBestCover)(
      videoPath, durationSeconds);
  if (fresh.bytes != null && fresh.bytes!.isNotEmpty) {
    return (thumbUrl: await uploadCover(fresh.bytes!), error: null);
  }
  if (storedThumbUrl.isNotEmpty) return (thumbUrl: storedThumbUrl, error: null);
  return (
    thumbUrl: null,
    error: pickedError ?? fresh.error ?? 'cover capture failed: no frame',
  );
}

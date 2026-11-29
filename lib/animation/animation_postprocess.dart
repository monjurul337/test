import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../cloudinary_api.dart';
import 'animation_spec.dart';

/// Result of the Cloudinary upscale step: the 1620x2880 MP4 bytes,
/// the poster-frame cover bytes (null when Cloudinary gave none) and
/// the upscaled delivery URL.
class UpscaledVideo {
  const UpscaledVideo({
    required this.bytes,
    required this.coverBytes,
    required this.sourceUrl,
  });
  final Uint8List bytes;
  final Uint8List? coverBytes;
  final String sourceUrl;
}

/// Result of the 60fps conversion attempt. When [converted] is false
/// the file is unchanged (still native 24fps) and [note] says why -
/// the video record must then show "60fps conversion pending", never
/// claim 60fps.
class FpsConversion {
  const FpsConversion({
    required this.file,
    required this.converted,
    required this.note,
  });
  final File file;
  final bool converted;
  final String note;
}

/// Post-processing for a freshly generated animation video:
/// 1. Cloudinary upscale to exactly 1620x2880 (same account and
///    signing as the image upscale, but the video upload endpoint
///    and a `w_1620,h_2880,c_fill` video transformation).
/// 2. Cover frame: the Cloudinary poster frame of the uploaded video
///    (2s in), with an ffmpeg frame grab as fallback.
/// 3. 60fps conversion: ffmpeg `minterpolate` when ffmpeg is present
///    on the device. The bundled Android ffmpeg is audio-only, and
///    Windows has none by default, so a missing ffmpeg is NORMAL:
///    the file stays 24fps and is marked conversion-pending.
class AnimationPostprocess {
  AnimationPostprocess({http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  final http.Client _http;

  static const _upscaleFolder = 'ais_animation_upscale';

  /// Uploads [mp4] to Cloudinary and downloads the 1620x2880
  /// derivative. Throws [CloudinaryApiException] with a clear message
  /// when credentials are missing or Cloudinary fails.
  Future<UpscaledVideo> upscaleToSpec(
    Uint8List mp4,
    CloudinaryCredentials creds, {
    void Function(String line)? onLog,
    Duration pollDelay = const Duration(seconds: 3),
    int maxAttempts = 25,
  }) async {
    if (!creds.isComplete) {
      throw const CloudinaryApiException(
        category: 'upscale_error',
        code: 'CREDENTIALS_REQUIRED',
        message: 'Cloudinary credentials are required to upscale the '
            'video to 1620x2880. Add them in Settings.',
      );
    }
    final cloud = creds.cloudName.trim();
    final ts = (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString();
    final sig = sha1
        .convert(utf8.encode(
            'folder=$_upscaleFolder&timestamp=$ts${creds.apiSecret.trim()}'))
        .toString();
    final req = http.MultipartRequest('POST',
        Uri.parse('https://api.cloudinary.com/v1_1/$cloud/video/upload'))
      ..fields.addAll({
        'api_key': creds.apiKey.trim(),
        'timestamp': ts,
        'folder': _upscaleFolder,
        'signature': sig,
      })
      ..files.add(http.MultipartFile.fromBytes('file', mp4,
          filename: 'animation.mp4'));
    http.Response res;
    try {
      res = await http.Response.fromStream(
          await req.send().timeout(const Duration(seconds: 120)));
    } on TimeoutException {
      throw const CloudinaryApiException(
        category: 'network_error',
        code: 'UPLOAD_TIMEOUT',
        message: 'Video upload to Cloudinary timed out. Check your connection.',
      );
    }
    final j = res.body.isEmpty ? null : jsonDecode(res.body);
    final url = j is Map ? (j['secure_url'] ?? j['url'])?.toString() : null;
    if (res.statusCode != 200 || url == null || url.isEmpty) {
      final msg = j is Map && j['error'] is Map
          ? '${(j['error'] as Map)['message']}'
          : 'HTTP ${res.statusCode}';
      throw CloudinaryApiException(
        category: 'upload_error',
        code: 'VIDEO_UPLOAD_${res.statusCode}',
        message: 'Video upload failed: $msg',
      );
    }
    onLog?.call('Video uploaded, requesting the 1620x2880 version…');
    // Delivery URL: same video, exact portrait size.
    final delivery = _insertTransformation(
        url, 'w_$animationTargetWidth,h_$animationTargetHeight,c_fill/f_mp4');
    Uint8List? bytes;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        final r = await _http
            .get(Uri.parse(delivery))
            .timeout(const Duration(seconds: 30));
        final mime = (r.headers['content-type'] ?? '').toLowerCase();
        if (r.statusCode == 200 &&
            mime.startsWith('video/') &&
            r.bodyBytes.isNotEmpty) {
          bytes = r.bodyBytes;
          break;
        }
        if (r.statusCode == 420 ||
            r.statusCode == 423 ||
            r.statusCode == 429 ||
            r.statusCode >= 500) {
          await Future<void>.delayed(pollDelay);
          continue;
        }
        throw CloudinaryApiException(
          category: 'upscale_error',
          code: 'UPSCALE_${r.statusCode}',
          message: 'Cloudinary video upscale failed (HTTP ${r.statusCode}).',
        );
      } on TimeoutException {
        if (attempt + 1 < maxAttempts) {
          await Future<void>.delayed(pollDelay);
          continue;
        }
      }
    }
    if (bytes == null) {
      throw const CloudinaryApiException(
        category: 'upscale_error',
        code: 'UPSCALE_TIMEOUT',
        message: 'Cloudinary video upscale did not finish in time. Retry.',
      );
    }
    final cover = await captureCover(url);
    return UpscaledVideo(bytes: bytes, coverBytes: cover, sourceUrl: delivery);
  }

  /// Poster frame of an uploaded Cloudinary video: the frame at
  /// [second] seconds, 540x960 JPG. Returns null when Cloudinary
  /// does not return one (the caller then tries ffmpeg, and the
  /// upload stays blocked when no cover exists at all).
  Future<Uint8List?> captureCover(String videoUrl, {int second = 2}) async {
    try {
      final poster = _insertTransformation(videoUrl,
          'so_$second,w_540,h_960,c_fill/f_jpg', replaceExtension: 'jpg');
      final r = await _http
          .get(Uri.parse(poster))
          .timeout(const Duration(seconds: 30));
      final mime = (r.headers['content-type'] ?? '').toLowerCase();
      if (r.statusCode == 200 &&
          mime.startsWith('image/') &&
          r.bodyBytes.isNotEmpty) {
        return r.bodyBytes;
      }
    } catch (_) {}
    return null;
  }

  /// Inserts a Cloudinary transformation into a delivery URL, right
  /// after `/video/upload/` (or `/image/upload/`). Optionally swaps
  /// the file extension (mp4 -> jpg for poster frames).
  static String _insertTransformation(String url, String transformation,
      {String? replaceExtension}) {
    const marker = '/video/upload/';
    const altMarker = '/image/upload/';
    var out = url;
    if (out.contains(marker)) {
      out = out.replaceFirst(marker, '$marker$transformation/');
    } else if (out.contains(altMarker)) {
      out = out.replaceFirst(altMarker, '$altMarker$transformation/');
    } else {
      return url;
    }
    if (replaceExtension != null) {
      final dot = out.lastIndexOf('.');
      final slash = out.lastIndexOf('/');
      if (dot > slash) out = '${out.substring(0, dot)}.$replaceExtension';
    }
    return out;
  }

  /// Tries to convert [input] to 60fps with ffmpeg frame
  /// interpolation. Returns the converted file on success; on any
  /// failure (ffmpeg missing is the normal case) returns the input
  /// unchanged with `converted == false` and a plain-language note.
  Future<FpsConversion> convertTo60Fps(File input,
      {void Function(String line)? onLog}) async {
    final outPath =
        input.path.replaceFirst(RegExp(r'\.[^.\\/]+$'), '_60fps.mp4');
    final out = File(outPath);
    try {
      final probe = await Process.run('ffmpeg', ['-version'])
          .timeout(const Duration(seconds: 10));
      if (probe.exitCode != 0) {
        return FpsConversion(
          file: input,
          converted: false,
          note: 'ffmpeg not found on this device, so the file stays '
              '24fps. Install ffmpeg to enable the 60fps conversion.',
        );
      }
    } catch (_) {
      return FpsConversion(
        file: input,
        converted: false,
        note: 'ffmpeg not found on this device, so the file stays '
            '24fps. Install ffmpeg to enable the 60fps conversion.',
      );
    }
    try {
      onLog?.call('Converting 24fps to 60fps (frame interpolation)…');
      final r = await Process.run('ffmpeg', [
        '-y',
        '-i',
        input.path,
        '-vf',
        'minterpolate=fps=$animationFpsTarget:mi_mode=mci:mc_mode=aobmc:me_mode=bidir:vsbmc=1',
        '-c:v',
        'libx264',
        '-pix_fmt',
        'yuv420p',
        '-crf',
        '18',
        '-c:a',
        'copy',
        out.path,
      ]).timeout(const Duration(minutes: 10));
      if (r.exitCode == 0 && await out.exists()) {
        return FpsConversion(file: out, converted: true, note: '');
      }
      return FpsConversion(
        file: input,
        converted: false,
        note: 'ffmpeg 60fps conversion failed (exit ${r.exitCode}), '
            'file stays 24fps.',
      );
    } catch (e) {
      return FpsConversion(
        file: input,
        converted: false,
        note: 'ffmpeg 60fps conversion failed ($e), file stays 24fps.',
      );
    }
  }

  /// Grabs one frame with ffmpeg when it exists (fallback cover
  /// path). Returns the written JPG file, or null when ffmpeg is
  /// missing or the grab fails.
  Future<File?> captureCoverWithFfmpeg(File input, {int second = 2}) async {
    final outPath =
        input.path.replaceFirst(RegExp(r'\.[^.\\/]+$'), '_cover.jpg');
    final out = File(outPath);
    try {
      final r = await Process.run('ffmpeg', [
        '-y',
        '-ss',
        '$second',
        '-i',
        input.path,
        '-frames:v',
        '1',
        '-q:v',
        '3',
        out.path,
      ]).timeout(const Duration(seconds: 60));
      if (r.exitCode == 0 && await out.exists()) return out;
    } catch (_) {}
    return null;
  }
}

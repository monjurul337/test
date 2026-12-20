import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import 'secure_store.dart';
import 'browser/image_prompt_service.dart';
import 'cloudinary_api.dart';
import 'cloudinary_upscale.dart';
import 'extension_upscale.dart';
import 'gemini_web.dart';
import 'muse_web.dart';
import 'local_image_server.dart';

/// Which service draws the pictures.
enum ImageEngineKind { cloudinary, gemini, muse }

class ImageEngine {
  static ImageEngineKind kind = ImageEngineKind.cloudinary;
  static bool get isGemini => kind == ImageEngineKind.gemini;
  static bool get isMuse => kind == ImageEngineKind.muse;

  /// Engines that draw in a signed-in web session (no API key) and
  /// finish through the built-in upscale route.
  static bool get isWebSession => isGemini || isMuse;

  static Future<void> load() async {
    try {
      final p = await AppPrefs.prefs();
      kind = switch (p.getString('image_engine')) {
        'gemini' => ImageEngineKind.gemini,
        'muse' => ImageEngineKind.muse,
        _ => ImageEngineKind.cloudinary,
      };
    } catch (_) {}
    if (isWebSession) unawaited(LocalImageServer.instance.start());
  }

  static Future<void> set(ImageEngineKind k) async {
    kind = k;
    final p = await AppPrefs.prefs();
    await p.setString('image_engine', k.name);
    if (isWebSession) await LocalImageServer.instance.start();
  }

  /// Generation API for the chosen engine (same calls for both).
  static CloudinaryApi api(CloudinaryCredentials creds) => switch (kind) {
        ImageEngineKind.gemini => GeminiImageApi(creds),
        ImageEngineKind.muse => MuseImageApi(creds),
        ImageEngineKind.cloudinary => CloudinaryApi(creds),
      };
}

/// Gemini draws the image; it is then AI-upscaled through the
/// extension's built-in credential-free Cloudinary route and resized
/// to the exact target size for the chosen ratio (9:16 = 1620x2880,
/// JPG <= 8 MB) - the same pipeline as the Gemini HD Studio
/// extension. Final results are saved on the device and served from
/// http://127.0.0.1.
class GeminiImageApi extends CloudinaryApi {
  GeminiImageApi(super.creds);

  /// One Gemini conversation at a time (the web client is stateful).
  static Future<void> _queue = Future.value();

  Future<T> _serial<T>(Future<T> Function() job) {
    final c = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        c.complete(await job());
      } catch (e, st) {
        c.completeError(e, st);
      }
    });
    return c.future;
  }

  @override
  Future<GenerationResult> textToImage({
    required String prompt,
    required String modelId,
    required String aspectRatio,
    required String resolution,
    required String format,
    int? seed,
    void Function(String status)? onStatus,
    void Function(String status, Duration elapsed)? onProgress,
  }) =>
      _draw(prompt, const [], aspectRatio, resolution, format, seed,
          onProgress);

  @override
  Future<GenerationResult> imageToImage({
    required String prompt,
    String? modelId,
    required List<String> referenceUrls,
    required String aspectRatio,
    required String resolution,
    required String format,
    int? seed,
    void Function(String status)? onStatus,
    void Function(String status, Duration elapsed)? onProgress,
  }) =>
      _draw(prompt, referenceUrls, aspectRatio, resolution, format, seed,
          onProgress);

  /// "Upload" = keep it on the device.
  @override
  Future<String> uploadImage(List<int> bytes,
          {String folder = 'ais_references'}) =>
      LocalImageServer.instance.save(Uint8List.fromList(bytes));

  @override
  Future<bool> testConnection() async {
    final c = await ImagePromptService.instance.geminiClient();
    return (await c.test()).ok;
  }

  /// Model label / request-id prefix stored with the result.
  String get engineModelId => 'gemini-web';
  String get engineRequestPrefix => 'gemini';

  /// Whether to run external Cloudinary AI upscale on the cropped image.
  /// Gemini always upscales; Muse skips AI upscale when raw is already >= 1024px
  /// and runs it automatically for smaller chat thumbnails (e.g. 498x885).
  bool shouldAiUpscale(int width, int height) => true;

  /// Draws the raw picture (before crop/upscale/fit). Gemini here;
  /// MuseImageApi overrides with the muse.ai session driver.
  Future<Uint8List> drawRaw(
      String prompt, List<String> refs, String aspectRatio) async {
    final svc = ImagePromptService.instance;
    await svc.load();
    final client = await svc.geminiClient();
    final refBytes = await fetchRefsCompressed(refs);
    // Upload references in parallel too - they are independent.
    final files = await Future.wait([
      for (var i = 0; i < refBytes.length; i++)
        client.uploadImage(refBytes[i], filename: 'ref${i + 1}.jpg')
    ]);
    final out = await client.generateImages(
        geminiDrawPrompt(prompt, aspectRatio, refs.length),
        files: files,
        aspectRatio: aspectRatio);
    if (out.bytes != null) return out.bytes!;
    if (out.urls.isEmpty) {
      throw GeminiWebException(
          'Gemini replied without an image. Try again.');
    }
    return client.downloadGeneratedImage(out.urls.first,
        size: 4096); // largest the server has
  }

  Future<GenerationResult> _draw(
    String prompt,
    List<String> refs,
    String aspectRatio,
    String resolution,
    String format,
    int? seed,
    void Function(String status, Duration elapsed)? onProgress,
  ) {
    // No hard Cloudinary gate (v1.20.0): the extension this mirrors
    // always finishes the image - Cloudinary AI upscale when
    // credentials are available, on-device upscale otherwise. The
    // final resize to the exact target size (9:16 = 1620x2880)
    // happens locally either way, so generation never blocks on
    // Cloudinary setup.
    final sw = Stopwatch()..start();
    onProgress?.call('pending', Duration.zero);
    return _serial(() async {
      final queued = sw.elapsed;
      var stage = 'processing';
      final tick = Timer.periodic(const Duration(seconds: 1),
          (_) => onProgress?.call(stage, sw.elapsed));
      try {
        final submit = sw.elapsed - queued;
        final raw = await drawRaw(prompt, refs, aspectRatio);
        String trace(Uint8List b) {
          var h = 0x811c9dc5;
          for (var i = 0; i < b.length; i += 97) {
            h = ((h ^ b[i]) * 0x01000193) & 0xffffffff;
          }
          final d = img.decodeImage(b);
          return '${b.length}B ${d?.width}x${d?.height} '
              '#${h.toRadixString(16)}';
        }
        final traceRaw = trace(raw);
        // Crop before AI super-resolution, like the extension. Do not
        // enlarge the input locally before sending it to Cloudinary.
        final crop = await cropForUpscaleInBackground(raw, aspectRatio);
        if (crop == null) {
          throw const CloudinaryApiException(category: 'upscale_error',
              code: 'INVALID_WEB_IMAGE', message: 'The web engine returned an unreadable image.');
        }
        var enhanced = crop.bytes;
        if (shouldAiUpscale(crop.width, crop.height)) {
          stage = 'upscaling';
          onProgress?.call(stage, sw.elapsed);
          // Upscale step - the extension's own route first: the
          // credential-free built-in Cloudinary AI upscale
          // (ExtensionUpscaler, live-verified). Fallbacks, in order:
          // the user's own Cloudinary account if they added one, then
          // the on-device upscale inside fitToAspect.
          try {
            enhanced = await ExtensionUpscaler().upscale(crop.bytes);
          } catch (_) {
            if (creds.isComplete) {
              try {
                enhanced = await CloudinaryUpscaler(creds).upscale(crop.bytes);
              } catch (_) {
                enhanced = crop.bytes; // local upscale in the fit below
              }
            }
          }
        }
        // Final wallpaper deliverable: JPG (1620x2880 for 9:16).
        final fitted = await fitToAspectInBackground(enhanced, aspectRatio, false);
        if (fitted == null) {
          throw const CloudinaryApiException(category: 'upscale_error',
              code: 'INVALID_UPSCALE_IMAGE', message: 'The generated image could not be processed.');
        }
        final bytes = fitted.bytes;
        final debugTrace = 'raw $traceRaw | crop ${trace(crop.bytes)} | '
            'up ${trace(enhanced)} | fit ${trace(bytes)}'
            '${engineModelId == 'muse-web' && MuseSessionManager.lastCaptureDiag.isNotEmpty ? ' | ${MuseSessionManager.lastCaptureDiag}' : ''}';
        final url = await LocalImageServer.instance
            .save(bytes, ext: 'jpg');
        sw.stop();
        return GenerationResult(
          imageUrl: url,
          width: fitted.width,
          height: fitted.height,
          bytes: bytes.length,
          format: 'jpg',
          modelId: engineModelId,
          seed: seed,
          requestId: '$engineRequestPrefix-${DateTime.now().millisecondsSinceEpoch}',
          quotaRemaining: null,
          quotaLimit: null,
          prompt: prompt,
          debugTrace: debugTrace,
          timing: GenerationTiming(
              submit: submit,
              queued: queued,
              render: sw.elapsed - queued - submit),
        );
      } finally {
        tick.cancel();
      }
    });
  }
}

/// Muse AI draws the image through the signed-in muse.ai web
/// session (Settings > Muse web session, no API key); crop, AI
/// upscale and the exact-size fit are the same pipeline as Gemini.
/// Never falls back to another engine silently: a missing/expired
/// Muse session is a clear error telling the user to sign in.
class MuseImageApi extends GeminiImageApi {
  MuseImageApi(super.creds);

  /// Local URLs of images generated in the currently open Muse set chat.
  /// Anchor (`textToImage`) starts a fresh chat and resets this set; chained
  /// variants (`imageToImage` referencing any URL in this set) stay in the
  /// SAME Muse chat without re-uploading `ref1.jpg`.
  static final Set<String> _activeChatUrls = <String>{};

  @override
  String get engineModelId => 'muse-web';
  @override
  String get engineRequestPrefix => 'muse';
  @override
  bool shouldAiUpscale(int width, int height) => width < 1024 && height < 1024;

  @override
  Future<bool> testConnection() async =>
      (await MuseSessionManager.test()).ok;

  @override
  Future<GenerationResult> textToImage({
    required String prompt,
    required String modelId,
    required String aspectRatio,
    required String resolution,
    required String format,
    int? seed,
    void Function(String status)? onStatus,
    void Function(String status, Duration elapsed)? onProgress,
  }) async {
    final r = await super.textToImage(
      prompt: prompt,
      modelId: modelId,
      aspectRatio: aspectRatio,
      resolution: resolution,
      format: format,
      seed: seed,
      onStatus: onStatus,
      onProgress: onProgress,
    );
    _activeChatUrls
      ..clear()
      ..add(r.imageUrl);
    return r;
  }

  @override
  Future<GenerationResult> imageToImage({
    required String prompt,
    String? modelId,
    required List<String> referenceUrls,
    required String aspectRatio,
    required String resolution,
    required String format,
    int? seed,
    void Function(String status)? onStatus,
    void Function(String status, Duration elapsed)? onProgress,
  }) async {
    final r = await super.imageToImage(
      prompt: prompt,
      modelId: modelId,
      referenceUrls: referenceUrls,
      aspectRatio: aspectRatio,
      resolution: resolution,
      format: format,
      seed: seed,
      onStatus: onStatus,
      onProgress: onProgress,
    );
    _activeChatUrls.add(r.imageUrl);
    return r;
  }

  @override
  Future<Uint8List> drawRaw(
      String prompt, List<String> refs, String aspectRatio) async {
    final sameChat = refs.length == 1 && _activeChatUrls.contains(refs.first);
    if (sameChat) {
      return MuseSessionManager.generateImage(
        museSameChatPrompt(prompt, aspectRatio),
        refs: const [],
        keepChat: true,
      );
    }
    final refBytes = await fetchRefsCompressed(refs);
    return MuseSessionManager.generateImage(
      geminiDrawPrompt(prompt, aspectRatio, refs.length),
      refs: refBytes,
      keepChat: false,
    );
  }
}

/// Prompt for Same-Chat-Per-Set edits on Muse AI: edits the first generated
/// image already in the open chat thread without re-uploading a reference file.
String museSameChatPrompt(String prompt, String aspectRatio) {
  var p = prompt.trim();
  p = p.replaceAll(RegExp(r'\[(\d)\]'), 'the first generated image in this chat');
  p = p.replaceAll(
      RegExp(r'the reference image', caseSensitive: false),
      'the first generated image in this chat');
  final ar = aspectRatio.trim();
  final orient = _orientation(ar);
  final b = StringBuffer()
    ..write('Edit the first generated image in this chat. ')
    ..write('Generate a NEW edited image and reply with the image only, no text and no questions. ');
  if (ar.isNotEmpty && ar != 'auto') {
    b.write('Compose natively for a $ar${orient.isEmpty ? '' : ' $orient'} '
        'frame filled edge to edge. ');
  }
  b
    ..write('\n\n')
    ..write(p)
    ..write('\n\nQUALITY: premium high-resolution wallpaper, tack-sharp focus, crisp edges, no text, no watermark, no borders.');
  if (ar.isNotEmpty && ar != 'auto') b.write(' (aspect ratio $ar)');
  return b.toString();
}


/// Downloads reference images in parallel (slow-net friendly), one quick
/// retry on a transient failure, then shrinks each to at most 1280px
/// JPEG so the upload to Gemini/Muse is small and fast on slow Wi-Fi.
/// Falls back to the original bytes if decoding fails.
Future<List<Uint8List>> fetchRefsCompressed(List<String> refs) async {
  Future<Uint8List> one(int i) async {
    Object? lastErr;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final r = await http
            .get(Uri.parse(refs[i].trim()))
            .timeout(const Duration(seconds: 120));
        if (r.statusCode != 200) {
          throw GeminiWebException(
              'Reference image ${i + 1} could not be downloaded '
              '(HTTP ${r.statusCode}).');
        }
        return await Isolate.run(() {
          final decoded = img.decodeImage(r.bodyBytes);
          if (decoded == null) return r.bodyBytes;
          final longest =
              decoded.width > decoded.height ? decoded.width : decoded.height;
          if (longest <= 1280 && r.bodyBytes.length < 600000) {
            return r.bodyBytes;
          }
          final resized = longest > 1280
              ? img.copyResize(decoded,
                  width: decoded.width >= decoded.height ? 1280 : null,
                  height: decoded.height > decoded.width ? 1280 : null)
              : decoded;
          return Uint8List.fromList(img.encodeJpg(resized, quality: 82));
        });
      } catch (e) {
        lastErr = e;
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 800));
        }
      }
    }
    throw lastErr!;
  }

  return Future.wait([for (var i = 0; i < refs.length; i++) one(i)]);
}

/// Prompt sent to Gemini web: an explicit "draw" request (so Gemini
/// answers with an image, not text), the aspect ratio, and the
/// Cloudinary [n] reference syntax turned into "attached image n".
String geminiDrawPrompt(String prompt, String aspectRatio, int refCount) {
  var p = prompt.trim();
  if (refCount > 0) {
    p = p.replaceAllMapped(
        RegExp(r'\[(\d)\]'), (m) => 'attached image ${m.group(1)}');
  }
  final ar = aspectRatio.trim();
  final orient = _orientation(ar);
  final cartoonAsked = RegExp(
          r'cartoon|anime|chibi|comic|kawaii|pixel art|clip ?art|flat vector',
          caseSensitive: false)
      .hasMatch(p);
  final b = StringBuffer()
    ..write(refCount > 0
        ? 'Generate an image based on the attached '
            '${refCount == 1 ? 'image' : '$refCount images'}. '
        : 'Generate an image. ')
    ..write('Reply with the image only, no text and no questions. ');
  if (ar.isNotEmpty && ar != 'auto') {
    b.write('Compose natively for a $ar${orient.isEmpty ? '' : ' $orient'} '
        'frame filled edge to edge. ');
  }
  b
    ..write('\n\n')
    ..write(p)
    ..write('\n\nQUALITY: premium high-resolution wallpaper, tack-sharp focus '
        'on the main subject, crisp clean edges, rich fine detail and '
        'texture, professional lighting and colour grading, faithful to the '
        'style described above.\n')
    ..write('FRAMING: the whole main subject stays inside the frame with '
        'breathing room; nothing important touches or is cut by the edges.\n')
    ..write('ORIGINALITY: before generating, search and check for similar '
        'existing images (a Google Lens / web search style check). The '
        'result must be fully original: no copyrighted characters, logos, '
        'brands or watermarks, and no composition closely similar to any '
        'existing copyrighted artwork. If the idea resembles existing work, '
        'change the subject, composition and colours enough to make it '
        'clearly different.\n')
    ..write('AVOID: ')
    ..write(cartoonAsked ? '' : 'cartoonish or childish look, clip-art, ')
    ..write('blurry or soft focus, low resolution, pixelation, compression '
        'artifacts, noise, muddy or washed-out colours, oversaturation, '
        'plastic or waxy textures, distorted or duplicated subjects, cropped '
        'or cut-off subject, borders, frames, split panels, text, letters, '
        'watermark, signature, logo.');
  // Same hint the Gemini HD Studio extension appends; Gemini reads it.
  if (ar.isNotEmpty && ar != 'auto') b.write(' (aspect ratio $ar)');
  return b.toString();
}

String _orientation(String ar) {
  final f = _ratio(ar);
  if (f == null) return '';
  if ((f - 1).abs() < 0.02) return 'square';
  return f < 1 ? 'portrait' : 'landscape';
}

double? _ratio(String ar) {
  final m = RegExp(r'^(\d+(?:\.\d+)?)\s*[:x]\s*(\d+(?:\.\d+)?)$').firstMatch(ar);
  if (m == null) return null;
  final w = double.parse(m.group(1)!), h = double.parse(m.group(2)!);
  if (w <= 0 || h <= 0) return null;
  return w / h;
}

/// [fitToAspect] on a background isolate. Top-level on purpose: a
/// closure inside a method would capture that method's context (screen
/// state, futures, callbacks), which cannot be sent to an isolate.
Future<({Uint8List bytes, int width, int height})?> fitToAspectInBackground(
        Uint8List bytes, String aspectRatio, bool png) =>
    Isolate.run(() => fitToAspect(bytes, aspectRatio, png: png));

/// Crop to the target ratio ONLY - no resize at all before the AI
/// upscale (order fixed per his instruction, v1.20.2: age upscale,
/// then 1620x2880). The image keeps its native resolution; the
/// upscale step's own delivery chain handles input sizing, exactly
/// like the extension's preCropBlobToTargetAspect -> upscale ->
/// resize order.
Future<({Uint8List bytes, int width, int height})?> cropForUpscaleInBackground(
        Uint8List bytes, String aspectRatio) =>
    Isolate.run(() => fitToAspect(bytes, aspectRatio,
        longSide: 1 << 20, upscale: false));

/// Long side of every Gemini picture after upscaling (9:16 -> 1620x2880).
const geminiLongSide = 2880;

/// Crops [bytes] to [aspectRatio] around the most detailed part of the
/// picture (not blindly the centre), upscales so the long side is
/// [longSide] (9:16 -> 1620x2880) with a light sharpen, and re-encodes.
/// Null when the picture cannot be read.
({Uint8List bytes, int width, int height})? fitToAspect(
    Uint8List bytes, String aspectRatio,
    {bool png = false, int longSide = geminiLongSide, bool upscale = true}) {
  final im = img.decodeImage(bytes);
  if (im == null) return null;
  final want = _ratio(aspectRatio.trim()) ?? im.width / im.height;
  var out = im;
  final have = im.width / im.height;
  if ((have - want).abs() / want > 0.01) {
    final cutWidth = have > want;
    final w = cutWidth ? (im.height * want).round() : im.width;
    final h = cutWidth ? im.height : (im.width / want).round();
    final off = cropOffset(im, cutWidth: cutWidth, window: cutWidth ? w : h);
    out = img.copyCrop(im,
        x: cutWidth ? off : 0, y: cutWidth ? 0 : off, width: w, height: h);
  }
  final tw = want >= 1 ? longSide : (longSide * want).round();
  final th = want >= 1 ? (longSide / want).round() : longSide;
  if ((upscale || out.width > tw || out.height > th) &&
      (out.width != tw || out.height != th)) {
    final up = out.width < tw;
    out = img.copyResize(out,
        width: tw, height: th, interpolation: img.Interpolation.cubic);
    if (up) {
      // Gentle unsharp after upscaling (keeps edges crisp, no halos).
      out = img.convolution(out,
          filter: const [0, -1, 0, -1, 5, -1, 0, -1, 0], amount: 0.35);
    }
  }
  if (png) {
    return (bytes: Uint8List.fromList(img.encodePng(out)), width: out.width, height: out.height);
  }
  // JPG with the Zedge size guarantee (<= 8 MB per file, same check
  // the extension runs): start at q95 and step quality down until
  // the file fits - dimensions never change, only compression.
  var enc = img.encodeJpg(out, quality: 95);
  for (var q = 90; enc.length > 8 * 1024 * 1024 && q >= 35; q -= 5) {
    enc = img.encodeJpg(out, quality: q);
  }
  return (bytes: Uint8List.fromList(enc), width: out.width, height: out.height);
}

/// Best start (px) of a crop [window] along the cut axis: the position
/// holding the most edge detail (the subject), pulled slightly towards
/// the centre so plain scenes still crop centred.
int cropOffset(img.Image im, {required bool cutWidth, required int window}) {
  final full = cutWidth ? im.width : im.height;
  final slack = full - window;
  if (slack <= 0) return 0;
  const n = 96;
  final small = cutWidth
      ? img.copyResize(im, width: n, height: (n * im.height / im.width).round().clamp(8, 400))
      : img.copyResize(im, height: n, width: (n * im.width / im.height).round().clamp(8, 400));
  final prof = List<double>.filled(n, 0);
  for (var y = 1; y < small.height - 1; y++) {
    for (var x = 1; x < small.width - 1; x++) {
      final c = small.getPixel(x, y).luminance;
      final gx = (small.getPixel(x + 1, y).luminance - c).abs();
      final gy = (small.getPixel(x, y + 1).luminance - c).abs();
      prof[cutWidth ? x : y] += gx + gy;
    }
  }
  final win = (window / full * n).round().clamp(1, n);
  double sum = 0;
  for (var i = 0; i < win; i++) {
    sum += prof[i];
  }
  final total = prof.fold<double>(0, (a, b) => a + b);
  if (total <= 0) return slack ~/ 2; // no detail anywhere: centre
  var best = 0, bestScore = -1.0;
  for (var i = 0; i + win <= n; i++) {
    if (i > 0) sum += prof[i + win - 1] - prof[i - 1];
    final centre = (n - win) / 2;
    final bias = total * 0.08 * (1 - ((i - centre).abs() / (centre == 0 ? 1 : centre)));
    final score = sum + bias;
    if (score > bestScore) {
      bestScore = score;
      best = i;
    }
  }
  return (best / (n - win == 0 ? 1 : n - win) * slack).round().clamp(0, slack);
}

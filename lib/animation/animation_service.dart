import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import '../cloud_sync.dart';
import '../cloudinary_api.dart';
import '../distribute.dart';
import '../gemini_session_manager.dart';
import '../keep_awake.dart';
import '../ringtone/ringtone_publish.dart';
import '../secure_store.dart';
import 'animation_accounts.dart';
import 'animation_driver.dart';
import 'animation_models.dart';
import 'animation_postprocess.dart';
import 'animation_publish.dart';
import 'animation_spec.dart';

/// Animation Studio working state: the single account, generation
/// queue, library, publishing. Mirrors RingtoneService's shape
/// (singleton, ChangeNotifier, JSON library file, atomic saves) so
/// the screen can reuse the same patterns.
///
/// v1.24.12 — ONE account only: the Gmail already in Settings
/// (`CloudSync.email`). Generation always uses this account's
/// session. There is no second account to switch to: when its daily
/// quota ends, generation stops for the day. If the user is not
/// logged into the app at all, generation stays disabled.
///
/// v1.24.13 — the Animation screen no longer has any account card:
/// sign-in lives in Settings (the "Gemini web session" card). The
/// only plan surface left is the Pro/Free pill on the Animation
/// screen. With no saved session, run()/runBulkOneMessage() refuse
/// with "Settings-e giye Sign in koro".
///
/// v1.24.15 — the session is the SHARED one: Animation reads it
/// from `GeminiWebStore` (key `gemini_web_session`, the key
/// Settings writes and "Renew sign in" refreshes), with the old
/// `anim_acct_1_session` key only as a legacy fallback. Before
/// this, a Settings sign-in never reached Animation at all.
class AnimationService extends ChangeNotifier {
  AnimationService({
    AnimationAccountStore? accountStore,
    AnimationDriver? driver,
    AnimationPostprocess? postprocess,
    Future<String?> Function()? settingsEmailProvider,
  })  : _accountStore = accountStore ?? AnimationAccountStore(),
        _driver = driver ?? AnimationDriver(),
        _postprocess = postprocess ?? AnimationPostprocess(),
        _settingsEmailProvider =
            settingsEmailProvider ?? (() => CloudSync.email);

  static final AnimationService instance = AnimationService();

  final AnimationAccountStore _accountStore;
  final AnimationDriver _driver;
  final AnimationPostprocess _postprocess;

  /// Reads the Settings Gmail. Injected in tests so the screen can
  /// be rendered without secure storage.
  final Future<String?> Function() _settingsEmailProvider;

  /// THE single Gemini account (session + plan tag). A slot-1
  /// session saved by v1.24.11 is still this account.
  AnimationAccountSlot account = AnimationAccountSlot(index: 1);

  /// The Gmail in Settings, or null when the user is not logged
  /// into the app at all. Loaded in [init]; the screen shows it.
  String? settingsEmail;

  /// True when the app has a logged-in Gmail to generate with.
  bool get loggedIn =>
      settingsEmail != null && settingsEmail!.trim().isNotEmpty;

  List<AnimationVideo> library = [];
  DistConfig dist = const DistConfig();

  bool ready = false;
  bool running = false;
  bool _stopRequested = false;
  int total = 0;
  int completed = 0;
  String task = '';
  String promptsText = '';
  String styleId = 'neon';
  int durationSeconds = animationDefaultDuration;
  bool seamlessLoop = true;

  /// v1.24.11 — the Gemini chat model the driver picks in the page
  /// before typing ('neon' default; 'carbon' is locked and falls
  /// back to Neon). Recorded on every video it generates.
  String modelId = kDefaultAnimationChatModel;

  /// v1.24.11 — bulk one-message mode (ported from Zedge v169):
  /// true = ONE Gemini Task message for all bulk lines; false
  /// (default, safe) = one message per line, as before.
  bool bulkOneMessage = false;

  /// v1.24.11 — last progress time, for the lifecycle logger's
  /// "quiet for Xs" note. Updated on every log line.
  DateTime? _lastProgressAt;
  _JobLifecycleLogger? _lifecycleLogger;

  final List<String> logs = [];

  void log(String line) {
    _lastProgressAt = DateTime.now();
    logs.add('[${DateTime.now().toIso8601String().substring(11, 19)}] $line');
    if (logs.length > 100) logs.removeRange(0, logs.length - 100);
    notifyListeners();
  }

  void clearLogs() {
    logs.clear();
    notifyListeners();
  }

  Future<void> init() async {
    // Each load is independent: a failure (e.g. secure storage
    // unavailable in a test) must not keep the screen on a spinner.
    try {
      account = await _accountStore.loadAccount();
    } catch (_) {}
    try {
      settingsEmail = await _settingsEmailProvider();
    } catch (_) {
      settingsEmail = null;
    }
    try {
      dist = await DistributeStore.load();
    } catch (_) {}
    await _loadLibrary();
    ready = true;
    notifyListeners();
  }

  Future<Directory> _videosDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(
        '${docs.path}${Platform.pathSeparator}animation_videos');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> _libraryFile() async {
    final docs = await getApplicationDocumentsDirectory();
    return File(
        '${docs.path}${Platform.pathSeparator}animation_library.json');
  }

  Future<void> _loadLibrary() async {
    try {
      final f = await _libraryFile();
      if (await f.exists()) {
        library = AnimationVideo.decodeList(await f.readAsString());
        library.removeWhere((v) =>
            v.localPath.isNotEmpty && !File(v.localPath).existsSync());
      }
    } catch (_) {
      library = [];
    }
  }

  Future<void> _saveLibrary() async {
    try {
      final f = await _libraryFile();
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(AnimationVideo.encodeList(library));
      await tmp.rename(f.path);
    } catch (_) {}
  }

  Future<void> _refreshAccount() async {
    account = await _accountStore.loadAccount();
    notifyListeners();
  }

  /// Picks the Gemini chat model for the next generation. A locked
  /// model (Carbon) is refused with a log line and Neon stays.
  void setModel(String id) {
    final model = animationChatModelById(id);
    if (model.locked) {
      log('${model.label} is locked in the Gemini picker — Neon stays.');
      return;
    }
    modelId = model.id;
    log('Model: ${model.label} (${model.subtitle}).');
    notifyListeners();
  }

  Future<void> setPlan(AnimationPlan plan) async {
    await _accountStore.setPlan(plan);
    await _refreshAccount();
    log('Account plan: ${plan.label}.');
  }

  Future<void> clearAccount() async {
    await _accountStore.clearAccount();
    await _refreshAccount();
    log('Account cleared — sign in again to generate.');
  }

  /// Opens the app browser so the user signs in himself with the
  /// Settings Gmail, then saves that session as THE account — to
  /// the SHARED key Settings reads (v1.24.15), never a second key.
  /// Never asks for a password.
  Future<void> signIn() async {
    task = 'Signing in…';
    notifyListeners();
    try {
      final s = await GeminiSessionManager.signInWithBrowser();
      if (s == null) {
        log('Sign-in did not complete.');
        return;
      }
      await _accountStore.saveSession(s.toStorageJson());
      await _refreshAccount();
      log('Signed in, session saved.');
    } finally {
      task = '';
      notifyListeners();
    }
  }

  /// Saves whatever account is currently signed in to the app
  /// browser (no new sign-in window) — to the SHARED key Settings
  /// reads (v1.24.15). The browser refresh itself already saves
  /// there; this call just makes sure the store agrees.
  Future<void> saveBrowserSession() async {
    task = 'Reading the browser session…';
    notifyListeners();
    try {
      final s = await GeminiSessionManager.refreshFromBrowser();
      if (s == null) {
        throw Exception(
            'The app browser is not signed in to Google. Sign in first.');
      }
      await _accountStore.saveSession(s.toStorageJson());
      await _refreshAccount();
      log('Browser session saved.');
    } finally {
      task = '';
      notifyListeners();
    }
  }

  /// Liveness check of the account's session (no generation).
  Future<void> testSession() async {
    final session = await _accountStore.loadSession();
    final result = await _driver.checkSession(session);
    log('Session test: ${result.message}');
    if (!result.ok) {
      throw AnimationDriverException('session-expired', result.message,
          expired: true);
    }
  }

  void stop() {
    _stopRequested = true;
    task = 'Stopping after the current video…';
    notifyListeners();
  }

  /// Runs one generation per line, sequentially, on the single
  /// account. Lines the Copyright Guard flags are skipped (logged,
  /// no card). Refuses when the user is not logged into the app
  /// (no Settings Gmail) or the account has no saved session — the
  /// second refusal points at Settings, where the one Gemini
  /// sign-in lives ("Settings-e giye Sign in koro").
  Future<void> run(List<String> prompts) async {
    if (running || prompts.isEmpty) return;
    if (!loggedIn) {
      throw AnimationDriverException('no-login',
          'Settings-e age login koro — Animation-er jonno Settings-er '
          'Gmail diye login thakte hobe.',
          expired: true);
    }
    final sessionJson = await _accountStore.loadSession();
    if (sessionJson.trim().isEmpty) {
      throw AnimationDriverException('no-session',
          'Settings-e giye Sign in koro',
          expired: true);
    }
    running = true;
    _stopRequested = false;
    total = prompts.length;
    completed = 0;
    KeepAwake.start('animation', 'Generating animation');
    _lifecycleLogger ??= _JobLifecycleLogger(this);
    WidgetsBinding.instance.addObserver(_lifecycleLogger!);
    try {
      for (final prompt in prompts) {
        if (_stopRequested) break;
        final flags = checkAnimationPromptSafety(prompt);
        if (flags.isNotEmpty) {
          log('Skipped (Copyright Guard): $prompt — ${flags.join(', ')}');
          completed++;
          await _saveLibrary();
          notifyListeners();
          continue;
        }
        task = 'Generating ${completed + 1}/$total…';
        final video = AnimationVideo(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          prompt: prompt,
          masterPrompt: buildAnimationMasterPrompt(
            userPrompt: prompt,
            style: animationStyleById(styleId),
            durationSeconds: durationSeconds,
            seamlessLoop: seamlessLoop,
          ),
          styleId: styleId,
          durationSeconds: clampAnimationDuration(durationSeconds),
          seamlessLoop: seamlessLoop,
          modelId: modelId,
          accountSlot: account.index,
          status: 'generating',
          createdAt: DateTime.now().millisecondsSinceEpoch,
        );
        library.insert(0, video);
        await _saveLibrary();
        notifyListeners();
        try {
          final bytes = await _driver.generate(
            masterPrompt: video.masterPrompt,
            sessionJson: sessionJson,
            slotIndex: account.index,
            modelId: modelId,
            onLog: log,
          );
          final dir = await _videosDir();
          final file = File(
              '${dir.path}${Platform.pathSeparator}${video.id}.mp4');
          await file.writeAsBytes(bytes);
          video.localPath = file.path;
          video.width = animationGeneratedWidth;
          video.height = animationGeneratedHeight;
          video.fps = animationFpsNative;
          video.status = 'generating';
          await _saveLibrary();
          notifyListeners();
          await finishProcessing(video);
        } on AnimationDriverException catch (e) {
          video.status = 'failed';
          video.error = e.message;
          log('FAILED: ${e.message}');
        } catch (e) {
          video.status = 'failed';
          video.error = '$e';
          log('FAILED: $e');
        }
        completed++;
        await _saveLibrary();
        notifyListeners();
      }
    } finally {
      running = false;
      task = _stopRequested ? 'Stopped.' : '';
      KeepAwake.stop('animation');
      if (_lifecycleLogger != null) {
        WidgetsBinding.instance.removeObserver(_lifecycleLogger!);
      }
      notifyListeners();
    }
  }

  /// v1.24.11 — bulk one-message mode (ported from Zedge v169): ONE
  /// Gemini Task message asks for one video per line; the driver
  /// answers with one video per line (by index) and each video gets
  /// its own card matched to its own prompt. Lines the Copyright
  /// Guard flags are skipped before sending (logged, no card).
  /// Lines that never got a video stay 'failed' — the card shows
  /// only the red error icon; the reason is in the generation log.
  Future<void> runBulkOneMessage(List<String> prompts) async {
    if (running || prompts.isEmpty) return;
    if (!loggedIn) {
      throw AnimationDriverException('no-login',
          'Settings-e age login koro — Animation-er jonno Settings-er '
          'Gmail diye login thakte hobe.',
          expired: true);
    }
    final sessionJson = await _accountStore.loadSession();
    if (sessionJson.trim().isEmpty) {
      throw AnimationDriverException('no-session',
          'Settings-e giye Sign in koro',
          expired: true);
    }
    final runnable = <String>[];
    for (final prompt in prompts) {
      final flags = checkAnimationPromptSafety(prompt);
      if (flags.isNotEmpty) {
        log('Skipped (Copyright Guard): $prompt — ${flags.join(', ')}');
        continue;
      }
      runnable.add(prompt);
    }
    if (runnable.isEmpty) {
      log('Bulk: no runnable lines — all were skipped by the guard.');
      return;
    }
    running = true;
    _stopRequested = false;
    total = runnable.length;
    completed = 0;
    KeepAwake.start('animation', 'Generating animations');
    _lifecycleLogger ??= _JobLifecycleLogger(this);
    WidgetsBinding.instance.addObserver(_lifecycleLogger!);
    try {
      task = 'Sending ${runnable.length} prompts in one message…';
      final videos = <AnimationVideo>[];
      for (final prompt in runnable) {
        final video = AnimationVideo(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          prompt: prompt,
          masterPrompt: buildAnimationMasterPrompt(
            userPrompt: prompt,
            style: animationStyleById(styleId),
            durationSeconds: durationSeconds,
            seamlessLoop: seamlessLoop,
          ),
          styleId: styleId,
          durationSeconds: clampAnimationDuration(durationSeconds),
          seamlessLoop: seamlessLoop,
          modelId: modelId,
          accountSlot: account.index,
          status: 'generating',
          createdAt: DateTime.now().millisecondsSinceEpoch,
        );
        videos.add(video);
        library.insert(0, video);
      }
      await _saveLibrary();
      notifyListeners();
      final combined = buildAnimationBulkMasterPrompt(
        runnable,
        style: animationStyleById(styleId),
        durationSeconds: durationSeconds,
        seamlessLoop: seamlessLoop,
      );
      List<Uint8List?> results;
      try {
        results = await _driver.generateBatch(
          masterPrompt: combined,
          sessionJson: sessionJson,
          slotIndex: account.index,
          modelId: modelId,
          count: runnable.length,
          onLog: log,
        );
      } on AnimationDriverException catch (e) {
        for (final video in videos) {
          video.status = 'failed';
          video.error = e.message;
        }
        log('FAILED: ${e.message}');
        await _saveLibrary();
        notifyListeners();
        return;
      }
      for (var i = 0; i < videos.length; i++) {
        if (_stopRequested) break;
        final video = videos[i];
        final bytes = i < results.length ? results[i] : null;
        if (bytes == null) {
          video.status = 'failed';
          video.error = 'Video ashe-ni — re-run this line.';
          log('FAILED: line ${i + 1} (${video.prompt}): no video arrived.');
          completed++;
          continue;
        }
        try {
          final dir = await _videosDir();
          final file = File(
              '${dir.path}${Platform.pathSeparator}${video.id}.mp4');
          await file.writeAsBytes(bytes);
          video.localPath = file.path;
          video.width = animationGeneratedWidth;
          video.height = animationGeneratedHeight;
          video.fps = animationFpsNative;
          await _saveLibrary();
          notifyListeners();
          await finishProcessing(video);
        } on AnimationDriverException catch (e) {
          video.status = 'failed';
          video.error = e.message;
          log('FAILED: ${e.message}');
        } catch (e) {
          video.status = 'failed';
          video.error = '$e';
          log('FAILED: $e');
        }
        completed++;
        await _saveLibrary();
        notifyListeners();
      }
      final done = videos.where((v) => v.isReady).length;
      log('One-message bulk done: $done/${videos.length} videos ready.');
    } finally {
      running = false;
      task = _stopRequested ? 'Stopped.' : '';
      KeepAwake.stop('animation');
      if (_lifecycleLogger != null) {
        WidgetsBinding.instance.removeObserver(_lifecycleLogger!);
      }
      notifyListeners();
    }
  }

  /// Post-processing of a downloaded video: upscale to exactly
  /// 1620x2880, cover frame, 60fps conversion. Re-runnable: a video
  /// whose upscale failed (e.g. no Cloudinary credentials yet) keeps
  /// its raw file and can be finished later from the gallery.
  Future<void> finishProcessing(AnimationVideo video) async {
    if (video.localPath.isEmpty ||
        !File(video.localPath).existsSync()) {
      throw Exception('Video file is missing, cannot process.');
    }
    task = 'Post-processing ${video.id}…';
    notifyListeners();
    try {
      final creds = await CredentialStore.load();
      final bytes = await File(video.localPath).readAsBytes();
      final up = await _postprocess.upscaleToSpec(
        bytes,
        creds,
        onLog: log,
      );
      final file = File(video.localPath);
      await file.writeAsBytes(up.bytes);
      video.width = animationTargetWidth;
      video.height = animationTargetHeight;
      Uint8List? coverBytes = up.coverBytes;
      if (coverBytes == null) {
        final grabbed =
            await _postprocess.captureCoverWithFfmpeg(file);
        if (grabbed != null) coverBytes = await grabbed.readAsBytes();
      }
      if (coverBytes != null) {
        final dir = await _videosDir();
        final coverFile = File(
            '${dir.path}${Platform.pathSeparator}${video.id}_cover.jpg');
        await coverFile.writeAsBytes(coverBytes);
        video.coverPath = coverFile.path;
      } else {
        log('WARNING: no cover frame could be made for ${video.id}. '
            'Upload will stay blocked until a cover exists.');
      }
      final conv = await _postprocess.convertTo60Fps(file, onLog: log);
      if (conv.converted) {
        try {
          await file.delete();
        } catch (_) {}
        video.localPath = conv.file.path;
        video.fps = animationFpsTarget;
        video.fpsConverted = true;
        video.fpsNote = '';
        log('60fps conversion done.');
      } else {
        video.fps = animationFpsNative;
        video.fpsConverted = false;
        video.fpsNote = conv.note;
        log('60fps conversion pending: ${conv.note}');
      }
      video.status = 'ready';
      video.error = '';
    } on CloudinaryApiException catch (e) {
      video.status = 'failed';
      video.error = e.message;
      log('Post-processing failed: ${e.message}');
      rethrow;
    } finally {
      task = '';
      await _saveLibrary();
      notifyListeners();
    }
  }

  Future<void> updateMeta(
    AnimationVideo video, {
    String? title,
    String? tags,
    String? description,
    String? panelType,
  }) async {
    if (title != null) video.title = title;
    if (tags != null) video.tags = tags;
    if (description != null) video.description = description;
    if (panelType != null) {
      video.panelType = normalizeVideoPanelType(panelType);
    }
    await _saveLibrary();
    notifyListeners();
  }

  /// v1.24.11 — the panel-type chip on the video card: Charging
  /// Animation (default) or Live Wallpaper. The choice rides on
  /// the video, so the next upload — single or Upload-all — files
  /// the record under it (record contentType + category). LOCKED
  /// once the video is queued (published): the panel record is
  /// already filed by then, so a late change would lie. Refusals
  /// are logged, not thrown — the chip is disabled in that state
  /// anyway.
  Future<void> setVideoPanelType(AnimationVideo video, String type) async {
    final normalized = normalizeVideoPanelType(type);
    if (video.published) {
      log('Panel type locked — video is already queued on the panel.');
      return;
    }
    if (normalized == video.panelType) return;
    video.panelType = normalized;
    await _saveLibrary();
    notifyListeners();
  }

  /// v1.24.11 — the user's manual cover pick from the picker row:
  /// [timeMs] is the timestamp (ms) of the chosen frame, -1 clears
  /// the pick back to Auto. Persisted on the video, so a re-upload
  /// uses the same pick (honoured with NO luminance gate).
  Future<void> pickCoverFrame(AnimationVideo video, int timeMs) async {
    video.pickedCoverTimeMs = timeMs;
    await _saveLibrary();
    notifyListeners();
    log(timeMs < 0
        ? 'Cover pick cleared (Auto).'
        : 'Cover frame picked at ${timeMs}ms — upload-e ei frame jabe.');
  }

  /// Publishes one ready video to [accountName]. The cover gate
  /// lives in [AnimationPublisher]: the cover is re-captured fresh
  /// at upload time (picked frame first, then the 3-4s window),
  /// and no cover at all means no upload.
  Future<void> publish(AnimationVideo video, String accountName) async {
    if (video.localPath.isEmpty ||
        !File(video.localPath).existsSync()) {
      throw Exception('Video file is missing.');
    }
    final cfg = await DistributeStore.load();
    final targets = AnimationPublisher.resolveTargets(cfg, accountName);
    if (targets.isEmpty) {
      throw Exception(
          'Configure a distribution account in Settings first.');
    }
    final account = targets.first;
    final videoBytes = await File(video.localPath).readAsBytes();
    task = 'Uploading to ${account.name}…';
    notifyListeners();
    try {
      final result = await const AnimationPublisher().publish(
        video: video,
        videoBytes: videoBytes,
        account: account,
        config: cfg,
      );
      video.thumbUrl = result.thumbUrl;
      video.published = true;
      video.dbName = account.name;
      video.firebaseKey = result.firebaseKey;
      video.status = 'published';
      await _saveLibrary();
      notifyListeners();
      log('Published to ${account.name} (key ${result.firebaseKey}).');
    } finally {
      task = '';
      notifyListeners();
    }
  }

  /// v1.24.11 — Upload-all: uploads every ready, not-yet-queued
  /// video to [accountName], one by one, each with its OWN panel
  /// type (Charging Animation by default, Live Wallpaper when
  /// picked on the card). A failure logs the reason and the queue
  /// CONTINUES with the next video. Returns how many succeeded.
  Future<int> uploadAllToPanel(String accountName) async {
    final pending = [
      for (final v in library)
        if (v.status == 'ready' && !v.published) v
    ];
    var done = 0;
    for (final v in pending) {
      try {
        await publish(v, accountName);
        done++;
      } catch (e) {
        log('Upload-all: "${v.title.isNotEmpty ? v.title : v.prompt}" '
            'hoyni — $e');
      }
    }
    log(done == pending.length
        ? 'Shob video Panel-e upload hoye geche ✓ ($done/${pending.length})'
        : '$done/${pending.length} video upload hoyeche — baki gulo '
            'hoyni, log dekho.');
    return done;
  }

  /// Deletes a video locally; when it was published, its queue entry
  /// and R2 files are removed too (best effort - a remote failure is
  /// logged, not fatal).
  Future<void> delete(AnimationVideo video) async {
    if (video.published && video.firebaseKey.isNotEmpty) {
      try {
        final cfg = await DistributeStore.load();
        final targets =
            AnimationPublisher.resolveTargets(cfg, video.dbName);
        if (targets.isNotEmpty) {
          final account = targets.first;
          final pub = RingtonePublisher();
          await pub.deleteRecord(account, cfg.queuePath, video.firebaseKey);
          if (video.fileUrl.isNotEmpty) {
            await pub.deleteFromR2(video.fileUrl, cfg.r2WorkerUrl);
          }
          if (video.thumbUrl.isNotEmpty) {
            await pub.deleteFromR2(video.thumbUrl, cfg.r2WorkerUrl);
          }
        }
      } catch (e) {
        log('Remote delete failed (local copy still removed): $e');
      }
    }
    try {
      final f = File(video.localPath);
      if (video.localPath.isNotEmpty && await f.exists()) await f.delete();
    } catch (_) {}
    try {
      final c = File(video.coverPath);
      if (video.coverPath.isNotEmpty && await c.exists()) await c.delete();
    } catch (_) {}
    library.removeWhere((v) => v.id == video.id);
    await _saveLibrary();
    notifyListeners();
  }

  /// v1.24.14 — Clear all (Gallery header): removes every video
  /// from the LOCAL gallery only. Unlike [delete], already-uploaded
  /// panel records are NOT touched: no queue entry or R2 file is
  /// removed, the records stay in the panel. Only this phone's
  /// local video + cover files go away (best effort) and the
  /// library rows are dropped. Prompts, settings and the log are
  /// untouched.
  ///
  /// v1.24.15 — the listeners are notified as soon as the in-memory
  /// library is cleared, BEFORE the disk write. The screen must show
  /// the empty gallery the moment the user confirms, not after the
  /// file lands: on a slow disk (or a stalled write) the old order
  /// left the gallery showing videos that were already gone from
  /// [library]. The save is still awaited before this returns, so
  /// callers keep the persisted-before-return guarantee.
  Future<void> clearGalleryLocal() async {
    for (final v in library) {
      try {
        final f = File(v.localPath);
        if (v.localPath.isNotEmpty && await f.exists()) await f.delete();
      } catch (_) {}
      try {
        final c = File(v.coverPath);
        if (v.coverPath.isNotEmpty && await c.exists()) await c.delete();
      } catch (_) {}
    }
    library.clear();
    notifyListeners();
    await _saveLibrary();
  }

  Future<void> saveConfig() async {
    await _saveLibrary();
  }
}

/// v1.24.11 — logs app background/foreground changes while a video
/// job runs (ported from Zedge v169: the user reported generation
/// does not progress with the screen off). The generation log then
/// shows WHEN the app went to the background and how long the driver
/// had been quiet when it came back, so a stall can be pinned on the
/// phone (battery killer) or on the headless Gemini page (paused in
/// background). Only active while [AnimationService.running] is true;
/// on return to the foreground the quiet window resets so a long
/// screen-off run is not failed for silence right after waking.
class _JobLifecycleLogger with WidgetsBindingObserver {
  _JobLifecycleLogger(this.service);
  final AnimationService service;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // inactive / hidden are transitions on the way to paused or
    // resumed — only the two real states matter.
    if (state != AppLifecycleState.resumed &&
        state != AppLifecycleState.paused) {
      return;
    }
    final resumed = state == AppLifecycleState.resumed;
    if (!service.running) return;
    final last = service._lastProgressAt;
    final quiet = last == null
        ? ''
        : ' (last progress '
            '${DateTime.now().difference(last).inSeconds}s ago)';
    if (resumed) service._lastProgressAt = DateTime.now();
    service.log(resumed
        ? 'App foreground-e firlo$quiet'
        : 'App background-e gelo (screen off / onno app)$quiet');
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../browser/chromium_browser.dart';
import '../gemini_session_manager.dart';
import '../gemini_web.dart';
import 'android_gecko_video_driver.dart';

/// Error from the Animation Studio session driver. [expired] means
/// the slot's session is dead and the user must re-sign in for that
/// slot only (in the app browser, himself - never a password).
class AnimationDriverException implements Exception {
  AnimationDriverException(this.code, this.message, {this.expired = false});
  final String code;
  final String message;
  final bool expired;
  @override
  String toString() => message;
}

/// Session-based video generation driver (v1.24.4).
///
/// How a generation runs, step by step:
/// 1. The single account's session JSON is parsed and wrapped in a
///    [GeminiWebClient] built by [GeminiSessionManager.clientFor]:
///    the saved cookies are tried first, and when Google refuses
///    them the client renews from the app browser's LIVE cookie jar
///    (the same profile Settings sign-in / "Renew sign in" uses)
///    and can fall back to running inside that browser. That
///    wiring is the v1.24.16 fix: before it, the driver built a
///    BARE client (no refreshSession, no browserFallback), so a
///    dead saved session failed at once with "session expired"
///    even while the app browser was still signed in — the user
///    saw exactly that live on 2026-11-29 ("Christmas 2027
///    charging animation", FAILED at the session check). The old
///    "no browser fallback" rule was written for the 5-slot era
///    (a fallback could silently spend ANOTHER slot's account);
///    with one account the browser profile IS that account, so
///    the rule no longer applies. A session that is dead in the
///    saved store AND in the browser still fails here with
///    `expired == true`, and the message points at Settings >
///    Renew sign in (never at the Windows app on Android).
/// 2. On desktop (Windows/Linux/macOS) the master prompt is driven
///    into the signed-in Gemini page's Task/video UI through the
///    hidden browser tab ([ChromiumBrowser.evaluateOnGeminiTab]) and
///    the driver polls the page for a finished video URL, then
///    downloads the MP4. v1.24.11: before typing, the driver picks
///    the chat model in the page's model chip (Neon default — the
///    user reports live that the Neon task shows no visible
///    watermark; Carbon is locked, so it falls back to Neon).
///    Batch one-message mode drives ONE combined prompt and polls
///    until [count] distinct video URLs have appeared. This is
///    EXPERIMENTAL and UNPROVEN live: it drives Gemini's page DOM,
///    which Google changes without notice. Every step is written to
///    the driver log so a live run shows exactly where it stopped.
/// 3. On Android the Task is driven inside the 100% INVISIBLE
///    headless GeckoSession (v1.24.17, ported from Zedge Studio
///    v2.5.102+168 — proven live there 2026-11-22): the job is
///    posted to the built-in extension, the in-page Gemini driver
///    (gemini_bridge.js) switches Task mode on, picks Neon, types
///    the prompt and reports each finished MP4 back as a
///    video_ready event, ending with video_batch_done. The browser
///    NEVER shows during generation. Same outcome shape as the
///    desktop path, so the gallery / cover / panel-upload code
///    below works unchanged.
/// No API key is used anywhere in this driver.
class AnimationDriver {
  AnimationDriver({
    http.Client? httpClient,
    GeminiWebClient Function(GeminiWebSession session)? clientFactory,
    AndroidVideoDriver? androidVideoDriver,
    bool Function()? isAndroid,
    Duration Function(int count)? androidWaitFor,
    Duration androidTimeoutSlack = const Duration(minutes: 4),
  })  : _http = httpClient ?? http.Client(),
        _clientFactory = clientFactory ?? GeminiSessionManager.clientFor,
        _androidVideoDriver = androidVideoDriver,
        _isAndroid = isAndroid ?? (() => Platform.isAndroid),
        _androidWaitFor = androidWaitFor ??
            ((count) => Duration(
                milliseconds: 360000 + (count - 1) * 300000)),
        _androidTimeoutSlack = androidTimeoutSlack;

  final http.Client _http;

  /// Builds the client a generation runs on. Production default is
  /// [GeminiSessionManager.clientFor]: saved cookies first, renewal
  /// from the app browser's live cookie jar when Google refuses
  /// them, browser fallback after that, and renewed cookies saved
  /// back to the shared store. Injected in tests so the renewal
  /// path can be exercised with a fake browser jar (no real
  /// browser, no live Google).
  final GeminiWebClient Function(GeminiWebSession session) _clientFactory;

  /// Android headless video driver (injected in tests; the real
  /// channel driver on a phone). Only used on Android.
  final AndroidVideoDriver? _androidVideoDriver;

  /// Platform gate for the Android branch (injected in tests —
  /// `flutter test` runs on Linux, so Platform.isAndroid is false
  /// there even when the Android path is under test).
  final bool Function() _isAndroid;

  /// How long the Android driver may take for [count] videos: 6
  /// minutes for the first video, +5 minutes per extra one (same
  /// window as the desktop CDP wait). Injected in tests so the
  /// timeout path runs in milliseconds.
  final Duration Function(int count) _androidWaitFor;

  /// Slack past [_androidWaitFor] before the Dart side gives up:
  /// the in-page driver's hard cap is waitMs + 3 minutes, so the
  /// page always answers first and this is only a backstop for a
  /// dead tab. Injected in tests (0 there).
  final Duration _androidTimeoutSlack;

  /// The video job currently driving on Android, if any — the Stop
  /// button cancels exactly this one.
  String? _currentVideoJobId;

  /// Stops the Android video job currently in flight (if any) so a
  /// stopped generation does not keep the in-page driver busy for
  /// the next Generate. Best effort; never throws.
  Future<void> cancelCurrentVideoJob() async {
    final jobId = _currentVideoJobId;
    if (jobId == null) return;
    try {
      await (_androidVideoDriver ?? AndroidGeckoVideoDriver())
          .cancelVideo(jobId);
    } catch (_) {}
  }

  static const taskPollTimeout = Duration(minutes: 7);

  /// Liveness check of the single account's saved session JSON.
  /// Returns (ok, message, expired, sessionJson). [sessionJson] is
  /// the session the check ENDED with: when the saved cookies were
  /// refused but the browser jar renewed them, it is the FRESH
  /// session — callers must use it (e.g. for downloads) instead of
  /// the stale input. Never throws for a dead session.
  Future<({bool ok, String message, bool expired, String sessionJson})>
      checkSession(String sessionJson) async {
    if (sessionJson.trim().isEmpty) {
      return (
        ok: false,
        message: 'Settings-e giye Sign in koro',
        expired: true,
        sessionJson: sessionJson,
      );
    }
    late final GeminiWebSession session;
    try {
      session = GeminiWebSession.parse(sessionJson);
    } catch (e) {
      return (
        ok: false,
        message: 'Saved session is not valid: $e',
        expired: true,
        sessionJson: sessionJson,
      );
    }
    if (!session.authCookies.contains('__Secure-1PSID')) {
      return (
        ok: false,
        message: 'Saved session has no Google auth cookie. Sign in again.',
        expired: true,
        sessionJson: sessionJson,
      );
    }
    // The wired client: saved cookies first, renewal from the app
    // browser's live jar when Google refuses them (v1.24.16). The
    // browser profile IS the single account, so no other account
    // can be spent here.
    final client = _clientFactory(session);
    final result = await client.test();
    return (
      ok: result.ok,
      message: result.message,
      expired: result.expired,
      sessionJson: client.session.toStorageJson(),
    );
  }

  /// Runs one video Task for [masterPrompt] with [sessionJson] and
  /// returns the downloaded MP4 bytes. Throws
  /// [AnimationDriverException] with a step-by-step reason otherwise.
  /// Progress lines go to [onLog]. [modelId] is the Gemini chat
  /// model to pick in the page before typing ('neon' default;
  /// 'carbon' is locked and falls back to Neon).
  Future<Uint8List> generate({
    required String masterPrompt,
    required String sessionJson,
    required int slotIndex,
    String modelId = 'neon',
    void Function(String line)? onLog,
  }) async {
    final bytes = await generateBatch(
      masterPrompt: masterPrompt,
      sessionJson: sessionJson,
      slotIndex: slotIndex,
      modelId: modelId,
      count: 1,
      onLog: onLog,
    );
    final single = bytes.single;
    if (single == null) {
      throw AnimationDriverException('download-empty',
          'The video downloaded as 0 bytes. Try again.');
    }
    return single;
  }

  /// Runs ONE combined Task message asking Gemini for [count] videos
  /// and returns the downloaded MP4 bytes, aligned with the prompt
  /// order (index 0 = Video 1). A slot is null when that video never
  /// arrived or its download failed — the caller marks that line
  /// failed and keeps the ones that did arrive. Throws
  /// [AnimationDriverException] only when NO video arrived at all.
  Future<List<Uint8List?>> generateBatch({
    required String masterPrompt,
    required String sessionJson,
    required int slotIndex,
    String modelId = 'neon',
    required int count,
    void Function(String line)? onLog,
  }) async {
    void log(String line) => onLog?.call(line);
    final model = modelId == 'carbon' ? 'neon' : modelId;
    if (model != modelId) {
      log('Carbon is locked in the Gemini picker — using Neon instead.');
    }
    // [slotIndex] is kept for callers (always 1, the single
    // account) but never shown: there is no "Account 1" any more.
    log('Checking saved Gemini session…');
    final check = await checkSession(sessionJson);
    if (!check.ok) {
      throw AnimationDriverException(
          'session-expired', check.message,
          expired: true);
    }
    log('Session alive. ${check.message}');
    // The check may have renewed the cookies from the browser jar:
    // downloads must use the FRESH session, not the stale input.
    final effectiveSessionJson = check.sessionJson;
    // v1.24.17 — Android drives the Task in the headless Gecko tab
    // (same outcome shape as the desktop path below, so the shared
    // tail — partial handling, downloads, padding — is identical).
    final Map<String, dynamic> outcome;
    if (_isAndroid()) {
      outcome = await _driveTaskOnAndroid(
        masterPrompt,
        log,
        modelId: model,
        count: count < 1 ? 1 : count,
      );
    } else {
      log('Opening the hidden signed-in Gemini tab…');
      outcome = await _driveTaskInBrowser(
        masterPrompt,
        log,
        modelId: model,
        count: count < 1 ? 1 : count,
      );
    }
    // 'partial-timeout' still carries the videos that DID arrive —
    // download those instead of throwing them away.
    final partial = outcome['step'] == 'partial-timeout';
    if (outcome['ok'] != true && !partial) {
      throw AnimationDriverException(
        'task-${outcome['step']}',
        'Video Task stopped at step "${outcome['step']}": '
        '${outcome['detail']}',
      );
    }
    if (partial) log('${outcome['detail']}');
    final urls = (outcome['videoUrls'] as List?)
            ?.map((u) => u.toString())
            .where((u) => u.isNotEmpty)
            .toList() ??
        [];
    if (urls.isEmpty) {
      final single = (outcome['videoUrl'] ?? '').toString();
      if (single.isNotEmpty) urls.add(single);
    }
    if (urls.isEmpty) {
      throw AnimationDriverException('task-no-url',
          'Gemini reported the video done but gave no download URL.');
    }
    if (urls.length < count) {
      log('Only ${urls.length} of $count videos arrived before the '
          'wait ran out — downloading those, the rest stay failed.');
    }
    final out = <Uint8List?>[];
    for (var i = 0; i < urls.length; i++) {
      log('Video ${i + 1}/$count ready, downloading MP4…');
      try {
        final bytes = await _downloadVideo(urls[i], effectiveSessionJson);
        if (bytes.isEmpty) {
          log('Video ${i + 1} downloaded as 0 bytes — kept as failed.');
          out.add(null);
          continue;
        }
        log('Downloaded ${(bytes.length / (1024 * 1024)).toStringAsFixed(1)} MB.');
        out.add(bytes);
      } catch (e) {
        log('Video ${i + 1} download failed ($e) — kept as failed.');
        out.add(null);
      }
    }
    // Pad to [count] so the caller can match by index.
    while (out.length < count) {
      out.add(null);
    }
    return out;
  }

  /// Drives the Task prompt into the headless Gemini tab on Android
  /// (v1.24.17) and waits for the finished video URLs ([count] of
  /// them for a one-message batch). Returns the same outcome map as
  /// [_driveTaskInBrowser] ({ok, step, detail, videoUrl,
  /// videoUrls}) — a video_ready whose URL is a blob: arrives here
  /// as a data: URL (the page inlines it); [_downloadVideo]
  /// decodes those instead of fetching them.
  ///
  /// The wait is the same window as the desktop path (6 minutes
  /// for the first video, +5 minutes per extra one) plus slack
  /// ([_androidTimeoutSlack], 4 minutes in production): the in-page
  /// driver answers first (its own soft deadline is [waitMs], hard
  /// cap +3 minutes), so a Dart timeout here means the page never
  /// answered at all — the job is cancelled on timeout so the
  /// in-page driver does not stay busy for the next Generate.
  Future<Map<String, dynamic>> _driveTaskOnAndroid(
    String masterPrompt,
    void Function(String line) log, {
    String modelId = 'neon',
    int count = 1,
  }) async {
    final driver = _androidVideoDriver ?? AndroidGeckoVideoDriver();
    final waitMs = _androidWaitFor(count).inMilliseconds;
    var jobId = 'mj_${DateTime.now().millisecondsSinceEpoch}_$count';
    // v1.24.33 — the hidden tab may still show the pre-sign-in
    // login page (opened before the sign-in/renewal), so the job
    // fails at step 'opening' even though the stored session is
    // alive (it passed checkSession above). Reload the tab ONCE and
    // re-post the same job; only if the reloaded page still shows
    // sign-in does the job fail with the sign-in error. One retry
    // only — a second opening failure is the real sign-in wall,
    // not a stale tab.
    var outcome = await _driveTaskOnAndroidAttempt(
      driver,
      masterPrompt,
      log,
      jobId,
      modelId: modelId,
      count: count,
      waitMs: waitMs,
    );
    if (outcome['ok'] != true && outcome['step'] == 'opening') {
      log('Tab-e sign-in page dekha jacche — tab reload kore abar '
          'try korchi…');
      final reloaded = await driver.reloadGeminiTab();
      if (reloaded) {
        jobId =
            'mj_${DateTime.now().millisecondsSinceEpoch}_${count}_retry';
        outcome = await _driveTaskOnAndroidAttempt(
          driver,
          masterPrompt,
          log,
          jobId,
          modelId: modelId,
          count: count,
          waitMs: waitMs,
        );
      } else {
        log('Tab reload hoyni — ager error-ei thamchi.');
      }
    }
    return outcome;
  }

  /// One posting of a video job to the headless tab, waiting for
  /// its outcome. Extracted from [_driveTaskOnAndroid] so the
  /// v1.24.33 stale-tab retry can run the same attempt twice.
  Future<Map<String, dynamic>> _driveTaskOnAndroidAttempt(
    AndroidVideoDriver driver,
    String masterPrompt,
    void Function(String line) log,
    String jobId, {
    String modelId = 'neon',
    int count = 1,
    required int waitMs,
  }) async {
    _currentVideoJobId = jobId;
    final urls = <String>[];
    String? errorStep;
    String errorDetail = '';
    var batchDone = false;
    final done = Completer<void>();
    late final StreamSubscription sub;
    void finish() {
      if (!done.isCompleted) done.complete();
    }

    sub = driver.events.listen((ev) {
      if (ev.jobId != jobId) return;
      switch (ev.action) {
        case 'video_progress':
          final phase = (ev.data['phase'] ?? '').toString();
          final message = (ev.data['message'] ?? '').toString();
          log('Driver: $phase${message.isEmpty ? '' : ' — $message'}');
        case 'video_ready':
          final url = (ev.data['url'] ?? '').toString();
          final dataUrl = (ev.data['dataUrl'] ?? '').toString();
          final found = dataUrl.isNotEmpty ? dataUrl : url;
          if (found.isEmpty) break;
          final index = ev.data['index'] is int
              ? ev.data['index'] as int
              : urls.length;
          while (urls.length <= index) {
            urls.add('');
          }
          urls[index] = found;
          log('Video ${index + 1}/$count ready.');
          if (count == 1) finish();
        case 'video_batch_done':
          batchDone = true;
          finish();
        case 'video_error':
          errorStep = (ev.data['step'] ?? 'error').toString();
          errorDetail = (ev.data['message'] ?? '').toString();
          final buttons = (ev.data['buttons'] ?? '').toString();
          if (buttons.isNotEmpty) {
            errorDetail = '$errorDetail Page-e ja chilo: $buttons';
          }
          finish();
      }
    });
    try {
      log('Driving the Task in the hidden Gemini tab (Android)…');
      final posted = await driver.startVideoHeadless(
        prompt: masterPrompt,
        modelId: modelId,
        jobId: jobId,
        count: count,
        waitMs: waitMs,
      );
      if (!posted) {
        log('Video job queued — headless tab still loading…');
      }
      await done.future.timeout(
        Duration(milliseconds: waitMs) + _androidTimeoutSlack,
        onTimeout: () {
          // The page never answered (tab never connected, or the
          // driver died silently) — cancel so the next Generate
          // does not hit the in-page driver's busy guard.
          unawaited(driver.cancelVideo(jobId));
        },
      );
    } finally {
      await sub.cancel();
      _currentVideoJobId = null;
    }
    final found = urls.where((u) => u.isNotEmpty).toList();
    if (errorStep != null) {
      return {
        'ok': false,
        'step': errorStep,
        'detail': errorDetail,
        'videoUrl': '',
        'videoUrls': <String>[],
      };
    }
    if (batchDone || found.length >= count) {
      return {
        'ok': found.isNotEmpty,
        'step': found.length >= count ? 'done' : 'partial-timeout',
        'detail': found.length >= count
            ? ''
            : 'Only ${found.length} of $count videos arrived before '
                'the turn ended.',
        'videoUrl': found.isNotEmpty ? found.first : '',
        'videoUrls': found,
      };
    }
    return {
      'ok': found.isNotEmpty,
      'step': found.isNotEmpty ? 'partial-timeout' : 'timeout',
      'detail': found.isNotEmpty
          ? 'Only ${found.length} of $count videos arrived within '
              '${Duration(milliseconds: waitMs).inMinutes} minutes.'
          : 'No finished video appeared within '
              '${Duration(milliseconds: waitMs).inMinutes} minutes.',
      'videoUrl': found.isNotEmpty ? found.first : '',
      'videoUrls': found,
    };
  }

  /// Drives the Task prompt into the hidden Gemini tab and polls for
  /// finished video URLs ([count] of them for a one-message batch).
  /// Returns the parsed outcome map.
  Future<Map<String, dynamic>> _driveTaskInBrowser(
    String masterPrompt,
    void Function(String line) log, {
    String modelId = 'neon',
    int count = 1,
  }) async {
    final promptJson = jsonEncode(masterPrompt);
    final modelJson = jsonEncode(modelId);
    // The wait: 6 minutes for the first video, +5 minutes per extra
    // one. The CDP evaluate timeout covers the same window plus a
    // minute of slack.
    final waitMs = 360000 + (count - 1) * 300000;
    final evalTimeout = Duration(minutes: 7 + 5 * (count - 1));
    // Fresh, defensive DOM driver written for this app. Gemini's page
    // changes without notice, so every step reports itself and any
    // miss fails with the step name instead of hanging.
    //
    // Model step (v1.24.11, ported from Zedge's windows driver):
    // the composer's model chip is a short button whose text starts
    // with a model word (Auto / Hydrogen / Neon / Carbon), level
    // with the prompt box. Pick the wanted model before typing.
    final script = '''
(async () => {
  const sleep = (ms) => new Promise(r => setTimeout(r, ms));
  const out = {ok:false, step:'start', detail:'', videoUrl:'', videoUrls:[]};
  const PROMPT = $promptJson;
  const MODEL_ID = $modelJson;
  const WANT = $waitMs;
  const COUNT = $count;
  const MODEL_TEXTS = {
    auto: ['Auto'],
    hydrogen: ['Hydrogen', 'Everyday help'],
    neon: ['Neon', 'Deeper analysis'],
    carbon: ['Carbon', 'Code & complex work'],
  };
  const MODEL_WORDS = ['auto', 'hydrogen', 'neon', 'carbon'];
  const norm = (s) => (s || '').replace(/\\s+/g, ' ').trim().toLowerCase();
  const flat = (el) => ((el.textContent || '')).replace(/\\s+/g, ' ').trim();
  const visible = (el) => {
    try {
      const r = el.getBoundingClientRect();
      if (!r || r.width === 0 || r.height === 0) return false;
      const s = getComputedStyle(el);
      return s.visibility !== 'hidden' && s.display !== 'none';
    } catch (e) { return false; }
  };
  const btns = () => [...document.querySelectorAll('button, [role="button"]')].filter(visible);
  try {
    if (!location.hostname.includes('gemini.google.com')) {
      out.step = 'not-on-gemini';
      out.detail = 'Hidden tab is not on gemini.google.com (' + location.href + ')';
      return JSON.stringify(out);
    }
    // --- model chip: pick MODEL_ID before typing (Neon default) ---
    const lastEditor = () => {
      const eds = [...document.querySelectorAll('div[contenteditable="true"], textarea')].filter(visible);
      return eds.length ? eds[eds.length - 1] : null;
    };
    const modelChip = () => {
      const ed = lastEditor();
      const er = ed ? ed.getBoundingClientRect() : null;
      const cands = btns().filter((b) => {
        if (b.closest('[role="menu"], [role="listbox"]')) return false;
        const t = norm(flat(b));
        return t.length > 0 && t.length <= 40 && !/^automat/.test(t)
          && MODEL_WORDS.some((w) => t === w || t.startsWith(w));
      });
      if (!cands.length) return null;
      if (er) {
        const near = cands.filter((b) => {
          const r = b.getBoundingClientRect();
          return Math.abs((r.top + r.height / 2) - (er.top + er.height / 2)) < 160;
        });
        return near.length ? near[near.length - 1] : null;
      }
      return cands[cands.length - 1];
    };
    const chipHas = (chip) => {
      const t = norm(flat(chip));
      return (MODEL_TEXTS[MODEL_ID] || [MODEL_ID]).some((x) => t.includes(norm(x)));
    };
    const ensureModel = async () => {
      try {
        const texts = (MODEL_TEXTS[MODEL_ID] || [MODEL_ID]).map(norm);
        let chip = null;
        for (let i = 0; i < 10 && !chip; i++) { chip = modelChip(); if (!chip) await sleep(500); }
        if (!chip) return 'nochip';
        if (chipHas(chip)) return 'ok';
        for (let attempt = 0; attempt < 2; attempt++) {
          chip = modelChip() || chip;
          chip.click();
          let opt = null;
          const end = Date.now() + 4000;
          while (Date.now() < end && !opt) {
            await sleep(300);
            opt = [...document.querySelectorAll('[role="menuitem"], [role="menuitemradio"], [role="option"], [role="radio"], li, button, [role="button"]')]
              .filter(visible)
              .filter((el) => el !== chip && !chip.contains(el) && !el.contains(chip))
              .find((el) => {
                const t = norm(flat(el));
                return t.length > 0 && t.length <= 120 && texts.some((x) => t.includes(x));
              }) || null;
          }
          if (!opt) { try { chip.click(); } catch (e) {} await sleep(300); continue; }
          opt.click();
          await sleep(700);
          const now = modelChip();
          if (now && chipHas(now)) return 'ok';
        }
        return 'fail';
      } catch (e) { return 'fail'; }
    };
    const modelResult = await ensureModel();
    if (modelResult === 'fail') {
      out.step = 'model-select';
      out.detail = 'Could not pick the ' + MODEL_ID + ' model in the Gemini picker - the page layout may have changed.';
      return JSON.stringify(out);
    }
    const composer = document.querySelector('div[contenteditable="true"][role="textbox"]')
      || document.querySelector('div[contenteditable="true"]')
      || document.querySelector('textarea');
    if (!composer) {
      out.step = 'no-composer';
      out.detail = 'Prompt box not found - the Gemini page layout may have changed.';
      return JSON.stringify(out);
    }
    composer.focus();
    if (composer.tagName === 'TEXTAREA') { composer.value = PROMPT; }
    else { composer.textContent = PROMPT; }
    composer.dispatchEvent(new Event('input', {bubbles:true}));
    composer.dispatchEvent(new Event('change', {bubbles:true}));
    await sleep(800);
    const allBtns = [...document.querySelectorAll('button')];
    const videoBtn = allBtns.find(b => /video/i.test(b.getAttribute('aria-label') || '')
      || /create videos?/i.test(b.textContent || ''));
    if (!videoBtn) {
      out.step = 'no-video-tool';
      out.detail = 'No Video tool button found on the page - video may not be offered for this account.';
      return JSON.stringify(out);
    }
    videoBtn.click();
    await sleep(1200);
    const send = allBtns.find(b => /send/i.test(b.getAttribute('aria-label') || ''))
      || document.querySelector('[data-test-id="send-button"]');
    if (!send) {
      out.step = 'no-send';
      out.detail = 'Send button not found after typing the prompt.';
      return JSON.stringify(out);
    }
    send.click();
    out.step = 'generating';
    const found = new Set();
    const collect = () => {
      const vids = [...document.querySelectorAll('video')].filter(v => v.currentSrc || v.src);
      for (const v of vids) {
        const u = v.currentSrc || v.src;
        if (u && !u.startsWith('blob:')) found.add(u);
      }
      const links = [...document.querySelectorAll('a[download], a[href\$=".mp4"]')];
      for (const a of links) { if (a.href) found.add(a.href); }
    };
    const deadline = Date.now() + WANT;
    while (Date.now() < deadline) {
      await sleep(5000);
      collect();
      if (found.size >= COUNT) {
        out.ok = true; out.step = 'done';
        out.videoUrls = [...found].slice(0, COUNT);
        out.videoUrl = out.videoUrls[0];
        return JSON.stringify(out);
      }
      if (found.size > 0) {
        out.step = 'waiting-more-videos';
        out.detail = found.size + ' of ' + COUNT + ' videos ready so far.';
      } else {
        out.step = 'waiting-video-src';
        out.detail = 'Video element found but no downloadable URL yet.';
      }
    }
    if (found.size > 0) {
      out.step = 'partial-timeout';
      out.detail = found.size + ' of ' + COUNT + ' videos appeared within the wait.';
      out.videoUrls = [...found];
      out.videoUrl = out.videoUrls[0];
      return JSON.stringify(out);
    }
    out.step = 'timeout';
    out.detail = 'No finished video appeared within ' + Math.round(WANT / 60000) + ' minutes.';
    return JSON.stringify(out);
  } catch (e) {
    out.step = 'error';
    out.detail = String(e && e.message || e);
    return JSON.stringify(out);
  }
})()''';
    log('Typing the Task prompt into the Gemini page…');
    final raw = await ChromiumBrowser.evaluateOnGeminiTab(
      script,
      timeout: evalTimeout,
    );
    if (raw == null) {
      return {
        'ok': false,
        'step': 'no-browser',
        'detail': 'No desktop browser is available for the hidden tab.',
        'videoUrl': '',
        'videoUrls': <String>[],
      };
    }
    try {
      final map = jsonDecode(raw.toString()) as Map<String, dynamic>;
      log('Driver step: ${map['step']}');
      return map;
    } catch (_) {
      return {
        'ok': false,
        'step': 'bad-driver-result',
        'detail': 'Driver returned an unreadable result.',
        'videoUrl': '',
        'videoUrls': <String>[],
      };
    }
  }

  /// Downloads the finished MP4. Signed googlevideo URLs usually
  /// work without auth; the session cookies are sent as well.
  /// A data: URL (Android blob: video, inlined by the page as
  /// base64) is decoded directly instead of fetched.
  Future<Uint8List> _downloadVideo(String url, String sessionJson) async {
    if (url.startsWith('data:')) {
      final comma = url.indexOf(',');
      if (comma < 0) {
        throw AnimationDriverException('download-empty',
            'The video downloaded as 0 bytes. Try again.');
      }
      final bytes = base64Decode(url.substring(comma + 1));
      if (bytes.isEmpty) {
        throw AnimationDriverException('download-empty',
            'The video downloaded as 0 bytes. Try again.');
      }
      return bytes;
    }
    final headers = <String, String>{};
    try {
      final session = GeminiWebSession.parse(sessionJson);
      final cookie = session.cookieHeader;
      if (cookie.isNotEmpty) headers['Cookie'] = cookie;
    } catch (_) {}
    final resp = await _http
        .get(Uri.parse(url), headers: headers)
        .timeout(const Duration(minutes: 5));
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw AnimationDriverException('download-http',
          'Video download failed (HTTP ${resp.statusCode}).');
    }
    return resp.bodyBytes;
  }
}

import 'dart:convert';

import 'package:flutter/services.dart';

import '../android_gecko.dart';
import '../browser/gecko_prompt_browser.dart';

/// The Android headless Gecko video driver, Dart side (v1.24.17).
///
/// Thin channel wrapper over the ported Kotlin bridge
/// (GeckoBridge.browserVideoHeadless / browserVideoCancel): it hands
/// a Task job to the in-page Gemini driver and the answers come back
/// as [GeckoVideoEvent]s on the shared 'ais/gecko' channel (the
/// 'browserRequest' / 'q' wrapper, parsed by GeckoPromptBrowser).
/// Fire-and-forget — the job's progress, ready videos, batch end
/// and errors arrive through [events], never through the start call.
///
/// The orchestration (wait for [count] videos, timeout, outcome
/// map) lives in [AnimationDriver] so it can be tested with a fake
/// driver; this class only talks to the channel.
abstract class AndroidVideoDriver {
  /// Hands the job to the headless tab. Returns true when Kotlin
  /// posted it to the extension port at once, false when it was
  /// queued (tab still loading) or the call failed — the job may
  /// still arrive; the caller keeps waiting for events.
  Future<bool> startVideoHeadless({
    required String prompt,
    required String modelId,
    required String jobId,
    required int count,
    required int waitMs,
  });

  /// Drops a video job (waiting list + the in-page driver's
  /// running job). Best effort; never throws.
  Future<void> cancelVideo(String jobId);

  /// Video-driver events (video_progress / video_ready /
  /// video_batch_done / video_error), all jobs. The caller filters
  /// by jobId.
  Stream<GeckoVideoEvent> get events;
}

/// Production video driver: the real 'ais/gecko' channel.
class AndroidGeckoVideoDriver implements AndroidVideoDriver {
  static const _ch = MethodChannel('ais/gecko');

  @override
  Stream<GeckoVideoEvent> get events =>
      // Touching .instance installs the channel's MethodCallHandler
      // (GeckoPromptBrowser owns it) so the events actually arrive.
      GeckoPromptBrowser.instance.videoEvents;

  @override
  Future<bool> startVideoHeadless({
    required String prompt,
    required String modelId,
    required String jobId,
    required int count,
    required int waitMs,
  }) async {
    try {
      final posted = await _ch.invokeMethod<bool>(
          'browserVideoHeadless',
          jsonEncode({
            'prompt': prompt,
            'model': modelId,
            'jobId': jobId,
            'count': count,
            'waitMs': waitMs,
          }));
      return posted ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> cancelVideo(String jobId) async {
    try {
      await _ch.invokeMethod('browserVideoCancel', jobId);
    } catch (_) {}
  }
}

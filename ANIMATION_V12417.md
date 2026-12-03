# ANIMATION v1.24.17 — Android Task driver (phone generation)

**Version:** 1.24.17+79 · **Date:** 2026-11-29
**Order:** user's voice answer 2026-11-29 04:44 — "Ha, phone-er Task driver-ta banao".

## What changed

Before this version, `AnimationDriver.generateBatch` threw
`driver-unavailable-android` on Android: "the built-in browser has no
script channel into the Gemini tab." Generation only worked on the
Windows desktop app. v1.24.17 ports Zedge Studio's headless Gecko Task
driver (proven live there 2026-11-22 ~15:27, "Animation ready ✓") into
MJ STUDIO, so videos now generate **on his phone** — no PC needed.

The `driver-unavailable-android` throw is gone. The Android branch of
`generateBatch` now calls `_driveTaskOnAndroid`, which returns the
**same outcome shape** as the desktop `_driveTaskInBrowser` path
(`ok` / `step` / `detail` / `videoUrls`), so the gallery, cover,
metadata and panel-upload code work unchanged. Single (`generate`,
count 1) and bulk one-message (`runBulkOneMessage`, count > 1) both go
through `generateBatch` and both use the new driver.

## What was ported from where

Reference: Zedge Studio v2.5.102+167, `~/workspace/gemini-hd-studio-flutter/`.

| MJ file | Ported from (Zedge) | What |
|---|---|---|
| `android_native/assets/ais_cookies/gemini_bridge.js` (video driver merged in) | `android/app/src/main/assets/ais_cookies/content.js`, video-driver IIFE ~lines 641–1400 | Task-mode driver: model pick (Neon, Carbon falls back to Neon), type the prompt, prove it left the box, wait loop, keyframe follow-up (max 2), MP4 file-chip click incl. truncated names, `blob:` → dataUrl (≤ 25 MB), `video_ready` once per job |
| `android_native/assets/ais_cookies/background.js` (`pendingVideo` queue, `video` / `videoCancel` routing, `q` forwarding) | `android/app/src/main/assets/ais_cookies/background.js` | `video` → first Gemini tab, else queued 240 s max; `videoCancel` drops a queued job + notifies all Gemini tabs; pending job delivered when a Gemini tab connects |
| `android_native/kotlin/GeckoBridge.kt` (`browserVideoHeadless`, `sendVideoJob`, `browserVideoCancel`, onConnect flush) | `android/app/src/main/kotlin/com/geminihd/studio/GeckoBridge.kt` (663 lines) | Headless video session: `ensureGeminiTab` then post the job, or queue it in `videoWaitingForPort` (240 s max age, cancelled jobs skipped); `onMessage` "q" path already forwarded to Dart, unchanged |
| `android_native/kotlin/MainActivity.kt` (two new method cases) | Zedge's `MainActivity` video cases | `browserVideoHeadless` / `browserVideoCancel` on the `ais/gecko` channel |
| `lib/android_gecko.dart` (`GeckoVideoEvent`, `fromEntry`) + `lib/browser/gecko_prompt_browser.dart` (`videoEvents` stream) | `lib/gecko_browser.dart` (`GeckoBrowserRequest`, `browserRequest` events) | `video_*` actions are parsed into `GeckoVideoEvent` and routed to the video stream — never into the picture stream (before this, a video event would have leaked in as an empty-image request) |
| `lib/animation/android_gecko_video_driver.dart` (new) | `lib/gecko_browser.dart` `startVideoHeadless` ~line 218 | `AndroidVideoDriver` abstract + `AndroidGeckoVideoDriver` channel wrapper (`startVideoHeadless` / `cancelVideo` / `events`); touching `GeckoPromptBrowser.instance` installs the handler |
| `lib/animation/animation_driver.dart` (Android branch, `_driveTaskOnAndroid`, `cancelCurrentVideoJob`, data-URL download) | `lib/animation_engine.dart` `start()` ~line 584, `startBulk()` ~1046, `handleRequest()` ~1247, `_finishReady()` ~1351 | Session check (v1.24.16 wiring) → headless Gecko drive → collect URLs by index → download (base64 data URLs decoded, no HTTP fetch for those) |
| `lib/animation/animation_service.dart` (`stop()`) | — | Stop now also cancels the in-page video job (fire-and-forget) |

## Channel / message flow

```
AnimationService.run / runBulkOneMessage
  → AnimationDriver.generateBatch
    → checkSession (shared gemini_web_session, v1.24.16 renewal)
    → _driveTaskOnAndroid(masterPrompt, modelId, count)
      → AndroidGeckoVideoDriver.startVideoHeadless
        → MethodChannel 'ais/gecko' / 'browserVideoHeadless'
          {prompt, model, jobId: 'mj_<ms>_<count>', count, waitMs}
          → GeckoBridge.browserVideoHeadless
            → ensureGeminiTab (headless GeckoSession, kept alive)
            → sendVideoJob → native port "ais" → extension background.js
              → 'ais-gemini' port → gemini_bridge.js in the Gemini tab
                → types the Task prompt, waits, clicks the MP4 chip
              ← video_progress {phase} / video_ready {index, url|dataUrl}
                / video_error {step, detail} / video_batch_done {found, want}
            ← onMessage "q" → Dart browserRequest → videoEvents stream
      → driver collects URLs by index, downloads bytes
      → outcome {ok, step, detail, videoUrls} → gallery / cover / panel
```

Job IDs are `mj_<milliseconds>_<count>`; the driver ignores events for
any other jobId. The driver log records every step (progress phases,
ready/error/batch-done, timeout) so a live run shows exactly where it
stopped.

## Headless guarantee (standing order)

No Activity is ever started for video — only a headless GeckoSession
(`ensureGeminiTab`). The browser stays hidden and **never shows** during
generation. The visible `GeckoBrowserActivity` is not used for video.

## What still differs from Zedge (MJ-only by design)

- **Bulk one-message mode:** the job carries `count` (bulk = N videos
  in ONE Task turn). The in-page driver answers one `video_ready` per
  video with its `index`, then `video_batch_done {found, want}`.
  Zedge has no `video_batch_done` — its bulk is sequential single jobs
  via `startBulk()` → `start()`. MJ's bulk is one message, one turn.
- **`waitMs`:** the job carries a soft deadline so the in-page wait and
  the app wait agree (in-page hard cap = soft + 3 min; Dart timeout =
  waitMs + 4 min slack). Zedge has no shared deadline.
- **Cancel answers:** a cancelled job answers `video_error`
  {step: 'cancelled'} so Dart returns at once (Zedge stays silent on
  cancel; MJ's Stop button needs the answer). On a Dart timeout the job
  is cancelled, so the next Generate does not hit the in-page busy guard.
- **Multi-chip clicking:** the in-page driver clicks EVERY new MP4 chip
  once (multi-video turns), tracking clicked stems in the seen sets.
  Zedge clicks the first new chip only.
- **No backend route:** Zedge's backend-first route (`task_backend.dart`,
  PageBackendTransport) is NOT ported. MJ's desktop driver has no
  backend either; the Android path is session-check → headless Gecko
  driver. No API key anywhere.
- **No second extension:** the video driver is merged INTO MJ's existing
  `gemini_bridge.js` on the same `ais-gemini` port (guarded by
  `window.__mjVideoInstalled`). A second content script connecting as
  "ais-gemini" would recreate Zedge's v151 bug (job delivered to a port
  that ignores it — background.js routes to the first Gemini tab).
  MJ keeps its own EXT_ID `ais-cookies@mjstudio`.
- **No cover-capture port:** cover frames still come from the downloaded
  MP4 on the Dart side (v1.24.11–v1.24.14 logic, unchanged).

## Standing rules (unchanged)

- Neon default, Task mode mandatory, Carbon locked (falls back to Neon).
  Style / duration come from the existing dropdowns; the driver only
  drives what the screen already picked.
- Session from the shared `gemini_web_session` key (v1.24.15/16 wiring
  untouched). Sign-in lives ONLY in Settings — no new sign-in UI.
- No API key, no paid route.
- **Zero-watermark rule stands:** the first live test must check the
  MP4's bottom-right corner. If a watermark IS there, the v1.24.5
  removal rule applies — the live test decides, not this build.

## Verification

- `flutter analyze`: **0 errors**, 2 pre-existing warnings, 79 issues
  (baseline v1.24.16 restored exactly).
- `flutter test`: **155 pass / 5 fail / 14 skipped**. The 5 failures are
  the same pre-existing ones by name (`gemini_auth_recovery_test`,
  `gemini_fallback_regression_test`, `gemini_image_fast_test`,
  `ringtone_screen_smoke_test`, `widget_test`). 12 new tests in
  `test/animation_android_driver_test.dart`, all passing: single video
  (session → driver → URL → bytes), other-jobId events ignored,
  `video_error` → `task-<step>`, bulk count=2 in order, partial batch
  (1 of 2 → one video + one null), no-video timeout + job cancelled,
  blob dataUrl decoded with no HTTP fetch, `posted==false` still
  completes, `cancelCurrentVideoJob`, `GeckoVideoEvent.fromEntry` ×2,
  platform-message routing (video `browserRequest` → `videoEvents`,
  never the picture stream).
- Test note: the routing test is a plain `test` (real async), not
  `testWidgets` — `handlePlatformMessage` never completes inside the
  fake-async zone.
- Screenshots: `~/workspace/mj-studio-logo/animation_v12417_top_dark.png`
  and `..._light.png` (fresh golden rig, header + Create card only, no
  Gallery; rig deleted after use). The screen itself is unchanged in
  this version — the shots only prove it still renders.

## NOT live-tested

Kotlin CI is the first real compile. First live test, **on his phone**:
one short Neon video — the driver log will show where it stops, and the
MP4's bottom-right corner must be checked for a watermark. The existing
image-to-prompt Gecko flows (signIn / refresh / geminiFetch / stable
audio) are untouched by this port, but they share the same bridge, so
the first live run should also confirm image generation still works.

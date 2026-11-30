# Animation Studio returns — v1.24.11 (2026-11-28)

> v1.24.12: the 5-slot accounts card is gone — see
> `ANIMATION_V12412.md`. The Settings Gmail is now the only account.

Animation Studio is back after its v1.24.5 removal. Base: the
v1.24.4 section, restored verbatim and re-wired into the current
v1.24.10 tree (Home card + toolbar movie icon), then upgraded with
the Zedge v168 deltas, adapted to MJ — not copied.

## Why it is back — the Neon watermark claim

- The v1.24.5 removal happened because Veo videos were thought to
  always carry a visible watermark, and the user's rule is ZERO
  visible watermark on thumbnail or video.
- The user has now ordered the section back twice, and reports live
  that **selecting the Neon task shows NO visible watermark**
  ("neon task select korle watermask ase na dekci ami").
- So: Animation Studio returns with **Neon as the default model**
  (model picker: Auto / Hydrogen / Neon / Carbon locked).
- **No watermark-removal, cropping, or covering code was added.**
  Nothing in this build changes watermark behaviour — the claim is
  the user's live observation, recorded here, not a mechanism.
- **First live test: one short Neon video, checking the bottom-right
  corner of the actual MP4 for a watermark.** If a watermark IS
  there, the v1.24.5 rule applies again and the section goes.

## What was ported from v1.24.4 (restored)

- `lib/animation/` (7 files) + `lib/screens/animation_screen.dart`
  + 3 animation tests.
- Session route, no API key: generation runs on the signed-in Gemini
  web session of the active account slot (1–5). Task mode mandatory.
  Carbon locked. Portrait 9:16 locked, final size 1620x2880, 60fps
  target (24fps native + ffmpeg `minterpolate` attempt; the card
  never claims 60fps for an unconverted file). Seamless loop default
  ON. Durations 4/6/8s, default 8s. Cover frame, per-video panel
  type, AI metadata + R2/Firebase panel upload, Error/Generation
  log, Copyright Guard (RingtonePolicy, ~340 protected names).
- Home wiring exactly as v1.24.4: toolbar movie icon after Batch
  Sets, Animation Studio card under the Generate button.

## Zedge v168 deltas ported (adapted to MJ)

1. **Bulk one-message mode** — "Ek message-e shob prompt" switch
   (only when >1 line). One Gemini Task message asks for all bulk
   lines; the driver answers per video with its index; each video
   gets its own card matched to its prompt. Per-line mode stays the
   default/safe option. A video that never arrives is marked failed
   ("Video ashe-ni — re-run this line.") and the queue continues.
2. **Save to Gallery** — Android only (MediaStore, `Movies/MJ
   STUDIO`), via the `com.mjstudio.mj_studio/media` MethodChannel
   in MainActivity. Disabled with a reason elsewhere.
3. **Job lifecycle logger** — app background/foreground changes
   while a video job runs are written into the Generation log
   (diagnoses screen-off stalls).
4. **Local preview frame** — one real frame captured from the local
   MP4 per video card, one at a time, before any panel upload gives
   a thumbUrl. Failing capture leaves the play mark.
5. **Failed bulk lines** — only the red error icon on the card; the
   reason stays in the Generation log.
6. **Panel upload refinements** (Zedge v158/v159/v166/v168) — see
   below.

## Panel upload — per-video type + cover guarantee

Base flow (unchanged from v1.24.4, verified against current
`distribute.dart`): MP4 + cover JPG to R2 via `uploadFileToR2`,
then a Firebase queue record via `pushToDatabase` with
`isVideo: true`, `contentType` + `category` = the video's panel
type, `thumbUrl`, `status: 'queued'`.

### Per-video panel type (v1.24.11)

- Each video card has **Panel:** chips — **Charging Animation**
  (default) / **Live Wallpaper**. The choice rides on the video
  (`AnimationVideo.panelType`, normalised by
  `normalizeVideoPanelType`), so the next upload files the record
  under it (record `contentType` + `category`).
- **Locked once queued** (`published == true`): the chips disable,
  because the panel record is already filed. Upload-all uses each
  video's OWN choice — a Live Wallpaper video and a Charging
  Animation video in the same batch file under different sections.
- **Upload all to Panel** button in the Gallery header (one account
  pick, then every ready, not-yet-queued video goes up; a failure
  logs the reason and the queue continues).

### Cover: re-capture, pick, fail-closed (v1.24.11)

The cover is now resolved **at upload time inside
`AnimationPublisher.publish`**, in this order:

1. **User-picked frame first** — the manual picker row on the card
   shows the 3–4s window frames (5 candidates); tapping one stores
   `pickedCoverTimeMs` on the video. At upload the frame is captured
   at exactly that timestamp and uploaded with **NO luminance gate**
   — the user saw the frame and chose it. 'Auto' clears the pick.
2. **Fresh capture** — the brightest gate-passing frame sampled in
   the 3–4s window (timestamps 3000/3250/3500/3750/4000ms, clamped
   inside the clip; short clips spread five points across the
   middle). Luminance is the Rec. 601 mean on a 32x32 downscale;
   frames below `kCoverMinLuminance` (10/255) are rejected. If no
   frame passes the gate, the BRIGHTEST sampled frame is used —
   darkness alone never blocks the upload. **A fresh gate-passing
   frame beats the stored thumbUrl** — a stored black thumb is
   never re-uploaded forever.
3. **Stored thumbUrl, only as a last resort** — when fresh capture
   finds no frame at all.
4. **Fail-closed** — if no cover bytes exist at all (and no stored
   thumb), the upload THROWS before the Firebase record is pushed:
   "Thumbnail banano jayni — video Panel-e pathano hoyni." The MP4
   may already be on R2 (orphan file, acceptable); the video stays
   on the device so the upload can be retried. A coverless record
   is NEVER created.

Capture paths in MJ: Android native MediaMetadataRetriever bridge
(`captureCoverFrame` on the media channel — the panel's own recipe,
decodes Gemini's H.264 High @ 5.2 files), then the ffmpeg frame grab
(desktop; fractional `-ss`, so the 3.25s/3.75s points work). Zedge's
browser-canvas and headless-Chrome cover paths were NOT ported — MJ
has no Gecko bridge on Android and no Chrome cover profile.

The returned thumbUrl is stored on the video after a successful
upload, so a re-upload can reuse it as the last resort.

## What was NOT ported from Zedge v168

- The backend TaskBackend / headless Gecko driver — MJ keeps its
  `ChromiumBrowser.evaluateOnGeminiTab` desktop driver; Android
  Task generation is still desktop-only (driver-unavailable-android).
- The v167 cover-picker diagnostics / brightest-fallback UI beyond
  the dimmed-dark-candidate row above.
- Any watermark mechanism (see above).

## Honest limits — NOT live-tested

- Animation generation, the Neon watermark check, bulk one-message
  mode, Save to Gallery, the cover picker, and the re-upload
  re-capture have **never run on a real device in this build**.
- Kotlin (MainActivity media channel) is not locally compilable —
  **CI is the first real compile**.
- First live test list:
  1. One short Neon video — check the **bottom-right corner of
     the actual MP4** for a watermark.
  2. Two-line bulk with the one-message switch ON — both cards
     arrive, each matched to its prompt.
  3. Upload one video as Charging Animation, one as Live Wallpaper
     — both records carry a thumbUrl and the right contentType.
  4. Re-upload a video whose stored thumb was black — the new
     record must carry a FRESH bright thumb, not the old one.
  5. Pick a cover frame in the picker, upload — the record's
     thumbUrl must be that frame.
  6. Save to Gallery on Android — video appears in Movies/MJ STUDIO.

## Verification (this build)

- `flutter analyze`: **0 errors**, 2 pre-existing warnings (the same
  two as v1.24.10: `gemini_web.dart:832` unnecessary null comparison,
  `stable_audio_browser.dart` unused `dart:math` import), 80 issues
  total.
- `flutter test` (full suite): **113 pass / 5 fail / 14 skipped**.
  The 5 failures are the SAME pre-existing 5 as the v1.24.10
  baseline (`gemini_auth_recovery_test`,
  `gemini_fallback_regression_test`, `gemini_image_fast_test`,
  `ringtone_screen_smoke_test`, `widget_test`) — no new failures.
  The 3 restored animation tests pass, and the 18 new
  `animation_publish_test.dart` tests pass (record fields for both
  panel types, luminance + window, resolveUploadCover order incl.
  fail-closed, picked-cover JSON round-trip).
- Screenshots (fresh, from the real screen via a temporary golden
  rig, rig deleted after use): `animation_v12411_dark.png` /
  `animation_v12411_light.png` in `~/workspace/mj-studio-logo/`.
  Note: the sample card's cover pane renders grey in the rig —
  `Image.file` never decodes under the test harness (verified with
  a probe); on a real phone the cover image shows. Everything else
  in the shot is the real screen.

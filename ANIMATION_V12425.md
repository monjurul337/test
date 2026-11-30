# Animation Studio — v1.24.25

Fixes the live Animation card from the user's phone screenshot +
voice call (2026-11-29 ~10:52 Dhaka), and — on his order, five
times on the live call — makes the video file itself 60fps.

## 1. Card redesign — title on top, specs on one side

Before (his screenshot): the spec chips (8s / Neon Glow /
1620x2880 / 24fps — 60fps pending / ready) scattered across 4
wrapped rows, and the title/description/tags sat BELOW them. The
fps note was cut off mid-word ("Install ffmpeg…").

After (`lib/screens/animation_screen.dart`, `_videoCard`):
- TOP of the card, in order: title (maxLines 2) → description
  (maxLines 4) → tags (maxLines 2, muted). Keys
  `animCardTitle-` / `animCardDescription-` / `animCardTags-<id>`.
- ONE SIDE: all specs grouped in one dedicated spec box
  (`animCardSpecs-<id>`, surfaceContainerHighest 0.5 alpha,
  rounded 10) next to the cover pane: Duration / Style / Size /
  FPS / Status lines, plus "Queued: <name>" when published.
  Failed videos show no FPS line.
- The fps note moved FULL WIDTH below the cover/spec row with NO
  maxLines (`animCardFpsNote-<id>`) — shown in full, never cut
  off mid-word. It only appears when the file is NOT 60fps.
- Cover pane, Panel chips (Charging Animation default / Live
  Wallpaper, locked once queued), cover-candidates line, and the
  5 action icons (play / cover / edit metadata / upload / delete)
  stay ON the card — nothing moved out ("Card er sathei rakho").
  Generating/failed metadata states stay where they were.

## 2. Play fix — the video plays IN the app

Before: `_playVideo` did `launchUrl(uri, mode: externalApplication)`
on the local MP4 — Android opens that in the external browser,
which cannot play a local file, so tapping play played nothing.

After (new `lib/animation/animation_playback.dart`, `_playVideo`
rewritten):
- Android: the MP4 is played in the in-app Gecko browser
  (`GeckoBridge.browserOpen` via the existing `ais/gecko`
  channel — zero native changes): a cover-fit wrapper page
  (`<name>.preview.html` beside the MP4, `<video autoplay muted
  loop playsinline>`, no controls) is opened, raw `file://` URL
  as fallback. Deliberately NO `video_player` primary: it is not
  in pubspec, and it would use exactly the ExoPlayer path that
  rejects Gemini's H.264 High @ 5.2 files on his TECNO (proven in
  Zedge v156) — the Gecko route is the one that plays. If the
  device codec cannot decode, the Gecko route is still the
  fallback, with a Banglish note naming the reason.
- Desktop: `launchUrl` kept (the external browser plays local
  files fine there).
- Missing/empty local file: Banglish note "Video file-ta pawa
  jayni — abar generate koro." and nothing opens. Never silently
  launches a local file that cannot play. Same ▶ icon position.

## 3. REAL 60fps — Cloudinary `fps_60` + measured, never claimed

The user ordered it five times on the live call ("60 fps",
"site" = sixty). This reverses the earlier out-of-scope line:
the conversion IS in this build. The main chat's
post-processing analysis is no longer running and produced no
findings, so the route was investigated and fixed here.

### What was wrong

`finishProcessing` upscaled the 24fps file to 1620x2880 on
Cloudinary, then tried on-device ffmpeg `minterpolate` — and
ffmpeg does not exist on his TECNO (nor on Windows by default),
so every file stayed 24fps with the note "ffmpeg not found on
this device…".

### The route — server-side, no on-device ffmpeg needed

Cloudinary's documented video transformation parameter
`fps_<frames per second>` (`fps_60`) is now part of the EXISTING
upscale delivery URL (`lib/animation/animation_postprocess.dart`):
`w_1620,h_2880,c_fill,fps_60/f_mp4`. No new upload, no new
dependency, no new endpoint — the same derivative download the
app already polls for. The server transcodes the 24fps source
to a real 60fps file.

One real fix inside that change: the multipart upload used
`req.send()`, which builds its OWN default client and bypasses
the injected `http.Client` — so the upload could never be
driven by a test fake (it hit the real network and died with
400 under TestWidgetsFlutterBinding). It now goes through
`_http.send(req)`; production behaviour is identical (the
default client is a plain `http.Client`).

### Measured, never trusted

A video-only parameter on the wrong base can fail silently
(URL still returns 200 with the wrong output), so the app
MEASURES the downloaded bytes before the card claims 60fps:
new `lib/animation/mp4_info.dart` (ported from Zedge Studio
v154/v156, pure Dart) reads the real fps from the MP4 moov
box (mdhd timescale + stts sample deltas). `finishProcessing`
(`lib/animation/animation_service.dart`):
- measured fps ≥ 60 → `fps = measured`, `fpsConverted = true`,
  `fpsNote = ''`, log "Cloudinary delivered 60fps." — and the
  on-device ffmpeg step is SKIPPED entirely (his phone has no
  ffmpeg, and interpolating an already-60fps file is wasted
  work).
- still 24fps (or unreadable bytes) → the old ffmpeg
  `minterpolate` attempt runs, then the honest 24fps label +
  readable note. The chip never claims 60fps it did not measure.

The card's fps chip + note show the REAL measured fps
(`fpsLabel`: "60fps" when converted, else "24fps — 60fps
pending").

### Why not bundle ffmpeg instead

ffmpeg_kit is discontinued; maintained forks exist, but
bundling a full ffmpeg binary (~20–30 MB per ABI, new native
build risk, CI risk) is disproportionate when the server route
already does the transcode on the same upload the app makes —
and the measurement step catches it if Cloudinary ever stops
applying the parameter. Bundling was not pursued.

### Honest limits — say them plainly

- `fps_60` UPSAMPLES by duplicating frames: the file IS a true
  60fps file (60 frames/sec in the header, plays at 60fps, the
  card honestly reads 60fps), but the motion still has 24
  distinct poses per second — NOT motion-interpolated
  smoothness like local `minterpolate` would give. Playback on
  60Hz/120Hz screens is smoother (no 24→60 pulldown judder),
  but no new in-between poses are invented.
- Live verification is his phone test: generate one video and
  check the card reads "FPS: 60fps" with no fps note. If it
  still reads 24fps + note, Cloudinary did not apply `fps_60`
  on that file and the honest fallback ran — say so, do not
  force the chip.

## Tests

- `test/animation_playback_test.dart` (11): dispatch, wrapper
  HTML + escaping, wrapper write, openVideoFile missing /
  Android / desktop / throwing / false cases.
- `test/animation_card_redesign_test.dart` (9): order title →
  desc → tags → spec box by y-position, all specs inside the
  spec box, fps note full with maxLines null, failed card has no
  FPS line, metadata block hidden when empty, failed-metadata
  Retry still shows, play missing-file note + no Gecko call,
  Android play opens the wrapper URL in the mocked `ais/gecko`
  channel, desktop play calls url_launcher.
- `test/animation_fps60_test.dart` (8): MP4 reader (60fps
  synthetic reads 60 + 8s, 24fps reads 24, garbage/HTML read
  null, truncated moov reads null never throws); upscaleToSpec
  requests `fps_60` in the delivery URL; finishProcessing —
  60fps bytes → chip 60fps + NO ffmpeg attempt, 24fps bytes →
  ffmpeg fallback + honest 24fps label, unreadable bytes →
  fallback, never a faked 60fps.
- `test/animation_session_renewal_test.dart`: 2 tests updated
  to the new spec-line text ("Status: failed",
  "FPS: 24fps — 60fps pending") with v1.24.25 dated comments.
- `test/animation_card_metadata_test.dart`: description
  maxLines 2 → 4, v1.24.25 dated comment.

Full suite: **206 pass / 5 fail / 14 skipped** (the 5 are the
pre-existing failures: gemini_auth_recovery_test,
gemini_fallback_regression_test, gemini_image_fast_test,
ringtone_screen_smoke_test, widget_test). `flutter analyze`:
**0 errors**, 2 pre-existing warnings, 79 issues (baseline).

## Screenshots (temporary golden rig, deleted after use)

- `~/workspace/mj-studio-logo/animation_v12425_top_dark.png`
- `~/workspace/mj-studio-logo/animation_v12425_top_light.png`
- `~/workspace/mj-studio-logo/animation_v12425_card_dark.png`
  (title/desc/tags on top, specs grouped on one side,
  "FPS: 60fps", all 5 actions on the card — seeded with the
  live "Neon Pine Charge Loop" data in the new 60fps state)
- No player shot: the player is a native Gecko Activity via
  MethodChannel, which a widget-test rig cannot render — the
  play path is covered by tests, live verification is his tap
  on the card.

Rig notes (for the next screenshot round): seed videos with
`localPath: ''` — a non-empty path makes the card request a
local preview frame, and its ffmpeg grab leaves a 60s timeout
timer pending at test end. At 390 logical px the dropdown row
overflows with the Ahem test font — load real Inter +
MaterialIcons fonts in setUpAll (flutter335 cache path).

## NOT live-tested; Kotlin CI is first real compile

First live test: (1) generate one short Neon video — the card
must read "FPS: 60fps" with no fps note; (2) tap play on the
"Neon Pine Charge Loop" card — the video must play IN the app;
(3) check the card — title/desc/tags on top, size/FPS grouped
on one side; (4) check the MP4's bottom-right corner for a
watermark — if one is there, the v1.24.5 removal rule applies
again.

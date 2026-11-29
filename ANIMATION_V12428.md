# ANIMATION — v1.24.28 (1.24.28+90)

## The user's correction (voice call 2026-11-29 ~12:53 Dhaka)

v1.24.27 was built on the assumption that Veo caps at 8s per clip, so the
cloud looped the seamless clip to 10s (`e_loop:1/du_10`). The user corrected
this from live experience: in Task mode, Veo honors the duration AND the fps
given in the prompt — "task mode on thakle oikhane jodi tumi 20 second-o dao
seta banabe. Ebong oikhane tomar joto fps dibe toto fps-e banabe. Bujhchos?
task mode on thaklei holo." And: "na na amader default thakbe holo 10 second
60 fps ota backend-ei thakbe. Ami chachchi tomake bollam tumi je bolteso je
Cloudinary diye ba Lens diye two second barano diba seta lagbe na. Tomar oi
task mode on thaklei egulo sobkichu automatic hoye jabe." — "Tumi shudhu
confirm kore dio je task mode jeno confirm hoy."

The 20s was him explaining what Task mode CAN do, NOT a request. So the
corrected scope is:

1. **Default unchanged: 10s / 60fps in the backend.** Durations stay
   [4, 6, 8, 10], default 10s. No 15s / 20s in the picker.
2. **The Cloudinary loop is REMOVED** — no `e_loop`, no `du_`, anywhere.
   Task mode generates the requested duration natively, so the 2-second
   extension is not needed.
3. **Task-mode confirmation is the one guarantee** — verified present and
   correct in the driver (see below), not assumed.

## What changed vs v1.24.27

### Loop removed
- `lib/animation/animation_postprocess.dart`:
  `deliveryTransformation()` now takes no parameters and returns the fixed
  `'w_1620,h_2880,c_fill,fps_60,ac_none/f_mp4'` — upscale + 60fps + silent,
  never a loop. Deleted `_generatedSecondsFor`; `upscaleToSpec` dropped the
  `deliverySeconds` parameter (and the now-unused `mp4_info.dart` import).
- `lib/animation/animation_service.dart`: 3 call sites that passed
  `generationDurationFor(durationSeconds)` now pass
  `clampAnimationDuration(durationSeconds)`; `upscaleToSpec` calls dropped
  `deliverySeconds:`.
- `lib/animation/animation_spec.dart`: deleted `animationGenerationDurations`,
  `animationGenerationMaxSeconds`, `generationDurationFor`. The prompt now
  asks for the requested duration directly ("Duration 10 seconds" for 10s)
  — the v1.24.27 10→8 mapping is gone. The only clamp left is the picker
  maximum (10s).

### Create-card info note
`lib/screens/animation_screen.dart` — the "Veo generates at most 8s ... loops
the seamless clip to 10s in the cloud" claim is gone. New wording: "Task
mode-e 10s / 60fps backend-ei set thake; Task mode confirm holei video oi
duration/fps-e banabe — Cloudinary loop lage na; size, frame rate and
silence are set by post-processing. No API key: generation uses the Gemini
session signed in from Settings."

### What stayed
- Cloudinary delivery: `w_1620,h_2880,c_fill,fps_60,ac_none/f_mp4`
  (1620×2880 upscale, real 60fps file, audio track stripped server-side).
- MP4-header measurement + honest duration label: if a delivered file ever
  measures shorter than requested, the card shows the MEASURED length and
  logs it — never silently extended, never a labelled length the file does
  not have.
- Silent prompt wording ("no audio, completely silent, no sound, no music,
  no voice") and the v1.24.27 Task-mode confirmation flow (below).

## Task-mode confirmation — verified, not assumed

Read in the tree (`android_native/assets/ais_cookies/gemini_bridge.js`) and
re-checked with a fresh node harness (`/tmp/taskmode_harness.js`, deleted
after use) driving the REAL bridge with a stubbed DOM:

- `videoTaskModeOn()` — Task pill aria-pressed/selected/class, mode-picker
  label, editor placeholder.
- `videoEnsureTaskModeOnce()` — every Task-pill / mode-picker click is
  re-verified with `videoTaskModeOn()` in a 10s wait loop; returns false if
  unconfirmed.
- `videoEnsureTaskMode()` — one attempt, then one retry on a fresh
  "New Chat", else false.
- Job flow: on failure it throws `__notask__` → `videoFail(jobId,
  'task_mode', ...)`; the driver posts `video_progress` phase `task_mode`
  ("Task mode confirmed — video banacche…") only AFTER confirmation and
  BEFORE typing. The prompt is NEVER typed in an unverified mode.

Harness results (node v24.22.1, both PASS):
- **confirm path** — pill click confirms: "Task mode confirmed" progress
  arrives, the prompt is typed and sent ("creating" phase reached).
- **silent-fail path** — pill click does nothing: `video_error` step
  `task_mode`, editor text stays EMPTY (the prompt was never typed).
- No bridge fix was needed: v1.24.27's confirmation was already present
  and correct. If Task mode can't be confirmed, the job FAILS instead of
  generating a watermarked video — that failure is the correct behaviour.

Known limit (unchanged from v1.24.27): the desktop driver script is a
different older flow with no Task-mode step — confirmation covers the
Android bridge, his live path.

## Tests

- `test/animation_spec_test.dart`: durations are exactly [4, 6, 8, 10] with
  10s default; prompt asks for the requested duration directly (10s →
  "Duration 10 seconds", 8s → "Duration 8 seconds", bulk 2× "Duration 10
  seconds"); no 8s generation cap, no cloud loop; out-of-range clamp (20 →
  10s, the picker maximum).
- `test/animation_fps60_test.dart`: delivery URL for a 10s request contains
  NO `e_loop`, NO `du_` (from an 8s clip and from a 4s clip); fixed
  transformation is exactly `w_1620,h_2880,c_fill,fps_60,ac_none/f_mp4`;
  duration wiring unchanged (measures 10s → stays 10s; measures 8s →
  corrects to 8s, never a labelled 10s).
- `test/animation_auto_metadata_test.dart`: fake postprocess signature
  updated (no `deliverySeconds`).
- Full suite: 214 pass / 14 skipped / 5 fail — the 5 are the pre-existing
  failures only (`gemini_auth_recovery_test`,
  `gemini_fallback_regression_test`, `gemini_image_fast_test`,
  `ringtone_screen_smoke_test`, `widget_test`).
- `flutter analyze`: 0 errors, 2 pre-existing warnings, 79 issues
  (same as v1.24.27).

## Screenshots

Top crops only (standing rule), Duration dropdown on the 10s default:
- `~/workspace/mj-studio-logo/animation_v12428_top_dark.png` (780×1600)
- `~/workspace/mj-studio-logo/animation_v12428_top_light.png` (780×1600)

Both viewed: Duration shows "10s", the new info note is visible in full
with no loop claim, icons render correctly (the rig loads the bundled Inter
+ MaterialIcons fonts).

## Honest limits

- NOT live-tested; Kotlin CI is first real compile.
- The claim that Task mode generates 10s/60fps natively rests on the user's
  live report — it is not proven by this build.
- First live test: generate one short Neon video — the card must show 10s,
  the delivered file must measure 10s with no sound, and the MP4's
  bottom-right corner must be checked for a watermark. If a watermark is
  STILL there on a confirmed Task-mode video, report it plainly — the
  watermark is NOT claimed gone until he confirms live.
- If a delivered file ever measures shorter than 10s, the card will show
  the measured length (e.g. 8s) — that is the honest label, not a bug.

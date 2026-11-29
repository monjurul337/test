# MJ STUDIO v1.24.27 — Silent video, 10 seconds, Task mode for real

Version **1.24.27+89**. Three user orders from the 2026-11-29 voice call, one build.

## 1. Silent video — no sound at all

**The problem:** Veo 3 bakes an audio track into the generated MP4. The in-app
Gecko player was already `muted`, but the FILE still had sound, so it played
with audio in the gallery, the panel, and any external player.

**The fix (two layers):**

1. **The guarantee — Cloudinary `ac_none`.** The upscale delivery
   transformation is now
   `w_1620,h_2880,c_fill,fps_60,ac_none/f_mp4`
   (`lib/animation/animation_postprocess.dart`, `deliveryTransformation()`).
   `ac_none` is Cloudinary's documented audio parameter (audio codec none):
   it removes the audio track entirely, so the delivered file has **no audio
   stream at all**. The strip happens server-side at upscale time, on every
   new generation. Verified by test: the delivery URL requested from
   Cloudinary contains `ac_none` (`test/animation_fps60_test.dart`).
2. **The ask — prompt wording.** The master prompt spec suffix now ends
   "…no watermark, no audio, completely silent, no sound, no music, no
   voice." (single + bulk, via the shared builder in
   `lib/animation/animation_spec.dart`). This tells Veo not to generate audio
   in the first place; `ac_none` is the guarantee behind it.

**Playback paths checked:** the in-app Gecko browser player is already
`<video autoplay muted loop playsinline>` (`animation_playback.dart:55`) —
muted by default, no volume control, no unmute button added. The desktop
external-browser path cannot be forced muted, but the file it opens now has
no audio track, so nothing can come out. **Existing videos already on his
phone keep their audio** — only NEW generations are silent.

## 2. Ten seconds — genuinely 10s, measured, never labelled

**The problem:** Veo caps generation at 8s per clip. A "10s" label on an 8s
file would be a lie.

**The honest route (no generation change, cloud extension):**

- Durations are now `[4, 6, 8, 10]`, default **10s**
  (`animationDurations` / `animationDefaultDuration` in
  `animation_spec.dart`). 4/6/8 stay in the picker.
- The driver still asks Veo for what Veo can make: new
  `generationDurationFor()` maps a 10s delivery to an **8s generation**
  (4/6/8 map to themselves). The master prompt builder clamps to the
  generatable length too, so the prompt never says "Duration 10 seconds" —
  it says "Duration 8 seconds" and the cloud does the rest.
- The Cloudinary delivery loops the seamless clip and trims it:
  `w_1620,h_2880,c_fill,fps_60,ac_none/e_loop:1/du_10/f_mp4`.
  `e_loop:1` encodes one extra play of the 8s clip (8s → 16s);
  `du_10` then caps the file at 10 seconds. The loop count comes from the
  SOURCE clip's measured length (`readMp4Info` on the uploaded bytes, not
  the ask): an 8s source loops once, a 4s source loops twice. The loop
  point is invisible when Seamless loop is on (the default); with it off
  there is a visible jump at 8s.
- **Measured proof:** `finishProcessing` reads the delivered file's real
  length from the MP4 header (`readMp4Info`). If it measures ≥ 9.5s, the
  card keeps 10s. If the loop silently failed (or the source was short)
  and the file measures e.g. 8s, `video.durationSeconds` is corrected to
  the measured 8 and the Generation log says so — the card shows the real
  length, never a labelled 10s. Tests cover both cases with synthetic
  10s/8s MP4s (`test/animation_fps60_test.dart`, "finishProcessing duration
  wiring") and the transformation itself
  (`deliveryTransformation(10, 8)` =
  `w_1620,h_2880,c_fill,fps_60,ac_none/e_loop:1/du_10/f_mp4`).

**What did NOT change:** the 60fps handling (Cloudinary `fps_60`, measured
before claiming), the background wording, the originality clause, the card
layout.

## 3. Task mode for real — verified, or the job fails

**The problem (his live report):** the video was NOT being made in Task mode,
and that is why the watermark appears. His expectation: when the code renders
it in Task mode, no watermark comes.

**The weak spot (code-verified):** in
`android_native/assets/ais_cookies/gemini_bridge.js`,
`videoEnsureTaskModeOnce()` clicked the Task pill and then returned `true`
after the wait loop **even when `videoTaskModeOn()` never confirmed the
mode**. The comment said a segmented control "does not no-op on its inactive
option, so the click means the mode switched" — if that click silently failed
(page changed, slow network), the prompt got typed in Chat mode and the video
came out watermarked (or as an image).

**The fix:**

- After clicking the Task pill (or the mode-picker option), the driver now
  **re-verifies with `videoTaskModeOn()` in a wait loop and proceeds ONLY
  when Task mode is CONFIRMED on**. The mode-picker path already verified
  this way; the pill path now does too.
- If it cannot be confirmed, the attempt fails: the driver retries once on
  a fresh chat ("New Chat"), and if that also fails the job fails with
  `task_mode` — **the prompt is NEVER typed in an unverified mode**.
  There is still no Chat fallback (v103), by design.
- **The Generation log now shows it:** right before typing, the driver
  posts `Task mode confirmed — video banacche…`, which the app logs as
  `Driver: task_mode — Task mode confirmed`. A failure logs the `task_mode`
  error with the Banglish reason ("Task mode pelam na — Task mode chara
  animation hobe na. Gemini web UI bodle geche hote pare.") plus the
  buttons the page actually showed.

**Verification (node harness, real file, stubbed DOM — `/tmp/taskmode_check.js`,
run 2026-11-29, deleted after use):**

- Pill click flips Task on → `videoEnsureTaskModeOnce()` returns **true**.
- Pill click does nothing (silent failure) → returns **false** after the
  10s wait (the old code returned `true` here).
- Full `onVideoJob` with unconfirmable Task mode → `video_error` step
  `task_mode` with the Banglish message, and the editor's text stays empty
  (prompt never typed).

**No watermark-cropping or watermark-removal code was added** — the fix is
Task mode for real, per his live observation (Neon Task = no watermark).
No separate programmatic video renderer was built — "render" here means the
existing driver-driven Task-mode generation.

**Known limit:** the DESKTOP driver script (`animation_driver.dart`,
`_driveTaskInBrowser`) is a different, older flow — model chip → type prompt
→ Video tool button — with no Task-mode step at all. Item 3 covers the
Android headless Gecko bridge, the path he uses on his phone. The desktop
flow is unchanged and out of scope for this build.

## Tests

- `flutter analyze`: **0 errors**, 2 pre-existing warnings, 79 issues
  (same baseline as v1.24.26).
- `flutter test`: full suite — **214 pass / 5 fail / 14 skipped**. The 5
  failures are the same pre-existing ones
  (`gemini_auth_recovery_test`, `gemini_fallback_regression_test`,
  `gemini_image_fast_test`, `ringtone_screen_smoke_test`, `widget_test`).
- New/updated tests: Cloudinary transformation contains `ac_none`;
  10s delivery loops once (`e_loop:1`) then trims (`du_10`), 4s source
  loops twice; master prompt contains the silent wording (single + bulk);
  durations include 10, default is 10, `generationDurationFor(10) == 8`;
  delivered duration is measured (10s stays 10s, 8s file corrects the card
  to 8s); `task_mode` video_error still throws `task-task_mode` on the Dart
  side; JS confirm path verified by the node harness above.

## First live test (on his phone)

Generate one short Neon video. It must:

1. play with **NO sound anywhere** (in-app, gallery, external player);
2. show **10s** on the card;
3. have its MP4 **bottom-right corner checked for a watermark** — if a
   watermark is STILL there on a confirmed Task-mode video, report that
   plainly; the watermark is NOT claimed gone until he confirms live.

The Generation log should show `Driver: task_mode — Task mode confirmed`
before the video starts generating.

## Honest limits

- NOT live-tested; Kotlin CI is the first real compile.
- The 10s loop extension is a Cloudinary transformation — the file is a
  real 10s file, but the last 2s repeat the first 2s of the seamless clip
  (same motion, not new footage). With Seamless loop on (default) the join
  is invisible.
- The `fps_60` upsampling limit from v1.24.25 still holds: the file IS a
  true 60fps file, but motion still has 24 distinct poses/sec.
- If Task mode cannot be confirmed on his phone (Gemini UI changed), the
  job will now FAIL with `task_mode` instead of generating a watermarked
  video — that failure is the correct behaviour, and the log will say why.

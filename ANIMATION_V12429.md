# MJ STUDIO v1.24.29 — Task mode not turning on live (STALE APK + re-check gap)

Version 1.24.29+91. Live symptom (voice call 2026-11-29 ~20:06, user
frustrated): he installed the latest build and generated — the job RAN
in text/Chat mode instead of Task mode. His instruction: look at the
file he gave us (Zedge Studio v168) and copy how Task mode is turned
on THERE — there is a Task mode BUTTON.

## Root cause: (a) STALE APK — the installed build predates v1.24.27

Found by reading the code, not guessed. All four hypotheses were
traced:

- **(a) STALE APK — CONFIRMED as the cause.** Zedge's
  `ensureTaskModeOnce()` (`content.js` ~900) WAITS up to 10s for
  `taskModeOn()` after clicking the Task pill, then returns `true`
  EVEN IF unconfirmed ("a segmented control does not no-op on its
  inactive option, so the click means the mode switched"). MJ's
  v1.24.17–v1.24.26 bridge had the SAME trusting return (ported
  verbatim). v1.24.27 changed ONLY that return to `false`
  (`gemini_bridge.js`, `videoEnsureTaskModeOnce`, with the v1.24.27
  comment). With the trusting code, a silently-failed pill click
  types the prompt in Chat mode — exactly the live symptom. With
  the v1.24.28 strict code, that symptom is IMPOSSIBLE through
  `onVideoJob` (see (b)). The installed version was never confirmed
  live ("presumably v1.24.28"), and the user has a history of
  testing stale builds with identical APK names.
- **(b) Entry ignores a `false` return — RULED OUT.** `onVideoJob`:
  `const inTask = await videoEnsureTaskMode(); if (!inTask) throw
  new Error('__notask__');` → catch maps `__notask__` →
  `videoFail(jobId, 'task_mode', …)` → Dart `generateBatch` throws
  `AnimationDriverException('task-task_mode', …)` → the service
  marks the video failed and logs `FAILED: …`. No Chat fallback
  exists anywhere: no `task_backend` in MJ `lib/`, no
  browser-fallback generation path; the overlay script
  (`lib/browser/overlay_script.dart`, built into `content.js` by
  `android_native/patch_android.py`) only captures pictures/video
  frames for image-to-prompt and never types in the composer.
  Job routing is single-path: Kotlin `GeckoBridge.browserVideoHeadless`
  → `sendVideoJob` → `background.js` `pendingVideo` queue → port
  message `{type:'video'}` → `onVideoJob` in `gemini_bridge.js`
  (content script on `https://gemini.google.com/*`). Single and
  bulk one-message both go through the same ensure step.
- **(c) `videoTaskModeOn()` false-positives on Chat mode — CANNOT be
  fully excluded from code alone** (the live Gemini page is
  uninspectable here), but every check is IDENTICAL to Zedge's
  live-proven `taskModeOn()` (pill aria-pressed/selected `true`,
  pill class selected/active/checked, mode-picker label
  "currently task", editor placeholder/data-placeholder/aria-label
  matching `/task/i`), and no check can fire on a Chat-mode
  composer as documented ("Ask Gemini" placeholder,
  aria-pressed=false on the unselected pill). Unlikely.
- **(d) Button not found/clicked — RULED OUT.** The button helpers
  are IDENTICAL to Zedge's, character for character:
  `btns()`/`visible()`/`norm()`/`textOf()`/`findBtn()`/`findBtnExact()`
  == `videoBtns()`/`videoVisible()`/`videoNorm()`/`videoTextOf()`/
  `videoFindBtn()`/`videoFindBtnExact()`. The Task BUTTON approach
  as Zedge does it was already ported exactly; the button lookup is
  not the difference.

## What changed

1. **Bridge — unconditional post-model re-verification**
   (`android_native/assets/ais_cookies/gemini_bridge.js`,
   `onVideoJob`, after the model pick). This is the one real gap
   found while tracing (b): the old re-check only re-ensured when a
   Task pill existed AND showed aria false, so it was skipped
   entirely if the model pick rebuilt the composer without a pill
   (mode picker instead) — the prompt could then be typed in
   whatever mode the rebuilt composer was in. Now:
   `if (!videoTaskModeOn() && !(await videoEnsureTaskMode())) throw
   new Error('__notask__');`
   It can never toggle Task off: `videoEnsureTaskMode()` returns
   true without clicking when already on. The hard rule stands —
   the prompt is NEVER typed in an unverified mode.
   Also verified while tracing: `videoPickTaskFromModePicker()`
   already matches Zedge's structure exactly (try/catch returning
   false, inline 4s option wait, `false` after the 10s verify wait)
   — no change needed there; a missing picker/Task option already
   fails as `task_mode`, never as a generic `creating` failure.
2. **Loud, version-stamped task_mode failure (the (a) fix).** New
   `lib/app_version.dart`: `const String kAppVersion =
   '1.24.29+91'` (must match `pubspec.yaml` — a test enforces it).
   `lib/animation/animation_service.dart`: new `_logDriverFailure()`
   used by all three `AnimationDriverException` catches (`run()`,
   `runBulkOneMessage` top-level, bulk per-video loop). A
   task_mode failure now logs
   `FAILED: … (MJ STUDIO v1.24.29+91)`; every other driver failure
   logs unchanged, so a stale install is spotted at once from the
   Generation log.
3. **Version bump** to 1.24.29+91 in `pubspec.yaml`.
4. **No watermark-cropping/removal code, no separate renderer, no
   new sign-in UI, no prompt changes.** Firebase config and package
   name untouched.

## Verification

- **Node harness against the REAL `gemini_bridge.js`** (stubbed
  DOM, deleted after use) — 6 scenarios, 25 checks, ALL PASS:
  1. Confirm path — pill click confirms → `video_ready` +
     `video_batch_done`, "Task mode confirmed" progress, prompt typed.
  2. Silent-fail pill click → job fails `task_mode`, editor stays
     empty, prompt NEVER typed.
  3. Mode-picker path (no pill, picker menu → Task) → `video_ready`
     + `video_batch_done`, prompt typed.
  4. Bulk one-message, count=2, silent-fail pill → `task_mode`, no
     video, no `video_batch_done`, editor empty.
  5. Re-check gap, NEW bridge — model pick rebuilds the composer
     to Chat mode with the pill gone → job fails `task_mode`,
     editor empty.
  6. Same gap, OLD bridge (pill-only re-check restored) →
     `video_ready` — the old code typed the prompt in the rebuilt
     Chat composer, proving the gap v1.24.29 closes.
- **New Dart tests** (`test/animation_task_mode_version_test.dart`,
  4 tests): `kAppVersion` matches `pubspec.yaml`; single `run()`
  task_mode failure logs `(MJ STUDIO v1.24.29+91)`; bulk
  one-message task_mode failure logs it; other driver failures do
  NOT carry the stamp.
- `flutter analyze`: **0 errors**, 2 pre-existing warnings,
  79 issues (same as v1.24.28).
- Full test suite: **218 pass / 14 skipped / 5 fail** — the 5 are
  the same pre-existing failures only (`gemini_auth_recovery_test`,
  `gemini_fallback_regression_test`, `gemini_image_fast_test`,
  `ringtone_screen_smoke_test`, `widget_test`).

## Screenshots

Top crops only (standing rule), no UI change in this build — the
shots confirm the screen still renders correctly:
- `~/workspace/mj-studio-logo/animation_v12429_top_dark.png` (780×1600)
- `~/workspace/mj-studio-logo/animation_v12429_top_light.png` (780×1600)

Both viewed: Duration 10s, Neon Glow, "Deeper analysis — 4 Neon",
Seamless loop ON, info note in full with no loop claim, "Gemini:
Signed in · Pro" + Generate in the bottom bar, icons render
correctly (rig loads the bundled Inter + MaterialIcons fonts).
Temporary golden rig deleted after use.

## Honest limits

- NOT live-tested; Kotlin CI is first real compile.
- The stale-APK verdict is code-grounded, not proven from the
  phone — the version stamp in the log is what proves it next
  time (a Chat-mode run with no `task_mode` failure on a build
  whose log says an older version = stale install).
- (c) cannot be fully excluded until a live run: if v1.24.29 still
  cannot confirm Task mode, the job must FAIL with `task_mode` in
  the log (never generate in text mode) — that failure is the
  correct behaviour, and the log line will name the version.
- First live test: install v1.24.29 — CHECK the version label reads
  1.24.29 first — generate one short Neon video, it must run in
  Task mode; if Task mode still cannot be confirmed the job must
  FAIL with task_mode in the log, never generate in text mode; the
  MP4's bottom-right corner must still be checked for a watermark.

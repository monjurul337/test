# MJ STUDIO v1.24.15 — shared Gemini session + mark-only logo (2026-11-28)

Two live bugs the user reported with a phone screenshot at 23:15.

## 1. Sign-in from Settings never reached Animation (ROOT CAUSE)

His screenshot: bottom bar "monjurulgd2001@gmail.com: Not signed
in", snackbar "Settings-e giye Sign in koro", log lines "Account
plan: Pro" / "Account plan: Not set". He had signed into Gemini in
Settings with his other Gmail, but Animation still said "Not signed
in".

Cause (code-verified): TWO different secure-storage keys.
- Settings "Gemini web session" saves to key `gemini_web_session`
  (`lib/secure_store.dart`, `GeminiWebStore._kSession`). The browser
  sign-in (`GeminiSessionManager.signInWithBrowser`) and the renewal
  (`refreshFromBrowser`, "Renew sign in") also save there.
- Animation Studio read ONLY key `anim_acct_1_session`
  (`lib/animation/animation_accounts.dart`). The ONLY writers of
  that key were `AnimationService.signIn()` and `saveBrowserSession()`
  — and since v1.24.13 removed the account card, NO button on the
  Animation screen calls them. So no UI path could ever make
  Animation signed in, unless a stale v1.24.11 slot-1 session
  survived.
- In the voice call the parent wrongly told the user Settings
  sign-in IS the Animation sign-in. That was wrong in the storage
  sense (same browser cookies, different keys). This fix makes it
  TRUE.

Fix (`lib/animation/animation_accounts.dart`):
- Single source of truth: Animation loads its session from
  `GeminiWebStore.load()` (key `gemini_web_session` — the key
  Settings writes). The store takes injectable shared
  loader/saver/clearer functions (defaulting to the
  `GeminiWebStore` static tear-offs) so tests can exercise the
  shared path without the platform channel.
- `anim_acct_1_session` survives ONLY as a legacy fallback: a
  v1.24.11 slot-1 session still works with no migration; the
  shared key wins whenever both exist.
- Sessions are never written to two keys: `saveSession` writes
  the shared key only (and removes a stale legacy value
  afterwards). `clearAccount` clears the shared session too (which
  also signs out the Settings session — there is only one now),
  plus legacy + plan.
- Renewal path verified, no change needed:
  `GeminiSessionManager.refreshFromBrowser()` ("Renew sign in")
  already saves to `GeminiWebStore`, so a renewed session keeps
  Animation signed in. Same for the cookie-rotation callback in
  `clientFor` (`onSessionUpdated` → `GeminiWebStore.save`).

## 2. The screen must NEVER assert an email (identity-display rule)

The session JSON carries cookies ONLY — the app CANNOT know which
Google account the cookies belong to (see the comment on
`AnimationAccountSlot`). The user signed in with his OTHER Gmail,
and the old bottom bar still printed the Settings Gmail next to
"Not signed in", which is exactly the confusion in his screenshot.

- Bottom bar (`lib/screens/animation_screen.dart`, `_statusLine()`):
  status + plan only — "Gemini: Signed in · Pro" /
  "Gemini: Signed in · Free" / "Gemini: Signed in" (plan Not set) /
  "Gemini: Not signed in". No email anywhere on the screen. The
  "Settings-e age login koro" line (not logged into the app at all)
  stays.
- The Settings Gmail stays visible only in Settings.
- The plan tag (Pro/Free, the user's own pick, drives the
  estimate) stays as-is. The "Settings-e giye Sign in koro"
  message stays — it is TRUE now: a Settings sign-in really signs
  Animation in.
- The Create-card hint no longer claims the session belongs to the
  Settings Gmail: "generation uses the Gemini session signed in
  from Settings."

## 3. Logo: mark-only applied everywhere

User: "logotar lekha charai". The v1.24.14 mark-only preview was
made but NOT applied; the installed build still showed the full
lockup WITH text. This build applies the squircle mark ONLY (no
"MJ STUDIO" / "ALL IN ONE") EVERYWHERE: Android launcher (all
mipmap densities + adaptive foreground), in-app app_icon.png
(login / splash / home / settings / batch), Windows app_icon.ico.
This REVERSES the v1.24.10 full-lockup order on his latest
explicit order. Applier:
`mj-studio-logo/apply_markonly_logo_v12415.py` (2048 render,
LANCZOS downscale only, true alpha, no keying, no extra
sharpening). Verified: no seam, no green fringe (max G-R 3/5,
limit 12), no text (band below the mark is exact #000068), fg
alpha bbox inside the Android adaptive safe zone. Preview:
`mj-studio-logo/preview_markonly_v12415.png` (384/192/96/48,
crisp at every size). CONSEQUENCE: the login screen shows ONLY
the mark, no app name anywhere on it. No text label added back.
See LOGO_FIX.md for the full entry.

## Everything else

Untouched from v1.24.14: no account card, Pro/Free pill in the
Create card header, dropdowns (Neon default, Carbon locked),
prompt rules, bulk one-message switch (English, under the prompts
box), prompts Clear button, Gallery Clear all, Save to Gallery,
per-video Panel chips, cover picker, fail-closed upload, single
Settings-Gmail account.

## Verification

- `flutter analyze`: 0 errors (2 pre-existing warnings, 79 issues
  — same as the v1.24.14 baseline; no new issues).
- Full suite: **134 pass / 5 fail / 14 skipped** — the v1.24.14
  baseline (127 pass) plus 5 new `animation_shared_session_test.dart`
  tests and 2 new `animation_single_account_test.dart` tests, all
  passing. The 5 failures are the same pre-existing 5
  (`gemini_auth_recovery_test`, `gemini_fallback_regression_test`,
  `gemini_image_fast_test`, `ringtone_screen_smoke_test`,
  `widget_test`).
- New tests prove: (a) a session saved via the shared key
  (Settings path) signs Animation in; (b) the shared key wins
  when both exist; (c) the legacy slot-1 key still works when the
  shared key is empty; (d) `saveSession` writes ONLY to the shared
  key; (e) clearing removes the shared session too. Screen tests
  prove the bottom bar never shows an email and shows
  "Gemini: Signed in · Free" instead.
- Screenshots `animation_v12415_top_dark.png` /
  `animation_v12415_top_light.png` are cropped to the Create
  animation card only (header + card, no Gallery — the user's
  standing rule), and `animation_v12415_status_dark.png` is a
  bottom-bar crop proving the new signed-in status text (rig seeds
  a shared session + Pro plan). Cover pane grey + picker loading
  text are test-rig limits; a real phone shows real frames.

## Gallery-clear failure found during this build (fixed, not the user's bugs)

- Mid-build the full suite showed one NEW failure:
  `animation_gallery_clear_test.dart` — after Clear all + confirm,
  the gallery did not show "No videos yet" even though
  `s.library` was empty. It was NOT caused by the v1.24.15 store
  change: the test had been passing only because a stale
  `/tmp/animation_library.json` did not exist yet, so `init()`'s
  library reload took the file-missing branch and its
  `notifyListeners()` rebuilt the screen as a side effect. Once
  the file existed (written by an earlier plain-test run), the
  reload took the `readAsString` branch, whose future stalls in
  the widget-test fake-async zone, so neither `init()`'s notify
  nor the clear's own notify ever fired — the screen never
  rebuilt. The clear's notify sat AFTER `await _saveLibrary()`,
  i.e. the UI update was held hostage to the disk write.
- Fix, two parts, no assertion weakened: (1) app —
  `clearGalleryLocal()` now calls `notifyListeners()` as soon as
  the in-memory library is cleared, then persists; the save is
  still awaited before the method returns, so callers keep the
  persisted-before-return guarantee. Tapping Clear all now
  empties the gallery on screen immediately, even on a slow disk.
  (2) test — the path-provider mock now returns a fresh per-test
  temp dir instead of the shared system temp dir, so the test no
  longer depends on ambient `/tmp` state. Verified: all 3 gallery
  tests pass with a stale library file still present, and the
  full suite is back to the pre-existing 5 failures only.

## Honest limits

- NOT live-tested. No Kotlin change in this build, but CI is still
  the first real compile.
- First live test is still the one short Neon video, checking the
  bottom-right corner of the actual MP4 for a watermark — and now
  also: sign in from Settings, open Animation Studio, and confirm
  the bottom bar says "Gemini: Signed in" (no email) with no
  extra sign-in step.

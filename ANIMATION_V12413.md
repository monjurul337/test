# Animation Studio v1.24.13 — account card removed, pickers compacted

## What changed

### The "Gemini account" card is gone (user's order, 2026-11-28)
The whole card left the Animation screen: email line, plan dropdown,
estimate line, Sign in / Save session / Test session / Clear buttons,
and the "no saved session yet" note. Nothing replaces it on this
screen — sign-in already lives in Settings, in the **"Gemini web
session"** card there (same `GeminiSessionManager.signInWithBrowser()`
/ `refreshFromBrowser()` the animation service uses; cookies renew
automatically from the signed-in browser profile). That Settings
section is untouched by this version.

- The bottom bar is the only status line left:
  `<email>: Signed in` / `<email>: Not signed in`.
- With no saved session, Generate refuses with
  **"Settings-e giye Sign in koro"** (thrown by `run()` /
  `runBulkOneMessage()` and by the driver's session check, shown as a
  snackbar). First-time users sign in once in Settings, then generate.
- Not logged into the app at all (`CloudSync.email` null): Generate
  stays disabled with "Settings-e age login koro", as before.

### Only the Pro/Free pill stays (user's order, 2026-11-28 ~21:53)
One small pill in the **Create animation card header** shows the
stored plan tag (`anim_acct_1_plan` key, carried over from v1.24.12 —
his own pick, never guessed from the email). Tapping it opens a small
dialog (Pro / Free / Not set); the choice persists in the same stored
key. That is the only account-related control left on the Animation
screen: no email line, no sign-in buttons, no estimate line, no
dropdown for the plan.

### Style / model / Duration are dropdowns now (user's order, 2026-11-28 ~21:53)
The three pickers had grown too big (chip rows + 4 full-width model
rows). All three are compact `DropdownButtonFormField`s in the same
labelled outline style the old plan picker used. Behaviour is
identical — only the controls changed:

- **Style / mood** — Cinematic, Neon Glow (default), Golden Luxury,
  Calm, Energetic, Dark Moody. Same style phrases feed the master
  prompt builder.
- **Gemini model** — Auto — Adapts to your needs; Everyday help —
  4 Hydrogen; Deeper analysis — 4 Neon (default); Code & complex
  work — 4 Carbon. Carbon stays **locked**: its menu item is
  disabled, and `setModel()` refuses it as well. The short lock note
  stays under the dropdown.
- **Duration** — 4s / 6s / 8s, default 8s. Same clamped values.

Kept as they are: prompts box, Seamless loop switch, "Ek message-e
shob prompt" switch, the 9:16 note, the bottom bar.

## What did NOT change
Neon default, Task mode mandatory, Carbon locked, 1620x2880 9:16,
60fps target, bulk one-message switch, Save to Gallery, per-video
Panel chips (Charging Animation / Live Wallpaper), cover picker,
fail-closed upload, lifecycle logger, backend master-prompt rules
(video-first lead + style phrase + duration + seamless loop +
1620x2880 spec suffix + originality clause), Copyright Guard.

## Consequences (honest)
- One account, one daily quota (free: ~5 Veo Lite 8s clips/day, then
  generation stops for the day). Reversible: the store keys are
  unchanged, so the slots could come back.
- The plan tag is only visible as the pill now; there is no estimate
  line on the Animation screen any more.
- A session saved by v1.24.11/v1.24.12 keeps working with no
  re-sign-in (same `anim_acct_1_session` key).

## Verification
- `flutter analyze`: 0 errors, 2 pre-existing warnings, 79 issues
  (baseline v1.24.12: 0 errors, 2 warnings, 80 issues — one fewer:
  the removed plan dropdown's deprecated `value:` went with it; the
  new dropdowns use `initialValue:`).
- `flutter test` (full suite): 121 pass / 5 fail / 14 skipped. The 5
  failures are the SAME pre-existing 5 as the v1.24.12 baseline
  (`gemini_auth_recovery_test`, `gemini_fallback_regression_test`,
  `gemini_image_fast_test`, `ringtone_screen_smoke_test`,
  `widget_test`) — no new failures.
- `test/animation_single_account_test.dart` (8 tests): no account
  card, only the pill; pill tap changes the stored plan; style /
  model / duration change through the dropdowns and reach the master
  prompt builder (Cinematic phrase + "Duration 6 seconds" +
  1620x2880); Carbon disabled in the menu; Generate without a
  session shows "Settings-e giye Sign in koro"; Settings keeps its
  "Gemini web session" card and has no animation account card.
- Screenshots (fresh, from the real screen via a temporary golden
  rig, rig deleted after use): `animation_v12413_dark.png` /
  `animation_v12413_light.png`. Same rig limits as v1.24.11: the
  sample card's cover pane renders grey (`Image.file` never decodes
  under the test harness; a real phone shows the frame) and the
  picker row shows its loading text.

## Limits
- NOT live-tested. CI is the first real compile.
- First live test: one short Neon video, checking the bottom-right
  corner of the actual MP4 for a watermark. If a watermark IS there,
  the v1.24.5 removal rule applies again.

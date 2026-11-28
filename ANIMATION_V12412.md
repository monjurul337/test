# Animation Studio — one account only — v1.24.12 (2026-11-28)

> Superseded by v1.24.13 (`ANIMATION_V12413.md`): the account card is
> gone entirely (only the Pro/Free pill stays) and the three pickers
> are dropdowns now.

The 5-slot Gemini accounts card is gone. The user's order: "amader
setting a jeta gmail ase oita dilei colbe" — the Gmail already in
Settings is enough.

## What changed

- **The "Gemini accounts" card is gone**: no Account 1..5 chips, no
  per-slot email-note field, no per-slot plan dropdowns, no per-slot
  Sign in / Save session / Test session / Clear slot buttons.
- **One compact "Gemini account" card** in its place, on the same
  screen: the Settings Gmail (`CloudSync.email`), sign-in status
  (Signed in / Not signed in), one plan dropdown (Pro / Free / Not
  set — still the user's own pick, never guessed), the daily estimate
  line, and Sign in / Save session / Test session / Clear buttons for
  that one account. Sign-in still opens the app browser; the user
  signs in himself — no password is ever asked for or stored.
- **Generation always uses this one session.** The bottom bar now
  shows the Settings Gmail ("you@example.com: Signed in") instead of
  "Account 1: Not signed in".
- **Not logged into the app at all** (`CloudSync.email` is null):
  the card says so plainly ("Settings-e age login koro") and
  Generate stays disabled with that reason. No fallback account is
  invented.
- **A slot-1 session saved by v1.24.11 keeps working**: the store
  still reads the old `anim_acct_1_session` / `anim_acct_1_plan`
  keys, so the already-signed-in session is still THE account. Old
  slots 2–5 sessions are left orphaned in storage and never read
  again.
- Everything else from v1.24.11 is untouched: Neon default, Task
  mode mandatory, Carbon locked, 1620x2880/60fps, bulk one-message
  switch, Save to Gallery, per-video Panel chips, cover picker,
  fail-closed upload, lifecycle logger.

## Honest consequence — ONE account, ONE daily quota

This is the real cost of the simplification, and the user should
know it before he feels it: with one account there is **no second
account to switch to when the daily quota ends**. On a free account
that is ~5 Veo Lite 8s clips/day (see the estimate line on the
screen); when they are spent, generation stops for the day. A Pro
account gets more. If he ever wants the slots back, the store keys
are unchanged and the change is reversible.

## Verification (this build)

- `flutter analyze`: **0 errors**, 2 pre-existing warnings (the same
  two as v1.24.11), 80 issues total.
- `flutter test` (full suite): **116 pass / 5 fail / 14 skipped**.
  The 5 failures are the SAME pre-existing 5 as the v1.24.11
  baseline — no new failures. The 6 rewritten
  `animation_accounts_test.dart` tests pass, and the 3 new
  `animation_single_account_test.dart` widget tests pass (screen
  shows the Settings Gmail with no slot chips; no app login →
  plain message + Generate disabled; generation uses the single
  stored session).
- Screenshots (fresh, from the real screen via a temporary golden
  rig, rig deleted after use): `animation_v12412_dark.png` /
  `animation_v12412_light.png` in `~/workspace/mj-studio-logo/`.
  Same rig limits as v1.24.11: the sample card's cover pane renders
  grey (`Image.file` never decodes under the test harness); on a
  real phone the cover image shows.

## Honest limits — NOT live-tested

- The single-account card, the not-logged-in disabled state, and
  the slot-1 session carry-over have **never run on a real device
  in this build**. Kotlin is untouched (no MainActivity change),
  but CI is still the first real compile.
- First live check: open Animation Studio — the card must show the
  Settings Gmail and the saved session must still be signed in
  (no re-sign-in needed if slot 1 was signed in under v1.24.11).

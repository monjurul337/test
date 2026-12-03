# ANIMATION v1.24.33 — 'opening' sign-in failure fix

## What the user saw live (2026-12-03, his phone)
Video "chrismas bettary animation not nature", 10s Cinematic, Status:
failed, card error `Video Task stopped at step "opening": Gemini-te
sign in kora nei — age Login tab thek…` — while the bottom bar said
"Gemini: Signed in · Pro".

## Two stores, not one
- The STORED session was alive: `AnimationDriver.checkSession`
  builds a client via `GeminiSessionManager.clientFor` and `client.test()`
  does a real Gemini round-trip. The run passed it (the failure came
  later, as `task-opening`, not `session-expired`), and the bottom bar
  reads the same stored session — so "Signed in · Pro" was correct
  for the stored session.
- The HEADLESS Gecko tab is what failed: `browserVideoHeadless` →
  `ensureGeminiTab` opens/loads `gemini.google.com` in a hidden session
  of the ONE shared GeckoRuntime, and the in-page driver waited up to
  60s for the composer. The tab's PAGE was the Gemini login screen —
  its cookie jar unsigned-in, or the tab STALE (`ensureGeminiTab`
  REUSES the open session without reloading, so a tab opened before
  the sign-in/renewal still shows the old login page). The stored
  session JSON is never injected into the tab.

## Root cause (added same day, voice call): a false-positive race
The user then reported sign-in IS done (re-signed-in / restarted) and
'opening' STILL comes every time — so the stale tab alone is not the
whole story. `gemini_bridge.js` threw `__signin__` on the FIRST poll
that saw any visible "Sign in"/"Log in" button (`videoFindBtn` is a
SUBSTRING match over every visible button/link; `videoWaitFor` polls
every 500ms). On his slow network the Gemini page shows the signed-out
header / pre-hydration "Sign in" button for seconds while loading,
so the job failed even with a fully valid session. A restart /
re-sign-in cannot fix a race.

## The fixes (v1.24.33)
1. **Bridge race fix** (`gemini_bridge.js`, opening wait): the wait now
   only looks for the composer. The sign-in wall is concluded AFTER
   the 60s wait, and only if a Sign in button is STILL present then.
   A genuinely signed-out page still fails with `__signin__`.
2. **Reload-retry** (stale-tab case): when a job fails at step
   'opening', Dart reloads the hidden Gemini tab ONCE
   (`AndroidVideoDriver.reloadGeminiTab()` → new Kotlin
   `GeckoBridge.reloadGeminiTab`, `loadUri(GEMINI_URL)` on the
   existing session, same waiter mechanism as `ensureGeminiTab`)
   and re-posts the same job once with a fresh jobId. One retry
   only; a failed reload re-posts nothing. Never reloads per job —
   the tab is shared with the page transport `geminiFetch`.
3. **Wording** (`gemini_bridge.js:758`): "Gemini-te sign in kora nei
   — age Login tab theke sign in koro." →
   "Gemini-te sign in kora nei — Settings > Gemini web session theke
   sign in koro." MJ has no Login tab; sign-in lives in Settings.
4. **Bottom-bar honesty**: a `task-opening` failure now marks the
   session warning (`sessionExpired`) in `AnimationService.run` /
   `runBulkOneMessage`, so the bottom bar stops claiming
   "Signed in · Pro" and points at Settings > Renew sign in — the
   correct recovery path (Renew re-signs-in via the app browser,
   which re-seeds the shared jar).

## Tests
- `test/animation_opening_reload_test.dart`: fake-driver retry
  (opening error → exactly one reload → second attempt ready);
  still unsigned-in after reload → `task-opening` with the corrected
  message, no "Login tab"; reload itself fails → no re-post;
  non-opening failure is NOT retried; bridge file text assertion;
  service flag + bottom-bar text after an opening failure.
- `test/gemini_bridge_opening_harness.js` (node, real bridge, stubbed
  DOM + fake clock) driven from the same Dart file: transient Sign in
  then composer → job proceeds to batch-done (the OLD bridge fails
  this scenario at 'opening' — verified); never-composer + Sign in
  → 'opening' with the corrected message. Skips when node is absent.

## Limits
- NOT live-tested; Kotlin CI is the first real compile — the reload
  path is Kotlin, so his CI build is the real check.
- First live test: install, Generate one short Neon video — a
  transient Sign in must no longer fail the job; if the jar itself
  is dead it must fail with the corrected Settings message, then
  Renew sign-in from Settings and Generate again.

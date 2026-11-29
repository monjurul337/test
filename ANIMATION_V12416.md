# MJ STUDIO v1.24.16 — Animation session renewal (2026-11-29)

## What the user saw live (2026-11-29 00:14, TECNO Android, v1.24.15)
- Bottom bar correctly said "Gemini: Signed in · Pro" (the v1.24.15 fix works).
- But his generation "Christmas 2027 charging animation" (8s, Neon Glow,
  1620x2880) FAILED. Gallery card: "failed" + red warning icon, empty cover.
- Generation log: `[00:14:13] FAILED: Account 1: The Gemini session expired
  and could not be renewed automatically. Refresh the cookies in the
  Windows app (Settings > Copy session) or paste a new export.`
- So a session JSON existed (hasSession true) but its COOKIES were dead —
  Google refused them at generation time, and no renewal happened. The
  message was also wrong for him: it told an Android user to refresh
  cookies "in the Windows app".
- His network was ~0.26 KB/s at the time, but the refusal came back in
  ~4s (00:14:09 → 00:14:13): a session refusal, not a timeout. Timeouts
  were left alone.

## Root cause (traced, not guessed)
`AnimationDriver.checkSession` built a BARE `GeminiWebClient(session)` —
no `refreshSession`, no `browserFallback`, no `onSessionUpdated`. The
doc comment said that was deliberate ("a fallback could silently spend
ANOTHER slot's account") — written for the 5-slot era. Since v1.24.12
there is ONE account, the shared Settings session, and the app browser
profile IS that same account (Settings sign-in writes cookies from that
profile: `AndroidGecko.signIn()` on Android, the Chrome/Edge profile on
Windows). The "another account" rationale is dead.

With the bare client, `client.test()` → `init()` ran: handshake refused
(401) → `rotateCookies` refused (app rotation is off, correctly, for
browser sessions) → refresh hook null → `_handshakeInBrowser` false
(`_engageBrowser` with no fallback) → threw the gemini_web.dart else
branch ("Refresh the cookies in the Windows app…"). Meanwhile
`GeminiSessionManager.clientFor` — used by every other Gemini feature —
builds the fully wired client: `refreshSession` =
`refreshFromBrowser()` (Android: `AndroidGecko.refresh()` reads the
live cookies from the built-in GeckoView profile, the SAME profile the
Settings sign-in wrote to; Windows: Chromium profile harvest),
`browserFallback` = the signed-in browser transport, `onSessionUpdated`
saves renewed cookies back to the shared store. The animation driver
was the only caller still building a bare client.

## What changed
1. **Driver uses the wired client** (`lib/animation/animation_driver.dart`):
   `AnimationDriver` takes an injectable `clientFactory` (default
   `GeminiSessionManager.clientFor`). `checkSession` runs through it,
   so a refused saved session renews from the app browser's LIVE
   cookie jar before failing, and can fall back into the browser.
   `checkSession` now also returns the session it ENDED with
   (`sessionJson`): when renewal happened, downloads use the FRESH
   session instead of the stale input. The 5-slot doc rationale is
   rewritten. No API key anywhere; sign-in is still his, in the app
   browser — never a password.
2. **Platform-aware expired message** (`lib/gemini_web.dart`):
   new `GeminiWebClient.expiredNoRenewalMessage({isAndroid})`. Android:
   "The Gemini session expired and could not be renewed automatically.
   Settings > Gemini web session theke \"Renew sign in\" koro, tarpor
   abar try koro." Desktop keeps the Windows / Copy-session hint. Fixed
   at the source so no bare-client caller can surface the Windows text
   on Android either. The other expired paths (`_recoverRejectedSession`,
   `_rejectedAfterRefresh`) already use the platform-neutral
   `_signInHint` — checked, unchanged.
3. **Status honesty** (`lib/animation/animation_service.dart`,
   `lib/screens/animation_screen.dart`): a generation that proves the
   session dead sets `AnimationService.sessionExpired` (and logs the
   way out once, next to the FAILED line). The bottom bar then says
   "Gemini session expired — Settings-e Renew sign in koro" instead of
   claiming "Signed in" while every generation fails on the same dead
   session. The flag clears on the next sign-in / renewal / successful
   generation. No new sign-in UI on the Animation screen — sign-in
   still lives only in Settings (standing order). A missing session
   (no JSON at all) is still "Not signed in", not "expired".
4. **Multi-slot leftovers**:
   - "Account 1:" prefix dropped from all driver log lines and the
     session-expired throw; the video-card "Account 1" chip is gone
     (there is only one account). `slotIndex` stays as a parameter
     (always 1) but is never displayed. The "Account plan: Pro." log
     line stays — that is the plan tag, not a slot.
   - A FAILED video card no longer shows the "24fps — 60fps pending"
     chip — no conversion is pending when generation failed. A ready
     card still shows its fps chip.

## Verification
- `flutter analyze`: 0 errors, same 2 pre-existing warnings, 79 issues
  (v1.24.15 baseline restored exactly).
- `flutter test`: 143 pass / 5 fail / 14 skipped (v1.24.15: 134 pass /
  5 fail / 14 skipped; +9 new tests, all passing). The 5 failures are
  exactly the pre-existing ones (gemini_auth_recovery_test,
  gemini_fallback_regression_test, gemini_image_fast_test,
  ringtone_screen_smoke_test, widget_test).
- New tests (`test/animation_session_renewal_test.dart`, 9 tests):
  (a) expired saved session + live browser jar → the driver's check
  renews (refresh hook called once) and returns ok with the FRESH
  session JSON (MockClient: /app 401s on old cookies, 200s on fresh);
  (b) browser jar also signed out → the failure names Settings renewal
  and contains NO "Windows" text; (c) failed video card shows no
  "60fps pending" chip and no "Account 1" chip (ready card still shows
  its fps chip); service flag set on session-expired failure and
  cleared by a later successful generation; bottom bar shows the
  expired line after a proven failure.
- Test-rig note (for the next agent): the screen's `init()` reloads
  the library with REAL file I/O, which never resolves inside
  testWidgets' fake-async zone — a widget test that pumps the real
  screen must drain it with `t.runAsync(...delayed 500ms)` + pump,
  or `init()` stalls before its final `notifyListeners()` and the
  bottom bar stays on its first build (same trap as the v1.24.15
  gallery-clear fix).
- Screenshots: `~/workspace/mj-studio-logo/animation_v12416_top_dark.png`
  and `animation_v12416_top_light.png` (header + Create card only, no
  Gallery — standing rule). Viewed by the agent. Rig limit: icons show
  as empty squares (the MaterialIcons font is not loaded in the golden
  rig); text is real Inter and fully readable. Icons render normally
  on a real device.

## Known limit (NOT fixed here — say so plainly)
On Android the Task step itself is still desktop-only: even with a
live session, `AnimationDriver.generateBatch` throws
'driver-unavailable-android' ("the built-in browser has no script
channel into the Gemini tab"). The v1.24.16 fix removes the session
failure that blocked the user first; the next step on his phone will
be that honest limitation, not a silent session failure. A real
Android Task driver (headless Gecko, as in Zedge Studio) is a
separate build, not part of this fix.

## First live test
1. Settings > Gemini web session > "Renew sign in" (only if the app
   browser is signed out — otherwise the saved session renews itself
   at generation time now).
2. Animation Studio: one short Neon video. The bottom-right corner of
   the actual MP4 must be checked for a watermark (v1.24.5 removal
   rule still applies if one is there).

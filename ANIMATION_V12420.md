# ANIMATION v1.24.20 — screen-off generation: battery-exemption card

User order (2026-11-29): "Mobile lock screen off thakleo jeno
generate hote thake" — generation must keep going with the phone
locked.

## What already existed (verified, not re-built)

The screen-off machinery was already wired for animation:

- `AnimationService.run()` / `runBulkOneMessage()` call
  `KeepAwake.start('animation', ...)` with a matching
  `KeepAwake.stop('animation')` in the `finally` blocks, so the
  whole job — driver + finishProcessing (upscale / cover / 60fps /
  auto metadata) — is covered by the foreground service.
- `KeepAwake` (`lib/keep_awake.dart`) starts the foreground service
  via MethodChannel `ais/keepawake` → `MainActivity` →
  `android_native/kotlin/GenerationService.kt` (foreground service
  + partial wake lock + Wi-Fi lock, notification channel
  `ais_generation`). The same machinery the batch/image flows
  already use live, so the manifest side is proven by those flows
  (the AndroidManifest is not in the tree — CI generates it).
- The lifecycle logger (`_JobLifecycleLogger`) already records
  background/foreground transitions in the Generation log, so a
  screen-off stall can be pinned on the phone vs the page.

## The one gap

The battery-exemption check was NEVER done on the Animation path.
`KeepAwake.batteryUnrestricted()` / `askBatteryUnrestricted()`
were only called from Batch (`batch_screen.dart`) and Settings.
On the user's TECNO (HiOS 14, aggressive battery killer — his
phone's Power Saver lists apps as 'Draining apps'), a
battery-Optimized MJ STUDIO can still be throttled/killed despite
the foreground service. Zedge Studio fixed this exact thing with
a per-session battery-exemption re-check + 'Allow koro' card
(v77). This build ports that pattern to Animation Studio.

## What was added (v1.24.20+82)

1. **Battery card on the Animation screen**
   (`lib/screens/animation_screen.dart`): re-checked every time
   the screen opens (`_checkBattery()` in `initState`, one cheap
   platform-channel call, never blocks opening the screen or
   starting generation). Shown ONLY when the app is
   battery-Optimized on Android, above the Create card:
   "Phone battery save chalu ache — screen off thakle generation
   thamte pare. Unrestricted korle lock screen-eo generation
   cholbe." with an **Allow koro** button (opens the system
   "Let app always run in background?" dialog via
   `KeepAwake.askBatteryUnrestricted()`, then re-checks 2s later)
   and an X to dismiss it for this visit. When Unrestricted, no
   card shows. Off-Android the check is skipped entirely.
2. **Battery state in the Generation log**
   (`lib/animation/animation_service.dart` `_logBatteryState()`):
   one line at generation start in both `run()` and
   `runBulkOneMessage()` — `Battery: Unrestricted — screen-off
   generation cholbe.` or `Battery: Optimized — screen-off-e
   generation thamte pare. Settings > Background theke Allow
   koro.` — so a screen-off stall names the cause in the log.

## What was deliberately NOT changed

The driver, `AnimationService` generation flow, `KeepAwake`, and
`GenerationService` are untouched (already correct). No new
permission, no new service, no new settings page. The Create card
layout is untouched apart from the battery card above it.

## Verification

- `flutter analyze`: 0 errors, 2 pre-existing warnings, 79 issues
  (v1.24.19 baseline restored exactly).
- `flutter test`: 176 pass / 5 fail / 14 skipped. The 5 failures
  are the pre-existing ones by name (`gemini_auth_recovery_test`,
  `gemini_fallback_regression_test`, `gemini_image_fast_test`,
  `ringtone_screen_smoke_test`, `widget_test`).
- New tests (`test/animation_battery_card_test.dart`, 6): card
  shows when restricted / hides when unrestricted / Allow asks
  the system and the card goes away once unrestricted / dismiss
  hides it for the visit / restricted run logs the Optimized
  warning / unrestricted run logs Unrestricted.
- Screenshots (`~/workspace/mj-studio-logo/`):
  `animation_v12420_top_dark.png` + `animation_v12420_top_light.png`
  (header + Create card, no battery card) and
  `animation_v12420_battery_dark.png` (header + battery card).

## Honest limits

NOT live-tested; Kotlin CI is first real compile. First live
test: tap **Allow** on the battery card so the app is
Unrestricted, start one short Neon video, LOCK the screen, and
confirm the video is ready when unlocked — plus the MP4's
bottom-right corner must still be checked for a watermark.

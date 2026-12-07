# Automation Hub v2.2.0 — Web Panel Parity

Web panel (`index.html`) ja dito, Android + Desktop-e ja chilo na — eita te bosano hoise.
Baki shob (upload, AI metadata, GitHub control, locks, format toggles) unchanged.

## Ki ki notun (Android + Desktop, duita tei — same Firebase data, ekshathe sync)

- **Schedule:** din-onujayi slot view (3/6/9/14 din), pending file auto-distribute
  daily-limit slot-e (pinned age, `scheduledDate` somman kore), proti din-er run
  countdown, Seasonal Radar (11 event — New Year theke Christmas, 45–60 din age
  "Upload Now"), slot-e tap kore Move-to-date / Unpin.
- **Earnings:** Split by Platform, Split by Content Type, Day-by-Day table,
  Payments History, Portfolio Status (Approved/Pending/Rejected + filter),
  Top Niches + Best Category, 1-Click Live Earnings Sync bookmarklet (Copy Code).
- **Queue:** pick kora file-er preview strip (image thumb, video/audio icon;
  EPS/AI/SVG-te shotti kotha — "JPG preview is generated on upload", kono fake
  render na), Export CSV button.
- **VPN:** multiple profile (WireGuard/OpenVPN), config detector (endpoint, key
  check), Live Test stepper (Dispatch → Connect → Verify IP → Ready) + IP
  Before/After + GitHub run link, Proxy card + Quick Paste. Purono single-config
  field-eo lekha hoy, jate purono web/desktop porte pare.
- **Android sudhu:** Platform Matrix tab notun (7th tab, bottom nav scrollable),
  Dashboard-e 5 KPI row.
- **Desktop sudhu:** Dashboard-e 5 KPI row + Recently Added + schedule countdown
  pill, Matrix-e AI Generated Flag row.

## Ja port kora hoy nai
- Schedule drag-and-drop (web-e slot drag kora jay): tap → Move-to-date dialog
  diye same kaj hoy.
- VPN test-er auto-poll (web 5s-e poll kore): "Refresh status" button + top-bar
  LIVE refresh diye dekha jay.

## Verify
- Desktop: `flutter analyze` — No issues found.
- Android: Kotlin compile kora jay nai ei VM-e (Android SDK nei) — CI / Android
  Studio-te prothom build-e compile check korte hobe. Symbol + delimiter review
  kora hoise, kono leftover reference nei.

## v2.2.1 — CI build fix (2026-12-07)
Prothom CI build-e 6-ta Kotlin compile error aschilo, 3-ta karon:
1. `ApiClient.kt`-er KDoc-e `/*` lekha chilo (`earnings/*,`) — Kotlin-e block
   comment nest kore, tai comment-ta file-er sesh porjonto khula chilo ar
   `buildLiveSyncBookmarklet` function-ta gile felchilo (3-ta error-er mul).
2. Schedule dialog-e `HubGoldButton("Save")`-e `palette` deoa hoy nai.
3. `ScreensControl.kt`-e `CircleShape`-er import chilo na.
Tin-ta-i thik kora hoise; shob Kotlin file-er comment/string/brace scan clean.

## v2.2.2 — Web-panel design parity (2026-12-07)
User screenshot-e dekhailo desktop-er design web panel-er moto hoy nai — tai
Android + Desktop duita-r-i design web CSS onujayi notun kore bosano hoise
(function ager motoi ase, sudhu chehara bodleche):
- Fonts: Outfit (heading/number) + Inter (body) asol TTF bundle kora hoise
  (Android res/font + Desktop assets/fonts).
- Sidebar header: dark-e kalo gradient + shona lekha (light-e shona gradient +
  kalo lekha); active menu shona gradient pill + kalo lekha.
- Topbar notun (Desktop): tab title + LIVE chip + theme + refresh.
  Android top bar-eo LIVE chip + refresh.
- Hero: shomoy-onujayi greeting ("Good morning/afternoon/evening, Automation
  Hub"), boro shona ghori (ring nai, 34px), countdown pill (h/m/s ticking),
  solid gold Upload + ghost View Earnings button.
- Stock Earnings: boro wrapper card khula — section head + 6 site card
  (nijer rong, monogram, Live/Pending pill, payout progress bar, "N sales ·
  Synced X ago") + summary bar.
- Stat cards: ager 5-ta shada KPI-er bodle web-er 10-ta card (gradient icon
  chip soho): Queued, Submitted, Failed, Daily Batch Limit, Scheduled Days,
  Vectors/Photos/Videos/Audios/Templates-PSD.
- Recently Added: web-er moto card grid (title, TYPE · status, target chips),
  thumbnail/SEO pill nai.
- Verify: Desktop `flutter analyze` clean + dark/light golden screenshot
  dekha hoise; Android Kotlin scan clean (comment/string/brace) — asol Gradle
  compile + phone/PC-te live run ekhono user-er korte hobe.

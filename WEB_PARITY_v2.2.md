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

# ANIMATION v1.24.32 — NEW FINAL logo: neon glassy MJ (2026-11-30)

User order: "Ata final logo". The neon glassy SVG supersedes Logo1.svg
(blue M #006AEB + grey J #6B6C6F on white, v1.24.23) everywhere.

## Source (applied verbatim — never recoloured, never redrawn)
- `workspace/mj-studio-logo/mj_studio_logo_neon_glassy.svg`, byte-identical
  to the user-supplied `workspace/user/files/mj-studio-neon-glassy-logo.svg`.
- Mark-only, NO text. Dark obsidian-cosmic glass squircle
  (#131836 → #090C1E → #040610, rect 64..960 of 1024, rx 216) with neon
  MJ letters (cyan #00F5FF → violet → magenta #FF2EF5), glass
  reflections, bloom, sparkles. The dark background IS the design —
  the Logo1 white-background rule does NOT carry over.
- Applier: `workspace/mj-studio-logo/apply_logo_neon_glassy.py`
  (proven v1.24.14/23 recipe: 2048px rsvg render, LANCZOS downscale
  only, true alpha, no sharpening). Logo1 files kept as history.

## Where applied
- `assets/icon/app_icon.png` (1024, transparent corners — the icon IS a
  squircle; an opaque dark canvas would show as a dark square on light
  in-app backgrounds) — used by the login tile, home, settings, batch.
- `assets/icon/app_icon.ico` (16–256px) — Windows exe + installer
  (`installer/windows.iss` → `windows/runner/resources/app_icon.ico`).
- Android legacy `mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png`
  (48/72/96/144/192, full icon) and `ic_launcher_foreground.png`
  (same full icon — the foreground IS the complete squircle).
- `assets/icon/android/values/ai_studio_colors.xml` → `#090C1E`.

## Adaptive background: #090C1E — and why
The squircle's diagonal gradient runs #131836 (top) → #090C1E (48%) →
#040610 (bottom), and the orbs lift the top/left edges with cyan glow
and the bottom-right with magenta glow, so no single colour matches
all four corner arcs. #090C1E is the SVG's own middle stop and the
measured base tone: the two cleanest edge samples (bottom/right
midpoints, least orb glow) are (16,20,43) and (18,21,47) — within 30
per channel of #090C1E. Verified by measurement: foreground composited
over #090C1E at 1024, worst corner-to-interior luminance step 82.6
(≤100 = blends; a white background would step ~170).

## Measured verification (applier output)
- 2048 render corner (0,0) alpha 0 (transparent outside squircle);
  squircle body bbox alpha≥200: x 128–1919, y 128–1919 (= 64..960 ×2).
  The alpha>10 fringe (105–1942) is the SVG's own drop shadow.
- Neon gradient present: 50,039 px near #00F5FF, 116,459 near #7C3AED,
  80,789 near #FF2EF5. Interior just inside top rim (50,71,94),
  luminance 67 — dark navy.
- Squircle alpha edge width: 1px at 2048 AND 1px at 1024 — the LANCZOS
  downscale added no blur. 48px: 126 neon pixels, luminance stddev
  58.9 — the letters still read at launcher size.
- No fit shrink: the letters sit inside the squircle with margins by
  design (the v1.24.26 "54% mark" lesson was for the white Logo1 mark;
  this is a complete icon — do NOT shrink the letters or add margins).

## Tests / checks
- `flutter analyze`: 0 errors.
- `flutter test`: full suite — the 5 pre-existing failures
  (gemini_auth_recovery_test, gemini_fallback_regression_test,
  gemini_image_fast_test, ringtone_screen_smoke_test, widget_test)
  remain the ONLY failures.
- New: `test/app_icon_neon_glassy_test.dart` — icon assets exist at
  all densities/sizes, squircle + neon gradient present, adaptive
  background is #090C1E, login tile uses the new icon.

## First live test
Install on his phone: launcher icon + login screen must show the dark
glassy neon MJ, sharp, no clipping. No Dart logic changed (icon is
data); Kotlin CI is first real compile.

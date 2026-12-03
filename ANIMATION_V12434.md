# MJ STUDIO v1.24.34 — launcher icon fit (2026-12-03)

User live report (home-screen screenshot): the neon MJ launcher icon is
CUT on his phone — the squircle's left/right rims are not visible, the
M's left stem and the J are sliced; top/bottom rounded corners intact.

## Cause

His launcher (TECNO HiOS) crops the adaptive-icon foreground to a
tight window (visibly ~58-60% of the layer wide). Android's
guaranteed-visible safe zone is only the central 66dp of the 108dp
foreground layer (61%). The v1.24.32 adaptive foreground was
full-bleed — squircle body 6.25%..93.75%, letters 18.5%..81.5% — so
everything outside the window got cut. The v1.24.32 "no fit shrink"
decision was wrong for this launcher; the v1.24.26 Logo1 lesson (fit
inside the safe zone) applies here too.

## Fix (launcher assets only)

`~/workspace/mj-studio-logo/apply_logo_neon_glassy.py` now renders the
LAUNCHER tiles — legacy `ic_launcher.png` and adaptive
`ic_launcher_foreground.png`, all densities — with the squircle
artwork scaled to 58% of the canvas width, centred on a transparent
background (one LANCZOS downscale from the 2048 master, same recipe).
The letters then sit at ~29%..71% of the layer — inside even his
tight window. SVG, colours, and the dark background are unchanged;
adaptive background stays #090C1E.

NOT touched (shown as-is, no mask crop — they looked right in the
v1.24.32 login screenshots): `assets/icon/app_icon.png` (in-app +
login tile) and `app_icon.ico` (Windows), both still full-bleed.

## Verification (measured, not by eye alone)

Applier output (all asserted):
- Foreground 192px: squircle body 20.8%..78.1%, neon letters
  29.7%..69.8% — inside the central 55% safe zone (22.5%..77.5%).
- 58% crop simulation (foreground over #090C1E, central 58% window):
  letter glow 87..572 of 593 (inside with margin), squircle alpha
  0..592 (rim reaches both window edges).
- Adaptive composite corner-to-interior step 66.7 (blends, ≤100).
- 48px launcher tile still reads: 124 bright pixels (lum>120),
  luminance stddev 42.9 — verified by eye (MJ + rim clear at 48px).
- All densities re-checked independently: squircle ~21%..78%,
  letters ~29%..70% at mdpi/hdpi/xhdpi/xxhdpi/xxxhdpi.

Tests: `test/launcher_icon_safe_zone_test.dart` (5 tests — foreground
+ legacy letter bbox inside the central 55% at xxxhdpi and mdpi,
squircle ~58% centred, 58% crop simulation, app_icon stays
full-bleed). Screenshot `preview_neon_glassy_launcher_fit.png`
shows the icon at 256/96/48px inside a simulated tight launcher
mask — full MJ + rim visible in every size, nothing sliced.

## Honest limits

NOT live-tested; Kotlin CI is first real compile. First live test:
install on his phone — the home-screen icon must show the FULL MJ
with the squircle rim visible on all four sides, nothing sliced. The
icon will look a little smaller on the home screen than before,
because the artwork now sits inside the safe zone instead of
filling the tile.

# MJ STUDIO v1.24.14 — Clear buttons + English bulk switch + logo fix (2026-11-28)

Four small changes, all ordered by the user on voice calls while
looking at the Animation screen and the app icon on his phone.

## 1. Clear button for the prompts box

- A small **Clear** button sits in the "Prompts — one per line" label
  row, at the top-right of the prompts box (`animClearPrompts`).
- One tap empties ONLY the prompts text box (field + `promptsText`).
  It does NOT touch Style, Gemini model, Duration, Seamless loop, the
  bulk switch, the Gallery, or the Generation log.
- Disabled (greyed out) while the box is empty or a generation is
  running. No confirmation dialog.

## 2. Bulk one-message switch: English + moved

- The switch is now in English, exact text:
  - Title: **"Send all prompts in one message"**
  - Subtitle: **"Gemini creates every video in one task. Off = one
    message per line (safer)."**
- The old Banglish label/subtitle ("Ek message-e shob prompt" + the
  Banglish subtitle) is gone — no Banglish text for this switch
  anywhere in the app code.
- It moved to directly BELOW the prompts box (it used to sit after the
  Seamless loop switch). Card order is now: prompts box (+ Clear) →
  bulk switch (only when 2+ lines) → Style / Gemini model / Duration
  dropdowns → Seamless loop → info note.
- Behaviour is unchanged: per-line stays the default/safe mode; ON =
  one Gemini Task message for all lines.

## 3. Gallery "Clear all" button

- A **Clear all** button sits in the Gallery header, next to
  "Upload all to Panel" (`animClearAllGallery`, danger style).
- Tapping asks ONCE ("Clear all videos?" — the dialog states that
  already-uploaded panel records are NOT deleted), then removes ALL
  videos from the LOCAL gallery only: local MP4 + cover files are
  deleted best-effort and the library rows are dropped
  (`AnimationService.clearGalleryLocal()`).
- It NEVER touches panel records (unlike the per-video trash icon,
  which deletes the Firebase queue entry + R2 files for a published
  video), prompts, settings, or the log. Hidden while the gallery is
  empty; disabled while a generation is running. Per-video trash
  icons are unchanged.

## 4. Logo fix — blur + tearing (V9 full lockup, unchanged design)

- Blur cause: the old pipeline rendered the SVG at 1024, cropped the
  lockup, then UPSCALED it to 760px and sharpened it with UnsharpMask
  (radius 2, 140%) — upscaling a raster blurs it, the sharpening
  added halos.
- Tearing cause: the mark was pasted as a hard opaque rectangle and
  the adaptive foreground was cut out with COLOR-DISTANCE keying
  (near-navy → transparent), which chewed the glass halo's soft edge
  into a ragged greenish fringe with a visible rectangle seam.
- Fix (`mj-studio-logo/apply_svg_logo_v9.py`): the user's SVG is now
  rendered at 2048 with rsvg-convert and only ever DOWNSCALED with
  LANCZOS; the transparent variant comes from a temp copy of the SVG
  with ONLY the Obsidian_Canvas navy rect removed (the user's original
  SVG is never edited), so the adaptive foreground uses TRUE ALPHA —
  the keying code path is deleted. No sharpening was needed: the
  squircle rim transition measures 1px, crisp. Verified: no seam
  (corner == margin == exact #000068), no green fringe (max G−R 2–3,
  limit 12), mark bbox inside every output, foreground alpha bbox
  inside the Android adaptive safe zone.
- Design unchanged: V9 full lockup, verbatim — no redraw, no
  recolour, no text change. The text-less (mark-only) launcher is NOT
  applied: the user has not answered whether it is launcher-only or
  everywhere. A mark-only preview sheet is supplied for comparison
  (`mj-studio-logo/preview_markonly_v12414.png`); the full-lockup
  preview is `preview_supplied_v12414.png`.

## Everything else

Untouched from v1.24.13: no account card, Pro/Free pill in the card
header, dropdowns (Neon default, Carbon locked), prompt rules, bulk
one-message behaviour, Save to Gallery, per-video Panel chips, cover
picker, fail-closed upload, single Settings-Gmail account, session
rules (sign-in lives in Settings' "Gemini web session" card).

## Verification

- `flutter analyze`: 0 errors (2 pre-existing warnings, 79 issues —
  v1.24.13 baseline was 80; no new issues).
- Full suite: **127 pass / 5 fail / 14 skipped** — the v1.24.13
  baseline (121 pass) plus the 3 new `animation_create_card_test.dart`
  tests and the 3 new `animation_gallery_clear_test.dart` tests, all
  passing. The 5 failures are the same pre-existing 5.
- Test-rig note: the gallery tests seed videos into the service, so
  the path_provider mock returns a real temp dir (a null docs dir
  would make `init()` wipe the seeded library), the viewport is tall
  (the Gallery card is below the Create card in a ListView), and the
  service-level test is a plain `test` — as `testWidgets` it hung,
  because the real file I/O in `_saveLibrary` never resolves inside
  the fake-async zone.
- Screenshots `animation_v12414_top_dark.png` /
  `animation_v12414_top_light.png` are cropped to the Create animation
  card only (header + card, no Gallery — the user asked for no Gallery
  in the shot), and `animation_v12414_gallery_dark.png` /
  `animation_v12414_gallery_light.png` show the Gallery header with
  "Upload all to Panel" + "Clear all". Cover pane grey + picker
  loading text are test-rig limits; a real phone shows real frames.

## Honest limits

- NOT live-tested. No Kotlin change in this build, but CI is still the
  first real compile.
- First live test is still the one short Neon video, checking the
  bottom-right corner of the actual MP4 for a watermark.
- The full-lockup text is a smudge at 48px by nature (the mark-only
  preview reads clearly at 48px); the user has not yet said whether
  the launcher should go mark-only.

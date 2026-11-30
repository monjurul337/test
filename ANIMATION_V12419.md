# MJ STUDIO v1.24.19 — AI metadata ON the video card

User order (2026-11-29): "Card ei jeno metadata dekay" — the metadata
should show on the video card itself, not only in the "Edit listing"
dialog.

## What changed

`_videoCard` (`lib/screens/animation_screen.dart`) now shows the
metadata under the title/chips area:

- the DESCRIPTION in `bodySmall`, max 2 lines, ellipsis;
- the TAGS (the CSV as stored) in a muted line under it, max 2 lines,
  ellipsis.

The block appears ONLY when the video actually has metadata
(description or tags non-empty). When both are empty the card looks
exactly as before — no empty block, no extra height.

The v1.24.18 states did not move: while the fetch runs the card still
shows "AI Metadata banacche…", and a failed fetch still shows the
Banglish note + Retry. When metadata exists AND the failed flag is set
(stale metadata + a failed refresh), the Retry stays visible next to
the shown metadata.

Nothing else on the card changed: cover pane, chips, Panel chips,
cover picker and action icons are untouched. No new screen, no new
dialog, no expand/collapse.

## Verification

- `flutter analyze`: 0 errors, 2 pre-existing warnings, 79 issues
  (v1.24.18 baseline restored exactly).
- `flutter test`: 170 pass / 5 fail / 14 skipped. The 5 failures are
  the same pre-existing ones by name (`gemini_auth_recovery_test`,
  `gemini_fallback_regression_test`, `gemini_image_fast_test`,
  `ringtone_screen_smoke_test`, `widget_test`).
- New tests in `test/animation_card_metadata_test.dart` (4): card shows
  AI title + description + tags; block hidden when description and
  tags are both empty; long description ellipsized to 2 lines;
  failed-metadata Retry stays next to shown metadata.
- Screenshots (temporary golden rig, deleted after use):
  `animation_v12419_top_dark.png`, `animation_v12419_top_light.png`
  (header + Create card only) and `animation_v12419_card_dark.png`
  (Gallery card with AI title, description and tags). "Cover frames
  load hocche…" on the card shot is the known test-rig limit.

## Honest limits

NOT live-tested; Kotlin CI is first real compile. First live test: one
short Neon video on his phone — the card should show its AI title,
description and tags by itself, and the MP4's bottom-right corner
must still be checked for a watermark.

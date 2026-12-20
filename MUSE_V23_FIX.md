# Muse AI Engine Fix (v1.30.23+91)

## Root cause (proven by harness reproduction of v1.30.22)
Image generated inside Muse but the app never showed it.

`generating()` in `lib/muse_web.dart` inferred generation from page
TEXT: `/(generating|creating image|thinking|...)/` on the last
3000 chars of body text. Our own draw prompt (`geminiDrawPrompt`)
contains the ORIGINALITY instruction **"before generating, search
and check for similar existing images"** - so the prompt bubble
itself matched forever. `gen` never became false, and the
More options -> Download rescue was gated on `!gen`, so it NEVER
ran. In the hidden 0x0 Gecko tab the generated `<img>` does not
mount (v1.30.18), candidates stayed 0, and the app polled for
15 minutes showing nothing.

Harness (simulated thread: prompt bubble with the real
instruction, no `<img>`, assistant React/Share/More options,
Download -> blob JPEG): v1.30.22 driver = `moreClicks=0`,
`generating=seen`, wait pending. v1.30.23 = captured
`more-download-raw`, one More click, one Download click.

The same false `generating()` also gave museSend fake "sent"
evidence from the typed prompt text.

## Fixes
1. `generating()`: no body-text phrase check at all. Only scoped
   `aria-busy` (not header/nav/aside/footer/form) and a Stop
   button with a real >=8x8 rect, opacity >= 0.2, not hidden/
   aria-hidden (visible() returns true for everything in the
   0x0 tab, so a mounted inactive Stop also read as generating).
2. Rescue gate: not blocked by `gen`, not blocked by a stuck/
   decoy candidate (only by a candidate not yet tried). Short
   30s budget while generation truly runs, 120s after.
3. Download wait: was 20s per button - too short for fs.raw on
   slow net, and a late blob got poisoned into the next
   attempt's `beforeClickSet`. Now budget-bounded (up to 120s),
   capture stays ON for the whole wait, and a late-blob check
   each loop accepts the explicit download blob whenever it
   arrives. `museSend` clears stale download capture so a
   previous command's blob can never be returned.
4. `findAssistantMoreBtns`: a single Share-paired More counts
   (user More may not mount in 0x0); Share pairing no longer
   climbs into a container holding another message's More.
5. Menu item: single click first, pointer gesture as fallback
   (was pointerTap + click = double select). pointerTap now
   carries pointerId/isPrimary.
6. `magicOk` floor 25 KB -> 8 KB (dimsOk >=384px is the real
   gate; compact generated JPEG thumbnails were rejected as
   "not an image"). Dart remote download floor aligned.
7. Diag adds `genNow=` so one screenshot shows live state.

## Verification
- Harness A: normal thread, Download blob delayed 23s (> old
  20s limit) - captured, moreClicks=1, dlClicks=1.
- Harness B: decoy pending background candidate - tried, failed,
  rescue still ran and captured.
- Harness C: single Share-paired More button - captured.
- flutter analyze / tests: see delivery note.
- Live proof still needs his phone: Muse generate 1, image must
  appear in the app matching the newest Muse chat.

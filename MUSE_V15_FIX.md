# Muse AI Engine v1.30.15 Fix

## Root Cause (Live Android Screenshot Evidence)
The app captured a `256x256` (`17399B`) brown briefcase UI icon (`raw 17399B 256x256`) instead of the generated `9:16` portrait Christmas tree sitting between the prompt bubble and the `+ Message` composer.

Why it slipped through:
1. `dimsOk` (`>= 256`, `>= 120`, `>= 40000`) and `magicOk` (`> 5000`) allowed `256x256` / `17.4 KB` UI icons.
2. `inReply(e)` only checked `DOCUMENT_POSITION_FOLLOWING` after the prompt bubble without bounding above the `+ Message` composer (`boxNow`), so post-composer bottom-bar/drawer elements also passed as Tier 2.
3. The `remoteUrls` CORS fallback could hand off size-rejected candidates to Dart without checking dimensions.

## Fixes
- Raised `dimsOk` to `max >= 384`, `min >= 200`, `area >= 90000` (matching `museChatStateObj` `bigImgs` and canvas check) and `magicOk` to `> 25000` bytes.
- Bounded `inReply(e)` strictly between the prompt bubble (`FOLLOWING`) and the `+ Message` composer (`PRECEDING`), and rejected post-composer elements in `eligibleTier()` as `chrome`.
- Blocked `sizeRejected` (`too small` / `not an image`) candidates from falling through to `remoteUrls`, and enforced the same `> 25 KB` + `384x200 / 90k px` check inside Dart `_downloadRemoteUrls`.

## Additional Root Cause Found in Chromium Verification
4. **Image-only assistant reply bubble tie bug**: When Muse replies with an image and no extra text (exactly as in the live screenshot), the outer chat wrapper has the **exact same `innerText.length`** as the user prompt bubble. Because `hits.sort` only compared text length, the stable sort picked the outer wrapper as `bubble`, causing `isInsideBubble(realImage)` to return `true` and **reject the real Christmas tree as `outside`**.
   - **Fix**: Added an innermost-descendant tie-breaker (`if (a.contains(b)) return 1; if (b.contains(a)) return -1; return at(b) - at(a);`) so `bubble` always resolves to the exact prompt bubble, never its enclosing chat container.

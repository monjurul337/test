# Muse AI Engine Fix (v1.30.24+92)

Live debug dump from his phone (2026-12-20, v1.30.22 run, diag
without genNow/dlStep = old version) showed the real thread DOM:
- Assistant action bar: React / Reply / More options. NO Share
  button - v1.30.23's Share pairing would never match; only the
  reverse-order fallback would have tried the assistant More.
- Send and Stop BOTH mounted at the same composer spot after
  generation, both passing the old visible() filter.
- Only img mounted: 256x256 sidebar space-icon (chrome). The
  generated image is not in the DOM in the 0x0 tab - More ->
  Download remains the capture route.
- Reply text present ("Nature wallpaper, 9:16 - baniye dicchi."),
  bubble=true, cand=0, generating=seen (old text check).

Fixes on top of v1.30.23 (supersedes it before his test):
1. Action-bar pairing accepts React / Reply / Share siblings.
2. generating(): Stop counts only when Send is not equally
   shown (real rect + opacity + pointer-events for both).
3. Rescue download budget: 30s only while gen is fresh (<60s),
   then 120s - a stuck gen flag cannot cap slow-net downloads.
4. Debug dump buttons now include rw/rh/opacity/pointerEvents
   so the next dump proves the Stop/Send state exactly.

# MJ Studio v1.30.7 - Muse capture/recovery fix

Live evidence (2026-12-18): Monjurul opened muse.ai himself and
the image WAS generated there. Prompt submission + Muse generation
work; the app's wait/capture missed the finished picture.

Capture weaknesses fixed in lib/muse_web.dart driver:
- img visible only via srcset / <picture><source> / data-src was
  invisible (src empty) -> imgUrls() collects all, snapshot covers
  displayed variants.
- Lazy imgs never load in the hidden view=0x0 tab
  (IntersectionObserver never fires) -> forceLoad(): eager,
  data-src/srcset promotion, scrollIntoView, decode().
- Portrait chat thumbnails (e.g. 180x320 natural) rejected by the
  old >=200x>=200 rule -> dimsOk max>=256, min>=120, area>=40000.
- One bad pending candidate blocked the real one (only top tried)
  -> up to 6 candidates tried per poll, throttled per src.
- Snapshot poisoning: lazy data-* URL of a placeholder img was
  snapshotted pre-send, so the swapped-in real picture read as
  "already seen" -> snapshot excludes lazy URLs of placeholder
  imgs; old history lazy imgs guarded by pre-send imgCount +
  displayed-src-change check (rej.oldLazy).
- Shadow-DOM imgs now scanned; rejection reasons in diag
  (rej seen/small/alt/chrome/oldLazy); error phrases matched only
  in page tail (stale sidebar text no longer fails the wait).
- Fetch download has a 110s abort so one hung URL cannot eat the
  whole chunk on slow net.

Recovery:
- Wait failure/timeout -> recovery scan of current page, then
  muse.ai reload + rescan, before failing. Only images not in the
  pre-send snapshot are taken; never re-sends (no quota risk).
- Settings > Muse web session > "Recover last Muse image":
  pulls newest generated picture from the session, saves to
  Downloads with path + KB shown.

Honest limit: live muse.ai capture still only provable on his
phone (no signed-in session here; Android compile CI-first).

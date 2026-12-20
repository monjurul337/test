# v1.30.11 Muse re-check fix

Verification pass over v1.30.10 (Muse only) with adversarial harness
(shipped driver extracted, headless Chrome, fake muse.ai). Two real
bugs proven and fixed:

1. Reference image inside the user bubble was captured as the result.
   compareDocumentPosition reports a descendant as
   FOLLOWING|CONTAINED_BY, so the attachment preview passed the
   in-reply check and outranked the smaller generated card.
   Fix: bubble-contained images are never candidates; ranking now
   prefers latest-in-reply over larger area.
2. A result finishing between wait chunks was permanently suspected
   when the generating indicator was missed: firstSeenAt resets per
   chunk, so the first-10s suspect rule fired at every chunk start.
   Fix: suspect/early rules apply to the first chunk only
   (startedBefore carried by Dart; recovery scans exempt).

Also: prompt-bubble search tries shorter prefixes when the bubble
renders truncated/collapsed.

Harness after fix: normal+bag token rotation OK (gen), ref-in-bubble
OK (gen, ref outsideReply), multi-reply decoy OK (gen), link-wrapped
OK, bag-only correctly returns nothing, suspect-carry chunk2 OK
(gen). Bubble-truncated and image-before-bubble fail safe (no wrong
image; recovery scan remains available).

Analyze 0 errors (78 baseline issues). Tests +87 pass, ~14 skipped,
-6 pre-existing failures (same as v1.30.10 baseline).

# ANIMATION — v1.24.22: stronger originality clause (no resemblance to common copyrighted works)

## What the user ordered

"Copyright common similar jeno na dey ata aro strong koro" — make the
copyright/originality protection stronger so a generated video does not
come out looking similar to common copyrighted works.

## Why "not a copy" was not enough

Two layers already existed: (1) the input-side Copyright Guard
(RingtonePolicy, ~70 terms) blocks flagged prompts before sending;
(2) the originality clause appended to every master prompt, last
strengthened in v1.24.18. But "not a copy" only bans a direct copy —
a fresh render can still LOOK like a popular work (same character
shape, same famous scene, same studio style), and that is what the
user was seeing.

## What changed (prompt only, no UI change)

`lib/animation/animation_spec.dart` — `animationOriginalityClause`
rewritten, still one paragraph appended at the end of every master
prompt. It now ALSO bans:

- **resemblance / similarity** — "not a copy, not a resemblance,
  and not a derivative of any existing artwork, video, character,
  brand or franchise", and the result "could not be mistaken for any
  existing or popular work";
- **style imitation** — "Do not imitate any known artist, creator
  or studio style.";
- **famous-scene recreation** — "Do not recreate any famous scene,
  location or moment.";
- **lookalike prompts** — "If the prompt resembles something that
  already exists, reinterpret it into something completely new and
  unrecognizable as that work."

The v1.24.18 named prohibitions are kept, not replaced: no existing
character, no celebrity likeness, no logo, no trademarked design,
no film scene, no song.

The bulk header in `buildAnimationBulkMasterPrompt` mirrors the same
strengthened list (as v1.24.18 did), and each numbered video carries
the full clause via reuse — verified by test, not assumed.

Untouched: the v1.24.21 background wording, the six style phrases,
the spec suffix, durations, and the input-side Copyright Guard term
list. This build is the clause only.

## Full new clause

> Make it fully original — an entirely new invention, not a copy, not
> a resemblance, and not a derivative of any existing artwork, video,
> character, brand or franchise: a new composition, viewpoint and
> palette that could not be mistaken for any existing or popular work.
> Do not imitate any known artist, creator or studio style. Do not
> recreate any famous scene, location or moment. If the prompt
> resembles something that already exists, reinterpret it into
> something completely new and unrecognizable as that work — no
> existing character, no celebrity likeness, no logo, no trademarked
> design, no film scene, no song.

## Full new example master prompt (verified by running the real builder)

Prompt "neon city rain", Neon Glow, 8s, loop ON:

> Create a vertical video animation: neon city rain. vibrant neon glow,
> high contrast, electric colors. Duration 8 seconds, seamless loop.
> 1620x2880 vertical 9:16, 60fps, realistic, sharp detailed, high
> production value, smooth natural motion, stable framing, clean
> cinematic lighting, rich detailed layered background with depth,
> background in sharp focus, full environment matching the scene, no
> plain or empty background, no text, no logo, no watermark. Make it
> fully original — an entirely new invention, not a copy, not a
> resemblance, and not a derivative of any existing artwork, video,
> character, brand or franchise: a new composition, viewpoint and
> palette that could not be mistaken for any existing or popular work.
> Do not imitate any known artist, creator or studio style. Do not
> recreate any famous scene, location or moment. If the prompt
> resembles something that already exists, reinterpret it into
> something completely new and unrecognizable as that work — no
> existing character, no celebrity likeness, no logo, no trademarked
> design, no film scene, no song.

## Verification

- `flutter analyze`: 0 errors, 2 pre-existing warnings, 79 issues.
- `flutter test` full suite: 178 pass / 5 fail / 14 skipped (177 + 1
  new). The 5 failures are the pre-existing ones, confirmed by name:
  `gemini_auth_recovery_test`, `gemini_fallback_regression_test`,
  `gemini_image_fast_test`, `ringtone_screen_smoke_test`,
  `widget_test`.
- New test in `test/animation_spec_test.dart` ("v1.24.22:
  strengthened originality clause …"): asserts every new key
  phrase in the single prompt, in the bulk header, and once per
  numbered video (clause appears twice in a 2-video bulk, the
  "not a copy, not a resemblance, and not a derivative" phrase
  three times: header + one per video).
- No screenshots: prompt-only change, zero UI change.

## Honest limits

- The prompt can only ASK — Veo still decides what the video looks
  like. The input-side guard remains the hard block for named terms;
  the clause is the second layer.
- If a generated video still looks too close to an existing work, the
  user should send a screenshot of it so the wording can be tuned to
  that case.
- NOT live-tested; Kotlin CI is first real compile.

# MJ STUDIO v1.24.18 — Auto AI metadata for animation videos + prompt hardening

User order (2026-11-29, same turn): "Ha, auto metadata add koro" — after a
finished animation video, the app must take its AI metadata by itself;
and, in the same build, improve the backend animation prompts for
video quality and copyright safety.

## 1. Auto AI metadata (the main change)

### What happens now
When `finishProcessing` finishes a video (status `'ready'`), the service
runs `generateMetadataForVideo(video)` — the same Zedge v161 pattern
("ভিডিও জেনারেশন শেষ হলে অটো মেটা ডেটা নেবে"): a finished video
fetches its own title / tags / description. Bulk is sequential, one
video after the other, like the rest of `finishProcessing` — no
parallel Gemini chats. The retry-from-gallery path calls
`finishProcessing` too, so a re-finished video gets its metadata as
well.

### Reused, not reinvented
- Generator: `GeminiApi.generate` (`lib/gemini_api.dart`) — the same
  Gemini web (cookie) session the image flow uses for metadata, via
  `GeminiSessionManager.savedClient()` (the SHARED `gemini_web_session`
  key animation itself runs on, with its renewal + browser fallback).
  No new sign-in, no API key. The call is `type` = 'Charging Animation
  video' / 'Live Wallpaper video' (the video's panel type),
  `concept` = the video's prompt, `prompt` = the master prompt,
  `file` = the video id. The AI `category` is unused: MJ videos file
  under their panel type, not a Zedge category.
- The generator is injected (`VideoMetadataGenerator` typedef, constructor
  param, production default `_defaultVideoMetadataGenerator`) so tests
  drive the whole flow without a Gemini session.

### Rules
- **Failure never blocks the video.** A failed fetch keeps status
  `'ready'` and sets `AnimationVideo.metadataFailed = true`
  (persisted in the library JSON, so it survives a restart and is not
  retried silently on every screen open). The card shows the Banglish
  note "AI Metadata hoyni — abar try koro." + a Retry button; a later
  success clears the flag. While a fetch runs the card shows a small
  spinner + "AI Metadata banacche…" (`isMetadataGenerating`, in-memory
  only).
- **Never-overwrite, per field.** Only fields that are still empty are
  filled. If the user already typed a title in the Edit dialog, the AI
  title is dropped and the user's title stands; tags/description are
  still filled when empty. When all three are already filled the
  generator is not called at all. A full manual edit (all three fields
  non-empty) also clears a stale `metadataFailed` in `updateMeta`.
- **The Edit dialog stays** as the manual path and still works after
  auto metadata lands.

### Guard (verified, not assumed)
`GeminiApi.parseMetadata` does **NOT** enforce the copyright guard —
it only lowercases/alphanumerics the tags and truncates the fields.
So the AI output is guarded in `generateMetadataForVideo` before it
is saved, with `RingtonePolicy` (the ~340 protected-names guard +
generic-words rule):
- tags go through `RingtonePolicy.cleanTags` — protected tags are
  dropped outright (max 10);
- title/description go through a surgical term-removal (`_guardText`):
  `RingtonePolicy.issues()` names the offending term, it is cut out,
  the field is re-checked (bounded, 8 passes); the field is blanked
  only when nothing usable is left. A protected name can never land
  in a listing.
- `cleanTitle` / `cleanDescription` are NOT reused:
  `cleanDescription` truncates to 3 words / 28 chars for ringtones,
  which would mangle a 200-char video description, and `cleanTitle`'s
  quote/bold extraction is for raw model prose while `parseMetadata`
  already returns a plain title.

### Tests (`test/animation_auto_metadata_test.dart`, 10 new)
Success fills title/tags/description; failure keeps the video ready +
`metadataFailed=true` and retry succeeds; user-edited fields are never
overwritten; all-filled skips the generator (0 calls); protected names
blocked (`Mickey Mouse Christmas Lights` → `Mouse Christmas Lights`,
`disney` tag dropped, `Disney` cut from the description);
generating flag set while the fetch runs; `metadataFailed` round-trips
through JSON; `finishProcessing` auto-runs metadata after ready;
card shows the Banglish note + Retry and tapping Retry fills the AI
title; ready card with AI metadata shows the AI title.

## 2. Backend prompt hardening (same build, same turn)

`lib/animation/animation_spec.dart` — order unchanged (lead + user
prompt + style phrase + duration + loop + spec suffix + originality
clause), no new UI / settings / toggle.

- **Quality:** the spec suffix now asks, after 'realistic', for
  "sharp detailed, high production value, smooth natural motion,
  stable framing, clean cinematic lighting". One short phrase; the
  prompt stays focused.
- **Copyright:** `animationOriginalityClause` now names the traps
  explicitly — "no existing character, no celebrity likeness, no
  logo, no trademarked design, no film scene, no song" — and the bulk
  header (`buildAnimationBulkMasterPrompt`) carries the same list, so
  single and bulk stay consistent. This is the SECOND layer: the
  input-side Copyright Guard (`RingtonePolicy`, ~70 terms) still
  blocks flagged prompts before sending; the guard itself is
  untouched.
- **Honest limit:** the prompt only ASKS. Veo still generates natively
  at 24fps/1080p and the app upscales to 1620x2880 and converts to
  60fps after (the screen already says so honestly) — the encoder
  still decides what comes out.

Tests: the master-prompt order test updated to the new suffix wording,
plus a new test asserting the quality phrase and the strengthened
clause are present in both the single and the bulk prompts.

## Verification
- `flutter analyze`: 0 errors, 2 pre-existing warnings, 79 issues
  (v1.24.17 baseline restored exactly).
- `flutter test`: **166 pass / 5 fail / 14 skipped** (v1.24.17: 155
  pass — +10 auto-metadata tests +1 prompt test). The 5 failures are
  the same pre-existing ones by name: `gemini_auth_recovery_test`,
  `gemini_fallback_regression_test`, `gemini_image_fast_test`,
  `ringtone_screen_smoke_test`, `widget_test`.
- Screenshots: `animation_v12418_top_dark.png` /
  `animation_v12418_top_light.png` (top crops, standing rule) and
  `animation_v12418_card_dark.png` (gallery video card with AI title
  + metadata state — the feature's visible change is on the card).

## Honest limits
NOT live-tested; Kotlin CI is first real compile. First live test, on
his phone: one short Neon video — the card should show its AI title by
itself (no pencil tap), and the MP4's bottom-right corner must still
be checked for a watermark (zero-watermark rule stands).

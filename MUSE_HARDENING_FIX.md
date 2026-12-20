# Muse engine hardening (v1.30.3)

Deep audit of the whole Muse flow (driver JS, session, Android
GeckoView bridge, desktop CDP, settings card) + fixes:

- Driver: scored composer detection (60s slow-net wait, login-page
  fast-fail), reference attach fails loudly instead of silently
  skipping, image snapshot taken AFTER attach (reference preview can
  no longer be grabbed as the result), typing verified with fallback,
  send verified (composer cleared / user bubble / stop button) with
  Enter and Ctrl/Cmd+Enter escalation only when nothing was sent,
  new-image detection excludes sidebar/header thumbnails, avatars and
  small renders and waits for a stable final file, error/limit reply
  fails fast, download tries srcset-largest + retries + canvas
  fallback and verifies image magic bytes, >3.5MB results re-encoded
  in-page (max 2560px) for a small bridge payload.
- Session: saved-session check parses real cookie values; Remove now
  sticks (generation no longer silently re-reads the profile session
  until sign-in/Refresh); status probe polls 15s and detects the
  login page; one automatic retry for pre-send stages only
  (composer/attach/send - zero quota risk); Bangla-friendly
  stage-named errors; returned bytes magic-checked in Dart too.
- Android: hidden Muse tab invalidated after sign-in and on
  composer-stage failure (stale signed-out tab bug).
- Desktop: page-load wait 45s -> 60s for slow net.

Verified with a simulated muse.ai harness in headless Chrome
(textarea+button+reference+traps, contenteditable+Enter+blob,
slow composer/image, login page, limit error, broken send, missing
upload control, status probe) - all scenarios behaved correctly.
Live muse.ai generation still needs the user's own sign-in test;
no 100% guarantee is claimed.

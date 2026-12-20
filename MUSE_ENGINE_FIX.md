# v1.30.0 - Firebase r-final-f0c62 + Muse AI third engine

Base: MH STUDIO v1.29.0+67 (imga_final.zip). Two changes only; name,
logo, UI, Cloudinary and Gemini engines unchanged in behaviour.

## 1. Firebase swap
Old project replaced everywhere by `r-final-f0c62` (RTDB URL + public
web API key in `lib/cloud_sync.dart`, setup doc updated). Old
accounts do NOT carry over - create a fresh account in the app.
Email/Password sign-in and the per-user RTDB rules must be enabled
on r-final-f0c62 (see CLOUD_SYNC_SETUP.md).

## 2. Muse AI engine (session login, no API key)
- Settings > Image engine: Cloudinary / Gemini web / **Muse AI**
  (persisted in the existing `image_engine` pref).
- Settings > **Muse web session** card: Sign in (muse.ai in the
  app's own browser profile - Windows Chrome/Edge window, Android
  built-in GeckoView), Refresh, Test, Remove. Cookies saved in OS
  secure storage under `muse_web_session` and cloud-synced like the
  Gemini session. Status shows signed-in only, never an email.
- Generation (`MuseImageApi`, serial queue): the driver runs inside
  the signed-in muse.ai page - types the prompt in the composer
  (textarea / contenteditable / textbox fallbacks), attaches
  reference images when a file input exists, sends (send-button
  aria-labels, Enter fallback), waits for the NEW large picture and
  downloads it with the page session. Then the SAME pipeline as
  Gemini: crop -> built-in AI upscale -> exact target size
  (9:16 = 1620x2880 JPG, <= 8 MB).
- No silent fallback: missing/expired session = clear error
  ("Settings-e giye Muse sign in koro"); every failure names its
  stage (composer / send / wait / download) for a screenshot.

## Honest limit
The muse.ai page structure was NOT live-tested at build time (no
signed-in session available to the builder). First test: sign in,
select Muse AI, generate 1 image, check the size. If a stage fails,
screenshot the error and it gets fixed from that.

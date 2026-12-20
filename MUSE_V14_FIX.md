# v1.30.14 Muse final hardening

1. Android `background.js`: tracks in-flight `muse_eval` IDs per tab port and immediately returns `tab_navigated` on `onDisconnect`, eliminating 2-6 minute hangs when `muse.ai` navigates mid-eval.
2. `lib/muse_web.dart`: sends explicit `Accept: image/jpeg,image/png,image/webp,*/*;q=0.8` in both JS `fetchBuf` and Dart `_downloadRemoteUrls` so CDNs / Next.js don't serve unsupported `image/avif`.
3. `lib/muse_web.dart`: `museSend` rethrows `MuseWebException(expired: true)` immediately instead of hanging 15 min in `museWait`.
4. `lib/muse_web.dart` + `lib/gemini_image_api.dart`: resets `lastCaptureDiag` on every Muse generation and scopes it strictly to `muse-web`.

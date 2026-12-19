# v1.30.12 Muse capture & CORS download fix

Live report: image WAS generated on muse.ai, but MJ Studio did not show/capture it.

## Root causes fixed in `lib/muse_web.dart`
1. **Next.js / proxy URL collision in `normUrl()`**: stripping the entire query string collapsed `/_next/image?url=...` (and `?id=` / `?key=` proxies) for ALL images to the exact same string, causing `before.has(normUrl(u))` to reject every newly generated image as `rej.seen`. Fixed by preserving & recursively normalizing inner `url`/`src` and `id`/`imageId`/`file`/`key`/`path`/`asset` params while still stripping rotating signed tokens and resize params.
2. **Fast-finished image blacklisted in `suspects`**: because `museSend` can wait 15-45s for send evidence before `museWait` starts, a fast-finished image already on screen with `generating() == false` hit `firstSeenAt - t0 < 10000` and was permanently added to `suspects`. Fixed by passing `genSeen` from `museSend` and never blacklisting strict `inReply` post-send images as suspects.
3. **CORS wildcard & strict CDN download failure**: `fetch(u, {credentials: 'include'})` fails on any CDN returning `Access-Control-Allow-Origin: *`, canvas fallback throws tainted `SecurityError`, and the catch silently swallowed the error until timeout. Fixed with:
   - automatic `credentials: 'omit'` retry inside `fetchBuf()`
   - surfacing `dlErr=` in `diag`
   - `remoteUrls` handoff to Dart `http.get` (CORS-free, tries with saved Muse cookies + Referer, then plain) when browser CORS blocks in-page download completely.
4. **Resilient 2-tier `inReply` capture**: whitespace-normalized bubble matching across `div, p, span, li, pre, article, section` + 2-tier ranking (`tier 2` strict DOM-following in-reply first; `tier 1` safe post-send fallback for separate preview panels / `column-reverse` / Shadow DOM), while keeping home suggestion art (rotating tokens) and bubble-contained reference previews 100% blocked.

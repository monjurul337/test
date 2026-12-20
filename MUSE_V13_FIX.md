# v1.30.13 Muse full-audit fix (Desktop + Android + Driver)

Fixes 6 additional bugs found in full Muse Engine audit:
1. Desktop `ChromiumBrowser._museSession()` now accepts `https://muse.ai` and `https://*.muse.ai` subdomains instead of closing & recreating the tab on every eval when redirected to `www.muse.ai` or `app.muse.ai`.
2. Desktop `MuseSessionManager.resetTab()` and `removeSession()` now actually close the hidden Chromium Muse tab (`closeMuseTab`) and clear `muse.ai` cookies (`clearMuseCookies`).
3. `museChatStateObj()` `rootOrNew` now covers `/app`, `/home`, `/create`, `/studio`, `/chat`, `/chats` in addition to `/`, `/new`, `/chat/new`, `/chats/new` (still excluding specific chat IDs).
4. Transient `remoteUrls` download failure in `_generateImage` retries inside the wait loop instead of aborting early.
5. Android `GeckoSignInActivity.onBackPressed()` now closes cleanly on `muse.ai` instead of looping `goBack()`.
6. `museSend` typing verification normalizes whitespace (`normS`) so collapsed spaces/newlines don't false-fail stage `send`.

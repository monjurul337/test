# Automation Hub — A-to-Z Setup & Operations Manual (v2.9.56)

Unified Microstock Content Studio for **Adobe Stock, Shutterstock, Pond5, Freepik, Vecteezy & iStock (Getty ESP)** across Web (`index.html`), Windows Desktop (Flutter WebView2), Native Android (Kotlin + Jetpack Compose), Cloudflare R2 + Cron Worker, and GitHub Actions Pure Backend API workflows.

---

## 1. Repository & Build Layout (ZIP Root Rule)

Push this ZIP cleanly to your GitHub repo (`main` branch):
- `.github/workflows/build-all.yml` — Automatically builds **Android APK** and **Windows Desktop EXE** on GitHub Actions.
- **Root workflow files** (move/copy to `.github/workflows/` on your runner repo as needed):
  - `main.yml` — Auto-Upload + Post-Upload Earnings (all 6 sites).
  - `stock-earnings.yml` — Scheduled Earnings Sync.

---

## 2. Single Account (Main Studio)

One account only (the second account was removed in v3.0.23 — when pushing, also delete its two old workflow files from your GitHub repo, and its old Firebase/repo secrets can be removed). The panel and the Android app (v3.0.25) have no account switcher; everything uses the Main Studio workspace. Old app installs that had the second account active migrate to Main Studio automatically on first launch:

| Profile | Firebase RTDB | R2 Folder | Upload Workflow | Earnings Workflow | Sites |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Main Studio** | `stock-automation-99ed7-default-rtdb.firebaseio.com` | `(root)` | `main.yml` | `stock-earnings.yml` | All 6 sites |

---

## 3. Cloudflare R2 Worker Setup (`r2-worker/worker.js`)

1. Deploy `r2-worker/worker.js` to your Cloudflare Worker (`stock.graphics21-bd.workers.dev`).
2. Bind your R2 bucket as `MEDIA_BUCKET` (or `MY_BUCKET`).
3. Configure **Settings → Variables and Secrets** (zero Firebase URLs are hardcoded in `worker.js`):
   - `FIREBASE_URL` *(Secret)*: Main Studio Firebase RTDB URL
   - `FIREBASE_SECRET` *(Optional Secret)*: only if Firebase RTDB requires auth
   - `GH_TOKEN` *(Secret)*: GitHub PAT (`repo` + `workflow` scope)
   - `GH_REPO` *(Variable)*: e.g. `edwardbales/apk`
   - `AUTH_TOKEN` *(Optional Secret)*: `X-Auth-Token` for R2 writes/deletes
4. Keep Cron Trigger set to `*/5 * * * *` (Asia/Dhaka scheduler checks the account automatically).
5. Verify live status anytime at: `https://<your-worker>.workers.dev/_schedule-status`.

---

## 4. Turbo Bulk Upload, Metadata & Smart Partial Retry (v2.9.56)

- **4x Parallel Turbo R2 Multipart Upload**: Files > 12 MB split into 8 MB chunks across 4 concurrent streams with 3x auto-retry and live `MB/s` speed.
- **Parallel Bulk Upload Pipeline**: Multi-file & Smart Archive uploads push 2–4 files concurrently on Web/Desktop and 3 files concurrently on Android.
- **SEO Metadata Rules**:
  - **Title**: Strictly **60–80 characters** (word-boundary smart trim, safe for Pond5 & all 6 platforms).
  - **Keywords**: Hard cap **max 40 keywords** everywhere (Web, Desktop, Android, Gemini AI, and backend).
  - **Shutterstock Categories**: Automatically strips photo-only `"23"` on videos and maps valid Video categories (`"26"` Abstract, `"3"` Backgrounds, `"16"` Tech, `"4"` Business, `"12"` Nature).
- **100% Pure Backend API**: Uses `curl_cffi` Chrome TLS + native `curl.exe` S3 streaming (no 30s timeout on 4K videos) + HAR-exact Adobe `csrf-token` + Pond5 `X-Access-Token` + XHR/DOM Earnings fallback.
- **Telegram Proof & Auto-Cleanup**:
  - Sends In-Review screenshots from Adobe `en/uploads/review`, Pond5 `CLIP DETAILS` (auto-scrolled), and Shutterstock `portfolio/pending/video` or `photo`.
  - Once all active target sites succeed for a file, it is permanently deleted from both R2 and Firebase Queue. If one site fails, Smart Partial Retry retries only the failed site on the next run.

---

## 5. Building Android APK & Windows Desktop EXE

1. Push the unzipped repository contents to your GitHub repo (`main` branch).
2. Open **GitHub → Actions → Build All** (`build-all.yml`) and run or wait for automatic push trigger.
3. Download the built **Android APK** (`v2.9.56`) and **Windows Desktop ZIP/EXE** (`v2.9.56`, fixed loopback port `47831` so settings persist across restarts) from the workflow artifacts.

---

## 6. Earnings Backend API (5 Sites, HAR-Verified) — v3.0.16

Earnings sync runs automatically on GitHub Actions (`stock-earnings.yml`, cron `19 */6 * * *`, plus the post-upload collector in `main.yml`) — no browser or manual panel sync is needed; when the bot workflow runs, everything (balances, product sales, payment history) arrives in Firebase on its own. The panel has no Sync Earnings button (removed in v3.0.22); the Earnings header shows “Auto-synced by bot · last sync …” from the real `summary.updatedAt`. It writes `earnings/<site>`, `earnings/summary`, `earnings/daily`, `earnings/recentSales`, `earnings/payments`, `earnings/byContentType`, `earnings/portfolioStatus` to Firebase; Web/Desktop/Android only read Firebase.

Per site (backend login + HAR web-access requests, no browser window):
- **Adobe Stock** — `statistics/overview`, `insights/earnings`, `insights/top-sellers` (per-product sales), payout history. `monthEarnings` derived from the daily series.
- **Shutterstock** — `v2/earnings/header|summary|aggregate|graph`, `earnings/recent` (per-product sales + country), `payouts/history` (all pages).
- **Pond5** — `ajax/user/balance`, `ajax/user-account/financials/<y>/<m>`, `ajax/dashboard/sales` (per-product sales). Payment rows are read from the financials payload/payout endpoints when exposed; the all-time `totalPayout` aggregate is never turned into a fake dated history row.
- **Freepik / Magnific** — `/xhr/stats` daily + per-type, TaxCenter `invoices/notPaid` + `invoices/paid` (all pages). Per-product rows are read from the resource-format stats response when the API returns them; the daily format itself is aggregate-only.
- **Vecteezy** — `finance/account_summaries`, `contributor_earnings_by_content_type`, `finance/invoices` (all pages). Per-product/month fields are read when the API exposes them; known HAR endpoints are aggregate by content type.
- **iStock ESP** — pending. Needs an iStock ESP HAR capture to activate; panel shows HAR Pending/Paused until then.

Failure isolation: one site failing (exception or login failure) does not stop the other sites, does not overwrite that site's last good Firebase data with zeros (previous data is merged back and listed in `summary.staleSites`), and Telegram shows the failed row.

Required GitHub Secrets (names only): `ADOBE_EMAIL`, `ADOBE_PASSWORD`, `SHUTTERSTOCK_USER`, `SHUTTERSTOCK_PASSWORD`, `POND5_USER`, `POND5_PASSWORD`, `FREEPIK_EMAIL`, `FREEPIK_PASSWORD`, `VECTEEZY_EMAIL`, `VECTEEZY_PASSWORD`, plus `FIREBASE_URL`/`FIREBASE_SECRET`, `TG_BOT_TOKEN`, `TG_CHAT_ID`. Optional Gmail OTP: `ADOBE_GMAIL_USER`/`ADOBE_GMAIL_PASS`, `VECTEEZY_GMAIL_USER`/`VECTEEZY_GMAIL_PASS` (or shared `GMAIL_USER`/`GMAIL_PASS`). No secret values are hardcoded in the workflows; saved-session cache can substitute for a site login when present.

---

## 7. macOS OS Theme (v3.0.21, Web + Desktop panel; v3.0.22 removes all Sync Earnings buttons — earnings are auto-synced by the bot schedule)

The panel now opens like a macOS desktop: menu bar, wallpaper, floating window, Dock-only navigation (no sidebar), traffic-light minimize/maximize/close, right-click menu with real Refresh + Change Wallpaper, and a small centred desktop greeting with the subtitle “Developer by Meta Monjurul”.

- **Lock screen** shows on load (click or press any key to open). Disable it in Control Center → Lock Screen → “Show on load”. Re-lock from the Apple menu or `⌃⌘Q`. Data keeps loading behind it.
- **Spotlight** `⌘Space` (or menu-bar magnifier): search tabs, queue items, platforms and recent sales; arrow keys + Enter to open.
- **Control Center** (menu-bar toggles icon): Light/Dark, accent colour (blue/violet/pink/green/orange), wallpaper (Dynamic follows Dhaka time of day, or Tahoe/Lagoon/Sunset/Bloom), Dock size, auto-hide, magnification, Dock position (bottom/left/right), lock-screen toggle. All persisted.
- **Launchpad** (Dock grid icon): full-screen app grid with search. **Mission Control** `F3`: tab overview cards with live counts. **Notification Center** (menu-bar clock): calendar + real notifications from GitHub runs, queue and earnings sync time.
- Shortcuts: `⌘1`–`⌘8` tabs, `⌘M` minimize, `⌃⌘F` maximize, `⌘R` refresh (reload panel data), `⌘,` Control Center, `Esc` close panels.
- Android app is unchanged in this release; earnings designs, the Adobe Daily/Weekly/Monthly/Yearly selector and product-sales/payment-history reports work inside the macOS window as before.

---

## 8. Smart Features (v3.0.27)

All features run on real bot/Firebase data only; nothing is invented. The
first earnings-bot run after upgrading silently seeds a baseline, so old
sales never flood Telegram as "new".

- **New Sale + Payout Alerts** — `stock-earnings.yml` diffs sale rows against
  seen keys stored in `earnings/alertState` (dedupe by platform + item id +
  date, else title/date/amount/country/type; capped at 500 keys). A genuinely
  new sale sends one Telegram message and adds a panel alert
  (`earnings/alerts`, last 50, unread badge in Notification Center/dashboard;
  "Mark all read" clears it). Payout alert fires once when a fresh site
  balance crosses its minimum (Adobe $25, Shutterstock $35, Pond5 $25,
  Freepik $25, Vecteezy $25, iStock $100) and re-arms only after the balance
  drops below again — no repeat spam. Telegram failure never fails the sync.
- **Session Health** — the bot records `earnings/health/<site>`
  (last success/failure, last checked). Dashboard shows OK / stale (no
  successful check in 12h+) / login-session failed with the action to
  re-login or update the saved session. Labelled "last checked by bot".
- **Monthly Report** — Earnings shows this month vs last month per site,
  best product and tracked sales count (partial data is labelled). On the
  first earnings run of a new month (Dhaka) the previous month's summary is
  sent to Telegram exactly once (`earnings/reportState.lastReportMonth`).
- **Queue Duplicate Check** — adding files (direct, archive, SFTP) warns when
  the same normalized title or same file name + size already exists in the
  queue; choose Keep both, Skip duplicates, or Cancel. Bulk adds report how
  many were skipped. Nothing is silently blocked.
- **Failed Auto-Retry** — failed/partial items retry automatically up to 3
  times with backoff (30 min, then 2h, then 6h) via `retryCount`,
  `lastError` and `nextRetryAt`; a gate step in `main.yml` holds items until
  due. After 3 failures the item stays failed with its reason; the Queue
  card shows retry count, next retry time, reason and a manual Retry button
  (manual retry runs immediately and does not reset the count).
- **Earnings Goal** — set a monthly $ goal in Earnings; stored in Firebase
  `dashboardSettings/monthlyGoal` so panel, desktop and Android share it.
  Dashboard/Earnings show progress, remaining amount and daily pace needed.
- **Best Upload Time** — computed from real sale dates (weekday, plus hour
  only when sites provide sale times). Under 10 dated sales it honestly says
  there is not enough data yet.
- **Android** — dashboard shows goal progress, unread alert count and
  session-health warning; no Sync button anywhere (earnings are bot-synced).

## 9. Daily Voice Summary (v3.0.29)

- Dashboard-এর **🔊 আজকের সারাংশ শোনো** বাটনে চাপ দিলে বাংলায় শোনাবে:
  শুভেচ্ছা (ঢাকার সময়), আজ ও গতকালের সেল/আয়, এই মাসের মোট আয় ও
  goal progress, কিউতে অপেক্ষমাণ ফাইল, session warning আর payout-ready
  সাইট। ডেটা না থাকলে সৎভাবে বলবে, বানানো সংখ্যা বলবে না। সারাংশের
  লেখাটা কার্ডেই দেখা যায়, পড়েও নেওয়া যায়।
- Panel/desktop browser-এর speechSynthesis ব্যবহার করে (bn-BD voice
  পছন্দ, না থাকলে bn-IN, তারপর default)। Android app-এ একই কার্ড +
  TextToSpeech (bn locale)। ডিভাইসে বাংলা voice না থাকলে লেখাটা পড়তে
  হবে — phone-এর TTS settings থেকে বাংলা voice install করা যায়।
- **প্যানেল খুললেই শোনাও** toggle default OFF; ON করলে দিনে একবার,
  প্রথম click/key press-এর পর নিজে শোনাবে। অন্য tab-এ গেলে বা থামাও
  বাটনে চাপ দিলে বন্ধ হবে।

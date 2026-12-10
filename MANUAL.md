# Automation Hub — A-to-Z Setup & Operations Manual (v2.9.56)

Unified Microstock Content Studio for **Adobe Stock, Shutterstock, Pond5, Freepik, Vecteezy & iStock (Getty ESP)** across Web (`index.html`), Windows Desktop (Flutter WebView2), Native Android (Kotlin + Jetpack Compose), Cloudflare R2 + Cron Worker, and GitHub Actions Pure Backend API workflows.

---

## 1. Repository & Build Layout (ZIP Root Rule)

Push this ZIP cleanly to your GitHub repo (`main` branch):
- `.github/workflows/build-all.yml` — Automatically builds **Android APK** and **Windows Desktop EXE** on GitHub Actions.
- **Root workflow files** (move/copy to `.github/workflows/` on your runner repo as needed):
  - `main.yml` — Account 1 Auto-Upload + Post-Upload Earnings (all 6 sites).
  - `stock-earnings.yml` — Account 1 Scheduled Earnings Sync.
  - `main-acc2.yml` — Account 2 Auto-Upload + Post-Upload Earnings (**Adobe Stock only** by default, `stock-upload-acc2` event, `adobe2-70227` Firebase).
  - `stock-earnings-acc2.yml` — Account 2 Scheduled Earnings Sync (**Adobe Stock only**, `stock-earnings-acc2` event).

---

## 2. Account Switcher (Account 1 Main + Adobe Stock Acc 2)

Use the **Account Switcher** in the Top Bar (Web, Desktop, Android) to switch between your Main account and your dedicated Adobe Stock (Acc 2) workspace, and set each profile's `GitHub Repo (owner/repo)` directly inside the modal:

| Profile | Firebase RTDB | R2 Folder | Upload Workflow | Earnings Workflow | Default Sites |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Account 1 (Main)** | `stock-automation-99ed7-default-rtdb.firebaseio.com` | `(root)` | `main.yml` | `stock-earnings.yml` | All 6 sites |
| **Adobe Stock (Acc 2)** | `adobe2-70227-default-rtdb.firebaseio.com` | `acc2/` | `main-acc2.yml` | `stock-earnings-acc2.yml` | **Adobe Stock only** |

> **Important Security Tip**: Always assign a **separate residential VPN/Proxy profile** inside each account's VPN tab so two microstock accounts never share the same IP.

---

## 3. Cloudflare R2 Worker Setup (`r2-worker/worker.js`)

1. Deploy `r2-worker/worker.js` to your Cloudflare Worker (`stock.graphics21-bd.workers.dev`).
2. Bind your R2 bucket as `MEDIA_BUCKET` (or `MY_BUCKET`).
3. Configure **Settings → Variables and Secrets** (zero Firebase URLs are hardcoded in `worker.js`):
   - `FIREBASE_URL` *(Secret)*: Account 1 Firebase RTDB URL
   - `FIREBASE_URL_ACC2` *(Secret)*: `https://adobe2-70227-default-rtdb.firebaseio.com`
   - `FIREBASE_SECRET` / `FIREBASE_SECRET_ACC2` *(Optional Secrets)*: only if Firebase RTDB requires auth
   - `GH_TOKEN` *(Secret)*: GitHub PAT (`repo` + `workflow` scope)
   - `GH_REPO` *(Variable)*: e.g. `edwardbales/apk` (optional `GH_REPO_ACC2` if Account 2 uses a different repo)
   - `AUTH_TOKEN` *(Optional Secret)*: `X-Auth-Token` for R2 writes/deletes
4. Keep Cron Trigger set to `*/5 * * * *` (Asia/Dhaka scheduler checks all accounts automatically).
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

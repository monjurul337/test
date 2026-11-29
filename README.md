# Gmail Automation Suite (Flutter Desktop Setup EXE + Android Release APK)

Cross-platform **Flutter** Gmail automation control panel with Team Drive's UI/UX design system, dedicated **File Queue** tab, permanently embedded & hidden **v19 Cloudflare R2** gateway, and **two separate GitHub Actions workflows**:

1. **`.github/workflows/gmail-automation.yml`** — 100% self-contained Gmail automation workflow (`workflow_dispatch`, no separate bot script files). Triggered by **cron-job.org** on your schedule or by the app's **Send Now** button. Attaches files ≤ 18 MB directly to Gmail, uploads files > 18 MB to Google Drive (`Anyone with the link`), and verifies R2 cleanup via `X-R2-Delete-Protocol: r2-delete-v1`.
2. **`.github/workflows/build-release.yml`** — Builds **Android Release APK** (`app-release.apk`), **Windows Setup EXE Installer** (`GmailAutomation-Setup-1.0.0.exe` via Inno Setup 6), and Portable `.zip`, publishing all to **GitHub Releases**.

## Quick Setup

1. Push this folder to a private GitHub repository (`main` branch).
2. Add your Google OAuth secrets to **GitHub Repo → Settings → Secrets and variables → Actions → Secrets**:
   - `GMAIL_CLIENT_ID`
   - `GMAIL_CLIENT_SECRET`
   - `GMAIL_REFRESH_TOKEN` (`gmail.send` + `drive.file` scopes)
3. **Set up your schedule on `cron-job.org`**:
   - **URL**: `https://api.github.com/repos/<OWNER>/<REPO>/actions/workflows/gmail-automation.yml/dispatches`
   - **Request Method**: `POST`
   - **Headers**:
     - `Authorization: Bearer <YOUR_GITHUB_PAT>`
     - `Accept: application/vnd.github+json`
     - `Content-Type: application/json`
   - **Request Body**: `{"ref":"main"}`
4. Run **Actions → Build Release APK and Windows Setup EXE** to download `app-release.apk` and `GmailAutomation-Setup-1.0.0.exe` from **Releases**.
5. Open the app → **Settings** → enter GitHub Owner, Repo Name, and PAT (`repo` + `workflow` scopes). Cloudflare R2 storage is permanently embedded and hidden from the UI.

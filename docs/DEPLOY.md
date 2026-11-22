# Putting KaBarangay online (Phase 9)

The result: one `https://…onrender.com` address that serves the **website** and the **API** together, the existing **Neon database**, and a signed **Android APK** that talks to that address.

## What you need
- A **GitHub** account (free), to hold the code.
- A **Render** account (free). The database stays on **Neon**.
- About 30 minutes. The first build on Render takes 10–15 minutes.

## 1. Put the code on GitHub
The project folder is not a git repository yet.
1. Create a **private** repository on GitHub, e.g. `kabarangay`.
2. In PowerShell, in `C:\xampp\htdocs\Kabarangay`:
   ```powershell
   git init
   git add .
   git status
   ```
   Check that `git status` shows **no** `.env`, `key.properties`, `.jks` or `build` files (`.gitignore` excludes them).
3. Then commit and push:
   ```powershell
   git commit -m "KaBarangay"
   git branch -M main
   git remote add origin https://github.com/<you>/kabarangay.git
   git push -u origin main
   ```

## 2. Create the service on Render
1. Render → **New → Blueprint** → connect GitHub → choose the repository. Render reads `render.yaml`.
2. When asked for **DATABASE_URL**, paste the Neon connection string for the **real** database (`…/neondb?sslmode=require…`), **not** `kabarangay_test`.
3. Click **Apply**. Render builds the `Dockerfile`: it compiles the API (about 2 minutes), adds the website from `hosting/web`, applies database migrations, and starts.
4. When it shows **Live**, open `https://<name>.onrender.com/health`. You should see `"database":"ok"`. Then open `https://<name>.onrender.com`: that is the website, for iPhones too.
5. If the address is not `kabarangay.onrender.com`, change `ALLOWED_ORIGINS` in Render → Environment to your address.

Every `git push` to `main` redeploys automatically.

**When you change the app's screens**, rebuild the website on your PC first; Render's free build machine does not have enough memory to build Flutter, so the built website is kept in `hosting/web`:
```powershell
.\prepare-deploy.cmd
git add hosting
git commit -m "Update website"
git push
```
Changes only to the server (`backend`) need just commit and push.

### Free plan limits (be aware during the trial)
- The service **sleeps after 15 minutes** without visitors. The next visit takes about **1 minute** to wake it. A paid instance ($7/month) stays awake.
- Photos are stored **in the database** (migration 0004), so they are **not** lost when the service restarts.
- Neon free gives 0.5 GB of storage, which is plenty for a one-week trial.

## 3. Build the Android app (APK)
1. **Once:** create the release signing key. You choose its password:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\make-keystore.ps1
   ```
   **Back up** `C:\Users\<you>\kabarangay-release.jks` and remember the password. Without them you can't publish updates that install over the old app.
2. Build with your Render address:
   ```powershell
   .\build-apk.cmd https://<name>.onrender.com
   ```
3. The file is `apps\kabarangay\build\app\outputs\flutter-apk\app-release.apk`. Share it (e.g. Google Drive link or QR code). Residents allow **Install unknown apps** when Android asks.

## 4. Before the trial starts
- [ ] Create the officials' accounts on the hosted database:
  ```powershell
  cd backend
  dart run bin\create_official.dart
  ```
  This works because `backend\.env` already points at the same Neon database.
- [ ] Sign in on the website and on the APK, report a test concern, update it as an official, and check the resident sees it.
- [ ] Print the **User Guide** (`docs/USER_GUIDE.md`), including the SMS keywords.
- [ ] Decide on SMS: keep **simulated** (texts only visible to officials), or set up the Android gateway phone (`docs/SETUP.md`, "Real SMS").
- [ ] Remove test residents and concerns from the real database if you added any.

## Optional later
- **Push notifications:** create a Firebase project. See `docs/SETUP.md`.
- **Custom domain** (e.g. `kabarangay.sanandres.gov.ph`): Render → Settings → Custom Domains.

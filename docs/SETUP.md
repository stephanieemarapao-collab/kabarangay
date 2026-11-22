# KaBarangay — Phase 2: Development Setup (Windows)

## Already installed on this PC
- Flutter 3.47.2 / Dart 3.13.2, Chrome, Android SDK 36.

## Still needed
1. **Android licenses:** `flutter doctor --android-licenses` (accept all).
2. **PostgreSQL 16+:** install from https://www.postgresql.org/download/windows/ (keep pgAdmin). Then in *SQL Shell (psql)*:
   ```sql
   CREATE USER kabarangay WITH PASSWORD 'choose-a-strong-password';
   CREATE DATABASE kabarangay OWNER kabarangay;
   ```
3. Copy `backend/.env.example` to `backend/.env` and set `DB_PASSWORD`.

Later phases need: a Firebase project (push), and for real SMS a spare Android phone + prepaid SIM with an SMS-gateway app (see PLANNING.md §7).

## Layout
Dart pub **workspace**: run `flutter pub get` once at the repo root; it resolves every package.

```text
apps/kabarangay     ONE Flutter app (Android + web) for residents AND officials
backend             Dart Shelf API + SQL migrations
packages/shared_models  statuses, validators, reference numbers, SMS parser
packages/shared_ui      theme, badges, alerts, logo
```

## Run
```bash
flutter pub get
```
Backend (from `backend/`):
```bash
dart run bin/migrate.dart
```
```bash
dart run bin/server.dart
```
Check http://localhost:8080/health — `"database":"ok"` means Postgres is connected.

Website (from `apps/kabarangay/`), on port 5000 to match `ALLOWED_ORIGINS`:
```bash
flutter run -d chrome --web-port 5000
```

Android app (same folder, `apps/kabarangay/`), with an emulator running or a phone in USB-debugging mode:
```bash
flutter run
```
Residents and officials sign in on the same page in both; the account's role decides the screens.
The emulator reaches the PC's backend at `http://10.0.2.2:8080`; a real phone uses the PC's LAN IP.

## Tests
```bash
dart test packages/shared_models
```
```bash
dart test backend
```
```bash
flutter analyze
```

## First-time database setup (Phase 3)
`backend/.env` already exists with a generated app password. From `backend/`:
```bash
dart run bin/setup_db.dart
```
(asks for your `postgres` superuser password; creates role `kabarangay`, databases `kabarangay` and `kabarangay_test`)
```bash
dart run bin/migrate.dart
```
```bash
dart run bin/create_official.dart
```
`dart test` runs the integration tests against `kabarangay_test` (which it wipes each run).
Currently `TEST_DATABASE_URL` points to a `kabarangay_test` database on the same Neon server as the app (created with `CREATE DATABASE kabarangay_test`); the app's own `neondb` database is never touched by tests. Last run: 17/17 tests pass (2026-11-22), including the end-to-end journey.

## API (Phase 3)
All JSON. Send `Authorization: Bearer <token>` after sign-in.

| Area | Endpoints |
|---|---|
| Auth | `POST /api/auth/register`, `POST /api/auth/login` (`client`: `app` or `web`; any role), `POST /api/auth/logout`, `GET /api/auth/me`, `POST /api/auth/change-password`, `PATCH /api/auth/me/profile`, `POST /api/auth/me/devices` |
| Concerns (resident) | `POST/GET /api/concerns`, `GET /api/concerns/{ref}`, `POST /api/concerns/{ref}/attachments` (raw JPEG/PNG/WebP, 5 MB, max 3), `GET /api/attachments/{id}` |
| Documents (resident) | `GET /api/document-types`, `POST/GET /api/document-requests`, `GET /api/document-requests/{ref}`, `POST /api/document-requests/{ref}/cancel` |
| Announcements | `GET /api/announcements` (with `read` flag + `unread` count), `GET /api/announcements/{id}` (published only; opening marks it read) |
| Notifications | `GET /api/notifications`, `POST /api/notifications/{id}/read`, `POST /api/notifications/read-all` |
| Admin | `GET /api/admin/stats`, `/api/admin/concerns[/{ref}[/status|/priority]]`, `/api/admin/document-requests[/{ref}[/status]]`, `/api/admin/document-types`, `/api/admin/announcements[/{id}[/publish|/archive|/readers]]` (readers: `?status=read|unread&purok=&q=`), `/api/admin/residents[/{id}[/active|/reset-password]]`, `/api/admin/activity-logs`, `/api/admin/officials` (create/deactivate: Punong Barangay only) |

Security rules built in: bcrypt passwords; random session tokens stored as SHA-256; official sessions expire after 15 min idle / 12 h (web and app); resident sessions last 30 days on the app, 7 on the web; 5 failed logins lock the account 15 min; residents only ever see their own records (others get 404); status changes follow the allowed workflow and are recorded in history + activity log; uploaded images are checked by content, stored under random names, served only to the owner or officials; errors never expose SQL or stack traces.

Password recovery is admin-assisted: an official verifies the resident in person and issues a temporary password from the dashboard; the resident must change it at next sign-in. The Punong Barangay and the Secretary reset each other's forgotten passwords the same way (Profile & Password → Official Accounts); nobody can reset their own. (Confirm this approach with the barangay.)

## Current status (honest)
| Area | State |
|---|---|
| Database schema, migrations | Done (0001 schema, 0002 auth column + demo document types) |
| API: auth, concerns, documents, announcements, notifications, admin | Done; integration-tested once the test DB exists |
| Push notifications (Phase 7) | Server sender done (FCM HTTP v1, every 15 s, removes dead device tokens); turns on when `FIREBASE_SERVICE_ACCOUNT` is set. **Not done:** the Android app does not register for push yet: that needs a Firebase project (`google-services.json`), see below. In-app notifications work without it |
| SMS Mode (Phase 7) | Done in simulation: REPORT, STATUS, DOCSTATUS, HELP, STOP/START with replies ≤ 160 characters; phone verification by 6-digit code; SMS announcements to verified, opted-in residents; full message log; failed texts retried (3 tries); duplicate gateway deliveries ignored. Officials' **SMS** page has the simulator. Real texts need the Android gateway phone (below); **not yet tried with a real phone** |
| Official dashboard (Phase 4) | Done: dashboard, concerns, documents, announcements + readers, residents, activity logs, officials, password resets |
| Resident app (Phase 5) | Done: home, simple concern report with photos, document requests, tracking, announcements, notifications, SMS guide, profile |
| Integration (Phase 6) | End-to-end test `End-to-end journey` in `backend/test/api_integration_test.dart`: resident on the app and on the web, Secretary and Punong Barangay on different devices, same records, reference numbers, history, notifications, announcement readers, officials resetting each other's passwords. The notification badge re-checks every 30 s and when the app returns to the foreground |

## Phase 7: real SMS and push (when you are ready)

### Real SMS with a spare Android phone
1. Put a prepaid SIM in a spare Android phone and install an SMS gateway app with a local server, e.g. **SMS Gateway for Android** (local server mode). Note its address (e.g. `http://192.168.1.50:8080`), username and password.
2. In `backend/.env`: `SMS_MODE=android_gateway`, `SMS_GATEWAY_URL=...`, `SMS_GATEWAY_USER=...`, `SMS_GATEWAY_PASSWORD=...`, and a long random `SMS_WEBHOOK_TOKEN`.
3. In the gateway app, add a webhook for **received SMS** to `https://<your API address>/api/sms/webhook?token=<SMS_WEBHOOK_TOKEN>`. The phone must reach the API and the API must reach the phone (same Wi-Fi for a local trial).
4. Restart the API. It prints `[SMS: android_gateway]`. Text `HELP` to the SIM's number to test.

### Push notifications
1. Create a Firebase project, add an Android app with package name from `apps/kabarangay/android/app/build.gradle.kts`, and download `google-services.json`.
2. Project settings → Service accounts → generate a private key (JSON). Save it outside git and set `FIREBASE_SERVICE_ACCOUNT=<path>` in `backend/.env`.
3. Then the app side (`firebase_messaging`, sending the token to `POST /api/auth/me/devices`) can be added.


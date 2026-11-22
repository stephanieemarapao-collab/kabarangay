# KaBarangay — Phase 8 Test Report

**Date of run:** 22 November 2026
**Scope:** functional testing by the developer. This is **not** a user evaluation. No respondent, usability or acceptance results are reported here; those come from the one-week trial with the barangay and residents.

## 1. How to run the tests

```powershell
cd C:\xampp\htdocs\Kabarangay\packages\shared_models; dart test
cd C:\xampp\htdocs\Kabarangay\backend; dart test
cd C:\xampp\htdocs\Kabarangay\apps\kabarangay; flutter analyze
```

The backend tests use `TEST_DATABASE_URL` (a separate `kabarangay_test` database on the same Neon server). They wipe it on every run and refuse to run if it equals `DATABASE_URL`.

## 2. Results summary

| Suite | Tests | Result |
|---|---|---|
| Shared rules: validation, reference numbers, SMS parsing, status workflows (`packages/shared_models/test`) | 36 | 36 passed |
| API integration against PostgreSQL (`backend/test/api_integration_test.dart`) | 18 | 18 passed |
| Server health without a database (`backend/test/health_test.dart`) | 1 | 1 passed |
| Static analysis, app (`flutter analyze`) and API (`dart analyze`) | — | No issues |
| **Total automated tests** | **55** | **55 passed, 0 failed** |

The backend run takes about 2 minutes because the test database is online.

## 3. What was tested

### 3.1 Input validation (36 unit tests + API checks)
- Mobile numbers: 7 accepted formats (`0917…`, `+63917…`, with spaces, dashes or brackets) and 8 rejected ones (too short or long, wrong prefix, letters, empty).
- Passwords: 8–72 characters with letters and numbers; boundaries at 7/8 and 72/73.
- Full name 3–100, username 4–30 (no spaces), purok from the list only, concern title 5–120 and description 10–2000; each boundary tested on both sides.
- Reference numbers: only `CN-`/`DR-` + 4-digit year + 6-digit number.
- The API returns field-by-field messages (422) for bad input, 400 for malformed JSON, and never a 500.

### 3.2 Access control (sweep over every endpoint)
- **40 endpoints**, each called signed out and with a fake token: all return **401**.
- All 24 officials-only endpoints called as a resident: all return **403**.
- Resident-only endpoints called as the Secretary: **403**. Punong-Barangay-only endpoints (add or deactivate officials) called as the Secretary: **403**.
- Residents cannot see another resident's concern, request or photo (**404**, no hint that it exists).
- Officials cannot reset their own password through the reset feature (**409**); they reset each other's.
- 5 wrong passwords lock the account for 15 minutes; a reset or logout signs out old sessions.
- Search boxes given SQL-like input (`' OR 1=1 --`, `'; DROP TABLE users; --`) treat it as plain text, and the data stays intact.

### 3.3 Integration (resident and officials on different devices)
One end-to-end test covers the whole flow: register; report from the app; officials see it at once; Secretary and Punong Barangay update it from different devices; the resident sees each step with remarks on both app and web; a document request reaches "Ready for Pickup"; an announcement reaches the resident and the officials see who read it; notifications point to the right record and "mark all read" syncs across devices; everything appears in the Activity Logs. Reference numbers count up without gaps (`…-000001`, `…-000002`).

### 3.4 SMS Mode (simulated gateway)
One test sends a sample text for every keyword and checks the exact reply:

| Text sent | Expected reply | Result |
|---|---|---|
| `help` from any number | Command list | Pass |
| `REPORT …` from an unregistered number | How to register | Pass |
| `REPORT …` before verifying the number | Verify first | Pass |
| `report   Sirang poste …` (verified) | `Concern received. Ref CN-…` (≤ 160 chars); concern appears in the app as SMS | Pass |
| `REPORT short` | Ask to describe the problem | Pass |
| `STATUS <own ref>` / `status …` | Current status and date | Pass |
| `STATUS <someone else's ref>` | "not found" (no data leaked) | Pass |
| `STATUS 123`, `DOCSTATUS CN-…` | Correct format example | Pass |
| `DOCSTATUS <ref>` when ready | "Ready for Pickup … in person" | Pass |
| `STOP`, then an SMS announcement | Opted out; 0 texts sent to them | Pass |
| `start` | Opted in again | Pass |
| `HELLO` | Command list | Pass |

The test also covers phone verification: a 6-digit code, a wrong code rejected, one code per minute. It also checks that the webhook stays closed without a secret and that residents can't read the SMS log.

### 3.5 Screens and responsive layout (manual, in the browser)
Checked on the built website against a copy of the API on the test database:

| Screen | Phone width (375 px) | Desktop | Notes |
|---|---|---|---|
| Sign-in | OK | OK | |
| Resident home | OK | — | |
| Report a Concern (simple form) | OK | — | |
| Profile (shows "SMS Mode: Not verified yet") | OK | — | |
| Verify number for SMS | OK | — | Code accepted; the one-per-minute limit message appeared as designed |
| Officials: SMS page (simulator + log) | **Fixed**, then OK | OK | The log was cramped on phones; status and date now go under the text |

## 4. Issues found and fixed in Phase 8
1. **SMS log cramped on phones:** each message was squeezed into a narrow column. Fixed by moving the status and date below the text on screens narrower than 600 px.
2. **Tests (not the app):** the photo test read an image as text. The SMS test needed an SMS text for announcements, which the app requires by design. Both tests were corrected.

## 5. Not tested (honest limits)
- **Real SMS** through an Android gateway phone and SIM: code written, not tried with hardware.
- **Push notifications** on a phone: the server sender is written; the app needs a Firebase project first.
- **The Android app on a real phone or emulator** in this phase: checked on the website build only. It uses the same code, but the camera, gallery and back button should be checked on a device.
- **Load or performance testing**, and accessibility with a screen reader.
- No widget tests for the Flutter screens yet; the screens were checked by hand.
- **User acceptance and usability**: these come from the barangay trial and are not reported here.

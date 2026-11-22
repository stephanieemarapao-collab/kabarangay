# KaBarangay — Phase 1: Requirements and Planning

Source of truth: *Kabarangay paper.docx* (Marapao, October 2026). Where this document and the paper disagree, the paper wins.

## 1. Purpose and objectives (from the paper)

KaBarangay lets residents of **Barangay San Andres, Panaon, Misamis Occidental** report concerns, request documents, receive announcements and track the status of their submissions — online through an Android app, or with an **SMS Mode** when they have no internet. Officials (Punong Barangay and Barangay Secretary) use a web admin dashboard. It supports SDG 16 targets 16.6, 16.7 and 16.10.

Specific objectives:

1. Develop a mobile application with six features: Report a Barangay Concern, Barangay Announcements (push), Online Barangay Services (document requests + ready-for-pickup), Report Tracking (push on progress), Barangay Admin Dashboard, SMS Mode.
2. Evaluate system quality (including SMS Mode) with ISO/IEC 25010:2023 — functional suitability, performance efficiency, interaction capability, reliability, security.
3. Determine user acceptance (including SMS Mode) with TAM — perceived usefulness, perceived ease of use, behavioral intention to use.

## 1a. Scope change decided by the researcher (2026-11-22)

The system is **one Flutter app delivered as both a website and an Android app**. Residents and officials sign in on the same page in either; the account's role decides the screens:

| | Website | Android app |
|---|---|---|
| Resident | Resident portal | Resident portal (+ push) |
| Punong Barangay / Secretary | Admin dashboard | Admin dashboard (mobile layout) |

This differs from the paper, which says the mobile app is "Android devices only" for residents and the dashboard is web for officials. **Update the paper's Scope and Limitations** (and Table 1) to say residents may also use a web browser and officials may also use the app. Unchanged: only the Punong Barangay and Barangay Secretary have admin access (enforced by the server on every request), push notifications are delivered to the Android app, and SMS Mode is unchanged.

## 2. Features: required by the paper vs. recommended

### Required (stated in the paper)

| # | Feature | App (internet) | SMS Mode (no internet) |
|---|---|---|---|
| 1 | Report a Barangay Concern | Full details | Basic text-only concern |
| 2 | Barangay Announcements | Push notifications | Important announcements only, as SMS |
| 3 | Online Barangay Services (document requests) | Available; shows when ready for pickup | **Not available** |
| 4 | Report Tracking | Push notifications on progress | Status check by text |
| 5 | Admin Dashboard (PB + Secretary only) | Web | **Not available** |
| 6 | SMS Mode | — | Predefined keywords, finalized in design phase and documented in the user guide |

Stated limitations that the system must respect:

- Android only for the resident app. Admin dashboard is web.
- Only the Punong Barangay and Barangay Secretary access the dashboard, with individual accounts and passwords.
- No online payments (fees paid at the hall on pickup).
- No electronic issuance of documents (printed, signed, claimed in person).
- Does not replace Katarungang Pambarangay; mediation happens in person.
- SMS: cellular coverage needed, standard SMS charges may apply, keyword-only, no photos/attachments.
- Mobile numbers used for SMS Mode are used only to receive and answer SMS requests (RA 10173).
- Trial uses sample / non-sensitive concerns. Respondents are 18+.
- Trial data is deleted after the study → the system needs a data-purge procedure.

### Recommended improvements (mine, not in the paper — validate with officials)

| Item | Why | Status |
|---|---|---|
| Concern categories (e.g. Infrastructure, Sanitation, Peace & Order, Health, Others) | Helps officials prioritize | Proposed; confirm in interviews |
| Optional photo attachment on app concerns | "Full details" in Table 1; SMS explicitly excludes photos | Proposed |
| Status names (below) | Paper says "progress" and "ready for pickup" but not exact names | Proposed |
| Priority flag on concerns | Significance section: "prioritize urgent concerns" | Proposed |
| Password recovery | Required by your brief; paper silent | Implement via admin-assisted reset (no email/SMS cost) — confirm |
| Phone-number verification for SMS | Needed so `STATUS` cannot leak other residents' data | Required for security, design detail is mine |
| Activity/audit log | Data Privacy Act accountability | Recommended |
| In-app notification inbox | Push can be "delayed or blocked" (paper) — inbox is the fallback | Recommended |

Permissions between the two admin roles are **not** specified in the paper. Initial default: both roles have the same permissions, except only the Punong Barangay can create/deactivate admin accounts. Confirm during requirements interviews.

### Proposed status workflows

- **Concern:** Submitted → Under Review → In Progress → Resolved. Terminal alternatives: **Closed** (e.g. referred to in-person Katarungang Pambarangay mediation or duplicate) and **Rejected** (out of barangay scope; reason required).
- **Document request:** Submitted → Under Review → Processing → Ready for Pickup → Claimed. Alternative: **Rejected** (incomplete/invalid info; reason required) and **Cancelled** (by resident before processing).

Every change writes a row in the status-history table (who, when, from, to, remark).

### Document types

To be confirmed with the barangay. Seeded as *demonstration data* only: Barangay Clearance, Certificate of Residency, Certificate of Indigency, Barangay ID. Admins can edit this list.

## 3. Technology stack

| Component | Choice | Notes |
|---|---|---|
| Language | Dart 3.13 | Already installed with Flutter 3.47.2 |
| Resident + admin app | Flutter (Android + web), role-based screens | `apps/kabarangay` |
| Backend API | **Dart + Shelf (`shelf`, `shelf_router`)** | See below |
| Database | PostgreSQL 16+ via the `postgres` package (v3) | Plain SQL migrations |
| Auth | Server-side: bcrypt password hashes + opaque random session tokens stored hashed in DB | Revocable on logout; no JWT secret to leak |
| State management | `flutter_riverpod` (both apps) | One approach everywhere |
| Routing | `go_router` | Auth-guarded routes |
| HTTP | `http` package with a shared API client | REST + JSON |
| Push | Firebase Cloud Messaging (HTTP v1 API from backend) | Needs a Firebase project |
| SMS | Pluggable `SmsGateway` interface: **Simulated** (dev, clearly labelled), **Android SMS Gateway app on a spare phone with a SIM**, or a commercial provider (e.g. Semaphore) | See §7 |
| File storage | Local disk behind authenticated download endpoint (dev); object storage in production | Image type/size checked server-side |
| Monorepo | Dart pub workspaces | Shared packages resolve once |

**Why Shelf over Serverpod or Dart Frog.** Serverpod is powerful but brings its own ORM, code generator, Redis and a heavier deployment model — more to learn and explain in a thesis defense. Dart Frog adds a CLI and file-based routing codegen on top of Shelf. Shelf is maintained by the Dart team, is plain Dart you can read top to bottom, deploys as a single executable, and makes the SMS webhook and FCM calls straightforward. If you later want Serverpod's generated client, the database schema carries over unchanged.

## 4. Architecture

```text
 ┌──────────────────────┐        ┌──────────────────────┐
 │ Resident App          │        │ Admin Web Dashboard   │
 │ Flutter · Android     │        │ Flutter Web           │
 └──────────┬───────────┘        └──────────┬───────────┘
            │ HTTPS / JSON (Bearer session token)│
            └──────────────┬──────────────────┘
                           ▼
              ┌──────────────────────────────┐
              │ KaBarangay API (Dart · Shelf)│
              │  auth · concerns · documents │
              │  announcements · notifications│
              │  sms webhook · audit log     │
              └──┬─────────┬─────────┬───────┘
                 │         │         │
       ┌─────────▼──┐ ┌────▼─────┐ ┌─▼──────────────────────┐
       │ PostgreSQL │ │ Firebase │ │ SMS gateway             │
       │            │ │ FCM      │ │ (phone+SIM / provider / │
       └────────────┘ └────┬─────┘ │  simulator in dev)      │
                           │       └─▲──────────┬────────────┘
                     push to app     │ inbound  │ outbound
                                     │ webhook  ▼
                              Resident's basic phone (cellular SMS, no data)
```

Data flow examples:

- **Concern via app:** app → `POST /api/concerns` → validates, inserts concern + first history row, generates `CN-2026-000123` → returns ref → admins see it on the dashboard.
- **Status update:** admin → `PATCH /api/admin/concerns/:id/status` → history row + audit log → notification row → FCM push to the resident's registered devices.
- **SMS:** resident texts `STATUS CN-2026-000123` → gateway → `POST /api/sms/inbound` (shared-secret signed) → logs `sms_messages` → checks sender number is a **verified** number of the resident who owns that ref → replies via gateway.
- **Important announcement:** admin publishes with "Send via SMS" → push to all app users + SMS to residents who opted in with a verified number.

## 5. Database design (PostgreSQL)

```text
roles 1─* users 1─1 resident_profiles
users 1─* sessions
users 1─* device_tokens
users(resident) 1─* concerns 1─* concern_attachments
                         concerns 1─* concern_status_history *─1 users(actor)
document_types 1─* document_requests *─1 users(resident)
                    document_requests 1─* document_request_status_history
users(admin) 1─* announcements
users 1─* notifications
sms_messages *─0..1 users (matched by verified phone)
phone_verifications *─1 users
activity_logs *─0..1 users(actor)
```

Key rules: reference numbers are unique (`CN-YYYY-NNNNNN`, `DR-YYYY-NNNNNN`) from Postgres sequences; statuses are Postgres `CHECK`-constrained text; every table has `created_at`; mutable tables have `updated_at`; indexes on foreign keys, `status`, `reference_no`, phone numbers. Full DDL: `backend/migrations/0001_initial_schema.sql`.

Authorization rules enforced server-side (never in the UI only):

- A resident only reads rows where `resident_id = current_user`.
- Admin endpoints require role `punong_barangay` or `secretary`.
- SMS status checks require sender phone = verified phone of the record owner.

## 6. Screens

**Android resident app (19):** Splash · Welcome/Onboarding · Register · Login · Home · Report Concern · My Concerns · Concern Details · Concern Status Tracking · Announcements · Announcement Details · Request Document · My Document Requests · Document Request Details · Request Status Tracking · Notifications · SMS Mode Instructions · Profile · Account Settings (incl. change password, verify phone for SMS, logout). Bottom nav: Home · Concerns · Documents · Announcements · Profile.

**Flutter Web admin (13):** Admin Login · Dashboard · Manage Concerns · Concern Details · Document Requests · Document Request Details · Announcements · Create/Edit Announcement · Residents · Resident Details · Activity Logs · SMS Log (simulator console in dev mode, clearly labelled) · Profile / Change Password. Sidebar per your brief.

## 7. SMS Mode design

Proposed keywords (final list goes in the user guide after the design phase):

| Command | Example | Reply |
|---|---|---|
| `REPORT <details>` | `REPORT Baha sa Purok 3 kanal barado` | `KaBarangay: Concern received. Ref CN-2026-000124. Text STATUS CN-2026-000124 to check.` |
| `STATUS <ref>` | `STATUS CN-2026-000124` | Status + last update date, no personal details |
| `DOCSTATUS <ref>` | `DOCSTATUS DR-2026-000031` | Status; if ready: "Ready for pickup at the barangay hall." |
| `HELP` | `HELP` | Command list |
| `STOP` / `START` | | Opt out / in of SMS announcements |

- Keywords are case-insensitive; replies ≤ 160 characters where possible (one SMS).
- Only **verified** numbers can use `REPORT`/`STATUS`/`DOCSTATUS`. Verification: the resident adds their number in the app, the server texts a 6-digit code, the resident enters it in the app. (One-time internet use; the paper's respondents all own Android phones.)
- Unknown number → reply with how to register, no data leaked. Unknown command → HELP text.
- Duplicate inbound (same gateway message id) is ignored; failed outbound is retried and logged.
- Hardware options: (a) **spare Android phone + prepaid SIM running an SMS-gateway app** that forwards to the webhook — cheapest, works with a Philippine number, suits a 1-week trial; (b) USB GSM modem + gammu/smstools on the server PC; (c) commercial SMS API (outbound only for most PH providers — inbound needs a dedicated number). Recommended for the study: option (a).
- **Simulated gateway** for development: messages go into `sms_messages` with `channel = 'simulated'` and appear in the admin "SMS Simulator" page, which is labelled *SIMULATION — no real SMS sent*.

## 8. Design system (from VaultWise screenshots)

| Token | Value | Use |
|---|---|---|
| navy900 | `#0B1F3A` | Sidebar, login hero |
| navy800 | `#102A43` | Hero gradient end |
| teal600 | `#0FA99A` | Primary buttons, active nav |
| teal500 | `#16B8AE` | Accent, gradient |
| bg | `#F3F6FA` | Page background |
| card | `#FFFFFF` | Cards, radius 16, 1px border `#E5EAF0`, soft shadow |
| text | `#10243E` / muted `#64748B` | |
| success / warning / error | `#16A34A` / `#F59E0B` / `#DC2626` | Badges, alerts |
| info | `#2563EB` | "Under Review" badge |

Typography: Inter (via `google_fonts`), headings w700–800. Login: two columns — navy/teal gradient hero with KaBarangay shield + feature bullets, white rounded form card on the right; single column on mobile. Dashboard: navy sidebar with section label, teal-highlighted active item, footer card ("Auto-logout after inactivity") and Log Out; KPI cards with tinted icon squares; activity list with coloured dots. The VaultWise yellow "SIMULATION ONLY" strip becomes a strip shown **only** while the backend runs in demo/simulated-SMS mode.

Implemented in `packages/shared_ui/lib/src/theme.dart`.

## 9. Project structure

```text
Kabarangay/
  pubspec.yaml                 # Dart workspace root
  apps/
    kabarangay/                # Flutter Android + web, residents and officials
      lib/{main.dart, router/, core/, features/{auth,resident/...,admin/...}/{data,state,ui}/}
  backend/                     # Dart Shelf API
    bin/server.dart
    bin/migrate.dart
    lib/src/{config/, db/, http/, auth/, features/<feature>/, sms/, push/}
    migrations/*.sql
    test/
  packages/
    shared_models/             # pure Dart: enums, DTOs, validators, ref-number format
    shared_ui/                 # Flutter: theme, status badge, cards, buttons
  docs/
    PLANNING.md  SETUP.md
```

## 10. Roadmap (Agile sprints, matching the paper's order)

| Phase | Deliverable | Done when |
|---|---|---|
| 2 Setup | Workspace, apps, packages, backend health + migrations, theme | `dart test`, `flutter analyze`, server `/health` respond |
| 3 DB + backend | Schema, auth (register/login/logout/me), role guard, concerns, documents, announcements, notifications, audit | API tests pass against local Postgres |
| 4 Admin web | Login, shell, dashboard KPIs from DB, concern + document management, announcements, residents, logs | Manual walkthrough in Chrome |
| 5 Resident app | All 19 screens | Runs on emulator/device |
| 6 Integration | Ref numbers, history, cross-app sync | End-to-end script passes |
| 7 Push + SMS | FCM, SMS parser, simulated + real gateway | Sample SMS per service gets correct reply |
| 8 Testing | Validation, authz, responsive, SMS tests | Test report (no invented evaluation results) |
| 9 Deploy | Hosted backend + DB, Flutter Web hosting, signed APK, user guide with SMS keywords | Respondents can install |

Sprint 1 per the paper: Report a Barangay Concern + Admin Dashboard. SMS Mode after concerns and tracking exist.

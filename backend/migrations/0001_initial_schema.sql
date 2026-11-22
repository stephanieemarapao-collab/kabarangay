-- KaBarangay initial schema (PostgreSQL 14+).

CREATE TABLE roles (
  code        TEXT PRIMARY KEY CHECK (code IN ('resident','punong_barangay','secretary')),
  label       TEXT NOT NULL
);
INSERT INTO roles (code, label) VALUES
  ('resident','Resident'),
  ('punong_barangay','Punong Barangay'),
  ('secretary','Barangay Secretary');

CREATE TABLE users (
  id             BIGSERIAL PRIMARY KEY,
  name_key       TEXT NOT NULL UNIQUE,  -- normalized full name; everyone signs in with it
  password_hash  TEXT NOT NULL,
  role_code      TEXT NOT NULL REFERENCES roles(code),
  full_name      TEXT NOT NULL,
  is_active      BOOLEAN NOT NULL DEFAULT TRUE,
  failed_logins  INT NOT NULL DEFAULT 0,
  locked_until   TIMESTAMPTZ,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX users_role_idx ON users(role_code);

CREATE TABLE resident_profiles (
  user_id           BIGINT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  purok             TEXT NOT NULL,
  address_line      TEXT,
  birth_date        DATE,
  mobile_number     TEXT NOT NULL UNIQUE,  -- E.164 +639XXXXXXXXX; the resident's sign-in ID
  mobile_verified_at TIMESTAMPTZ,
  sms_opt_in        BOOLEAN NOT NULL DEFAULT TRUE,
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE sessions (
  id           BIGSERIAL PRIMARY KEY,
  user_id      BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  token_hash   TEXT NOT NULL UNIQUE,      -- SHA-256 of the bearer token
  client       TEXT NOT NULL CHECK (client IN ('app','web')),  -- Android app or website
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  last_seen_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at   TIMESTAMPTZ NOT NULL,
  revoked_at   TIMESTAMPTZ
);
CREATE INDEX sessions_user_idx ON sessions(user_id);

CREATE TABLE device_tokens (
  id          BIGSERIAL PRIMARY KEY,
  user_id     BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  fcm_token   TEXT NOT NULL UNIQUE,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE phone_verifications (
  id          BIGSERIAL PRIMARY KEY,
  user_id     BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  mobile_number TEXT NOT NULL,
  code_hash   TEXT NOT NULL,
  attempts    INT NOT NULL DEFAULT 0,
  expires_at  TIMESTAMPTZ NOT NULL,
  verified_at TIMESTAMPTZ,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Concerns ------------------------------------------------------------------
CREATE SEQUENCE concern_ref_seq;
CREATE TABLE concerns (
  id            BIGSERIAL PRIMARY KEY,
  reference_no  TEXT NOT NULL UNIQUE,
  resident_id   BIGINT NOT NULL REFERENCES users(id),
  title         TEXT NOT NULL CHECK (char_length(title) BETWEEN 5 AND 120),
  category      TEXT NOT NULL DEFAULT 'others',
  description   TEXT NOT NULL CHECK (char_length(description) BETWEEN 10 AND 2000),
  location      TEXT,
  channel       TEXT NOT NULL CHECK (channel IN ('app','sms')),
  priority      TEXT NOT NULL DEFAULT 'normal' CHECK (priority IN ('low','normal','high','urgent')),
  status        TEXT NOT NULL DEFAULT 'submitted'
                CHECK (status IN ('submitted','under_review','in_progress','resolved','closed','rejected')),
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX concerns_resident_idx ON concerns(resident_id);
CREATE INDEX concerns_status_idx ON concerns(status, created_at DESC);

CREATE TABLE concern_attachments (
  id           BIGSERIAL PRIMARY KEY,
  concern_id   BIGINT NOT NULL REFERENCES concerns(id) ON DELETE CASCADE,
  storage_key  TEXT NOT NULL,
  mime_type    TEXT NOT NULL CHECK (mime_type IN ('image/jpeg','image/png','image/webp')),
  size_bytes   INT NOT NULL CHECK (size_bytes <= 5242880),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX concern_attachments_concern_idx ON concern_attachments(concern_id);

CREATE TABLE concern_status_history (
  id           BIGSERIAL PRIMARY KEY,
  concern_id   BIGINT NOT NULL REFERENCES concerns(id) ON DELETE CASCADE,
  from_status  TEXT,
  to_status    TEXT NOT NULL,
  remarks      TEXT,
  actor_id     BIGINT REFERENCES users(id),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX concern_history_concern_idx ON concern_status_history(concern_id, created_at);

-- Documents -----------------------------------------------------------------
CREATE TABLE document_types (
  id           BIGSERIAL PRIMARY KEY,
  name         TEXT NOT NULL UNIQUE,
  description  TEXT,
  requirements TEXT,                      -- what to bring on pickup
  fee_note     TEXT,                      -- informational only; paid at the hall
  is_active    BOOLEAN NOT NULL DEFAULT TRUE,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE SEQUENCE document_ref_seq;
CREATE TABLE document_requests (
  id               BIGSERIAL PRIMARY KEY,
  reference_no     TEXT NOT NULL UNIQUE,
  resident_id      BIGINT NOT NULL REFERENCES users(id),
  document_type_id BIGINT NOT NULL REFERENCES document_types(id),
  purpose          TEXT NOT NULL CHECK (char_length(purpose) BETWEEN 3 AND 300),
  details          JSONB NOT NULL DEFAULT '{}'::jsonb,
  status           TEXT NOT NULL DEFAULT 'submitted'
                   CHECK (status IN ('submitted','under_review','processing','ready_for_pickup','claimed','rejected','cancelled')),
  ready_at         TIMESTAMPTZ,
  claimed_at       TIMESTAMPTZ,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX document_requests_resident_idx ON document_requests(resident_id);
CREATE INDEX document_requests_status_idx ON document_requests(status, created_at DESC);

CREATE TABLE document_request_status_history (
  id                  BIGSERIAL PRIMARY KEY,
  document_request_id BIGINT NOT NULL REFERENCES document_requests(id) ON DELETE CASCADE,
  from_status         TEXT,
  to_status           TEXT NOT NULL,
  remarks             TEXT,
  actor_id            BIGINT REFERENCES users(id),
  created_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX doc_history_request_idx ON document_request_status_history(document_request_id, created_at);

-- Announcements & notifications --------------------------------------------
CREATE TABLE announcements (
  id            BIGSERIAL PRIMARY KEY,
  title         TEXT NOT NULL CHECK (char_length(title) BETWEEN 3 AND 150),
  body          TEXT NOT NULL,
  category      TEXT NOT NULL DEFAULT 'general',
  status        TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','published','archived')),
  send_sms      BOOLEAN NOT NULL DEFAULT FALSE,
  sms_text      TEXT CHECK (sms_text IS NULL OR char_length(sms_text) <= 160),
  author_id     BIGINT NOT NULL REFERENCES users(id),
  published_at  TIMESTAMPTZ,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX announcements_published_idx ON announcements(status, published_at DESC);

-- Which resident opened which announcement in the app or website, and when.
-- Announcements received only by SMS cannot be tracked.
CREATE TABLE announcement_reads (
  announcement_id BIGINT NOT NULL REFERENCES announcements(id) ON DELETE CASCADE,
  user_id         BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  read_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (announcement_id, user_id)
);
CREATE INDEX announcement_reads_user_idx ON announcement_reads(user_id);

CREATE TABLE notifications (
  id           BIGSERIAL PRIMARY KEY,
  user_id      BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  kind         TEXT NOT NULL CHECK (kind IN ('concern_status','document_status','announcement','system')),
  title        TEXT NOT NULL,
  body         TEXT NOT NULL,
  target_ref   TEXT,
  read_at      TIMESTAMPTZ,
  push_status  TEXT NOT NULL DEFAULT 'pending' CHECK (push_status IN ('pending','sent','failed','skipped')),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX notifications_user_idx ON notifications(user_id, created_at DESC);

-- SMS -----------------------------------------------------------------------
CREATE TABLE sms_messages (
  id                 BIGSERIAL PRIMARY KEY,
  direction          TEXT NOT NULL CHECK (direction IN ('inbound','outbound')),
  channel            TEXT NOT NULL CHECK (channel IN ('simulated','android_gateway','gsm_modem','provider')),
  gateway_message_id TEXT,
  phone_number       TEXT NOT NULL,
  user_id            BIGINT REFERENCES users(id),
  body               TEXT NOT NULL,
  command            TEXT,
  status             TEXT NOT NULL CHECK (status IN ('received','processed','rejected','queued','sent','failed')),
  error              TEXT,
  related_ref        TEXT,
  attempts           INT NOT NULL DEFAULT 0,
  created_at         TIMESTAMPTZ NOT NULL DEFAULT now()
);
-- Dedupe inbound retries from the gateway.
CREATE UNIQUE INDEX sms_inbound_dedupe_uq ON sms_messages(channel, gateway_message_id)
  WHERE direction = 'inbound' AND gateway_message_id IS NOT NULL;
CREATE INDEX sms_phone_idx ON sms_messages(phone_number, created_at DESC);

-- Audit ---------------------------------------------------------------------
CREATE TABLE activity_logs (
  id          BIGSERIAL PRIMARY KEY,
  actor_id    BIGINT REFERENCES users(id),
  action      TEXT NOT NULL,              -- e.g. login_success, concern_status_changed
  entity_type TEXT,
  entity_id   BIGINT,
  details     JSONB NOT NULL DEFAULT '{}'::jsonb,
  ip_address  TEXT,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX activity_logs_created_idx ON activity_logs(created_at DESC);
CREATE INDEX activity_logs_actor_idx ON activity_logs(actor_id);

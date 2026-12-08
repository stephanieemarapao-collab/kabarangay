-- Forgot password by email, replacing the SMS code of 0008. Accounts get an
-- optional email address; a reset link (a one-time token) goes to it.
ALTER TABLE users ADD COLUMN email TEXT;
CREATE UNIQUE INDEX users_email_key ON users (lower(email)) WHERE email IS NOT NULL;

CREATE TABLE password_resets (
  id          BIGSERIAL PRIMARY KEY,
  user_id     BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  email       TEXT NOT NULL,           -- the address the link was sent to
  token_hash  TEXT NOT NULL UNIQUE,    -- SHA-256 of the token in the link
  expires_at  TIMESTAMPTZ NOT NULL,
  used_at     TIMESTAMPTZ,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX password_resets_user_idx ON password_resets(user_id, created_at DESC);

-- SMS reset codes are no longer used.
DELETE FROM phone_verifications WHERE purpose = 'password_reset';
DROP INDEX phone_verifications_user_purpose_idx;
ALTER TABLE phone_verifications DROP COLUMN purpose;

-- Forgot password: residents get a one-time code by SMS on their registered
-- mobile number. Codes share the phone-verification table; `purpose` keeps
-- the two kinds apart. A code expires after 10 minutes and works once.
ALTER TABLE phone_verifications ADD COLUMN purpose TEXT NOT NULL DEFAULT 'verify'
  CHECK (purpose IN ('verify', 'password_reset'));
CREATE INDEX phone_verifications_user_purpose_idx ON phone_verifications(user_id, purpose, id DESC);

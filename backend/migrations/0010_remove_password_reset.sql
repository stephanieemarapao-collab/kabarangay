-- Forgot Password was removed: drop what 0008/0009 added.
-- (0009 already removed phone_verifications.purpose from 0008.)
DROP TABLE IF EXISTS password_resets;
DROP INDEX IF EXISTS users_email_key;
ALTER TABLE users DROP COLUMN IF EXISTS email;

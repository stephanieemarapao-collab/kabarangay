-- Was: email password reset (feature since removed). Rewritten to only undo
-- 0008, and safe to run on a database a failed deploy left half-changed.
-- 0010 drops anything left from the old version of this file.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.columns
             WHERE table_name = 'phone_verifications' AND column_name = 'purpose') THEN
    DELETE FROM phone_verifications WHERE purpose = 'password_reset';
  END IF;
END $$;
DROP INDEX IF EXISTS phone_verifications_user_purpose_idx;
ALTER TABLE phone_verifications DROP COLUMN IF EXISTS purpose;

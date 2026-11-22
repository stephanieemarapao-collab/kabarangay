-- Officials (Punong Barangay, Barangay Secretary) sign in with a username
-- assigned to them; residents keep signing in with their full name.
ALTER TABLE users ADD COLUMN username TEXT UNIQUE;
ALTER TABLE users ADD CONSTRAINT officials_need_username
  CHECK (role_code = 'resident' OR username IS NOT NULL);

-- Photos are kept in the database so they survive restarts on hosting
-- without a persistent disk (e.g. Render free). Older rows keep using
-- storage_key files on disk.
ALTER TABLE concern_attachments ADD COLUMN data BYTEA;
ALTER TABLE concern_attachments ALTER COLUMN storage_key DROP NOT NULL;

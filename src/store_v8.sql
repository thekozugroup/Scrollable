ALTER TABLE captures ADD COLUMN original_filename TEXT;
ALTER TABLE capture_attachments ADD COLUMN original_filename TEXT;
PRAGMA user_version = 8;

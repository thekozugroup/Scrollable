CREATE TABLE capture_ai_attempts (
    capture_id TEXT PRIMARY KEY NOT NULL REFERENCES captures(id) ON DELETE CASCADE
) WITHOUT ROWID;
INSERT INTO capture_ai_attempts SELECT capture_id FROM capture_ai_reviews;
PRAGMA user_version = 21;

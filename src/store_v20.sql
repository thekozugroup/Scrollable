CREATE TABLE capture_ai_reviews (
    capture_id TEXT PRIMARY KEY NOT NULL REFERENCES captures(id) ON DELETE CASCADE,
    review_id TEXT NOT NULL,
    capture_version INTEGER NOT NULL,
    payload TEXT NOT NULL CHECK (json_valid(payload))
) WITHOUT ROWID;
PRAGMA user_version = 20;

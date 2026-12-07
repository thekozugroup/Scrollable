CREATE TABLE capture_source_metadata (
    capture_id TEXT PRIMARY KEY REFERENCES captures(id) ON DELETE CASCADE,
    description TEXT,
    source_app TEXT
) WITHOUT ROWID;
PRAGMA user_version = 9;

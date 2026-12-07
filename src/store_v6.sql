CREATE TABLE archive_imports (
    vault_id TEXT NOT NULL,
    source_id TEXT NOT NULL,
    capture_id TEXT NOT NULL UNIQUE REFERENCES captures(id) ON DELETE RESTRICT,
    fingerprint TEXT NOT NULL,
    source_dates TEXT NOT NULL,
    PRIMARY KEY (vault_id, source_id)
) WITHOUT ROWID;
PRAGMA user_version = 6;

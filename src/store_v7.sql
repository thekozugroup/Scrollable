CREATE TABLE capture_attachments (
    capture INTEGER NOT NULL REFERENCES captures(seq) ON DELETE CASCADE,
    position INTEGER NOT NULL,
    file TEXT NOT NULL,
    kind TEXT NOT NULL,
    PRIMARY KEY (capture, position)
) WITHOUT ROWID;
PRAGMA user_version = 7;

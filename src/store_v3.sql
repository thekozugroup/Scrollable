CREATE TABLE annotations (
    seq INTEGER PRIMARY KEY,
    key TEXT NOT NULL UNIQUE DEFAULT (lower(hex(randomblob(16)))),
    capture_id TEXT NOT NULL REFERENCES captures(id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('highlight', 'comment')),
    text TEXT NOT NULL,
    page INTEGER CHECK (page >= 0),
    start INTEGER CHECK (start >= 0),
    length INTEGER CHECK (length > 0),
    quote TEXT,
    created_at INTEGER NOT NULL DEFAULT (unixepoch()),
    CHECK ((start IS NULL) = (length IS NULL))
);
CREATE INDEX annotations_capture ON annotations(capture_id, seq);
PRAGMA user_version = 3;

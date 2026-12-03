CREATE TABLE spaces (name TEXT PRIMARY KEY NOT NULL);
CREATE TABLE captures (
    seq INTEGER PRIMARY KEY,
    id TEXT NOT NULL UNIQUE DEFAULT (lower(hex(randomblob(16)))),
    title TEXT NOT NULL,
    kind TEXT NOT NULL,
    body TEXT NOT NULL,
    url TEXT,
    space TEXT REFERENCES spaces(name) ON UPDATE CASCADE ON DELETE SET NULL,
    tags TEXT NOT NULL,
    preference TEXT NOT NULL CHECK (preference IN ('neutral', 'like', 'dislike')),
    favorite INTEGER NOT NULL DEFAULT 0,
    inbox INTEGER NOT NULL DEFAULT 1,
    trashed INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL DEFAULT (unixepoch()),
    file TEXT
);
CREATE INDEX captures_recent ON captures(trashed, created_at DESC, seq DESC);
CREATE INDEX captures_inbox ON captures(trashed, inbox, created_at DESC, seq DESC);
CREATE INDEX captures_favorites ON captures(trashed, favorite, created_at DESC, seq DESC);
CREATE INDEX captures_space ON captures(space, trashed, created_at DESC, seq DESC);
CREATE INDEX captures_kind ON captures(kind, trashed, created_at DESC, seq DESC);
CREATE INDEX captures_preference ON captures(preference, trashed, created_at DESC, seq DESC);

CREATE TABLE capture_tags (
    tag TEXT NOT NULL,
    capture INTEGER NOT NULL REFERENCES captures(seq) ON DELETE CASCADE,
    PRIMARY KEY (tag, capture)
) WITHOUT ROWID;
CREATE INDEX capture_tags_capture ON capture_tags(capture);

CREATE VIRTUAL TABLE capture_search USING fts5(
    title, body, url, tags, content='captures', content_rowid='seq',
    tokenize='unicode61 remove_diacritics 2', prefix='2 3'
);

CREATE TRIGGER capture_insert AFTER INSERT ON captures BEGIN
    INSERT INTO capture_search(rowid, title, body, url, tags)
        VALUES (new.seq, new.title, new.body, new.url, new.tags);
    INSERT INTO capture_tags SELECT value, new.seq FROM json_each(new.tags);
END;
CREATE TRIGGER capture_search_update AFTER UPDATE OF title, body, url, tags ON captures
WHEN old.title IS NOT new.title OR old.body IS NOT new.body
    OR old.url IS NOT new.url OR old.tags IS NOT new.tags
BEGIN
    INSERT INTO capture_search(capture_search, rowid, title, body, url, tags)
        VALUES ('delete', old.seq, old.title, old.body, old.url, old.tags);
    INSERT INTO capture_search(rowid, title, body, url, tags)
        VALUES (new.seq, new.title, new.body, new.url, new.tags);
END;
CREATE TRIGGER capture_tags_update AFTER UPDATE OF tags ON captures
WHEN old.tags IS NOT new.tags BEGIN
    DELETE FROM capture_tags WHERE capture = old.seq;
    INSERT INTO capture_tags SELECT value, new.seq FROM json_each(new.tags);
END;
CREATE TRIGGER capture_delete AFTER DELETE ON captures BEGIN
    INSERT INTO capture_search(capture_search, rowid, title, body, url, tags)
        VALUES ('delete', old.seq, old.title, old.body, old.url, old.tags);
END;
PRAGMA user_version = 1;

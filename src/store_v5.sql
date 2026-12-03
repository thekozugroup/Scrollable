ALTER TABLE captures ADD COLUMN attribution TEXT;
CREATE TABLE authors (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL
);
CREATE TABLE author_names (
    normalized TEXT PRIMARY KEY NOT NULL,
    display TEXT NOT NULL,
    author INTEGER NOT NULL REFERENCES authors(id) ON DELETE CASCADE,
    alias INTEGER NOT NULL
);
CREATE INDEX author_names_owner ON author_names(author, alias, normalized);
CREATE TABLE capture_authors (
    capture INTEGER NOT NULL REFERENCES captures(seq) ON DELETE CASCADE,
    author INTEGER NOT NULL REFERENCES authors(id) ON DELETE CASCADE,
    PRIMARY KEY (capture, author)
) WITHOUT ROWID;
CREATE INDEX capture_authors_author ON capture_authors(author, capture);

CREATE TRIGGER author_link_insert AFTER INSERT ON capture_authors BEGIN
    UPDATE replica_changes SET revision = revision + 1
    WHERE capture_id = (SELECT id FROM captures WHERE seq = NEW.capture);
END;
CREATE TRIGGER author_link_delete AFTER DELETE ON capture_authors BEGIN
    UPDATE replica_changes SET revision = revision + 1
    WHERE capture_id = (SELECT id FROM captures WHERE seq = OLD.capture);
END;
CREATE TRIGGER author_alias_insert AFTER INSERT ON author_names WHEN NEW.alias = 1 BEGIN
    UPDATE replica_changes SET revision = revision + 1
    WHERE capture_id IN (SELECT c.id FROM captures c
        JOIN capture_authors ca ON ca.capture = c.seq WHERE ca.author = NEW.author);
END;
PRAGMA user_version = 5;

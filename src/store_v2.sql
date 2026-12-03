CREATE TABLE areas (name TEXT PRIMARY KEY NOT NULL);
ALTER TABLE spaces ADD COLUMN area TEXT REFERENCES areas(name) ON UPDATE CASCADE ON DELETE SET NULL;
CREATE INDEX spaces_area ON spaces(area);

CREATE TABLE capture_spaces (
    capture INTEGER NOT NULL REFERENCES captures(seq) ON DELETE CASCADE,
    space TEXT NOT NULL REFERENCES spaces(name) ON UPDATE CASCADE ON DELETE CASCADE,
    position INTEGER NOT NULL,
    PRIMARY KEY (capture, position),
    UNIQUE (space, capture)
) WITHOUT ROWID;
INSERT INTO capture_spaces(capture, space, position)
    SELECT seq, space, 0 FROM captures WHERE space IS NOT NULL;
DROP INDEX captures_space;
ALTER TABLE captures DROP COLUMN space;

ALTER TABLE captures ADD COLUMN triage TEXT NOT NULL DEFAULT 'inbox'
    CHECK (triage IN ('inbox', 'later', 'archive'));
ALTER TABLE captures ADD COLUMN due_at INTEGER;
UPDATE captures SET triage = 'archive' WHERE inbox = 0;
CREATE INDEX captures_triage ON captures(trashed, triage, created_at DESC, seq DESC);
CREATE INDEX captures_due ON captures(trashed, due_at);
PRAGMA user_version = 2;

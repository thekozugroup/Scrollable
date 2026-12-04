CREATE TABLE capture_history (
    capture_id TEXT PRIMARY KEY REFERENCES captures(id) ON DELETE CASCADE,
    updated_at INTEGER NOT NULL,
    opened_at INTEGER
) WITHOUT ROWID;

INSERT INTO capture_history(capture_id, updated_at)
SELECT id, created_at * 1000 FROM captures;

CREATE TRIGGER capture_history_insert AFTER INSERT ON captures BEGIN
    INSERT INTO capture_history(capture_id, updated_at)
    VALUES (NEW.id, CASE WHEN NEW.created_at = unixepoch()
        THEN CAST(unixepoch('subsec') * 1000 AS INTEGER) ELSE NEW.created_at * 1000 END);
END;

CREATE TRIGGER capture_history_update AFTER UPDATE ON captures
WHEN (OLD.title, OLD.kind, OLD.body, OLD.url, OLD.tags, OLD.preference, OLD.favorite,
      OLD.inbox, OLD.trashed, OLD.file, OLD.triage, OLD.due_at, OLD.attribution, OLD.original_filename)
  IS NOT
     (NEW.title, NEW.kind, NEW.body, NEW.url, NEW.tags, NEW.preference, NEW.favorite,
      NEW.inbox, NEW.trashed, NEW.file, NEW.triage, NEW.due_at, NEW.attribution, NEW.original_filename)
BEGIN
    UPDATE capture_history SET updated_at = max(updated_at + 1, CAST(unixepoch('subsec') * 1000 AS INTEGER))
    WHERE capture_id = NEW.id;
END;

CREATE TRIGGER capture_history_space_insert AFTER INSERT ON capture_spaces BEGIN
    UPDATE capture_history SET updated_at = max(updated_at + 1, CAST(unixepoch('subsec') * 1000 AS INTEGER))
    WHERE capture_id = (SELECT id FROM captures WHERE seq = NEW.capture);
END;

CREATE TRIGGER capture_history_space_delete AFTER DELETE ON capture_spaces BEGIN
    UPDATE capture_history SET updated_at = max(updated_at + 1, CAST(unixepoch('subsec') * 1000 AS INTEGER))
    WHERE capture_id = (SELECT id FROM captures WHERE seq = OLD.capture);
END;

CREATE TRIGGER capture_history_annotation_insert AFTER INSERT ON annotations BEGIN
    UPDATE capture_history SET updated_at = max(updated_at + 1, CAST(unixepoch('subsec') * 1000 AS INTEGER))
    WHERE capture_id = NEW.capture_id;
END;

CREATE TRIGGER capture_history_annotation_update AFTER UPDATE ON annotations
WHEN (OLD.kind, OLD.text, OLD.page, OLD.start, OLD.length, OLD.quote)
  IS NOT (NEW.kind, NEW.text, NEW.page, NEW.start, NEW.length, NEW.quote)
BEGIN
    UPDATE capture_history SET updated_at = max(updated_at + 1, CAST(unixepoch('subsec') * 1000 AS INTEGER))
    WHERE capture_id = NEW.capture_id;
END;

CREATE TRIGGER capture_history_annotation_delete AFTER DELETE ON annotations BEGIN
    UPDATE capture_history SET updated_at = max(updated_at + 1, CAST(unixepoch('subsec') * 1000 AS INTEGER))
    WHERE capture_id = OLD.capture_id;
END;

PRAGMA user_version = 12;

ALTER TABLE captures ADD COLUMN trash_expires_at INTEGER;

-- Captures already in Trash have no reliable transition time. Give them a full window.
UPDATE captures SET trash_expires_at = unixepoch() + 2592000 WHERE trashed = 1;

CREATE INDEX captures_trash_expiry ON captures(trash_expires_at) WHERE trashed = 1;

CREATE TRIGGER capture_trash_clock_insert AFTER INSERT ON captures
WHEN NEW.trashed = 1 AND NEW.trash_expires_at IS NULL
BEGIN
    UPDATE captures SET trash_expires_at = unixepoch() + 2592000 WHERE id = NEW.id;
END;

CREATE TRIGGER capture_trash_clock_change AFTER UPDATE OF trashed ON captures
WHEN OLD.trashed IS NOT NEW.trashed
BEGIN
    UPDATE captures SET trash_expires_at =
        CASE WHEN NEW.trashed = 1 THEN unixepoch() + 2592000 ELSE NULL END
    WHERE id = NEW.id;
END;

PRAGMA user_version = 30;

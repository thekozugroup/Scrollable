ALTER TABLE captures ADD COLUMN user_note TEXT;
CREATE TRIGGER capture_history_user_note AFTER UPDATE OF user_note ON captures
WHEN OLD.user_note IS NOT NEW.user_note BEGIN
    UPDATE capture_history SET updated_at = max(updated_at + 1, CAST(unixepoch('subsec') * 1000 AS INTEGER)) WHERE capture_id = NEW.id;
END;
PRAGMA user_version = 17;

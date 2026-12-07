ALTER TABLE captures ADD COLUMN user_note TEXT;
CREATE TRIGGER capture_history_user_note AFTER UPDATE OF user_note ON captures
WHEN OLD.user_note IS NOT NEW.user_note BEGIN
    UPDATE capture_history SET updated_at = max(updated_at + 1, CAST(unixepoch('subsec') * 1000 AS INTEGER)) WHERE capture_id = NEW.id;
END;
DROP TRIGGER capture_insert;
DROP TRIGGER capture_search_update;
DROP TRIGGER capture_delete;
DROP TABLE capture_search;
CREATE VIRTUAL TABLE capture_search USING fts5(
    title, body, url, tags, user_note, content='captures', content_rowid='seq',
    tokenize='unicode61 remove_diacritics 2', prefix='2 3'
);
CREATE TRIGGER capture_insert AFTER INSERT ON captures BEGIN
    INSERT INTO capture_search(rowid, title, body, url, tags, user_note)
        VALUES (new.seq, new.title, new.body, new.url, new.tags, new.user_note);
    INSERT INTO capture_tags SELECT value, new.seq FROM json_each(new.tags);
END;
CREATE TRIGGER capture_search_update AFTER UPDATE OF title, body, url, tags, user_note ON captures
WHEN old.title IS NOT new.title OR old.body IS NOT new.body OR old.url IS NOT new.url
    OR old.tags IS NOT new.tags OR old.user_note IS NOT new.user_note
BEGIN
    INSERT INTO capture_search(capture_search, rowid, title, body, url, tags, user_note)
        VALUES ('delete', old.seq, old.title, old.body, old.url, old.tags, old.user_note);
    INSERT INTO capture_search(rowid, title, body, url, tags, user_note)
        VALUES (new.seq, new.title, new.body, new.url, new.tags, new.user_note);
END;
CREATE TRIGGER capture_delete AFTER DELETE ON captures BEGIN
    INSERT INTO capture_search(capture_search, rowid, title, body, url, tags, user_note)
        VALUES ('delete', old.seq, old.title, old.body, old.url, old.tags, old.user_note);
END;
INSERT INTO capture_search(capture_search) VALUES ('rebuild');
PRAGMA user_version = 17;

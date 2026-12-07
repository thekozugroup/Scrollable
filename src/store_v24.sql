DROP TRIGGER capture_insert;
DROP TRIGGER capture_search_update;
DROP TRIGGER capture_delete;
DROP TRIGGER capture_search_metadata_update;
DROP VIEW capture_search_fields;
DROP TABLE capture_search;

CREATE VIRTUAL TABLE capture_search USING fts5(
    title, body, url, tags, user_note, description, source_app, comments,
    content='', contentless_delete=1, tokenize='unicode61 remove_diacritics 2', prefix='2 3'
);
CREATE VIEW capture_search_fields AS
    SELECT c.seq, c.title, c.body, c.url, c.tags, c.user_note, m.description, m.source_app,
        (SELECT group_concat(trim(a.text), char(10) || char(10) ORDER BY a.seq)
         FROM annotations a WHERE a.capture_id = c.id AND a.kind = 'comment' AND trim(a.text) <> '') AS comments
    FROM captures c LEFT JOIN capture_source_metadata m ON m.capture_id = c.id;
INSERT INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
    SELECT * FROM capture_search_fields;

CREATE TRIGGER capture_insert AFTER INSERT ON captures BEGIN
    INSERT INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
        SELECT * FROM capture_search_fields WHERE seq = new.seq;
    INSERT INTO capture_tags SELECT value, new.seq FROM json_each(new.tags);
END;
CREATE TRIGGER capture_search_update AFTER UPDATE OF title, body, url, tags, user_note ON captures
WHEN old.title IS NOT new.title OR old.body IS NOT new.body OR old.url IS NOT new.url
    OR old.tags IS NOT new.tags OR old.user_note IS NOT new.user_note BEGIN
    INSERT OR REPLACE INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
        SELECT * FROM capture_search_fields WHERE seq = new.seq;
END;
CREATE TRIGGER capture_delete AFTER DELETE ON captures BEGIN
    DELETE FROM capture_search WHERE rowid = old.seq;
END;
CREATE TRIGGER capture_search_metadata_update AFTER UPDATE OF description, source_app ON capture_source_metadata
WHEN old.description IS NOT new.description OR old.source_app IS NOT new.source_app BEGIN
    INSERT OR REPLACE INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
        SELECT * FROM capture_search_fields WHERE seq = (SELECT seq FROM captures WHERE id = new.capture_id);
END;
CREATE TRIGGER capture_search_comment_insert AFTER INSERT ON annotations WHEN new.kind = 'comment' BEGIN
    INSERT OR REPLACE INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
        SELECT * FROM capture_search_fields WHERE seq = (SELECT seq FROM captures WHERE id = new.capture_id);
END;
CREATE TRIGGER capture_search_comment_update AFTER UPDATE OF text ON annotations
WHEN new.kind = 'comment' AND old.text IS NOT new.text BEGIN
    INSERT OR REPLACE INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
        SELECT * FROM capture_search_fields WHERE seq = (SELECT seq FROM captures WHERE id = new.capture_id);
END;
CREATE TRIGGER capture_search_comment_delete AFTER DELETE ON annotations WHEN old.kind = 'comment' BEGIN
    INSERT OR REPLACE INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
        SELECT * FROM capture_search_fields WHERE seq = (SELECT seq FROM captures WHERE id = old.capture_id);
END;
PRAGMA user_version = 24;

DROP VIEW capture_search_fields;
CREATE VIEW capture_search_fields AS
    SELECT c.seq, c.title, c.body, c.url, c.tags, c.user_note, m.description, m.source_app,
        (SELECT nullif(concat_ws(' ',
             group_concat(nullif(trim(a.text), ''), char(10) || char(10) ORDER BY a.seq),
             group_concat(nullif(trim(a.quote), ''), char(10) || char(10) ORDER BY a.seq)
         ), '') FROM annotations a WHERE a.capture_id = c.id) AS comments
    FROM captures c LEFT JOIN capture_source_metadata m ON m.capture_id = c.id;

DROP TRIGGER capture_search_comment_insert;
DROP TRIGGER capture_search_comment_update;
DROP TRIGGER capture_search_comment_delete;
CREATE TRIGGER capture_search_annotation_insert AFTER INSERT ON annotations BEGIN
    INSERT OR REPLACE INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
        SELECT * FROM capture_search_fields WHERE seq = (SELECT seq FROM captures WHERE id = new.capture_id);
END;
CREATE TRIGGER capture_search_annotation_update AFTER UPDATE OF text, quote ON annotations
WHEN old.text IS NOT new.text OR old.quote IS NOT new.quote BEGIN
    INSERT OR REPLACE INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
        SELECT * FROM capture_search_fields WHERE seq = (SELECT seq FROM captures WHERE id = new.capture_id);
END;
CREATE TRIGGER capture_search_annotation_delete AFTER DELETE ON annotations BEGIN
    INSERT OR REPLACE INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
        SELECT * FROM capture_search_fields WHERE seq = (SELECT seq FROM captures WHERE id = old.capture_id);
END;

INSERT INTO capture_search(capture_search) VALUES ('delete-all');
INSERT INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
    SELECT * FROM capture_search_fields;
PRAGMA user_version = 25;

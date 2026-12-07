DROP TRIGGER capture_insert;
DROP TRIGGER capture_search_update;
DROP TRIGGER capture_delete;
DROP TRIGGER capture_search_metadata_update;
DROP TRIGGER capture_search_annotation_insert;
DROP TRIGGER capture_search_annotation_update;
DROP TRIGGER capture_search_annotation_delete;
DROP TABLE capture_search;

CREATE VIRTUAL TABLE capture_search USING fts5(
    title, body, url, tags, user_note, description, source_app, comments,
    content='', contentless_delete=1, tokenize='trigram'
);
-- Use a delimiter outside ordinary text to collapse runs of ASCII spaces.
CREATE VIEW capture_literal_search_fields AS
    SELECT seq, title,
      CASE WHEN instr(body, char(31)) = 0 THEN
        replace(replace(replace(body, ' ', char(31) || ' '), ' ' || char(31), ''), char(31) || ' ', ' ')
      ELSE body END AS body,
      url, tags, user_note, description, source_app, comments
    FROM capture_search_fields;
INSERT INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
    SELECT * FROM capture_literal_search_fields;
CREATE TRIGGER capture_insert AFTER INSERT ON captures BEGIN
    INSERT INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
        SELECT * FROM capture_literal_search_fields WHERE seq = new.seq;
    INSERT INTO capture_tags SELECT value, new.seq FROM json_each(new.tags);
END;
CREATE TRIGGER capture_search_update AFTER UPDATE OF title, body, url, tags, user_note ON captures
WHEN old.title IS NOT new.title OR old.body IS NOT new.body OR old.url IS NOT new.url
    OR old.tags IS NOT new.tags OR old.user_note IS NOT new.user_note BEGIN
    INSERT OR REPLACE INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
        SELECT * FROM capture_literal_search_fields WHERE seq = new.seq;
END;
CREATE TRIGGER capture_delete AFTER DELETE ON captures BEGIN
    DELETE FROM capture_search WHERE rowid = old.seq;
END;
CREATE TRIGGER capture_search_metadata_update AFTER UPDATE OF description, source_app ON capture_source_metadata
WHEN old.description IS NOT new.description OR old.source_app IS NOT new.source_app BEGIN
    INSERT OR REPLACE INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
        SELECT * FROM capture_literal_search_fields WHERE seq = (SELECT seq FROM captures WHERE id = new.capture_id);
END;
CREATE TRIGGER capture_search_annotation_insert AFTER INSERT ON annotations BEGIN
    INSERT OR REPLACE INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
        SELECT * FROM capture_literal_search_fields WHERE seq = (SELECT seq FROM captures WHERE id = new.capture_id);
END;
CREATE TRIGGER capture_search_annotation_update AFTER UPDATE OF text, quote ON annotations
WHEN old.text IS NOT new.text OR old.quote IS NOT new.quote BEGIN
    INSERT OR REPLACE INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
        SELECT * FROM capture_literal_search_fields WHERE seq = (SELECT seq FROM captures WHERE id = new.capture_id);
END;
CREATE TRIGGER capture_search_annotation_delete AFTER DELETE ON annotations BEGIN
    INSERT OR REPLACE INTO capture_search(rowid, title, body, url, tags, user_note, description, source_app, comments)
        SELECT * FROM capture_literal_search_fields WHERE seq = (SELECT seq FROM captures WHERE id = old.capture_id);
END;

DROP TRIGGER reader_article_insert;
DROP TRIGGER reader_article_update;
DROP TRIGGER reader_article_delete;
DROP TRIGGER reader_article_capture_delete;
DROP TABLE reader_article_search;
CREATE VIRTUAL TABLE reader_article_search USING fts5(text, tokenize='trigram');
INSERT INTO reader_article_search(rowid, text)
    SELECT c.seq,a.text FROM reader_articles a JOIN captures c ON c.id=a.capture_id;
CREATE TRIGGER reader_article_insert AFTER INSERT ON reader_articles BEGIN
    INSERT INTO reader_article_search(rowid, text) SELECT seq, NEW.text FROM captures WHERE id = NEW.capture_id;
    UPDATE replica_changes SET revision = revision + 1 WHERE capture_id = NEW.capture_id;
END;
CREATE TRIGGER reader_article_update AFTER UPDATE ON reader_articles BEGIN
    DELETE FROM reader_article_search WHERE rowid = (SELECT seq FROM captures WHERE id = OLD.capture_id);
    INSERT INTO reader_article_search(rowid, text) SELECT seq, NEW.text FROM captures WHERE id = NEW.capture_id;
    UPDATE replica_changes SET revision = revision + 1 WHERE capture_id = NEW.capture_id;
END;
CREATE TRIGGER reader_article_delete AFTER DELETE ON reader_articles BEGIN
    DELETE FROM reader_article_search WHERE rowid = (SELECT seq FROM captures WHERE id = OLD.capture_id);
    UPDATE replica_changes SET revision = revision + 1 WHERE capture_id = OLD.capture_id;
END;
CREATE TRIGGER reader_article_capture_delete BEFORE DELETE ON captures BEGIN
    DELETE FROM reader_article_search WHERE rowid = OLD.seq;
END;
PRAGMA user_version = 26;

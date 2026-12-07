CREATE TABLE replica_state (
    folder TEXT NOT NULL,
    capture_id TEXT NOT NULL REFERENCES captures(id) ON DELETE CASCADE,
    head TEXT,
    payload_hash TEXT NOT NULL,
    PRIMARY KEY (folder, capture_id)
) WITHOUT ROWID;

ALTER TABLE replica_state ADD COLUMN revision INTEGER NOT NULL DEFAULT -1;
CREATE TABLE replica_changes (
    capture_id TEXT PRIMARY KEY REFERENCES captures(id) ON DELETE CASCADE,
    revision INTEGER NOT NULL
) WITHOUT ROWID;
INSERT INTO replica_changes SELECT id, 0 FROM captures;

CREATE TRIGGER replica_capture_insert AFTER INSERT ON captures BEGIN
    INSERT INTO replica_changes VALUES (NEW.id, 0);
END;
CREATE TRIGGER replica_capture_update AFTER UPDATE ON captures BEGIN
    UPDATE replica_changes SET revision = revision + 1 WHERE capture_id = NEW.id;
END;
CREATE TRIGGER replica_space_insert AFTER INSERT ON capture_spaces BEGIN
    UPDATE replica_changes SET revision = revision + 1
        WHERE capture_id = (SELECT id FROM captures WHERE seq = NEW.capture);
END;
CREATE TRIGGER replica_space_update AFTER UPDATE ON capture_spaces BEGIN
    UPDATE replica_changes SET revision = revision + 1
        WHERE capture_id = (SELECT id FROM captures WHERE seq = NEW.capture);
END;
CREATE TRIGGER replica_space_delete AFTER DELETE ON capture_spaces BEGIN
    UPDATE replica_changes SET revision = revision + 1
        WHERE capture_id = (SELECT id FROM captures WHERE seq = OLD.capture);
END;
CREATE TRIGGER replica_annotation_insert AFTER INSERT ON annotations BEGIN
    UPDATE replica_changes SET revision = revision + 1 WHERE capture_id = NEW.capture_id;
END;
CREATE TRIGGER replica_annotation_update AFTER UPDATE ON annotations BEGIN
    UPDATE replica_changes SET revision = revision + 1 WHERE capture_id IN (OLD.capture_id, NEW.capture_id);
END;
CREATE TRIGGER replica_annotation_delete AFTER DELETE ON annotations BEGIN
    UPDATE replica_changes SET revision = revision + 1 WHERE capture_id = OLD.capture_id;
END;
CREATE TABLE replica_inventory (
    folder TEXT PRIMARY KEY,
    fingerprint TEXT NOT NULL
) WITHOUT ROWID;
PRAGMA user_version = 4;

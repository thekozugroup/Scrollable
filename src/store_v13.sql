ALTER TABLE spaces ADD COLUMN sync_id TEXT;
UPDATE spaces SET sync_id = legacy_space_id(name);
CREATE UNIQUE INDEX spaces_sync_id ON spaces(sync_id);

CREATE TABLE space_replica_properties (
    id TEXT NOT NULL,
    field TEXT NOT NULL,
    clock INTEGER NOT NULL,
    value TEXT,
    PRIMARY KEY (id, field)
) WITHOUT ROWID;

CREATE TABLE space_replica_control (
    singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
    applying INTEGER NOT NULL,
    revision INTEGER NOT NULL
);
INSERT INTO space_replica_control VALUES (1, 0, 0);

CREATE TABLE space_replica_inventory (
    folder TEXT PRIMARY KEY,
    fingerprint TEXT NOT NULL,
    revision INTEGER NOT NULL
) WITHOUT ROWID;

INSERT INTO space_replica_properties
    SELECT sync_id, 'name', 1, name FROM spaces
    UNION ALL SELECT sync_id, 'color', 1, color FROM spaces
    UNION ALL SELECT sync_id, 'icon', 1, icon FROM spaces
    UNION ALL SELECT sync_id, 'area', 1, area FROM spaces;

-- Validate new names without blocking repairs of invalid names from older vaults.
CREATE TRIGGER validate_areas_name_insert BEFORE INSERT ON areas
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
    AND ((length(CAST(NEW.name AS BLOB)) > 16384 OR instr(NEW.name, char(0)) > 0))
BEGIN
    SELECT RAISE(ABORT, 'Space and Area names must be at most 16384 UTF-8 bytes and contain no NUL');
END;

CREATE TRIGGER validate_areas_name_update BEFORE UPDATE OF name ON areas
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
    AND ((OLD.name IS NOT NEW.name AND (length(CAST(NEW.name AS BLOB)) > 16384 OR instr(NEW.name, char(0)) > 0)))
BEGIN
    SELECT RAISE(ABORT, 'Space and Area names must be at most 16384 UTF-8 bytes and contain no NUL');
END;

CREATE TRIGGER validate_spaces_name_insert BEFORE INSERT ON spaces
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
    AND ((length(CAST(NEW.name AS BLOB)) > 16384 OR instr(NEW.name, char(0)) > 0) OR (length(CAST(NEW.area AS BLOB)) > 16384 OR instr(NEW.area, char(0)) > 0))
BEGIN
    SELECT RAISE(ABORT, 'Space and Area names must be at most 16384 UTF-8 bytes and contain no NUL');
END;

CREATE TRIGGER validate_spaces_name_update BEFORE UPDATE OF name, area ON spaces
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
    AND ((OLD.name IS NOT NEW.name AND (length(CAST(NEW.name AS BLOB)) > 16384 OR instr(NEW.name, char(0)) > 0)) OR (OLD.area IS NOT NEW.area AND (length(CAST(NEW.area AS BLOB)) > 16384 OR instr(NEW.area, char(0)) > 0)))
BEGIN
    SELECT RAISE(ABORT, 'Space and Area names must be at most 16384 UTF-8 bytes and contain no NUL');
END;

CREATE TRIGGER validate_capture_spaces_name_insert BEFORE INSERT ON capture_spaces
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
    AND ((length(CAST(NEW.space AS BLOB)) > 16384 OR instr(NEW.space, char(0)) > 0))
BEGIN
    SELECT RAISE(ABORT, 'Space and Area names must be at most 16384 UTF-8 bytes and contain no NUL');
END;

CREATE TRIGGER validate_capture_spaces_name_update BEFORE UPDATE OF space ON capture_spaces
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
    AND ((OLD.space IS NOT NEW.space AND (length(CAST(NEW.space AS BLOB)) > 16384 OR instr(NEW.space, char(0)) > 0)))
BEGIN
    SELECT RAISE(ABORT, 'Space and Area names must be at most 16384 UTF-8 bytes and contain no NUL');
END;

CREATE TRIGGER space_replica_clock_limit BEFORE UPDATE OF clock ON space_replica_properties
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
    AND NEW.clock > OLD.clock AND NEW.clock > 9007199254740991
BEGIN
    SELECT RAISE(ABORT, 'Space sync clock exhausted for this property. Recreate the Space to edit this property.');
END;

CREATE TRIGGER space_replica_property_insert AFTER INSERT ON space_replica_properties
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
BEGIN
    UPDATE space_replica_control SET revision = revision + 1 WHERE singleton = 1;
END;

CREATE TRIGGER space_replica_property_update AFTER UPDATE ON space_replica_properties
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
    AND (OLD.id, OLD.field, OLD.clock, OLD.value) IS NOT (NEW.id, NEW.field, NEW.clock, NEW.value)
BEGIN
    UPDATE space_replica_control SET revision = revision + 1 WHERE singleton = 1;
END;

CREATE TRIGGER space_replica_property_delete AFTER DELETE ON space_replica_properties
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
BEGIN
    UPDATE space_replica_control SET revision = revision + 1 WHERE singleton = 1;
END;

CREATE TRIGGER space_replica_insert AFTER INSERT ON spaces
BEGIN
    UPDATE spaces SET sync_id = lower(hex(randomblob(16)))
        WHERE name = NEW.name AND sync_id IS NULL;
    INSERT INTO space_replica_properties(id, field, clock, value)
        SELECT s.sync_id, p.field, 1, p.value
        FROM spaces s, (
            SELECT 'name' AS field, NEW.name AS value
            UNION ALL SELECT 'color', NEW.color
            UNION ALL SELECT 'icon', NEW.icon
            UNION ALL SELECT 'area', NEW.area
        ) p
        WHERE s.name = NEW.name
            AND (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0;
END;

CREATE TRIGGER space_replica_update AFTER UPDATE OF name, color, icon, area ON spaces
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
BEGIN
    INSERT INTO space_replica_properties(id, field, clock, value)
        SELECT NEW.sync_id, 'name', 1, NEW.name WHERE OLD.name IS NOT NEW.name
        UNION ALL SELECT NEW.sync_id, 'color', 1, NEW.color WHERE OLD.color IS NOT NEW.color
        UNION ALL SELECT NEW.sync_id, 'icon', 1, NEW.icon WHERE OLD.icon IS NOT NEW.icon
        UNION ALL SELECT NEW.sync_id, 'area', 1, NEW.area WHERE OLD.area IS NOT NEW.area
        ON CONFLICT(id, field) DO UPDATE SET clock = clock + 1, value = excluded.value;
END;

CREATE TRIGGER space_replica_delete AFTER DELETE ON spaces
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
BEGIN
    INSERT INTO space_replica_properties(id, field, clock, value)
        VALUES (OLD.sync_id, 'deleted', 1, '1')
        ON CONFLICT(id, field) DO NOTHING;
END;

DROP TRIGGER replica_space_update;
CREATE TRIGGER replica_space_update AFTER UPDATE ON capture_spaces
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
    AND EXISTS (SELECT 1 FROM spaces WHERE name = OLD.space)
BEGIN
    UPDATE replica_changes SET revision = revision + 1
        WHERE capture_id = (SELECT id FROM captures WHERE seq = NEW.capture);
END;

DROP TRIGGER replica_space_delete;
CREATE TRIGGER replica_space_delete AFTER DELETE ON capture_spaces
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
    AND EXISTS (SELECT 1 FROM spaces WHERE name = OLD.space)
BEGIN
    UPDATE replica_changes SET revision = revision + 1
        WHERE capture_id = (SELECT id FROM captures WHERE seq = OLD.capture);
END;

DROP TRIGGER capture_history_space_delete;
CREATE TRIGGER capture_history_space_delete AFTER DELETE ON capture_spaces
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
    AND EXISTS (SELECT 1 FROM spaces WHERE name = OLD.space)
BEGIN
    UPDATE capture_history SET updated_at = max(updated_at + 1, CAST(unixepoch('subsec') * 1000 AS INTEGER))
    WHERE capture_id = (SELECT id FROM captures WHERE seq = OLD.capture);
END;

PRAGMA user_version = 13;

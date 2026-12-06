ALTER TABLE captures ADD COLUMN device_name TEXT;

UPDATE replica_changes SET revision = revision + 1 WHERE capture_id IN (
    SELECT capture_id FROM resurf_imports
    WHERE json_type(source_dates, '$.sourceSnapshot.deviceName') = 'text'
);

CREATE TRIGGER resurf_device_name_replica_update AFTER UPDATE OF source_dates ON resurf_imports
WHEN json_extract(NEW.source_dates, '$.sourceSnapshot.deviceName')
     IS NOT json_extract(OLD.source_dates, '$.sourceSnapshot.deviceName')
  AND EXISTS (SELECT 1 FROM captures WHERE id = NEW.capture_id AND device_name IS NULL)
BEGIN
    UPDATE replica_changes SET revision = revision + 1 WHERE capture_id = NEW.capture_id;
END;

PRAGMA user_version = 37;

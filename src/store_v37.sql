ALTER TABLE captures ADD COLUMN device_name TEXT;

UPDATE replica_changes SET revision = revision + 1 WHERE capture_id IN (
    SELECT capture_id FROM archive_imports
    WHERE json_type(source_dates, '$.sourceSnapshot.deviceName') = 'text'
);

PRAGMA user_version = 37;

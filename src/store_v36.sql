CREATE TABLE IF NOT EXISTS cli_submission_receipts (
    request_id TEXT PRIMARY KEY, fingerprint BLOB NOT NULL, result_json TEXT NOT NULL
);
CREATE TABLE vault_intake_sequence (
    singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
    last_sequence INTEGER NOT NULL CHECK (last_sequence >= 0)
);
INSERT INTO vault_intake_sequence
SELECT 1,
    coalesce((SELECT max(json_extract(result_json, '$.items[#-1].sequence')) FROM cli_submission_receipts), 0)
    + (SELECT count(*) FROM captures WHERE id NOT IN (
        SELECT json_extract(item.value, '$.captureID')
        FROM cli_submission_receipts receipt, json_each(receipt.result_json, '$.items') item
        WHERE json_extract(item.value, '$.state') = 'saved'
          AND json_type(item.value, '$.captureID') = 'text'
    ));
CREATE TRIGGER vault_intake_capture_insert AFTER INSERT ON captures BEGIN
    UPDATE vault_intake_sequence SET last_sequence = last_sequence + 1;
END;
PRAGMA user_version = 36;

ALTER TABLE assistant_exchanges ADD COLUMN conversation_id TEXT;
UPDATE assistant_exchanges SET conversation_id = id;
CREATE INDEX assistant_exchange_conversation ON assistant_exchanges(conversation_id, sequence);
PRAGMA user_version = 33;

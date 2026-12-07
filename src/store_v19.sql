ALTER TABLE captures ADD COLUMN link_cover TEXT
    CHECK (link_cover IN ('custom', 'page', 'screenshot'));
PRAGMA user_version = 19;

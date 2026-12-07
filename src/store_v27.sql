ALTER TABLE smart_views ADD COLUMN sidebar_color TEXT
    CHECK (sidebar_color IS NULL OR sidebar_color GLOB '#[0-9A-F][0-9A-F][0-9A-F][0-9A-F][0-9A-F][0-9A-F]');
PRAGMA user_version = 27;

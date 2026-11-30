PRAGMA foreign_keys=ON;
CREATE TABLE IF NOT EXISTS schema_migrations(version INTEGER PRIMARY KEY);
CREATE TABLE IF NOT EXISTS users (
 id TEXT PRIMARY KEY, name TEXT NOT NULL, email TEXT NOT NULL UNIQUE,
 nim TEXT UNIQUE, study_program TEXT, password_hash TEXT NOT NULL,
 role TEXT NOT NULL CHECK(role IN ('student','admin')), created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS sessions (
 token_hash TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE, expires_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS sessions_user ON sessions(user_id);
CREATE TABLE IF NOT EXISTS reports (
 id TEXT PRIMARY KEY, code TEXT NOT NULL UNIQUE, owner_id TEXT NOT NULL REFERENCES users(id),
 category TEXT NOT NULL, facility_name TEXT NOT NULL, location TEXT NOT NULL, description TEXT NOT NULL,
 status TEXT NOT NULL CHECK(status IN ('pending','inProgress','completed','rejected')) DEFAULT 'pending',
 created_at TEXT NOT NULL, updated_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS reports_owner_created ON reports(owner_id,created_at);
CREATE INDEX IF NOT EXISTS reports_created ON reports(created_at);
CREATE TABLE IF NOT EXISTS report_photos (
 id TEXT PRIMARY KEY, report_id TEXT NOT NULL REFERENCES reports(id) ON DELETE CASCADE,
 storage_key TEXT NOT NULL UNIQUE, mime TEXT NOT NULL, size INTEGER NOT NULL, position INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS photos_report ON report_photos(report_id);
CREATE TABLE IF NOT EXISTS report_updates (
 id TEXT PRIMARY KEY, report_id TEXT NOT NULL REFERENCES reports(id) ON DELETE CASCADE,
 admin_id TEXT NOT NULL REFERENCES users(id), old_status TEXT NOT NULL, status TEXT NOT NULL,
 response TEXT, created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS updates_report ON report_updates(report_id);
INSERT OR IGNORE INTO schema_migrations(version) VALUES(1);

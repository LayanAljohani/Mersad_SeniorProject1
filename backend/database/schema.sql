PRAGMA foreign_keys=ON;
CREATE TABLE IF NOT EXISTS users (
 id TEXT PRIMARY KEY, name TEXT NOT NULL, email TEXT NOT NULL UNIQUE COLLATE NOCASE,
 phone TEXT NOT NULL DEFAULT '', role TEXT NOT NULL CHECK(role IN ('manager','rider')),
 password_hash TEXT NOT NULL, created_at TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS companies (
 id TEXT PRIMARY KEY, name TEXT NOT NULL, code TEXT NOT NULL UNIQUE, manager_id TEXT NOT NULL REFERENCES users(id));
CREATE TABLE IF NOT EXISTS memberships (
 rider_id TEXT NOT NULL REFERENCES users(id), company_id TEXT NOT NULL REFERENCES companies(id),
 PRIMARY KEY(rider_id,company_id));
CREATE TABLE IF NOT EXISTS sessions (
 token_hash TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id), expires REAL NOT NULL);
CREATE TABLE IF NOT EXISTS trips (
 id TEXT PRIMARY KEY, rider_id TEXT NOT NULL REFERENCES users(id), company_id TEXT REFERENCES companies(id),
 pickup TEXT NOT NULL, destination TEXT NOT NULL, state TEXT NOT NULL CHECK(state IN ('planned','active','completed')),
 started_at TEXT, completed_at TEXT, distance_m REAL NOT NULL DEFAULT 0, planned_route TEXT NOT NULL DEFAULT '[]', speed_limit_kph REAL,
 capture_transport TEXT NOT NULL DEFAULT 'usb' CHECK(capture_transport IN ('usb','ble','phone')));
CREATE UNIQUE INDEX IF NOT EXISTS one_active_trip ON trips(rider_id) WHERE state='active';
CREATE TABLE IF NOT EXISTS samples (
 id INTEGER PRIMARY KEY AUTOINCREMENT, trip_id TEXT NOT NULL REFERENCES trips(id),
 captured_at TEXT NOT NULL, received_at TEXT NOT NULL, device_ms INTEGER, source TEXT NOT NULL,
 fix_ok INTEGER NOT NULL, latitude REAL, longitude REAL, speed_mps REAL, horizontal_accuracy_m REAL,
 accel TEXT, gyro TEXT, linear_accel TEXT,
 boot_id TEXT NOT NULL DEFAULT 'legacy',external_gps TEXT,phone_gps TEXT,position_source TEXT,
 position_captured_at TEXT,speed_accuracy_mps REAL,sensor_age_ms INTEGER,clock_uncertainty_ms REAL,motion_window TEXT,
 UNIQUE(trip_id,source,boot_id,device_ms));
CREATE INDEX IF NOT EXISTS sample_trip_time ON samples(trip_id,id);
CREATE TABLE IF NOT EXISTS events (
 id TEXT PRIMARY KEY, trip_id TEXT NOT NULL REFERENCES trips(id), rider_id TEXT NOT NULL REFERENCES users(id),
 kind TEXT NOT NULL, severity TEXT NOT NULL, captured_at TEXT NOT NULL, latitude REAL, longitude REAL,
 evidence TEXT NOT NULL, acknowledged INTEGER NOT NULL DEFAULT 0);
CREATE INDEX IF NOT EXISTS event_trip ON events(trip_id,captured_at);
PRAGMA user_version=9;
CREATE TABLE IF NOT EXISTS user_preferences (
 user_id TEXT PRIMARY KEY REFERENCES users(id),
 high_risk_alerts INTEGER NOT NULL DEFAULT 1 CHECK(high_risk_alerts IN (0,1)),
 daily_summary_email INTEGER NOT NULL DEFAULT 1 CHECK(daily_summary_email IN (0,1)),
 language TEXT NOT NULL DEFAULT 'English' CHECK(language IN ('English','العربية')));
CREATE TABLE IF NOT EXISTS biometric_credentials (
 id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id),
 device_id TEXT NOT NULL, credential_hash TEXT NOT NULL UNIQUE,
 expires REAL NOT NULL, created_at TEXT NOT NULL, UNIQUE(user_id,device_id));

CREATE TABLE IF NOT EXISTS company_reviews (
 id TEXT PRIMARY KEY,company_id TEXT NOT NULL REFERENCES companies(id),
 reviewed_at TEXT NOT NULL,note TEXT NOT NULL);

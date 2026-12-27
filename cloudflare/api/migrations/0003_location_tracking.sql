PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS delivery_locations (
  delivery_partner_id TEXT PRIMARY KEY REFERENCES delivery_profiles(user_id) ON DELETE CASCADE,
  latitude REAL NOT NULL CHECK (latitude >= -90 AND latitude <= 90),
  longitude REAL NOT NULL CHECK (longitude >= -180 AND longitude <= 180),
  accuracy_m REAL,
  heading_deg REAL,
  speed_mps REAL,
  updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);

CREATE INDEX IF NOT EXISTS idx_delivery_locations_updated ON delivery_locations(updated_at);

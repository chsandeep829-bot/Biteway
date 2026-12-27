PRAGMA foreign_keys = ON;

-- Latest approved delivery-partner position. Coordinates are only updated
-- while the partner is online; going offline clears the live position.
ALTER TABLE delivery_profiles ADD COLUMN latitude REAL;
ALTER TABLE delivery_profiles ADD COLUMN longitude REAL;
ALTER TABLE delivery_profiles ADD COLUMN location_updated_at TEXT;

CREATE INDEX IF NOT EXISTS idx_delivery_live_location
  ON delivery_profiles(is_online, location_updated_at);

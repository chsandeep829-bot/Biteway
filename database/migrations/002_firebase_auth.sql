-- Replace Biteway phone-OTP identity with Firebase UID identity.
BEGIN;
ALTER TABLE users ADD COLUMN IF NOT EXISTS firebase_uid VARCHAR(128);
CREATE UNIQUE INDEX IF NOT EXISTS users_firebase_uid_unique
  ON users(firebase_uid) WHERE firebase_uid IS NOT NULL;
DROP TABLE IF EXISTS auth_otp_challenges;
COMMIT;

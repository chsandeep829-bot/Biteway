-- Biteway self-hosted phone OTP authentication.
BEGIN;

CREATE TABLE auth_otp_challenges (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  phone_e164 VARCHAR(16) NOT NULL,
  otp_hash CHAR(64) NOT NULL,
  expires_at TIMESTAMPTZ NOT NULL,
  consumed_at TIMESTAMPTZ,
  attempts SMALLINT NOT NULL DEFAULT 0 CHECK (attempts >= 0 AND attempts <= 5),
  request_ip INET NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_auth_otp_phone_created
  ON auth_otp_challenges(phone_e164, created_at DESC);
CREATE INDEX idx_auth_otp_ip_created
  ON auth_otp_challenges(request_ip, created_at DESC);
CREATE INDEX idx_auth_otp_expiry
  ON auth_otp_challenges(expires_at);

COMMIT;

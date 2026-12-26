# Biteway phone OTP authentication

Biteway owns the authentication flow in the NestJS API. OTP challenges are stored as HMAC-SHA256 hashes in PostgreSQL; raw OTPs are never stored. Access tokens are signed JWTs.

## Endpoints

All routes are under the configured API prefix (default `/api/v1`).

### Request an OTP

`POST /auth/phone/request-otp`

```json
{ "phone": "+919876543210" }
```

A 10-digit Indian mobile number is also accepted and normalized to +91. The API enforces a 5-minute expiry, 60-second resend cooldown, up to 5 requests per phone per hour, and up to 15 requests per IP per hour.

In non-production environments only, the response includes `devOtp`. The default test code is `123456`; override it with `DEV_OTP_CODE`. Never deploy with `NODE_ENV=production` omitted.

### Verify an OTP

`POST /auth/phone/verify-otp`

```json
{ "phone": "+919876543210", "otp": "123456" }
```

A successful verification consumes the challenge, creates the customer user if needed, and returns a 7-day Bearer JWT. Incorrect attempts are limited to five per challenge.

### Current user

`GET /auth/me`

Send `Authorization: Bearer <accessToken>`.

## Database setup

Apply migrations in order:

1. `database/migrations/001_initial_marketplace.sql`
2. `database/migrations/002_phone_auth.sql`

## Environment

Required for production:
- `NODE_ENV=production`
- `JWT_SECRET`: long random secret (at least 32 random bytes).
- `OTP_HASH_SECRET`: separate long random secret (at least 32 random bytes).
- `SMS_GATEWAY_URL`: HTTPS endpoint for your SMS gateway adapter.
- `SMS_GATEWAY_TOKEN`: bearer token for that adapter.

The SMS adapter receives a JSON POST body `{ "to": "+91...", "message": "..." }` with a Bearer authorization header. It must return a 2xx response only when the SMS has been accepted for delivery. Keep provider credentials on the server; never put them in an Android or web app.

No SMS provider is enabled by default. Production OTP requests fail safely until one is configured. Development OTP mode does not send SMS and is not suitable for public production use.

## Operational notes

- Serve the API only over HTTPS in production.
- Put a reverse proxy/WAF rate limit in front of the API as a second layer.
- Clean up expired challenges periodically (for example, delete rows older than 7 days).
- Add CAPTCHA/device attestation before public launch to reduce SMS pumping.
- JWT logout/revocation and refresh-token rotation are not included in this first phone-login implementation.

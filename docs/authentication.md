# Biteway authentication

## Selected sign-in methods
- Email/password using Firebase Authentication.
- Google sign-in using Firebase Authentication's Google provider (Google/Gmail account).
- Phone OTP has been removed from the API. The `phone_e164` field remains available for customer delivery/contact details only.

## Flow
1. The customer app uses the Firebase client SDK for email/password registration and login, Google sign-in, email verification and password reset.
2. The app sends the Firebase ID token as JSON to `POST /api/v1/auth/firebase/session` after sign-in.
3. NestJS verifies the token with Firebase Admin SDK and synchronizes the Firebase UID, email and display name into PostgreSQL.
4. The app sends the same ID token as JSON to `POST /api/v1/auth/email/verification` when it needs to request a verification email.
5. Password reset requests use `POST /api/v1/auth/password/reset` with an email address.
6. PostgreSQL owns Biteway account roles and account status. A client cannot assign itself a role.

## API endpoints
- `POST /api/v1/auth/firebase/session` — verify a Firebase ID token and synchronize the Biteway user profile.
- `POST /api/v1/auth/email/verification` — generate a Firebase verification action link and deliver it through Sendvanta.
- `POST /api/v1/auth/password/reset` — generate a Firebase password-reset link and deliver it through Sendvanta. The response is generic to reduce account enumeration.
- `GET /api/v1/auth/me` — return the authenticated Biteway profile. Send the Firebase ID token in `Authorization: Bearer <idToken>`.

## Firebase Console setup
1. Create/select the Biteway Firebase project.
2. Enable Email/Password and Google under Authentication → Sign-in method.
3. Add the web and Android app IDs and authorized domains.
4. Configure the email action continue URL.
5. Create a Firebase service account for the backend. Store its complete JSON only in deployment secrets as `FIREBASE_SERVICE_ACCOUNT_JSON`.

## Sendvanta
Sendvanta will deliver Biteway verification and password-reset emails. The adapter is present but intentionally not activated until the owner supplies the exact API endpoint, authorization format, and request-body schema. Configure the API key only as a deployment secret; never commit it.

## Migration and safety
Apply `database/migrations/002_firebase_auth.sql` after migration 001. It adds the Firebase UID mapping and removes the phone OTP challenge table. Existing phone numbers are retained as contact data, not sign-in credentials.

Before production, apply FirebaseAuthGuard to every protected customer, restaurant, delivery and admin API route, and add role-based authorization to staff/admin routes. The current guard verifies Firebase tokens and synchronizes the user profile; do not trust client-supplied roles.

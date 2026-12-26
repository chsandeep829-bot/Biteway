# Biteway

**Your food. Your way.** — an India-focused food delivery marketplace.

## Production architecture

- Four separate native Flutter Android apps: Customer, Restaurant, Delivery and Admin.
- Four separate Next.js web portals under `apps/*-web/`.
- Cloudflare Workers + Hono for the API.
- Cloudflare D1 for serverless relational data.
- Backblaze B2 (S3-compatible) for private image/object storage.
- Firebase Authentication for email/password and Google sign-in.
- Sendvanta for account verification and password-reset email delivery.

## Repository layout

- `apps/customer-android/` — native customer app.
- `apps/restaurant-android/` — native restaurant partner app.
- `apps/delivery-android/` — native delivery partner app.
- `apps/admin-android/` — private native admin app.
- `apps/customer-web/`, `apps/restaurant-web/`, `apps/delivery-web/`, `apps/admin-web/` — separate web portals.
- `cloudflare/api/` — Workers API, D1 migrations and marketplace routes.
- `.github/workflows/android-build.yml` — signed release APK builds for all four Android apps.
- `.github/workflows/cloudflare-deploy.yml` — API and web deployment.

The older `backend/` NestJS/PostgreSQL scaffold is a legacy development foundation; it is not the production API deployment path.

## Authentication and access

Firebase email/password and Google sign-in are supported. Protected API requests use Firebase ID tokens. Email verification is required before an account can use Biteway marketplace features.

The Admin app is a private internal tool. Its only permitted account is `chsandeep829@gmail.com`. The API also checks the stored `admin` role and exact email on every admin operation. Never add public admin registration or a client-side role escalation route.

Restaurant and delivery applications remain pending until an administrator approves them. Restaurant data is visible to customers only after approval and service-zone checks.

## Deploy

The Cloudflare deployment workflow applies D1 migrations, configures Worker secrets, deploys the API, then builds and deploys the four websites.

Required GitHub Actions secrets include Cloudflare account credentials, Backblaze B2 credentials, Sendvanta API key, and the four Android signing secrets. Keep all private credentials in GitHub/Cloudflare secrets; never commit them.

## Release

Android release APKs are built independently for:

- `com.biteway.customer`
- `com.biteway.restaurant`
- `com.biteway.delivery`
- `com.biteway.admin`

All four use the shared Biteway release keystore. The Admin APK is for private distribution only.

## Production readiness checklist

Before public launch, verify the complete purchase-to-delivery flow with real accounts and devices: email verification, Google sign-in, restaurant onboarding and approval, menu management, address validation, order placement, COD/payment settlement, restaurant order transitions, delivery assignment, delivery completion, image upload/download permissions, and admin access denial for every non-admin account.

Online payment provider integration, live rider GPS, push notifications, refunds, payout reconciliation, load/security testing and Play Store release review require separate end-to-end validation. Do not show a payment as successful until the provider confirms it server-side.

## Local Cloudflare API development

```bash
cd cloudflare/api
npm install
npm run typecheck
npm run dev
```

Apply D1 migrations using Wrangler against the intended database before deploying.

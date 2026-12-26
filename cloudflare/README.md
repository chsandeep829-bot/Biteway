# Biteway Cloudflare infrastructure

Biteway's target production infrastructure is Cloudflare Workers + D1 + R2.

- `cloudflare/api`: Hono API Worker.
- D1: relational marketplace data (users, restaurants, locations, menus, addresses, orders and order items).
- R2: restaurant and food image objects. Uploads are authenticated and limited to image types and 10 MB.
- Firebase Authentication remains the identity provider. The Worker verifies Firebase ID tokens with Google's Secure Token signing keys.
- Sendvanta remains the transactional email delivery service. Its API key is a Worker secret, never a browser variable.

## First deployment

The GitHub Actions workflow creates the D1 database and R2 bucket if missing, applies D1 migrations, sets Worker secrets, and deploys the API. Required GitHub repository secrets:

- `CLOUDFLARE_ACCOUNT_ID`
- `CLOUDFLARE_API_TOKEN` (API Token with Workers Scripts:Edit, D1:Edit, R2 Storage:Edit and required account read permissions)
- `SENDVANTA_API_KEY`
- `FIREBASE_WEB_API_KEY` (Firebase Web API key; it is not a service-account private key)

Before the first deployment, enable **R2** for the Cloudflare account in the Cloudflare Dashboard. The R2 API currently reports that R2 must be enabled in the dashboard; the deployment workflow will then create the `biteway-media` bucket in the APAC region. The D1 database `biteway` is already present in the account. Its primary region was not included in the account's list response; the workflow requests APAC for any new database it creates.

The Worker uses `FIREBASE_PROJECT_ID` from `wrangler.toml`. Do not put Firebase service-account JSON in the Worker: this Worker validates Firebase JWTs directly.

## Local development

From `cloudflare/api`:

```sh
npm install
npx wrangler d1 migrations apply biteway --local
npm run dev
```

For local email testing, use a test Sendvanta key only in a local ignored `.dev.vars` file.

## Important migration notes

The original PostgreSQL schema remains untouched during this migration. The D1 schema is a SQLite-compatible equivalent, with PostgreSQL arrays represented as JSON text and timestamps stored as UTC ISO strings. Do not delete PostgreSQL or import production records until a verified export/import and row-count reconciliation is complete.

The existing PostgreSQL-backed NestJS API remains in the repository as a rollback reference. Switch client API base URLs only after the Worker endpoints have passed smoke tests. Payment processing, checkout, delivery assignment, restaurant/admin workflows and role authorization still need to be ported before a full marketplace launch.

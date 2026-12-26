# Biteway Cloudflare infrastructure

Biteway's target production infrastructure is Cloudflare Workers + D1 + Backblaze B2.

- `cloudflare/api`: Hono API Worker.
- D1: relational marketplace data (users, restaurants, locations, menus, addresses, orders and order items).
- Backblaze B2: restaurant and food image objects through its S3-compatible API. Uploads are authenticated and limited to image types and 10 MB; the B2 bucket remains private and the Worker signs requests.
- Firebase Authentication remains the identity provider. The Worker verifies Firebase ID tokens with Google's Secure Token signing keys.
- Sendvanta remains the transactional email delivery service. Its API key is a Worker secret, never a browser variable.

## First deployment

The GitHub Actions workflow creates the D1 database if missing, applies D1 migrations, configures Firebase, Sendvanta and Backblaze B2 Worker secrets, and deploys the API. Required GitHub repository secrets:

- `CLOUDFLARE_ACCOUNT_ID`
- `CLOUDFLARE_API_TOKEN` (API Token with Workers Scripts:Edit, D1:Edit and required account read permissions)
- `SENDVANTA_API_KEY`
- `FIREBASE_WEB_API_KEY` (Firebase Web API key; it is not a service-account private key)\n- `B2_ENDPOINT` (for example, `https://s3.us-west-004.backblazeb2.com`; use your bucket's actual endpoint)\n- `B2_REGION` (for example, `us-west-004`; use your bucket's actual region)\n- `B2_BUCKET` (your private bucket name)\n- `B2_KEY_ID` (Backblaze application key ID)\n- `B2_APPLICATION_KEY` (Backblaze application key secret)

Create a **private** Backblaze B2 bucket and an application key restricted to that bucket with read/write access. Copy the S3 endpoint and region shown by Backblaze. The Worker uses the S3-compatible API and signs requests with `aws4fetch`; the credentials are deployed as Worker secrets and are never exposed to the browser. Cloudflare R2 is not required. The D1 database `biteway` is already present in the account; the workflow requests APAC for any new database it creates.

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

## Single public application URL

The customer website is the public entry point:

`https://biteway-customer-web.fancy-sunset-3893.workers.dev`

The Next.js rewrite in `apps/customer-web/next.config.js` forwards every
`/api/*` request to the internal API Worker at
`https://biteway-api.fancy-sunset-3893.workers.dev/api/*`.
Clients should use relative API paths such as `/api/v1/health` and
`/api/v1/restaurants`, so the browser stays on the customer website origin.
The API Worker remains separately deployed as the upstream service; users of
the customer app do not need to navigate to its hostname.

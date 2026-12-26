# Biteway

**Your food. Your way.** — an India-focused, multi-city food delivery marketplace.

## Initial scope
This repository is the Biteway monorepo foundation. The first milestone establishes the NestJS API, PostgreSQL schema and customer app/web foundations. Restaurant, delivery and admin applications will be added in later milestones.

## Repository layout
- `backend/` — NestJS REST API
- `database/migrations/` — versioned PostgreSQL SQL migrations
- `apps/customer-android/` — Flutter customer app (next implementation step)
- `apps/customer-web/` — Next.js customer website (next implementation step)
- `docs/` — architecture and development documentation
- `infrastructure/` — local development services

## Prerequisites
- Node.js 20+
- npm 10+
- Docker Engine with Compose (for local PostgreSQL)
- Flutter SDK (for Android app development)
- Git

## Backend quick start
1. Copy `.env.example` to `backend/.env` and set a strong `JWT_SECRET`.
2. Start PostgreSQL: `docker compose up -d postgres`.
3. Install and start the API:
   ```bash
   cd backend
   npm install
   npm run start:dev
   ```
4. Health check: `GET http://localhost:3000/api/v1/health`.

Database migrations are in `database/migrations`. Apply them with `psql` or a migration runner. TypeORM schema synchronization is disabled.

## Security notes
- Never commit real credentials, API keys, OTPs, payment secrets or customer data.
- Keep payment verification server-side and verify provider webhook signatures.
- Use migrations, backups and least-privilege database credentials.
- The current health endpoint is a foundation, not a production readiness certification.

## Product principles
- Build real workflows; do not represent mock payments or fake restaurants as live.
- Show service availability only where restaurants and delivery operations are active.
- Enforce tenant isolation between restaurants and role-based access for every protected API.
- Collect rider location only during an active delivery and with appropriate permission.

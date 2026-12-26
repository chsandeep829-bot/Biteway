# Biteway architecture

## First milestone
- NestJS API with versioned REST prefix: /api/v1.
- PostgreSQL is the transactional source of truth.
- Flutter customer Android app and Next.js customer web app are the first clients.
- Restaurant, delivery and admin clients follow after the customer order lifecycle is stable.

## Core boundaries
- Identity and authorization: users and role claims; enforce authorization on every protected route.
- Marketplace: restaurants, locations, menus and serviceability.
- Ordering: immutable item/price snapshots and explicit order state transitions.
- Payments: provider adapter, verified server-side webhooks and idempotency keys.
- Dispatch: only approved, available delivery partners in enabled service zones.
- Finance: append-only ledger and auditable settlements; never calculate payouts from mutable UI values.

## Money
Store money as integer paise. Return formatted INR values at the API boundary. Never use floating-point values for financial calculations.

## Location and privacy
Store only the minimum address/location data required. Rider live location should be shared only for an active assigned delivery and stopped when it ends. Define retention and access policies before production.

## Production safeguards
Use migrations (TypeORM synchronize is disabled), TLS, secret management, backups, least-privilege credentials, rate limits, audit logs, webhook signature checks, idempotency and monitoring. This initial schema requires further review before production.

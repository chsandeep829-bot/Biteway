# India launch plan and free-first operating model

Biteway is intended for an India-wide launch, with customer, restaurant, delivery-partner and admin experiences. The codebase is being built in milestones; an India-wide product does not mean every PIN code is operational on day one.

## Product surfaces

- Customer: Flutter Android app and Next.js website.
- Restaurant: responsive web portal first; Android client can follow.
- Delivery partner: Flutter Android app.
- Admin: protected web dashboard.

## Free-first constraints

Development can begin with open-source software and free allowances: PostgreSQL, NestJS, Flutter, Next.js, GitHub and local development. Free hosting, databases, maps, SMS, payment processing, email delivery and production monitoring have limits and may require paid plans at scale. Do not promise zero operating cost or activate paid services without approval.

## India-specific launch requirements

Before accepting real orders, validate applicable FSSAI licensing/registration and display requirements, GST and invoicing treatment, consumer-protection/e-commerce obligations, privacy and data-protection requirements, payment-provider onboarding, restaurant agreements, delivery-partner safety and insurance, and state/city operating requirements with qualified local professionals.

## Rollout gates

1. Build and test the API, database migrations and all four app shells.
2. Run a closed test with explicitly approved restaurants and delivery partners in one service area.
3. Validate order lifecycle, refunds, support, food safety, rider operations and payment reconciliation.
4. Expand PIN-code coverage only after local supply and delivery capacity are verified.

Never display seed/demo restaurants as real merchants, claim live delivery coverage without operations, or mark a payment as paid based only on a client-side callback.

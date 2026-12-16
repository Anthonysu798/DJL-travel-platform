# Go-live checklist

Every item must be done and evidenced in the intended production environment before live data or funds. Items map to PRD checks **LIVE.1** (sandbox contracts, settlement and cancellation, merchant setup, KMS policies, recovery objectives, retention, incident contacts) and **LIVE.2** (independent security review, compliance assessment, alert drills, explicit authorization). PRD.json is updated only by the tracker owner. This file records nothing as passed: an item marked `[x]` is done in code only, and still needs its evidence from the intended environment for LIVE.1.

Status today: the Duffel travel adapter and the Stripe payment adapter are registered; production mode still refuses to start because no key service, identity provider or audit sink is registered. That refusal is intended. Switching between mock, sandbox and live is configuration only ([switching modes](switching-modes.md)).

## Integration (LIVE.1)

- [x] Travel supplier chosen (Duffel flights and stays). Adapter written from `services/api/src/integrations/live-template.mjs` and registered in `LIVE_ADAPTERS` and `LIVE_PROVIDERS` ([live adapter guide](../integrations/live-adapter-guide.md)) (done in code; the sandbox contract run below is still open).
- [x] Payment processor chosen (Stripe). Adapter registered; the server accepts only a PaymentMethod or ConfirmationToken id (done in code).
- [x] Card data tokenized client-side on web and mobile, so it never reaches DJL servers (done in code: web Payment Element with `@stripe/react-stripe-js` 8.0.0 and `@stripe/stripe-js` 10.5.0 sends a `ctoken_`; mobile `flutter_stripe` 13.0.0 card field sends a `pm_`; the adapter refuses anything else). Verified 2026-12-15 against fakes: web 26 and mobile 16 tests pass. The run against a Stripe sandbox still waits for test credentials (see the contract line below).
- [ ] Stripe approves DJL's account for travel bookings.
- [x] Car supplier chosen, or car stays disabled (an undeclared kind fails closed). Decision 2026-12-15: cars stay disabled for launch. The Duffel adapter declares flight and hotel only; `tests/unit/integrations/duffel-adapter.test.mjs` ("car, hold, change and partial refunds are not declared") and the car-rate and rental tests pass, 139 of 139.
- [x] `DJL_CONTRACT_LIVE=<port>:<id> node --test tests/contract/ports` passes against each sandbox, with the run recorded (build, fixture, clock, result). Run 2026-12-16 00:40–00:42 UTC, source `mock-304e4748d35ea405` (the API adapters are unchanged from 1215041), with the test credentials in `artifacts/local/provider-secrets/sandbox.env`:
  - `payments:stripe`: 18 pass, 0 fail, 1 skipped (no outage control against a real sandbox).
  - `travel:duffel`, flights only (Stays not granted): 12 pass, 0 fail, 5 skipped. The skips are the lost response, supplier refusal, outage and webhook cases, which need fixtures or a Duffel webhook secret; the local fake-server suites cover them (66 pass).
  - Results: [BOARD.md](../qa/rc-20261214/BOARD.md).
- [ ] Sandbox exercises: lost response then reconcile by lookup, decline, 3-D Secure step-up, capture after expiry rejected, partial refunds up to the cap, changed refund binding rejected, cancellation fee and deadline, pay-at-property split.
- [ ] Realistic settlement and payout reconciliation reviewed with finance.
- [ ] Merchant account approved. Webhook endpoints registered with signing secrets in the secret store.
- [x] Domain services use `travelProvider`/`paymentsProvider` instead of importing mock modules. In sandbox and live modes, catalog search and offer detail call the supplier, and reconciliation drift comes from provider lookups instead of `mock_*` tables (done in code; provider records DJL has no row for still need the settlement reconciliation above).
- [x] Webhook ingress verifies via the adapter's `verifyWebhook`, then `parseWebhook`, at `POST /internal/provider-webhooks/{travel|payment}`; the synthetic route answers only in mock mode (done in code). Register those URLs with each provider and confirm a signed test event reaches the inbox.
- [x] Mode guard: sandbox refuses live credentials and live refuses test credentials by the provider's key patterns; mock mode never reaches the network (done in code). Confirm with `node src/config/check.mjs` in each environment.
- [x] Provider webhook body limit raised to 256 KiB on the provider route only (Duffel documents no event size and its events carry the whole order); every other route keeps 16 KiB (done in code). Confirm the largest subscribed event of each sandbox stays under it.

## Platform (LIVE.1)

- [ ] `node src/config/check.mjs` passes in the target environment (variable names only in output) and shows `live` for travel and payments; `--probe` reports each provider healthy.
- [ ] Audit sink chosen and implemented (`syntheticAuditSink` is local only; production holds audit events in the outbox and keeps `AUDIT_HEARTBEAT_MISSING` raised until a sink is registered in `services/api/src/workers/audit-delivery.mjs`).
- [ ] Key service registered (`DJL_KEY_PROVIDER`): an adapter in `services/api/src/integrations/keys/` that passes `assertKeyProvider` ([the one KeyService contract](../../services/api/src/integrations/keys/port.mjs): `activeVersion`, `wrap`, `unwrap`, `status`, optional `init`), returned by `keyProviderFor` and listed under `LIVE_PROVIDERS.keys` ([guide: KeyService](../integrations/live-adapter-guide.md#keyservice)). KMS policies restrict wrap and unwrap to the API role. Rotation procedure rehearsed (runbook section 5).
- [ ] Identity provider registered (`DJL_IDENTITY_PROVIDER`). Staff passkeys use the production RP id and origins. Synthetic `localOnly()` paths unreachable.
- [ ] Database: managed PostgreSQL 16, `verify-full` TLS, least-privilege roles, separate migration role.
- [ ] RPO and RTO decided and recorded. Point-in-time recovery enabled. Off-site immutable backups. Restore drill completed within the RTO.
- [ ] Log and audit retention decided and configured. Access to logs restricted.
- [ ] Incident contacts and on-call rotation recorded in the runbook.
- [ ] Images built by CI from a tagged commit. Orchestrator probes use API `GET /livez` and `GET /readyz` (wired; `DJL_ALLOWED_HOSTS` lists the probe host) and web/staff `GET /healthz`. Workers run as a separate process (`node src/worker.mjs`, API with `DJL_RUN_WORKERS=false`), with a termination grace period of at least 15 seconds.
- [ ] Metrics scraped from `DJL_METRICS_PORT` on loopback by a sidecar or node agent; request logs (`HTTP_REQUEST`) shipped with correlation ids.
- [ ] `DJL_PASSWORD_AUTH` decided: off by default in production; enable only with the rate limits and identity provider in place.
- [ ] Web and staff served on separate https origins with HSTS. CSP enforced with no violations on key pages (or staged with `DJL_CSP_MODE=report-only` first).

## Assurance (LIVE.2)

- [ ] Independent security review of the deployed system, including permission and leakage tests at the API and UI boundaries.
- [ ] Applicable compliance assessment completed (for example PCI DSS scope for the payment flow, and privacy obligations for traveler data).
- [ ] Alert drills: each alert code in runbook section 8 triggered in staging and routed to the right owner.
- [ ] Explicit written sign-off from engineering, security, payments or operations, and the business owner before accepting live data or funds.

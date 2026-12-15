# Production runbook (template)

Vendor-neutral procedures for running DJL outside the isolated synthetic stack. Production does not exist yet: the API refuses to start in production mode until a key service, an identity provider and an audit sink are registered (the Duffel travel and Stripe payment adapters are) (see [go-live-checklist.md](go-live-checklist.md)). Items marked **Decide** need an owner and a value before go-live. Local recovery procedures stay in [backend-recovery.md](backend-recovery.md).

## 1. Components

| Component | Image | Port | Liveness | Readiness |
|---|---|---|---|---|
| API | `services/api/Dockerfile` (target `runtime`), `node src/server.mjs` | 4300 | `GET /livez` (no I/O) | `GET /readyz`: 200 when the database is at (or, during a rollout or code-only rollback, ahead of) the migration head this build ships, the configuration loaded, the key provider can serve and every provider port resolves; 503 otherwise. Image `HEALTHCHECK` uses `/readyz`. `GET /health` and `/healthz` stay for existing callers. |
| Worker (optional split) | same image, `node src/worker.mjs` | none | process up | none (no HTTP); set `DJL_RUN_WORKERS=false` on the API when it runs |
| Migration job | same image, `node src/migrate.mjs` | none | exit code | exit code |
| Traveler web | `apps/web/Dockerfile` | 3000 | `GET /healthz` | `GET /healthz`: 200 `{status:'ok'}` when the API readiness endpoint answers within 1.5 s, else 503 |
| Staff web (dedicated origin) | `apps/staff/Dockerfile` | 3001 | `GET /healthz` | same as web |
| PostgreSQL 16 | managed service | 5432 | provider health | provider health |

`/readyz` lists component codes only (`config`, `database`, `migrations` (`ok`, `ahead` or the blocking `pending`), `provider_registry`, `provider_keys`, and the non-blocking `advisory_travel` / `advisory_payments` supplier checks). A supplier outage never fails readiness: the API keeps serving and parks uncertain work as pending operations. In production include the probe host (for example `127.0.0.1:4300`) in `DJL_ALLOWED_HOSTS` when the probe runs inside the container.

All images run as the non-root `node` user with read-only application code. Run them with a read-only root filesystem, all capabilities dropped and `no-new-privileges` (see `infra/compose/compose.yaml` for the pattern).

## 2. Configuration

Validate the exact environment before every deploy. The check opens no connections and prints variable names only:

```sh
docker run --rm --env-file <env> <api-image> node src/config/check.mjs
```

Every API variable, with its local and production rule, is in [../integrations/provider-configuration.md](../integrations/provider-configuration.md) and `services/api/.env.example`. Summary:

- Runtime: `DJL_ENVIRONMENT`, `NODE_ENV`, `DJL_BUILD_ID`, `DJL_LOG_LEVEL`, `DJL_RUN_WORKERS` (default true; false when the separate worker process runs the loops), `DJL_METRICS_PORT` (unset: no metrics listener).
- Identity: `DJL_PASSWORD_AUTH` (traveler email and password sign-in; on locally, off in production unless set to `1`).
- Network: `PORT`, `DJL_LISTEN_HOST`, `DJL_ALLOWED_HOSTS`, `DJL_TRUST_PROXY`, `DJL_WEB_ORIGIN`, `DJL_STAFF_ORIGIN`.
- Passkeys: `DJL_WEBAUTHN_RP_ID`, `DJL_WEBAUTHN_ORIGINS`.
- Providers: `DJL_TRAVEL_MODE`, `DJL_PAYMENT_MODE`, `DJL_KEY_PROVIDER`, `DJL_IDENTITY_PROVIDER`, plus each adapter's own variables (live credentials only; a test credential is refused): Duffel `DJL_DUFFEL_BASE_URL`, `DJL_DUFFEL_ACCESS_TOKEN`, optional `DJL_DUFFEL_WEBHOOK_SECRET`; Stripe `DJL_STRIPE_SECRET_KEY`, `DJL_STRIPE_WEBHOOK_SECRET`. Provider webhooks: `POST /internal/provider-webhooks/travel` and `/payment` on the API origin. See [switching-modes.md](switching-modes.md).
- Database: `DATABASE_URL`, `DJL_DB_POOL_MAX`, `DJL_DB_IDLE_TIMEOUT_MS`, `DJL_DB_STATEMENT_TIMEOUT_MS`, `DJL_DB_SSL_MODE`, `DJL_DB_SSL_CA_FILE`.
- Service keys: `DJL_IDEMPOTENCY_KEY`, `DJL_WEBHOOK_KEY`, `DJL_LOOKUP_KEY`.
- Refused in production: `DJL_LOCAL_MODE`, `DJL_MOCK_KEY`, `DJL_MOCK_KEY_V<n>`, `DJL_KEY_VERSION`, `DJL_LOCAL_IDENTITY_KEY`, `DJL_FIXED_CLOCK`, `DJL_MOCK_CATALOG_DELAY_MS`, and the synthetic risk knobs `DJL_VELOCITY_LIMIT` (prior bookings per owner per minute before a hold) and `DJL_RISK_UNAVAILABLE` (simulated risk outage). Production boot refuses to start while any of them is set; the synthetic risk check also holds every booking for review if it ever sees one outside the synthetic environment.

Mount secrets as files and pass `NAME_FILE=/run/secrets/<name>`; never bake them into images or commit them. Gateways: `API_ORIGIN`, `DJL_ENVIRONMENT=production`, `DJL_PUBLIC_ORIGIN`, `DJL_TRUST_PROXY`, `DJL_PUBLIC_WEB_ORIGIN` (web).

## 3. Deploy

1. CI is green on the commit (`.github/workflows/ci.yml`): contract drift, tokens, API unit and contract tests, port harness, web and staff typecheck, unit tests and build, Flutter analyze and test, image builds.
2. Build images once per commit and tag them with the commit SHA. `DJL_BUILD_ID` is that SHA.
3. Run the configuration check (section 2) against the target environment.
4. Take a backup or confirm point-in-time recovery is current (section 6).
5. Run the migration job. Migrations are forward-only and must be expand/contract: add columns and tables first, deploy code that writes both shapes, and remove old shapes in a later release. Set `DJL_DB_STATEMENT_TIMEOUT_MS=0` for the job if a migration needs longer than the default.
6. Roll out the API with at least two instances. Wait for readiness on each before shifting traffic.
7. Roll out web and staff.
8. Smoke test: a search, a quote, the staff sign-in page, and probe status. Watch error rates and the alert signals for 30 minutes.

## 4. Rollback

- **Code only:** redeploy the previous image tag. Expand/contract migrations keep the previous release compatible.
- **Migration problem:** stop the rollout and leave the new schema in place if old code tolerates it. Otherwise restore (section 6) to a new database, reconcile pending provider operations (section 7), then switch over. Never restore over the live database in place.
- **Provider incident:** set the affected capability off in the adapter (the action disappears from clients) or leave the provider failing closed. Pending operations reconcile once it recovers.

## 5. Key rotation

**Decide:** key service (KMS or HSM), rotation period, who approves.

1. Create a new key version in the key service. Do not delete the old version.
2. Deploy with the new active version. New writes use it; old envelopes stay readable.
3. Re-wrap stored fields with the security team's rotation job (`services/api/src/security/rotate-fields.mjs` is the local precedent).
4. Confirm `WRAPPING_KEY_UNAVAILABLE` stays clear and the encrypted canary check passes.
5. Retire the old version only after no envelope references it and the retention window for backups encrypted with it has passed.

Service keys (`DJL_IDEMPOTENCY_KEY`, `DJL_WEBHOOK_KEY`, `DJL_LOOKUP_KEY`) are independent. Rotating the webhook key needs the provider's dual-secret window. Rotating the lookup key needs a re-index of lookup digests.

## 6. Backup, point-in-time recovery and restore drill

**Decide:** RPO (proposed placeholder 15 minutes) and RTO (proposed placeholder 4 hours); backup region and immutable retention; who runs the quarterly drill.

- Use the managed database's continuous archiving and point-in-time recovery, encrypted with a key-service key, copied off-site to immutable storage.
- `BACKUP_LAGGING` fires when no backup completed in 24 hours. Wire it to the managed backup status.
- Drill each quarter: restore to an isolated database, run migrations to head, run reconciliation (section 7) before opening any view, verify counts and a sample of bookings, record the time against the RTO.
- The local encrypted backup and restore drill in [backend-recovery.md](backend-recovery.md) is the reference behaviour. It is loopback-only and not a production tool.

## 7. Reconciliation after an incident

An uncertain provider result (`OUTCOME_UNKNOWN`) is always a pending operation. After an outage or restore:

1. Keep workers paused for the affected provider.
2. For each pending booking, refund or cancellation, call `lookup` by DJL reference.
3. Settle each operation to the provider's answer. Never repeat a create or refund without a lookup first.
4. Clear `RECONCILIATION_DRIFT` and `OPERATIONS_NEED_REVIEW` before resuming traffic.

## 8. Observability and alerts

- Logs: one JSON line per event from `services/api/src/observability/logger.mjs` with `ts`, `level`, `service` (`api` or `worker`), `build`, `correlationId`, `code`. Every HTTP request emits exactly one `HTTP_REQUEST` line with `route` (a template such as `/v1/trips/:id`, never the raw path or query), `method`, `status`, `durationMs`, `correlationId`, and `error` (the error code) for 5xx. Fields are allowlisted before emission (`SAFE_FIELDS`, extended per logger with `fields`); anything else is replaced with `[REDACTED]`, sensitive names stay redacted even when allowlisted, and emitted strings are scrubbed of e-mail addresses, tokens and card-like numbers. Worker alerts (`ORDERS_AGING`, `WORKER_RETRY_EXHAUSTED`, ...) go through the same logger. Ship stdout to the log platform. **Decide:** retention (proposed 30 days) and access roles.
- Metrics: set `DJL_METRICS_PORT` to serve Prometheus text at `GET /metrics` on `127.0.0.1:<port>` (loopback only, never the API port). Scrape it from a sidecar or node agent in the same network namespace. Series: `djl_http_requests_total{route,method,status}`, `djl_http_request_duration_seconds{route,method}`, `djl_worker_ticks_total{worker,result}`. Labels are route templates and codes, never ids.
- Correlation: gateways forward `X-Correlation-ID`. The API reuses a value of 8-64 letters, digits, `.`, `-` or `_`, mints a UUID otherwise, echoes it on every response and logs it.
- Rate limits: 429 `RATE_LIMITED` and 503 `SERVICE_BUSY` responses carry `Retry-After` (whole seconds); gateways pass it through.
- Shutdown: on SIGTERM the API stops accepting connections and background ticks, finishes in-flight requests and the current tick, closes the pool and exits 0 within 10 seconds (exit 1 if the drain overruns). The worker drains the same way. Give the orchestrator a termination grace period of at least 15 seconds.

| Alert code | Proposed production threshold | Owner | First action |
|---|---|---|---|
| `ORDERS_AGING` | pending order or cancellation older than 10 minutes | Backend integration | check provider health, reconcile by lookup |
| `REFUNDS_AGING` | pending refund older than 30 minutes | Finance operations | compare the processor ledger with the queued operation |
| `HOLDS_NEAR_EXPIRY` | held quote expiring within 5 minutes | Risk | resolve the case or reprice |
| `RECONCILIATION_DRIFT` | any | Backend integration | park the operation, compare references (section 7) |
| `OPERATIONS_NEED_REVIEW` | any exhausted operation | Backend integration | audited redrive after the dependency recovers |
| `AUDIT_HEARTBEAT_MISSING` | 60 seconds | Security | check the audit sink and backlog delivery |
| `DENIED_ACCESS_SPIKE` | 8 denials per minute (tune with traffic) | Security | review masked audit events and grants |
| `WRAPPING_KEY_UNAVAILABLE` | any | Security | restore the key version, run the canary |
| `BACKUP_LAGGING` | 24 hours | Platform | run a backup and verify an isolated restore |
| Readiness failing | 2 consecutive probes | Platform | check database, migrations and providers in the probe's component codes |

**Decide:** paging tool, on-call rotation, escalation, and incident contacts for engineering, security, payments and the business owner. Record them here before LIVE.1.

## 9. Security headers and TLS

- Web and staff send CSP (self-hosted assets only; `'unsafe-inline'` scripts until nonce middleware lands), `X-Content-Type-Options`, `Referrer-Policy: same-origin`, `X-Frame-Options: DENY`, `frame-ancestors 'none'`, `Cross-Origin-Opener-Policy` and a restrictive `Permissions-Policy` (staff allows passkeys on its own origin). Production builds add HSTS (two years, subdomains) for every non-loopback host.
- Build with `DJL_CSP_MODE=report-only` to stage a CSP change before enforcing it.
- Terminate TLS at a proxy you control and set `DJL_TRUST_PROXY=true` on the API and gateways only there.
- Database connections use `verify-full` TLS in production.

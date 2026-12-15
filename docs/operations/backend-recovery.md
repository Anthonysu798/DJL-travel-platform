# Local booking and refund recovery

Use the checkout's synthetic PostgreSQL stack. Preserve the existing booking reference during recovery. The traveler sees pending while the provider outcome or refund settlement is unresolved.

## Retry exhaustion and redrive

1. The mock worker retries provider failures after 1.5, 3, 6, and 12 seconds. After the fifth failed attempt it moves the job to review, writes an operational event and an audit row, and emits a WORKER_RETRY_EXHAUSTED alert to the local service log. The alert fields are code, opaque operation ID, operation kind and attempt count.
2. The backend integration owner correlates the operation ID from artifacts/local/api.log to the travel_outbox row. Check provider availability and the current mock ledger. An existing supplier reservation resolves ambiguous creation. An existing processor refund resolves ambiguous settlement. For staff requests verify current authority.
3. Restore the affected synthetic dependency. Run the following command from a process supplied with the local stack environment. Redrive accepts jobs in review and records the audit event in the same transaction. Worker execution rechecks provider state.

       npm --prefix services/api run redrive -- <operation-id>

4. Confirm one supplier order, one processor intent, or one settlement per relevant opaque reference. Compare the user-facing status and the audit event. Leave a remaining mismatch in review for the backend integration owner.

The booking suite runs the refund outage on the `hotel-refund-outage` fixture with a deterministic clock. That fixture (and `car-refund-outage`) starts with its refund processor down for every refund of the booking: a traveler cancellation and a finance-approved staff refund both stay pending, with attempts and a next check on the staff refund record, and go to review after the fifth attempt. `python3 infra/local/scenario.py restore-refunds <trip-id>` clears the outage (and redrives jobs already in review); a pending job then settles on its next check without a redrive. `scenario.py refund-outage <trip-id>` arms it again. The service checks the staff request's amount, currency, booking version and original tender. The worker rechecks current authority before submitting a new refund.

A fulfilment job that reaches review also drops the payment method kept for it (a released risk hold, or a checkout authorization whose outcome was unknown). A redrive still reconciles an existing authorization by booking id; if none exists the worker never authorizes again and moves the booking to recovery with `PAYMENT_METHOD_UNVERIFIED`. An authorization whose amount or currency differs from the booking is never captured: the job fails with `PAYMENT_BINDING_CHANGED`, is retried, then waits in review for the backend integration owner.

`WRAPPING_KEY_UNAVAILABLE` counts every stored envelope version, the encrypted payment method kept for a held or pending-unknown booking included.

A velocity-race hold (risk allowed the purchase and checkout authorized it, then the re-check under the owner lock held it, so the checkout authorization was voided) is releasable like any other hold. On release the order worker authorizes the stored verified payment method again for the same bound amount under a fresh provider idempotency key, `<booking id>:release:<release decision version>` (every released hold uses this key; checkout and an unknown checkout outcome keep the booking id), then captures it once. A re-authorization that comes back voided is not retried: the booking moves to recovery with `AUTHORIZATION_EXPIRED` and nothing is captured. A declined hold is never authorized. Migration `034-payment-intent-idempotency.sql` adds the synthetic ledger's `idempotency_key` column for this; `stack.py restart-api` applies it (seed runs the migrations first).

Dropping a stored payment method reference (after authorization, decline, expiry or review) leaves `traveler_fields` as `{}` rather than NULL, so it writes no erasure-journal entry: it is credential cleanup, not subject erasure. Retention erasure still sets the column to NULL and is journaled.

The `risk_hold` demo fixture is releasable only while its quote is current (15 minutes after it was purchased); a release after that moves it to recovery with `QUOTE_EXPIRED_AFTER_REVIEW`. Re-running `python3 infra/local/stack.py seed` keeps the fixture releasable: a hold without a stored verified method and a current quote is repaired (`Repaired the risk_hold fixture`, history `FIXTURE_PAYMENT_METHOD_VERIFIED`); a hold whose quote expired, or a fixture released into recovery with `PAYMENT_METHOD_UNVERIFIED` or `QUOTE_EXPIRED_AFTER_REVIEW`, is replaced by a fresh hold (`Replaced the risk_hold fixture`). The replaced booking keeps its state and history. Seed right before a release drill and release within 15 minutes.

The packaged launcher uses `stack.py start --preserve-fixtures`. It initializes missing samples but does not renew an existing review hold when a colleague restarts the demo. The explicit seed repair above remains available for dedicated local review drills.

## Encrypted backup and isolated restore

Start the checkout database and apply migrations. Use fresh lower-case labels and target suffixes.

    python3 infra/local/stack.py migrate
    python3 infra/local/backend-ops.py backup rehearsal
    python3 infra/local/backend-ops.py restore rehearsal rehearsal_01
    python3 infra/local/backend-ops.py check --target rehearsal_01

The backup command writes an AES-256-GCM archive under artifacts/local/backups using the independent local backup key. Its authenticated manifest binds the archive to the originating database and cluster. Preserve the original key separately from the encrypted artifact if the drill must survive loss of the workspace. Both are synthetic local files.

Restore creates an empty djl_mock_restore database in the same loopback cluster and validates the whole archive before loading it. Before opening reads, the restore command overlays the authoritative source's current aliases, grants, passkeys, case assignments and legal holds. It invalidates restored sessions and pending passkey challenges. It also applies erasure entries by generation, imports verified inbox and audit entries, and reconciles against the source's mock provider ledgers. Current grant and case scope are copied at the replay snapshot time.

A restore that reports LOCAL_RESTORE_NEEDS_REVIEW stays closed to the API. Check its reported counts for missing post-snapshot bookings, unapplied refund approvals, ledger drift or unavailable wrapping keys. Keep the source intact and take a newer snapshot or resolve the discrepancy on the source before a fresh isolated restore. Successful restore marks the target ready after replay. The normal stack still starts against the source database. Restored databases are separate rehearsal snapshots and are outside the normal client routing.

Run the repeatable fresh-database drill with:

    python3 tests/integration/run-backend-local.py

The runner creates and removes four temporary databases in the checkout-owned cluster for integration, backup source, restore target and seed repair. Its platform checks use a separate private Unix socket. The restore drill tests tamper rejection, a revocation and case reassignment made after backup, old-session invalidation, erasure replay, callback replay and one captured supplier order. It reports measured recovery time and the snapshot-to-replay interval. The exercise uses the surviving source for the post-snapshot journal and ledger. Total source loss, off-cluster journal recovery and production recovery targets require separate evidence.

## Key and audit incidents

For mock key outage, stop request processing, restore the correct versioned key to the local process environment, then verify decryption from a known canary. Preserve old keys while active records and backups still depend on them. For suspected compromise, isolate the environment, record the affected version and time, and follow the security owner's key rotation and revocation procedure. Keep key material out of diagnostics and evidence.

Preserve audit history during incidents and legal holds. Restore audit persistence before retrying sensitive changes. A failed durable audit write aborts its domain transaction. The production security owner must approve retention periods, immutable replication, access to restored audit data and incident contacts before live activation.

## Local operational thresholds

The running API checks every 15 seconds and emits the code and aggregate count. A still-active signal repeats at most once per five minutes. The manual check scans current state once.

    python3 infra/local/backend-ops.py check

| Signal | Local threshold | Owner and recovery |
| --- | --- | --- |
| ORDERS_AGING | Pending order or cancellation older than two minutes | Backend integration checks dependency health and reconciles the upstream status. |
| REFUNDS_AGING | Pending or review refund older than two minutes | Finance checks the processor ledger, approval and original tender against the queued operation. |
| HOLDS_NEAR_EXPIRY | Held quote expires within five minutes or has expired | Risk resolves the case and uses fresh pricing where required. |
| RECONCILIATION_DRIFT | A terminal booking or refund disagrees with the provider (the local synthetic ledger in mock mode; provider lookups of the latest bookings and refunds, at most every five minutes, in sandbox and live), or an upstream effect has no tracked operation | Backend integration parks the operation, compares ledger references and verifies any recovery against the provider. |
| OPERATIONS_NEED_REVIEW | At least one exhausted operation | Backend integration uses the audited redrive procedure after restoring the dependency. |
| AUDIT_HEARTBEAT_MISSING | Audit worker heartbeat absent for 60 seconds | Security checks sink health and verifies delivery of the durable backlog. |
| DENIED_ACCESS_SPIKE | Eight durable denials in one minute | Security reviews masked scoped audit events and validates current grants. |
| WRAPPING_KEY_UNAVAILABLE | One active or retained envelope version has no configured key | Security restores the required key version and runs the encrypted canary check. |
| BACKUP_LAGGING | No successful backup in 24 hours | Backend integration takes an encrypted backup and verifies its isolated restore. |

A redacted example is a local log entry with code ORDERS_AGING and count 2. The immediate retry-exhaustion event separately carries an opaque operation ID for lookup. Production alert delivery, thresholds, retention and audit replicas require separate verification.

For the interrupted checkout walkthrough, run `python3 infra/local/scenario.py arm-response-loss traveler_A`, then buy Old Port Lodge as that traveler within ten minutes. The first response is dropped only after the mock supplier accepts. Refresh or reopen the checkout, retry the same purchase and check My Trips. Use repeat-callback with the opaque trip reference to exercise callback deduplication and the ledger tool to count the durable effects.

For stale-approval QA, `python3 infra/local/scenario.py supersede-refund REQUEST_UUID` changes the amount by one minor unit and increments the version of a pending synthetic request after the reviewer has opened it. For expiry QA, `python3 infra/local/scenario.py idle-staff-session support` advances the most recently used local support session beyond its 15-minute idle limit. These fixture controls require access to the checkout-owned operator environment.

For native loading-state QA, launch the mock API with `DJL_MOCK_CATALOG_DELAY_MS=4000 python3 infra/local/stack.py restart-api`. Only catalog list responses are delayed. Restart the API with the variable unset to restore normal latency. The fixture accepts at most five seconds.

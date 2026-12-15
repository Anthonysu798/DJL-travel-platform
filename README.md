# DJL Hotel and Flight

[Shared Travel architecture](ARCHITECTURE.md) · [Platform preview and relocation](MONOREPO_MIGRATION.md) · [Embedding Flutter](SUPER_APP_INTEGRATION.md)

The traveler website is a hotel, flight and car rental marketplace in a black and lemon theme: one search bar per product, a filter rail beside price-led results, and sticky price summaries. The staff console uses the same theme, type and motion rules as the traveler home page. The Flutter app adds car rentals with its own native layouts. [Traveler website design and Mobbin references](docs/design/marketplace-redesign.md) · [Car rentals spec](docs/integrations/car-rentals-spec.md) · [Release handoff](docs/operations/mock-handoff.md) · [Testing strategy](docs/qa/testing-strategy.md) · [Evidence index](docs/qa/README.md)

Run a synthetic travel marketplace on loopback. The traveler website, staff console and Flutter app use the same PostgreSQL-backed API. All prices, purchase decisions, supplier lookups and refunds run on the server. The travel and payment simulators keep their ledgers separately from the booking records. Each supplier sits behind a typed port in `services/api/src/integrations`; [connecting real providers](docs/operations/mock-handoff.md) means writing an adapter for that port and setting its environment variables, with no client changes.

## Start from a clean checkout

Install Node 24 with npm, Python 3.10+ and PostgreSQL 16 or newer. Put `initdb`, `pg_ctl`, `psql`, `pg_dump`, `pg_restore` and `createdb` on PATH. Run these commands as a regular user in the project directory.

```sh
python3 infra/local/stack.py install
python3 infra/local/stack.py generate
python3 infra/local/stack.py start
python3 infra/local/stack.py status
```

The first start creates a dedicated password-protected cluster, applies migrations, seeds sample records and starts the API and two development servers. Open the [traveler website](http://127.0.0.1:3000), [staff console](http://localhost:3001/staff) or [API health check](http://127.0.0.1:4300/health). The cluster listens on loopback port 55439. Runtime files, generated keys and service logs are under the ignored `artifacts/local` directory. Keep this directory private.

## Try a booking

1. Sign in as traveler A. Search Belize City for a hotel, YYZ to BZE for a flight, or a car from a counter such as YYZ or YVR. Review the rate, dates and cancellation terms, request a final quote and confirm the synthetic payment.
2. Open My Trips and refresh the receipt. Review cancellation terms and confirm to see supplier cancellation followed by refund settlement. Use the same fixture identity on another client to see the same trip.
3. In the staff console, open the assigned queue as support. Request a partial refund on a confirmed booking with a remaining balance. An independent finance session can approve the request. The worker checks current authority again and settles against the original mock tender.

The local seed includes traveler A and B in different organizations, assigned support agents, a manager, a risk analyst, finance, two admins, an auditor and an unassigned invitee. Travelers sign in as synthetic fixtures. Staff enroll and verify browser passkeys on the local console. Use a separate browser profile for each staff role. [Staff enrollment and recovery](docs/operations/security-local.md#enroll-a-local-staff-passkey)

## Website component system

The traveler site and staff console both use shadcn/ui. The traveler site adds HeroUI breadcrumbs, chips and an accordion. Aceternity UI supplies the discovery and workspace card interactions. React Bits Fade Content introduces the waterfront artwork on scroll. [Traveler components](docs/design/marketplace-redesign.md#components) · [Component design and registry setup](docs/design/web.md#website-components) · [Browser verification and screenshots](docs/qa/component-migration.md)

## Shared theme

Edit the [traveler colors](packages/design-tokens/traveler-colors.json), which the traveler website and the staff console share, or the [native colors](packages/design-tokens/tokens.json) for Flutter. Run `python3 infra/local/stack.py generate` and `python3 infra/local/stack.py check` to regenerate and verify the palettes and icons.

## Native travelers

Install Flutter with Xcode and an iOS Simulator on macOS, or an Android SDK and emulator. From `apps/mobile` run the following.

```sh
flutter pub get
flutter devices
flutter run -d DEVICE_ID
```

Use the device identifier reported by Flutter. The default iOS Simulator endpoint is 127.0.0.1:4300. The Android emulator reaches host loopback at 10.0.2.2:4300. For an attached Android device, use USB reverse forwarding to the host and the local API origin documented in the mobile README.

## Verification and recovery

```sh
python3 infra/local/stack.py migrate
python3 infra/local/stack.py seed
python3 infra/local/stack.py check
python3 infra/local/stack.py build
python3 infra/local/smoke.py
python3 infra/local/build-id.py
python3 infra/local/ledger.py OPAQUE_TRIP_UUID
```

Run every suite with one command. It prints a row per suite and writes logs to `artifacts/local/test-runs/<timestamp>`:

```sh
python3 infra/local/test-all.py --browser --staff --strict
python3 infra/local/clean-check.py
```

`test-all.py` covers contract drift, API unit and contract tests, security, web and staff component tests and type checks, Flutter tests with coverage, the bundle secret boundary, and browser journeys for hotels, flights, cars, sign-up, accessibility and the staff console on the running stack. `clean-check.py` builds a disposable copy of the whole stack and runs the database suites against it. [What each suite proves](docs/qa/testing-strategy.md)

With `--strict`, a suite that reports no tests, or an `--only` suite that did not run, fails its row; a runner error fails only its own row. The Flutter row follows `apps/mobile/tool/check.sh`: analysis covers lib, test and integration_test, every test must pass, and lib line coverage must reach `MOBILE_COVERAGE_MIN` (default 80). The release gate is `release_gates.v11` in PRD.json.

Browser car journeys leave synthetic risk holds behind. Decline the stale ones owned by `qa-*@example.invalid` travelers (older than 30 minutes by default) with an audited `fixture_qa_cleanup` decision; seeded travelers and fixtures are never touched. The eligibility rules are in `tests/browser/lib/qa-hold-sweep.mjs`.

```sh
python3 infra/local/stack.py qa-cleanup-holds --dry-run
python3 infra/local/stack.py qa-cleanup-holds --min-age-minutes 30
```

The HTTP smoke creates two fresh synthetic bookings and checks idempotent replay, ownership, cancellation, risk holds and staff audience denial. The disposable clean-start run also checks discretionary refund approval and risk release with newly provisioned WebAuthn test credentials. The read-only ledger prints redacted status, totals and provider counts for one trip. Check [PRD.json](PRD.json) for criterion-level evidence and gate disposition before describing a build as verified.

```sh
python3 infra/local/stack.py stop
python3 infra/local/stack.py reset-local
```

Stop preserves the cluster. Reset deletes only this checkout's synthetic cluster, including its booking history, and reseeds it. An externally supplied DATABASE_URL causes reset to refuse the operation. A full local reset should follow any completed QA run that requires preservation of evidence.

The [OpenAPI contract](packages/contracts/openapi.json) and [fixture examples](packages/contracts/examples/booking.json) describe the versioned transport. Regenerate both clients after a contract change. The [mobile](docs/design/mobile.md) and [web](docs/design/web.md) design notes record the Mobbin references and asset provenance.

Run the provider contracts with `npm --prefix services/api test`. Run the isolated PostgreSQL and encrypted recovery suite with `python3 tests/integration/run-backend-local.py`. Run the passkey, authorization, cryptography and audit checks with `python3 tests/security/run-local.py`. Run `python3 infra/local/clean-check.py` to repeat installation, builds, startup, the integrated smoke, cold restart and reset in a disposable copy on different loopback ports. The operator instructions cover [refund outages and recovery](docs/operations/backend-recovery.md). The [supplier mapping](docs/integrations/mock-travel-and-payments.md) identifies which supplier features would need sandbox verification.

The [mock handoff](docs/operations/mock-handoff.md) collects configuration, platform verification, operations guides and specialist assignments.

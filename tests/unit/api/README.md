# API unit tests

`npm --prefix services/api run test:unit` runs every `tests/unit/**/*.test.mjs` with `node --test`.

Rules for this folder:

- No PostgreSQL and no network. `no-database.test.mjs` walks the static imports of every test under
  `tests/unit/**` and `tests/security/unit/**` and fails if any path reaches `pg` or `services/api/src/db.mjs`,
  except the files in its commented allowlist, which name the exact bindings they import and why none opens a
  pool. Files that start a child process are allowlisted too: every `child_process` call names an explicit `env`
  (a call without one inherits `DATABASE_URL`), and `process.env` is never passed on whole (spread or aliased).
  Code with I/O (inbox, bookings, servicing, security) reaches route modules as injected dependencies, so routes
  are tested with fakes.
- `npm --prefix services/api run test:unit:no-db` runs the same suite with `DATABASE_URL` and `PG*` pointing at
  127.0.0.1:1 and preloads `tests/unit/support/no-database-guard.mjs`, which fails any test process that opens a
  connection to a PostgreSQL port (PM decision 34).
- Fixed clocks only. Pass a `now` such as `new Date('2026-12-07T12:00:00Z')`; never read the wall clock.
- Synthetic fixtures only.

`fixtures/offer-parity.json` pins the travel catalog output (search, offer detail, reprice, cancellation
terms and paging) as one SHA-256 per case from `fixtures/offer-parity-cases.mjs`. The hashes were captured
from the adapter before the kind registry. Regenerate them only for a deliberate pricing change, and list
the changed cases in `intentionalChanges` with the reason in `about`.

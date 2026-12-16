# DJL Hotel and Flight

`PRD.json` is the source of truth for scope, roles and permissions, task dependencies, test cases and release gates. Parts of it describe planned work, so check the checkout before assuming a path, script or control exists. Clean-start, seed, reset, client-generation, test and build commands are in `README.md` and `docs/operations/local-qa-commands.md`.

## Data and secrets

- Use synthetic data and the local mock providers, and reset only the isolated synthetic environment.
- Keep secrets, session material, customer identifiers (booking references too, even synthetic ones) and unredacted provider payloads out of logs, screenshots and reports, and keep sensitive traces and raw recordings out of shared evidence.

## Architecture decisions

- One backend, `services/api`, owns the business rules for every client; each client formats its supplier-independent response models for its own platform.
- In `services/api`, domain services own state transitions and transactions, and workers (webhook inbox, outbox, reconciliation, retention, retries) reuse them. External adapters in `src/integrations` are server-only, behind typed ports with mock adapters, and their documented capabilities decide which actions a client shows.
- `packages/contracts` holds the versioned OpenAPI source, examples and error codes. Publish the API and fixture examples before client integration, and regenerate the TypeScript and Dart clients from the contract rather than editing them.
- Credentials, risk scoring, prices and authorization stay on the server. Money and inventory changes use PostgreSQL transactions, unique constraints and versioned transitions.
- An uncertain supplier result is a pending operation to reconcile, not one to resubmit. A sensitive approval is bound to the exact object, amount, currency, version and beneficiary, so a changed request needs a fresh approval.
- The staff app (`apps/staff`) is a separate application with its own session audience and, in production, its own origin. Keep Next.js route files thin.
- Organize code around the traveler's or operator's task, keep behavior, validation and unit tests together, and use descriptive names such as `cancellation-quote` and `refund-approval`.

## UI work

- Web uses Next.js, TypeScript, Tailwind and shadcn/ui primitives. Mobile uses Flutter and Dart, with routing, theme and authenticated transport in `lib/core`.
- Use one Mobbin search per platform, inspect real interactions, and cite the specific screen or flow in `docs/design`. Use the frontend-design, gpt-taste and impeccable skills for the matching surface.
- Use editorial motion in discovery, keep checkout easy to read, and honor reduced motion. Screenshots come from the running product.

## Tasks and coordination

- `PRD.json` names five specialist owners. The integration lead coordinates contracts, shared files, migrations and release evidence. The reviewer can design fixtures and expected outcomes from the start and independently repeats critical journeys after integration.
- Pick a task by its stable ID, read its dependencies and criteria, note the files it owns, and mark it in progress. Dependencies gate integration and completion. Keep a single writer for `PRD.json` while work runs in parallel.
- Record actual check results and evidence against the matching criterion. A task is verified only when every criterion passes on the current build. A blocked check records the platform, the reason and the next executable step. Reopen a task when a relevant change makes its evidence stale.

## Testing and evidence

- Test both allowed and denied outcomes at the API and the UI. Booking journeys are proven only through Computer Use in a browser and on running iOS and Android targets; a unit test, HTTP call, mockup or phone-sized browser viewport doesn't count.
- For each run, record the build identifier, fixture and clock, environment, surface, role alias, steps, expected and observed outcomes, sanitized evidence path, and result. Sanitized images go under `docs/qa/screenshots/<platform>/<case-id>/`.
- Report missing dependencies and unverified gates plainly, and retest fixes on the integrated build.

## Build identity and local artifacts

- Identify a build by `git rev-parse --short HEAD`, plus `-dirty` when `git status --porcelain` is not empty, or by `python3 infra/local/build-id.py`.
- Commit only when asked, and never commit `artifacts/` or `outputs/`. Evidence that must point at an exact build needs a commit first, so ask for one.
- Work in the real checkout, a `git worktree`, or the temporary folders the `infra/local` scripts create and delete themselves. Never copy the source tree into the repository to freeze a build; if a one-off frozen copy can't be avoided, make it in a system temporary folder and delete it when the run ends.
- `artifacts/local` holds disposable run output only: screenshots, logs, reports, manifests and sha256 files. Never put source copies, caches or build folders there (`node_modules`, `.next`, `.turbo`, `.dart_tool`, `build`, `.gradle`, `.kotlin`, `.cxx`, `Pods`, `DerivedData`, `ephemeral`, `.symlinks`), nor copies of test goldens or app assets.
- Keep built packages (APK, IPA, simulator zips) for the current candidate only; older ones are identified by the sha256 in their manifest and deleted.
- Delete a run folder once its results are recorded in `docs/qa` or `PRD.json`, and keep at most the two most recent run folders of a series.
- Before ending a session that wrote to `artifacts/local`, run `python3 infra/local/prune-artifacts.py --apply --dedupe` and report the result.

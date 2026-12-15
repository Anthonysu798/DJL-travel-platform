# DJL Hotel and Flight

## Start here

Read PRD.json at the repository root. It owns the product scope, permission matrix, task dependencies, test cases, and release gates. This file owns the working conventions. Both describe a planned system. Inspect the actual checkout before assuming any path, script, dependency, or control exists. Use synthetic data and local mock providers by default.

## Find the owner of a change

Use this map when creating the codebase. Create directories with their first implementation. Keep related behavior, validation, and unit tests together. Organize around the traveler's or operator's task.

| Path | Responsibility |
|---|---|
| apps/web/src/app | Next.js public and authenticated traveler routes. Keep route files thin. |
| apps/web/src/features/{hotels,flights,checkout,trips,account} | Traveler components, view models, and feature tests. |
| apps/staff/src/app/staff | Separate staff web application and session audience. Production serves this app on a dedicated origin. Routes and actions are defined in the PRD. |
| apps/staff/src/features/{cases,risk,refunds,access,audit} | Staff screens, minimal response models, decisions, and history. |
| apps/mobile/lib/features/{hotels,flights,checkout,trips,account} | Flutter screens, state, repositories, and platform accessibility. Use lib/core for routing, theme, and authenticated transport. |
| services/api/src/modules | One directory per domain. Start with identity, access, catalog, quotes, bookings, payments, risk, cases, refunds, audit. Domain services own transitions and transactions. |
| services/api/src/integrations/{travel,payments,keys,identity} | Typed ports, mock adapters, server-only external adapters and capability mappings. |
| services/api/src/workers | Webhook inbox, transactional outbox, reconciliation, retention and retry jobs. Reuse domain services. |
| services/api/db/{migrations,seeds} | Versioned PostgreSQL schema, constraints, and deterministic local fixtures. |
| packages/contracts | Versioned OpenAPI source, schemas, examples, error codes and generation commands for TypeScript and Dart clients. |
| packages/design-tokens | Shared semantic tokens, accessible color pairs, spacing, typography and motion. Platform components remain in their app. |
| tests/{contract,integration,security,e2e} | Provider contracts, real-database checks, permission and leakage tests, and cross-client journeys. |
| infra/local | Local service orchestration, health checks, mock identity and key-service setup. |
| docs/{design,integrations,operations} | Mobbin references and asset rights, supplier mapping, startup and operational recovery guides. |
| docs/qa | Evidence index by build, task, case, platform and outcome. Store sanitized images under screenshots/<platform>/<case-id>/. |
| artifacts/local | Ignored disposable run output only: screenshots, logs, reports, manifests and hashes. Never source copies or caches (see "Local artifacts and build identity"). Keep sensitive traces, raw recordings and secrets out of shared evidence. |

Use descriptive names such as cancellation-quote and refund-approval. Keep generated clients identifiable and regenerate them from the contract. One backend owns business rules across all clients. Each client formats supplier-independent response models for its own platform.

## Coordinate implementation

Use the five specialist owners in PRD.json. The integration lead coordinates contracts, shared files, migrations and release evidence. Begin independent work in parallel up to the runtime limit. Queue any outstanding role. The reviewer can design fixtures and expected outcomes from day one and must independently repeat critical journeys after integration.

Select a task by stable ID. Read its dependencies and criteria, identify the files owned, and mark it in progress. Dependencies gate integration and completion. Keep a single writer for PRD.json during parallel updates. Record actual check results and evidence against the corresponding criterion. Mark a task verified only after every criterion passes on the current build. A blocked check records the platform, reason and next executable step. Reopen tasks whose evidence becomes stale after a relevant change.

## Build and UI conventions

Web uses Next.js, TypeScript, Tailwind and shadcn/ui primitives. Mobile uses Flutter and Dart. Use two Mobbin searches, one per platform. Inspect real interactions and cite the specific screen or flow in docs/design. Use the frontend-design, gpt-taste and impeccable skills for the appropriate surface. Apply editorial motion to discovery, protect checkout readability, and honor reduced motion. Screenshots must come from the running product.

Publish the versioned API and fixture examples before client integration. Use PostgreSQL transactions, unique constraints and versioned transitions for money and inventory. Keep credentials, risk scoring, prices and authorization on the server. Use documented adapter capabilities to control which actions appear. An uncertain supplier result is a pending operation requiring reconciliation. Bind sensitive approvals to the exact object, amount, currency, version and beneficiary. A changed request needs fresh approval.

## Evidence and handoff

Provide documented clean-start, seed, reset-local, client-generation, test and build commands with the first runnable slice. Reset only the isolated synthetic environment. Test both allowed and denied outcomes at API and UI boundaries. Exercise the visible booking journeys through Computer Use in a browser and on running iOS and Android targets. A unit test, HTTP request, generated mockup or browser viewport simulating a phone cannot demonstrate a native journey.

For each run record build identifier, fixture and clock, environment, surface, role alias, steps, expected and observed outcomes, sanitized evidence path and result. Keep security-sensitive values, session material, customer identifiers and unredacted provider payloads out of logs, screenshots and reports. Surface missing dependencies and unverified gates explicitly. Close the loop by retesting fixes and attaching evidence from the integrated build.

## Local artifacts and build identity

The repository is under git. Identify a build by its commit, `git rev-parse --short HEAD`, with `-dirty` added when `git status --porcelain` is not empty, or by `python3 infra/local/build-id.py`. Commit the change before recording evidence that must point at an exact build.

- Never copy the source tree into artifacts/local or anywhere else in the repository to freeze or identify a build. Test the real checkout, a `git worktree`, or the temporary folders the infra/local scripts create and delete themselves. If a one-off frozen copy is unavoidable, make it in a system temporary folder and delete it when the run ends.
- artifacts/local holds run output only: screenshots, logs, reports, manifests and sha256 files. Never put node_modules, .next, .turbo, .dart_tool, build, .gradle, .kotlin, .cxx, Pods, DerivedData, ephemeral or .symlinks there, and never copy test goldens or app assets into it.
- Keep built packages (APK, IPA, simulator zips) for the current candidate only. Older packages are identified by the sha256 in their manifest and are deleted.
- Delete a run folder once its results are recorded in docs/qa or PRD.json. Keep at most the two most recent run folders of a series.
- Before ending a session that wrote to artifacts/local, run `python3 infra/local/prune-artifacts.py --apply --dedupe` and report the result.
- Never commit artifacts/ or outputs/.

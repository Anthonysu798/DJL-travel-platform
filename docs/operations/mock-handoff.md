# DJL Hotel and Flight mock handoff

**Mock release qualification, December 4, 2026.** All 27 mock-scope tasks and all 12 Computer Use journeys passed on baseline build `mock-0be8c374b0c8aec4`. The traveler website, staff console and API were left running on loopback. The final independent scope and evidence are in the [QA index](../qa/README.md) and [release tracker](../../PRD.json).

The [current website redesign](../design/travel-desk.md) covers the traveler and staff sites. [Browser evidence](../qa/travel-desk-redesign.md) accompanies this revision. Earlier reviews document the [coastal theme, including the native apps](../qa/coastal-theme.md), and the [website component migration](../qa/component-migration.md).

## Run the release

Follow the [root startup guide](../../README.md) from this checkout. The traveler website runs on [port 3000](http://127.0.0.1:3000), the staff console on [localhost port 3001](http://localhost:3001/staff), and the mock API on [port 4300](http://127.0.0.1:4300/health). The staff hostname is part of its WebAuthn relying-party configuration. Enroll a synthetic staff alias with the [operator recovery procedure](security-local.md).

The default start command uses the Next.js development servers. To run the compiled websites on a stopped checkout, use the following commands. Node 24, npm, Python 3.10+, PostgreSQL 16+, Flutter, Android SDK, Xcode/CocoaPods on macOS and Chromium were used for verification.

```sh
python3 infra/local/stack.py install
python3 infra/local/stack.py generate
python3 infra/local/stack.py build
DJL_LOCAL_WEB_MODE=built python3 infra/local/stack.py start
```

The Flutter [device guide](../../apps/mobile/README.md) covers secure storage, Android emulator host routing and arm64 simulator builds. Development simulator builds allow the designated local HTTP transport. The [native clean-build tool](../../infra/local/native-build.py) repeats dependency resolution, analysis, tests and both platform builds in a fresh source copy. Pass `--simulator` with an installed target UDID.

## Staff controls and servicing

Traveler A and B belong to different organizations and teams. Travelers who create their own account on `/account` join the north/coast service region, so north support and risk staff handle their cases. `DJL_LOOKUP_KEY` (local state file `lookup-key`) keys the email lookup tokens; replacing it makes existing self-created accounts unreachable until they sign up again. The seed creates two hotel bookings and one unresolved flight hold. Support sees assigned cases, managers see their own team, analysts see assigned holds, finance sees refund requests, admins manage access, and auditors read scoped events. Each staff role uses a distinct session and a verified passkey.

The server serializes purchases and refund reservations and binds approvals to the booking version, amount, currency and original tender. The worker checks current authority and provider state before execution. The [recovery guide](backend-recovery.md) includes response-loss, callback, refund-outage, encrypted backup, isolated restore and operations checks. The [retention guide](retention.md) covers erasure replay and legal holds.

## Verify a build

```sh
python3 infra/local/verify.py
python3 infra/local/clean-check.py
python3 tests/integration/bundle-boundary.py
npm ci --prefix tests/browser
npm --prefix tests/browser test
```

The build ID command supports `--json` for separate API, client and contract fingerprints. The [tracker](../../PRD.json) owns the gate decision. The [QA evidence](../qa/lead-runs.md) records fresh installation, role-isolated staff browser checks, physical PostgreSQL standby checks and responsive traveler captures. The [independent plan](../qa/independent-plan.md) lists the twelve cross-surface journeys and expected ledger outcomes.

For native Android Computer Use, `python3 infra/local/android-view.py emulator-SERIAL` opens a loopback viewer on port 4317. Frames and input come from the running native Flutter activity on the named emulator. For staff QA, the optional `infra/local/staff-profiles.py` starts isolated visible Chromium contexts for previously unenrolled synthetic aliases. It requires the tests/browser npm install and an installed Chromium executable. The browser simulates CTAP2 user verification. Close the fixture process at the end of testing.

## Specialist assignments

The runtime allowed four active agents including the integration lead. Web, backend and Flutter started in the first wave. Security took the next available slot, followed by the independent reviewer. All five specialist spawn calls used `gpt-6.2-sol`, high reasoning and `fork_turns=none`. The calling chat requested `gpt-6.2-astra` with high reasoning for the coordinator. The runtime returned the specialist assignments but supplied no independent model attestation for the parent chat.

| Owner | Delivery |
| --- | --- |
| Integration lead | Versioned shared protocol and code generation, local stack, cross-client wiring, synthetic seeds, UI fixture drivers, release tracker and clean-start evidence |
| Web and staff | Traveler discovery/checkout/servicing, scoped staff screens, web Mobbin references and browser privacy verification |
| Backend and providers | PostgreSQL order transitions, mock travel and payment adapters, reconciliation, guarded restore and alert thresholds |
| Flutter | Shared-contract iOS and Android app, native Mobbin references, accessibility, platform builds and mobile defect retests |
| Defensive security and fraud | WebAuthn, current grants, maker-checker policy, envelope encryption, audit and risk decisions |
| Independent reviewer | Separate role fixtures, HTTP assurance, visible browser and native walkthroughs, screenshot evidence and independent ledger checks |

The release uses synthetic identities, catalog inventory, tender tokens and provider callbacks. Physical authenticators, production KMS/HSM policy, host-volume protection, external alert routing, off-host immutable backup custody, total source-loss recovery, supplier certification and real-money settlement require separate deployment evidence. The [provider map](../integrations/mock-travel-and-payments.md) identifies the live integration work.

On this host, FileVault was enabled for the local data volume. The isolated physical standby, application field keys and encrypted backup drill were exercised locally. See the [operational checks](backend-recovery.md) for thresholds, owners and the guarded restore procedure.

## Install the tested local binaries

The current workspace includes ignored local build products under `artifacts/local/release`. The Android APK is a debug build and the iOS bundle is for an arm64 Simulator. With the mock API running, install on the intended emulator or simulator by its explicit identifier.

```sh
adb -s ANDROID_EMULATOR_SERIAL install -r artifacts/local/release/djl-travel-debug.apk
xcrun simctl install IOS_SIMULATOR_UDID artifacts/local/release/Runner.app
xcrun simctl launch IOS_SIMULATOR_UDID com.djltravel.djlTravel
```

The coastal-theme APK SHA-256 is `3dfe4ca76d7410e939021e32823c72600bb43b1e668810a95d2760d48e773deb`. The refreshed native binaries and the contrast and visual checks are recorded in the [theme review](../qa/coastal-theme.md). The copied iOS bundle passed strict recursive code-signature verification and reports arm64 architecture.

The [risk register](release-risks.md) records corrected defects and the outstanding gate owners. For a successful risk-release demonstration, buy the North Atlantic Air review fixture and have the assigned analyst act while the new quote is valid. An older seeded hold exercises the expired-quote path.

The optional staff QA viewer uses a dedicated loopback port and ephemeral HTTP-only review cookie. `DJL_STAFF_VIEW=1 python3 infra/local/staff-profiles.py support finance` prints the selected local address. Pair the review tab by placing its displayed request ID in `artifacts/local/staff-view-allow`. The pairing ID is separate from credentials. Browser profiles remain isolated per role, and the operator can close the companion process when testing finishes.

[Native route inventory](../qa/native-screen-inventory.md) · [Web and staff route inventory](../qa/web-screen-inventory.md) · [Native handoff manifest](../qa/native-handoff.json) · [TalkBack checkout evidence](../qa/talkback-checkout.md).

## Local configuration reference

| Setting | Use |
| --- | --- |
| `DJL_LOCAL_DB_PORT`, `DJL_LOCAL_API_PORT`, `DJL_LOCAL_WEB_PORT`, `DJL_LOCAL_STAFF_PORT` | Optional loopback ports. Defaults are 55439, 4300, 3000 and 3001 respectively. Choose ports before initializing a separate checkout. |
| `DJL_LOCAL_WEB_MODE=built` | Starts the compiled Next.js applications. The default is development mode. `stack.py restart-web` reloads just the checkout-owned websites. |
| `DJL_FIXED_CLOCK` | Optional UTC anchor for a disposable test run. Mock time advances from this instant while the API process runs. The default uses the host clock. February/March 2027 inventory examples can be rehearsed using a fresh environment anchored in December 2026. Record the effective clock when testing expiry across restarts. |
| `DJL_MOCK_CATALOG_DELAY_MS` | Mock list-response latency, from 0 to 5000 ms; default zero. The four-second setting exercises the native and web loading states. |
| `DJL_VELOCITY_LIMIT`, `DJL_RISK_UNAVAILABLE` | Local risk thresholds and outage simulation. The default limit is twelve prior bookings in the previous minute. The booking service holds transactions when the decision service is unavailable. These knobs work only in the synthetic environment (`DJL_LOCAL_MODE=synthetic`, with neither `NODE_ENV` nor `DJL_ENVIRONMENT` set to `production`). Production boot refuses either variable by name, and any other process that still sees one holds every booking for review rather than loosening risk checks. |
| `DJL_API_URL` Flutter define | Overrides the native dev transport address. Defaults are host loopback on the iOS simulator and host gateway 10.0.2.2 on the Android emulator. |
| Runtime keys and database credentials | Generated in the private, ignored checkout runtime directory. The stack passes service credentials to the API. Web gateway processes receive the upstream API origin and build settings. |

# DJL Travel | 24-hour release plan

**Execution record** — [RC-20261214 progress and issues](../qa/rc-20261214/BOARD.md) · [Dependency register](../qa/rc-20261214/BOUNDARIES.md). The local run started Dec 14 at 19:19:21 Toronto and ends Dec 15 at 19:19:21 Toronto. Codex is the sole operator. A second run on a clean machine or checkout by this operator does not count as independent review.

**Target** — By hour 24, a colleague can install the candidate, enter Travel, search a flight, complete a synthetic booking, reopen the receipt and request help. Demonstrate the journey inside the real host if access arrives in time. Otherwise deliver a standalone build and a working sample-host integration with the remaining merge work documented.

**Release boundary** — Internal testing only. Use synthetic travelers, local mock providers and approved sandbox accounts. No real charges, live reservations, production rollout or app store submission. Keep both `LIVE` and `PLAT-08` blocked until their actual criteria pass.

## Start now | First 30 minutes

- [x] Lead records the Toronto start time, the deadline exactly 24 hours later, the candidate branch or source snapshot, and the shared issue board.
- [ ] Assign a person and backup to each row below. Begin all six workstreams together. Only the lead edits [PRD.json](../../PRD.json).
- [x] Freeze visual redesigns and unrelated changes. Establish a clean build from the current checkout, including any unfinished My Trips work. Record existing failures before merging changes.
- [x] Reserve an iOS and an Android test target. QA starts the baseline run immediately.
- [ ] Name one contact on the host team. Request the inputs below through approved channels. Keep credentials out of this file, tickets, recordings and chat.

| Role | Name / backup | Owns | First deliverable |
|---|---|---|---|
| Integration lead | Codex / unassigned | Host agreement, scope, builds, release decision | H1 ownership and dependency list |
| Mobile | Codex / unassigned | Flutter module, navigation, sign-in, checkout and My Trips | H3 baseline build and host entry |
| Backend | Codex / unassigned | Contracts, suppliers, booking state, payments and webhooks | H3 provider capability matrix |
| Security | Codex / unassigned | Identity, route authorization, secrets and Daybreak | H3 identity decision and review scope |
| Web and support | Codex / unassigned | Traveler web, FAQ, chatbot, agent and staff workflows | H3 support channel inventory |
| Independent QA | Unassigned / unassigned | Fresh installs, failure cases, regression evidence | H3 baseline results and test accounts A/B |

## Inputs needed from the host team by H3

| Needed | Owner to obtain it | If unavailable |
|---|---|---|
| Repository, base revision, host framework, build instructions, route and signing owners | Lead | Use [sample host](../../apps/travel_host/lib/main.dart). Record `PLAT-08` as blocked. A non-Flutter host needs a separate integration decision. |
| Identity issuer, supported sign-ins, token exchange, stable customer ID, logout and account-switch contract | Security | Use isolated test accounts. Do not create an unofficial second identity system or trust client-supplied IDs. |
| API gateway origin, test tenant, payment owner, test callbacks and permitted sandbox capabilities | Backend | Keep the affected journey on mocks and label it. Do not substitute mock results inside a supplier session. |
| Chatbot API contract, approved FAQ source, ticket queue, staffed hours and verified telephone number | Web and support | Ship the working self-service topics internally. Hide unconnected channels and record their owners. |
| Correct Daybreak repository, environment, revision and scan authorization | Security | Review local code and tests. Mark external assessment unverified. Never scan a similarly named repository. |

## Execution board

Times are elapsed from kickoff. These are integration deadlines. Teams should start independent work and test preparation immediately.

| Due | Responsible | Work and acceptance check |
|---|---|---|
| H3 | Lead + all owners | Confirm the host or fallback track, freeze the API contract and list enabled features by environment. Record a successful baseline launch or a blocker with an owner. |
| H6 | Mobile + security | Mount Travel through the [public module](../../apps/mobile/lib/djl_travel.dart). Test guest entry, email registration, sign-in, logout, deep links, Back and account switching. User B must see none of A’s trips, drafts, favorites or notifications. |
| H10 | Backend + mobile | Search flights, inspect fare conditions and reprice before checkout. Show a clear response to no inventory, changed price and expired offers. Verify hotel and rental capability flags at both API and UI boundaries. |
| H14 | Backend + QA | Complete the payment and recovery matrix below. Demonstrate one successful synthetic reservation, one declined attempt, one interrupted checkout and one eligible cancellation. Reconcile supplier and payment state. |
| H17 | Web and support + mobile | Open help from Profile and a trip. Demonstrate refund troubleshooting and an escalation path if connected. Verify the airline check-in handoff or leave it disabled. |
| H20 | Security + QA | Repeat ownership, session and payment checks on the integrated build. Record Daybreak coverage and limitations. Freeze features. Triage every failure, assign a fix or disable the unsafe path. |
| H22 | Lead + mobile | Cut one candidate, label the environment, record build identifiers and deliver installation and rollback instructions to QA. Only release-blocking fixes after this point. |
| H24 | Independent QA + lead | Repeat the critical journey on each supported target. Sign the decision below. Deliver the tested build, evidence, known limitations and merge instructions. |

**Escalation rule** — If blocked for 30 minutes, post the task ID, failing step, owner, needed input and next check time on the team board. Continue the documented fallback. A change after H22 requires a new build ID and a repeat of affected tests.

## Acceptance checklist

### Identity, middleware and data protection

- [x] Validate the server-issued Travel session, audience, expiry and role. Reject unauthenticated, expired, cross-account and traveler-to-staff requests. Verify authorization on receipts, cancellations, refunds, support cases and notifications.
- [x] Confirm sign-out and account switching clear account-specific state, including late responses. Test authenticator enrollment and invalid codes if enabled.
- [ ] Reuse the host’s Google and Sign in with Apple flows only after server validation and secure account linking. Hide unavailable sign-in buttons. Track email verification, password reset, lost-factor recovery, session revocation and account deletion separately.
- [ ] Check gateway host and origin restrictions, request size and rate limits, secure storage, redacted logs, secret separation and production rejection of test credentials. Document confirmed findings and remediation owners.
- [ ] Map production identity, key management and external audit delivery to named owners. The current production provider configuration cannot be treated as ready.

### Booking, payments and recovery

| Scenario | Required result |
|---|---|
| Double tap, retry or restart after payment submission | Reuse the same purchase attempt. Verify at most one charge and reservation against the backend. |
| Declined card, abandoned 3-D Secure or expired quote | No false confirmation. Explain the recovery action. A changed total requires fresh approval. |
| Payment succeeds but supplier times out, or supplier confirms and capture fails | Show pending or recovery status. Reconcile before retrying. Assign unresolved cases to an operator. |
| Duplicate, delayed or invalid webhook | Verify signatures, ignore duplicates and prevent stale events from reversing a settled state. |
| Cancellation and refund | Show eligibility, fee, deadline and currency before confirmation. Verify the resulting receipt and refund status. Do not promise unsupported partial refunds. |
| Hotels | Verify real test inventory, dates, occupants, room, taxes, payment terms and voucher before enabling supplier booking. Duffel Stays access was previously unavailable. |
| Cars | Verify pickup and return locations, local dates and times, opening hours, age, one-way fees, deposit, cancellation and return instructions. Current Duffel reservation support is local sandbox, pay-at-counter only. Keep prepaid and guaranteed rates disabled. |
| Flight check-in | Show the airline booking reference for an issued booking and offer copy plus a verified official airline link. Do not invent check-in windows, boarding passes or successful check-in status. |

### Support

- [ ] Cover receipt lookup, payment pending, cancellation fees, refund delays, check-in and car returns. Keep FAQ access available if chat is offline.
- [ ] If the chatbot API is available, restrict it to approved help content and authorized booking reads. Test “My refund hasn’t arrived” and an attempt to access another traveler’s booking.
- [ ] Keep “Talk to an agent” reachable without completing a bot conversation. Obtain consent before sharing a redacted transcript. Confirm a real queue acknowledgment before showing a case number. Show a call action only for a verified number.
- [ ] No autonomous cancellations, refunds or identity changes. A customer who cannot resolve a paid booking must have a staffed escalation route before public launch.

## QA commands and evidence

Run from the repository root with the documented SDKs and an isolated local test environment. QA records the exact revision, test mode, fixture, platform, expected outcome, actual outcome and sanitized evidence for each check.

```sh
python3 infra/local/validate-tracker.py
python3 packages/contracts/generate.py --check
node --test tests/contract/mobile-guide.test.mjs tests/contract/openapi-conformance.test.mjs tests/unit/api/route-table.test.mjs
node --test tests/integration/traveler-platform.test.mjs
(cd apps/mobile && flutter analyze --no-pub lib)
(cd apps/mobile && flutter test --no-pub test/auth_flow_test.dart test/traveler_session_test.dart test/features/checkout test/features/trips test/features/flights test/features/hotels test/features/cars)
(cd apps/travel_host && flutter test)
```

Use the [local QA guide](local-qa-commands.md) for the broader suite and [platform integration evidence](../qa/platform-integration.md) for prior results. Prior passes do not certify this candidate. Exercise the visible journey on iOS and Android, plus the browser if web is included. Include a compact phone, large text, offline recovery and an account change.

## H24 decision and handoff

- [ ] **Internal candidate** — Named build installs, the enabled test flow passes end to end, and no unresolved account isolation, exposed secret, duplicate payment, lost booking or false confirmation issue remains. Exclude any untested platform from the distribution claim.
- [x] **Fallback demonstration** — Real host access or supplier approval is missing. Deliver the standalone and sample-host evidence with explicit mock labels. Do not mark the real merge complete.
- [ ] **Hold** — A critical journey fails, the environment is ambiguous, or a serious security or financial issue remains. Return to the last known safe internal build and preserve pending transaction records for reconciliation.

Choose one decision. Attach the branch or snapshot, build links and checksums, install steps, flags, API revision, test results, screenshots, remaining blockers, owners and next review time.

**Decision** Fallback demonstration · **Build** 1215041 (`mock-011b6e0b98ab6952`) · **Lead** Claude (replacement operator) · **QA reviewer** none independent (same-operator reruns only) · **Time** 2026-12-15 17:55 EST

Record: [BOARD.md handoff](../qa/rc-20261214/BOARD.md). Internal candidate was not chosen because there is no real host access, no supplier or merchant approval and no independent QA reviewer. LIVE and PLAT-08 remain blocked.

**Public release requires a separate decision.** Complete the [go-live checklist](go-live-checklist.md), supplier and merchant approvals, settlement and refund reconciliation, independent security review, backup restoration, incident response, approved legal pages, store compliance and staffed support. Follow the [host integration guide](../../SUPER_APP_INTEGRATION.md) before enabling real Shop identity or checkout.

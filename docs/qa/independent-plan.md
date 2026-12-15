# Independent mock-release QA plan

Use a clean, isolated `djl_mock` stack for acceptance. Keep the developer stack and the reviewer database separate for access-role and lifecycle cases that change grants. Set the stack's `DJL_FIXED_CLOCK` anchor to `2026-12-04T07:00:00Z` for the full scheduled run. The configured local clock advances from that anchor. Record the effective time and time zone for each run. The replayable HTTP suite should use a fixed in-process clock so it can advance expiry, retries, and session deadlines explicitly.

## Surfaces

| Surface | Target and prerequisite | Independent confirmation |
|---|---|---|
| Desktop web | Brave on macOS, loopback traveler origin, 1440 px target viewport | Keyboard and accessibility state, native DOM focus after route and validation changes, actual browser captures |
| Mobile web | Brave, viewport widths 390 and 768 px on the traveler origin | Same booking state, touch-size controls, no horizontal overflow, retained inputs and readable errors |
| iOS | iPhone 18 Pro, iOS 27.0 simulator, signed local Flutter build, Device Hub controls | Native screenshots, VoiceOver and keyboard, Reduce Motion and platform text scaling |
| Android | Pixel 9 Pro API 36 emulator, installed Flutter APK, emulator-to-host gateway | Native emulator frames and touch input, TalkBack/large font, app restart, same persisted trip |
| Staff web | Brave, `http://localhost:3001/staff` for the passkey relying party | Separate profiles for concurrent principals, synthetic local authenticator, restricted modules and direct-route denials |

Run `python3 infra/local/build-id.py` before each build's acceptance batch. Mark each required surface pass, fail or blocked. A journey stopped after one checkpoint remains incomplete even when that checkpoint passed.

## Role fixtures

| Principal | Scope and use |
|---|---|
| traveler_A, traveler_B | North/Coast and South/Inland respectively. A owns the test transactions. B tests a foreign receipt and paginated list. |
| support, support_peer | Independent North/Coast case maker and eligible reassignment recipient. Open the same assigned case before moving it, then recheck former agent denial. |
| support_other | South/Inland support. Compare foreign-reference denial with unknown-reference denial and inspect bulk results. |
| manager | North/Coast manager. Triage, notes and in-team reassignment. Attempt a risk release and cross-team transfer and inspect the denial. |
| risk_analyst, risk_peer, reviewer_risk_unassigned | Two named analysts share the local assignment. The reviewer-only analyst has the same role and team without an assignment. Verify assignment boundaries and captured/issued state before and after each decision. |
| finance | North/Coast checker. Review the original tender, immutable request and remaining balance, then inspect worker settlement. |
| admin_A, admin_B | Distinct principals in the same org. Request and checker approval, self-approval denial and role changes. |
| auditor | Scoped read-only history. Check the redacted decision lineage and evaluate direct action denials. |
| invitee or a new synthetic invitee | Starts without a role. Grant it a scoped role, sign in and retain its session in a separate profile before suspension or revocation. Verify the active session loses access immediately. |

Credentials, passkey registration and contact reveals are excluded from shared captures. Capture the masked state and reason-coded audit outcome after a reveal.

## Fixture and oracle matrix

| Case | Selection / seeded state | Durable assertion |
|---|---|---|
| CU01 | Refundable hotel in Belize City, fixture `hotel-refund`, February 6–7, 2027, one guest | One supplier order and capture. Check the USD 25 cancellation fee, USD 133 refund and matching opaque reference after iOS cancellation. |
| CU02 | Air Meridian overnight offer `flight-overnight`, round trip YYZ/BZE | Compare dates, segment arrival offset, baggage and fare across all three traveler clients. One ticketed order and capture. |
| CU03 | The Palms Waterfront `hotel-reprice`, Caye House `hotel-sold-out`, then an alternate refundable room | Before acceptance, no booking or capture for either failed selection. The successful purchase must use the accepted total and preserve dates and occupancy. |
| CU04 | Old Port Lodge `hotel-timeout`, then documented `repeat-callback` against its opaque trip | Before reconciliation, pending. After retry/restart and callbacks, exactly one supplier order and capture. |
| CU05 | Flagged North Atlantic Air `flight-risk`. Separate valid release, expired held quote and decline runs. | Manager cannot access risk action. Release issues once. Expiry calls for rebooking before fulfillment. Decline issues zero tickets. |
| CU06 | Confirmed assigned hotel with a refundable balance | Support requests a partial refund. Finance independently approves unchanged request after step-up. Replay, wrong binding and old version cannot settle a second refund. |
| CU07 | Seeded travelers/two teams, support case with manager and separately signed-in support | Lists, counts and lookups remain scoped. No old assignee note after reassignment. Foreign and unknown records have the same unavailable response. |
| CU08 | Fresh invitee and two administrators | One checker-only approved role change. The active session loses authority at suspension. Auditor can see the scoped outcome and cannot mutate. |
| CU09 | Seeded `assigned_contact`, support and auditor | Reveal only contact against active case after step-up and valid purpose. Remask after the window and on navigation. Idle session denies later requests. Audit has no clear contact. |
| CU10 | Any refundable hotel using Mock payment · Decline, then approve | Confirm the failure is actionable, focus and inputs remain usable and one capture settles after approved retry. Run large text, keyboard, background/reload and reduced motion separately where needed. |
| CU11 | Belize City hotel and one-way DST fixture | Verify filtered/sorted results, empty and loading states, long names and missing images. Dates stay local, and monetary labels distinguish nightly, total and split tender where applicable. |
| CU12 | A confirmed Reef Lodge `hotel-refund-outage` with a staff-requested refund | Wait for retry exhaustion on the isolated mock. Restore payment provider and redrive. Confirm one settled refund, one correlated redacted alert and an attributable recovery history. |

Use `infra/local/scenario.py` for supported local fixtures and `infra/local/ledger.py` for single-trip post-run assertions. Keep the correlation between a visible opaque reference and the ledger in disposable local output. Keep raw attempts, values, sessions and provider payloads out of docs. Capture routes and errors from the running product after the observed state settles.

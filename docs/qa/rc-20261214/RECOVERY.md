# Payment and recovery evidence

All amounts are synthetic. These rehearsals used loopback services and the local mock providers unless a row explicitly names the loopback processor double. A fresh-environment repetition by the same operator is separate from independent QA. Times are Toronto local. No keys, private references, provider payloads or individual customer records belong in this evidence.

## Integrated rehearsals on December 14

| Run and surface | Steps and expected outcome | Observed |
| --- | --- | --- |
| 20:08 · iPhone SE, iOS 18 · sample 1214001 · Traveler A | Reprice YYZ–YVR, read terms, accept test charge, decline, abandon the next verification and submit the completed verification. No records before approval, one issued trip after. | [Decline](../screenshots/ios/RC-20261214/module/qa1-shop-ios-declined.png), [challenge](../screenshots/ios/RC-20261214/module/qa1-shop-ios-stepup.png) and [issued receipt](../screenshots/ios/RC-20261214/module/qa1-shop-ios-receipt.png). Booking, order and capture counts excluding the seeds went from 0/0/0 to 0/0/0 to 1/1/1. |
| 21:11 · clean-stack-20261215-021133 · mock-2da07d5261bd4197 · fresh database and browser | Reject expired quote, reprice and require fresh consent. Drop a checkout response, reload and repeat the callback. Check hostile ownership and separation of duties. Cold start and restore. | One confirmed captured reservation. Denials held. A second authorized role approved the exact original-tender refund. The payment history survived restart. A physical backup and read-only replica matched. Canaries absent from 1,530 files before and 1,534 after shutdown. Reset rejected an external target. |
| 21:15–21:17 · local in-app browser on port 3093 · web-run-2, mock-628129e2b75a8423 · seeded Traveler A | Open guest refund help, sign in, search YYZ–YVR for Feb 23 2027, inspect bags and fare terms, reprice one traveler in economy. Require consent before test payment. Check pending, issuance and airline instructions. Quote and confirm an eligible cancellation and inspect the settled refund. | Approval was disabled before consent. Authorized and pending became ticketed and captured. The reference copy action was available, with no unverified airline link. Cancellation showed the deadline, USD 75.00 fee, USD 379.50 refund and quote expiry before confirmation. Pending became cancelled and refunded. Opened help, signed out. The read-only aggregate below balanced. |
| 21:18 · two browser tabs, 390 × 844 · same services · new synthetic A and B | Register, opt in to history, save destination, follow a fare, book a repriced flight, open help from the receipt and resolve a delayed refund query. Sign out while another tab holds a draft. Re-enter as B. | No off-machine browser requests. A's draft was removed, B could not open A's receipt or see A's saved items, watch or notices. [Refund troubleshooting](../screenshots/mobile_web/RC-20261214/identity/refund-troubleshooting.png). |
| 21:24 · db-suites-20261215T022432Z · mock-83e3ffeacd341cce · isolated PostgreSQL | Lose the capture reply after the provider has settled. Start a fresh worker. Exhaust retries on a separate attempt, check assignment and redrive. Return incomplete cancellation evidence. Reject duplicates and stale callbacks. | 32 integration checks plus isolated restore, 10 security and 5 reviewer checks passed. One settled capture after lookup. Inconclusive payment went to an assigned case after five attempts. Audited replay settled once. No refund until cancellation was confirmed. The original database was unchanged. |

### Browser settlement in USD

| Bookings | Supplier orders | Captures | Charged | Cancellation fee | Settled to original tender | Difference |
| --- | --- | --- | --- | --- | --- | --- |
| 1 cancelled | 1 cancelled | 1 | 454.50 | 75.00 | 379.50 | 0.00 |

This was a single-account cancellation under the quoted rule. It makes no promise of partial refunds, external settlement times or airline check-in.

## Defects and repeat checks

- RC-B01 · A successful SDK return could be mistaken for proof of capture. The worker now requires matching booking, amount, currency, processor reference and captured state. It preserves the supplier acceptance while awaiting proof. Missing prior orders cannot trigger a new reservation. An incomplete supplier cancellation cannot release a refund. Negative tests first reproduced the errors. The focused purchase suite passed 59 checks, followed by the database run above.
- RC-B02 · With the local Stripe double, the authorization response could be lost before search could find the hold. Checkout used a different key from a cold worker. A second red test reproduced an unrelated authorization being accepted. Both checkout and retry now use the same verified method key. A step-up response must also bind the secret to the exact intent. The full purchase file passed 61 checks including both payment reference types. The external processor is disabled for distribution.
- Native interruption was verified in the later device rehearsal below. Repeat all critical checks on the named cut.

## Rental controls

**December 14, 21:57 EST · db-suites-20261215T025742Z · mock-287084648face1e2**. The direct service test used an isolated PostgreSQL database and an in-memory counter adapter. The HTTP test used the synthetic profile. A synthetic 30-year-old driver requested the same desk, February 6 and 8 at 10 am local time. The GBP 100 comparison changed to a GBP 101.34 quote including GBP 6.12 tax. The separate desk deposit, return instructions and cancellation condition were disclosed. The original total, a different currency, a second account and the exact expiry were rejected before the supplier operation. A changed driver could not replay a submitted reservation.

Two submissions claimed one row. The supplier double dropped the first acknowledgment. A new instance read pending, then confirmed by lookup. Two cancellation requests invoked one mutation. A foreign reference left the record cancelling, followed by a matching cancelled reply. One encrypted driver record, zero payment intents and zero refunds. An unauthenticated request to the reservation routes got 401. The authenticated internal profile got 409 on all four operations. All 34 integrated checks, isolated restore, 10 security and 5 reviewer checks passed.

**22:00 EST · subsequent local source**. Airport time and quote expiry guards were tightened after the first database rehearsal. The API only issues handles for positive, identified postpaid test rates and complete adapters. A same-day booking stops at the airport's 10 am pickup. Boundary tests covered Europe/London, America/Toronto and America/Vancouver. Rates, price arithmetic, driver rules, response binding and capability checks passed 28 tests. Two invalid mobile journeys were reproduced with a delayed list under a previous session and an open quote at the deadline. Five focused tests with the supplier flag and 145 web travel checks passed after repair. An integrated rerun is required on the cut.

No real airport vehicle, supplier telephone, opening hours, return location, deposit, public fee schedule or voucher was verified. The actual provider remains outside the release. The sample's ordinary mock car catalog uses separate pricing, hours, one-way and charge rules. Neither path certifies the other.

## Device interruption and cross-client reconciliation

**Build** 1214003, source mock-4dd930dd69368739. The local API, web and sample host were built together with OpenAPI 1.3.1, local release discovery and mock travel and payment providers. Native steps used Device Hub on an iPhone SE (3rd generation), iOS 18.0, with a loopback fault proxy. Browser steps used installed Chromium and the same database. The service clock used the real Toronto date, December 14, 2026. No fixture identifiers or credentials are in the captures.

| Toronto time | Actor and action | Expected and observed |
| --- | --- | --- |
| 22:55–22:59 | Guest in Shop, then seeded A. Open Travel. Choose Flights and reprice YYZ–YVR, January 19. Filter refundable fares. Select the overnight Air Meridian flight. | Six refundable fares, [route and cabin](../screenshots/ios/RC-20261214/recovery/qa3-se-air-detail.png), [base USD 396 and USD 58.50 taxes](../screenshots/ios/RC-20261214/recovery/qa3-se-air-fee.png). Cancellation fee USD 75 until January 18 at 22:30 in Toronto. The screen required login and [Pay was disabled without consent](../screenshots/ios/RC-20261214/recovery/qa3-se-consent-off.png). |
| 23:00:06–23:00:08 | Approve the exact test total once. Hold just the POST /v1/bookings reply for 45 seconds. After PostgreSQL shows one booking, terminate only Shop QA. | The server returned 202. The process was [checking payment](../screenshots/ios/RC-20261214/recovery/qa3-se-air-interrupt.png). The client disconnected after 2.559 seconds and the proxy discarded the reply. One distinct purchase key, booking, order and USD 454.50 capture. |
| 23:00:37–23:01:04 | Remove the rule. Cold-launch the public Trips link. Retry the restored request. | Session verification and Trips GET returned 200. [One pending attempt](../screenshots/ios/RC-20261214/recovery/qa3-se-restored-pending.png) was offered. Retry returned 202 and an [issued, paid receipt](../screenshots/ios/RC-20261214/recovery/qa3-se-recovered.png). The counts and amount remained 1/1/1/1 and USD 454.50. |
| 23:02–23:03 | A signs in through the browser. Open the iPhone purchase from My Trips. Then book a hotel for March 2–4. | Browser automation matched the exact private reference. [Browser flight](../screenshots/desktop_web/RC-20261214/recovery/check-flight.png) showed ticketed, airline reference, e-ticket and captured payment. [Web stay](../screenshots/desktop_web/RC-20261214/recovery/book-hotel.png) was confirmed for two guests in a Bay View King. |
| 23:05–23:06 | A opens the same March stay on iOS. Read the fee, refund, currency, local deadline and expiry. Confirm the mock cancellation. | [Quote](../screenshots/ios/RC-20261214/recovery/qa3-se-stay-refund-quote.png) showed USD 25 until March 1 at 15:00 Belize time. Requested changed to [settled on iOS](../screenshots/ios/RC-20261214/recovery/qa3-se-stay-refund-paid.png). [Web reopened the identical cancelled stay](../screenshots/desktop_web/RC-20261214/recovery/check-hotel.png). The settlement equation balanced exactly. |
| 23:08–23:11 | Drop requests only on the mobile proxy. Read help and refresh the list. Restore the connection and retry. | [Refund guidance](../screenshots/ios/RC-20261214/help/qa3-se-offline-refund.png) remained available. GET /v1/trips and /v1/account were dropped before forwarding. [Profile help](../screenshots/ios/RC-20261214/help/qa3-se-offline-profile-help.png) opened with all six topics. [Retry preserved previous trips](../screenshots/ios/RC-20261214/help/qa3-se-offline-retry.png), then returned 200 and moved the update time from 23:04 to 23:11. |
| 23:11–23:14 | Save Banff under A. Sign out and choose B. Compare the trip list, saved sheet and inbox against the database. | [A saved](../screenshots/ios/RC-20261214/identity/qa3-se-a-saved.png), [B unsaved](../screenshots/ios/RC-20261214/identity/qa3-se-b-unsaved.png). B saw an empty saved sheet, one seeded stay, [one seeded notice](../screenshots/ios/RC-20261214/identity/qa3-se-b-inbox.png) and no fare watches. No A flight or cancelled March stay. No notification targeted a foreign booking. A had six notices, including two refund events. |

| Source | Captured | Fee | Refunded | Destination | Difference |
| --- | ---: | ---: | ---: | --- | ---: |
| Web stay, cancelled from iOS | USD 316.00 | USD 25.00 | USD 291.00 | Original tender | USD 0.00 |

**Self-service check** A's [flight help](../screenshots/ios/RC-20261214/help/qa3-se-help-answer.png) explained that the airline handles check-in and test flights cannot be checked in. All help topics opened from the receipt. The refund topic returned to My Trips. Browser help likewise provided refund troubleshooting. No chatbot, agent queue, public phone number or official airline link was supplied. They remain hidden.

The first two taps sent by developer tooling did not register while Device Hub was showing a different simulator. The verified interactions above were performed on the selected SE from the actual visible state. Reopening with a cold link succeeded after interruption. On a separate clean iPhone 17 Pro Max, the [first-installed Trips URL](../screenshots/ios/RC-20261214/module/qa3-large-trips-cold.png) opened signed-out My Trips. A later Home link on the sign-in form was [deferred in Shop](../screenshots/ios/RC-20261214/module/qa3-large-deferred.png).

## Supplier reference and refund rechecks

**Dec 15, 01:23–01:28 Toronto.** The loopback processor double used synthetic identifiers and card references. Isolated PostgreSQL used a fresh test database for each run, a fixed clock starting Dec 4 at 12:00 UTC and the local A/B fixtures. The full 33-case rerun on `mock-4c7ecc764ce42d75` passed. No live adapter was invoked.

**RC-B04.** A pending processor response and an unrelated payment reference both reproduced an incorrect acceptance in the Stripe adapter tests. Stripe distinguishes pending and action-required refunds from a successful refund and allows an in-progress refund to fail later. [Stripe refund status reference](https://docs.stripe.com/api/refunds/object) and [refund processing guide](https://docs.stripe.com/refunds). Only a `succeeded` refund tied to the expected refund, booking, original payment and currency can now return a settlement record. When posting, the exact authorized amount is also checked. The worker independently compares the record to the approved amount and currency. Pending, action-required, absent and unrecognized statuses stay unresolved. Failed and cancelled refunds cannot settle. A pending or ambiguous lookup never grants permission for a second post.

The adapter and port run passed 170 tests, with three explicitly conditional cases. Two synthetic travel fixtures have no separate signature timestamp. The local inbox validates the signed event time instead. The third case requires an authorized external adapter. The dedicated PostgreSQL recovery test delivered a payment refund once, withheld the acknowledgment, interrupted lookup, then restarted the worker. The receipt showed zero settled while waiting. A successful lookup settled the approved refund once, with a single processor mutation.

**RC-B05.** Two of four initial database checks failed. With no lookup result the worker still tried a cancellation. An acknowledgment with a different supplier reference could incorrectly close the original order during compensation. The worker now records the supplier order binding privately while payment is uncertain, without publishing a customer confirmation or ticket. A disappeared, pending or mismatched order defers cancellation and refund. An accepted order that needs compensating requires cancellation evidence for exactly that order before releasing the payment.

Seven focused recovery checks then passed. The vanished, inconsistent and pending supplier lookups produced zero cancellation mutations. Recovery against the right order issued a single refund. Expired authorization with an uncertain cancellation stayed pending with the original order, then changed to recovery-required with cancellation and authorization void confirmed. Duplicate webhooks remained idempotent. A conflicting event under the same identifier returned 409, invalid signature returned 401, and events ten minutes before or after the fixed server clock returned 400. The settled receipt did not reverse.

The conditional external cases, delivery by a real supplier and actual return of funds to a bank remain unverified. The internal run authorizes no supplier or merchant operation.

## Reauthentication after an interrupted payment

**RC-W12.** Fresh synthetic email accounts, Chromium 390 × 844, origin 3135, local mock API 4414. A test traveler selected a Toronto–Vancouver flight and explicitly accepted the fresh price. Playwright forwarded the submission once with automatic retries disabled, verified a successful service response and withheld it from the browser. An independently ended session made the first browser return guard erase the retry key even for the original traveler. On `mock-19d08986459c0d19`, B isolation passed but A's recovered checkout never appeared.

The corrected browser preserves the existing quote and key for the same account and offer when the server refuses the session before looking up the purchase. Authentication uses the account in the server response. A different owner and explicit logout clear the checkout. No card, contact details or passenger fields are written into this journal.

On `mock-57586fc58fdcaddf`, Dec 15, 03:00 EST, the [same-case replay](../../../tests/browser/checkout-reentry.mjs) passed. A different account saw a fresh checkout and no pending record in tab storage. In a separate case, the same account reopened checkout with consent unchecked, accepted the total and retried with the identical key. One ticket, one supplier order and one matching capture per scenario. A third run used `--real-idle` and an actual wait, with no database edits or simulated time. Submission at 08:01:00 UTC, successful replay at 08:16:10 UTC after both the original offer quote and session had expired. The client retrieved the issued booking without creating another one.


## Packaged Shop flight and help

**Dec 15, 03:51–04:05 EST.** Rehearsal 1215019, `mock-8a88274be251899c`, Android API 36 ARM64, 1080 × 2400 at 420 dpi. The services came from a checksummed extraction under Local Shop/products/travel. UI input used Computer Use through the private emulator display. A read-only aggregate excluded the preloaded demo bookings.

| Step | Expected outcome and observation |
| --- | --- |
| Start signed out | My Trips → Find a flight opened Home with Toronto Pearson to Vancouver, Jan 19, one passenger. Seven fares dropped to six under Refundable only. The 22:30 departure arrived at 01:10 on Jan 20. [Base USD 396 plus tax USD 58.50](../screenshots/android/RC-20261214/inventory/qa19-and-fare.png). Cancellation fee USD 75 until Jan 18, 22:30 Toronto time. |
| Verify access and reprice | Guest saw the itinerary and a sign-in requirement. A signed in through the test profile. The [fresh quote](../screenshots/android/RC-20261214/inventory/qa19-and-quote.png) repeated USD 454.50 with the same cutoff and had Pay disabled without consent. |
| Decline and challenge | A chose the decline fixture. [Decline](../screenshots/android/RC-20261214/recovery/qa19-and-decline.png) cleared selection and acceptance. A chose verification and accepted again. [The verification step](../screenshots/android/RC-20261214/recovery/qa19-and-await-verification.png) stopped the flow. Zero new bookings in each intermediate check. |
| Finish and reconcile | One explicit completion produced [a ticketed and paid receipt](../screenshots/android/RC-20261214/recovery/qa19-and-ticket.png). Booking, airline and e-ticket identifiers are masked. Database join found one distinct key, one ticket, one accepted supplier order and one USD 454.50 capture. |
| Restart and support | Cold launch via Trips returned OK in 4.086 s. [Upcoming](../screenshots/android/RC-20261214/recovery/qa19-and-trips.png) contained the same paid flight. Opened the receipt again. Inline help disclosed that test flights cannot be checked in. The receipt help includes a reference so the evidence uses the [reference-free six-topic page](../screenshots/android/RC-20261214/help/qa19-and-support-topics.png). Refund troubleshooting led back to My Trips. |
| Change account | Explicit logout restored guest Profile. B saw only its sample hotel. [Filtering B to flights](../screenshots/android/RC-20261214/recovery/qa19-and-b-isolation.png) found no matching booking. |


## Stale and current restore comparison

**Dec 15, 04:48–04:54 Toronto.** Rehearsal `mock-9105247f77681c01` on the dedicated integration-20 loopback cluster. These are encrypted local PostgreSQL rehearsals. No available production backup, store credential or real customer record was used. The source database remained authoritative.

| Operation | Expected | Result |
| --- | --- | --- |
| Back up the completed run and restore to a fresh empty target | Ready, no missing bookings or approvals | Ready in 359 ms, no drift or unavailable keys |
| Commit two new test flights in Chromium | Response loss and reauthentication still result in one capture per booking | One different-user isolation case and one same-owner replay passed. Each had one ticket, order and capture |
| Restore the earlier snapshot to a second empty target | Keep the result closed to traffic | The restore returned exit code 2, `LOCAL_RESTORE_NEEDS_REVIEW`, two missing bookings, 19 replayed audit events and no false readiness. The stale target was never served |
| Take a current snapshot and restore into a third empty target | Ready, with all records present | Ready in 386 ms, zero missing bookings, unapplied approvals, drift and unavailable keys |

Read-only comparisons matched counts and row digests across booking state, supplier orders, payment intents, platform refunds and processor refunds. Non-seed totals were 26 booking rows, 22 orders, 22 captures, USD 4,396.63 captured and USD 1,799.00 refunded. No refund remained open and no amount, currency, owner-linked refund or payment-state mismatch appeared. Both the source and the recovered database reported one expiring hold. A separate query confirmed the held flight was the deliberately seeded staff case with payment not started. There were no held or pending bookings outside the seed.

Reproduction uses the [backend backup guide](../../operations/backend-recovery.md#encrypted-backup-and-isolated-restore), the [two synthetic response-loss cases](../../../tests/browser/checkout-reentry.mjs) after the first backup, and a new target for every restore. A stale snapshot must be rejected even if the records it does contain are internally consistent.


## Localized cancellation disclosure

**RC-M19, Dec 15 04:59–05:03 EST.** On the iPhone SE, iOS 18, 1215024 standalone, French (Canada) against the 1215019 local server, the sole new Air Meridian Jan 19 YYZ–YVR trip was listed as issued with USD 454,50. The overnight flight arrived on Jan 20. The receipt and quote accessibility labels showed “USD 7 500 fee until” with the Jan 18 22:30 Toronto deadline. The quote rows showed “Taxe” with USD 75,00 and USD 379,50 to refund. The traveler chose the keep action. The list still showed the issued ticket. This fails the financial disclosure gate even though the arithmetic matches. Screens containing identifiers have been excluded. Repeat after the repair with the same transaction, compare the visible tier, spoken text and money ledger, and only then confirm the synthetic cancellation.

**Dec 15, 05:17–05:19 EST.** Both QA packages were verified and upgraded to 1215026 on the reserved iPhone SE. Standalone, French Canada, same service and ticket. My Trips announced the issued status, both airport codes and the separate Toronto and Vancouver clocks in French. The paid amount was USD 454,50. The terms, live fee and [quotation sheet](../screenshots/ios/RC-20261214/locale/qa26-se-fr-estimate.png) agreed on USD 75,00. The quote displayed USD 379,50 to the original method, the Jan 18, 22:30 Toronto policy deadline, a separate Dec 15, 05:23 quote expiry, Confirm and Keep. The image is from the installed build. No booking reference appears.

Allowed the estimate to expire without a reload. At 05:24 EST, [the warning and Review action](../screenshots/ios/RC-20261214/locale/qa26-se-fr-expired.png) replaced both Confirm and Keep and the former fee lost its active styling. The currency, original deadline and amount stayed in place. Review returned a new expiry of 05:29 with the same USD 75.00 fee and USD 379.50 refund. Keep returned to a ticketed booking. Explicit logout returned to guest Profile.

**Dec 15, 05:25–05:29 EST.** [Shop guest](../screenshots/ios/RC-20261214/locale/qa26-se-es-shop-guest.png), Spanish, 1215026 on the same SE, host route /travel/trips. Signed in as A. My Trips announced the issued Air Meridian flight YYZ–YVR in Spanish. The overnight hours, payment, booking reference copy controls, receipt terms and [estimate](../screenshots/ios/RC-20261214/locale/qa26-se-es-shop-estimate.png) agreed with standalone. The prior read-only check still had just one new flight, one key, one accepted order, one capture and no refund. Confirmed the one synthetic cancellation. First state “Cancelación solicitada” and USD 0,00 returned. Automatic refresh showed [cancelled and refunded](../screenshots/ios/RC-20261214/locale/qa26-se-es-shop-refund.png) without manual reload. The visible amount reads USD 379,50, confirmed by inspecting the original pixels. The spoken combined timeline was still English, tracked separately as RC-M21.

| Source | Captured | Retained fee | Returned to the original method | Difference |
| --- | ---: | ---: | ---: | ---: |
| Android Shop flight, reopened from iOS standalone, cancelled from iOS Shop | USD 454.50 | USD 75.00 | USD 379.50 | USD 0.00 |

The ledger matched one key, one cancelled reservation, one cancelled supplier order, one captured payment and one settled refund. No pending refunds, wrong currency, beneficiary, amount or other mismatch. A partial return leaves the original capture recorded. This is a synthetic cancellation with a fixed fee, not a facility to request arbitrary amounts.

## Estimate expiry while waiting for a booking lock

**RC-B07.** Disposable local PostgreSQL. The fixture uses only the synthetic clock, a local hotel offer and a test login. [The regression](../../../tests/integration/mock-bookings.test.mjs) locks the new booking row, waits for an HTTP cancellation to block on that row, moves the test clock to the quote's exact expiry, then releases the lock. It never changes system time or another cluster. Before the correction, the service used the request's arrival time and returned 202. The same request on API `821df46ac88e924e` returned 409 QUOTE_EXPIRED. It left the estimate unaccepted, the booking confirmed and zero refund rows. Requesting a fresh price, confirming it and reconciling created one processor refund. A previously accepted estimate still replays without another refund.

The [port tests](../../../tests/unit/api/servicing-provider.test.mjs) also reproduced two unsafe currency cases, an invalid date and a cancellation tier expiring as the supplier answered. The service now verifies the currency and deadline and rereads the server clock. Invalid terms cannot produce a stored estimate. Booking previews omit an unverified cancellation tier. Twenty focused tests passed. The API and contract runner passed 786 with three documented conditional skips.

**RC-M21 recheck, 05:35–05:37 EST.** Standalone and Shop were upgraded in place to 1215028, source `mock-6f78eacf27708ed1`. From Spanish Shop's Trips route, signed in as A and filtered to cancelled. The row announced “Air Meridian, Reserva cancelada, Reembolso procesado, YYZ a YVR”. The [reopened receipt](../screenshots/ios/RC-20261214/locale/qa28-se-es-shop-refund.png) announced each reached milestone in Spanish and ended “Reembolsado USD 379,50”. No further cancellation was available. Help was still reachable. This was verified through the device accessibility tree. The check does not claim a listening test on physical hardware. All 190 mobile assertions and static analysis passed, including pending and settled labels at 200% in five languages.

## Restoring the language and privacy rehearsal

**Dec 15, 06:04–06:05 EST.** On integrated-30 the non-seed group had one cancelled flight with USD 379.50 returned, six confirmed hotels and three supplier refusal fixtures. Each refusal had a voided authorization, unavailable supplier, no supplier order, no unfinished operation, no open refund and a case assigned to a synthetic support alias for the correct owner. The one held risk review was a separate seeded booking.

Encrypted backup at 11:05:00 UTC. Restored only to a fresh unserved database in that local cluster. It was ready after 701 ms. No missing bookings or unapplied approvals. Aggregate counts and row digests matched for bookings, orders, payment intents and both refund ledgers. Matching owner and assignment counts on the refusal cases. Zero sessions restored. Ten non-seed records, seven orders, seven captures, USD 1,429.50 captured, USD 379.50 returned, no pending refund and no settlement mismatch. The original service remained available to its separate elapsed session test.

## Integrated interruption and closure recheck

**Dec 15, 06:51–07:16 EST.** Integrated build `mock-8d512c892a2677df` and extracted rehearsal `mock-ca4043b7655eaa9e`, API `e02a32f9a605226c`, discovery enabled. Synthetic travelers only.

- On integrated-36 the browser's accepted submission response was deliberately withheld at 11:52:24 UTC. The authenticated owner returned after a real idle interval at 12:07:34 UTC, signed in, accepted the exact price again and replayed the original key. One ticket, one supplier order and one captured amount. A separate two-account run also cleared a different user's checkouts, saved state and notifications on a delayed two-tab logout.
- On extracted 1215038 the new [language and payment check](../../../tests/browser/cancellation-language.mjs) first required the checkout and receipt panels to be immediately legible with normal system motion. With the earlier CSS the form used the offer preview animation. This time the computed payment controls and receipt remained fully opaque without movement. The browser switched between five languages and checked actual keyboard focus before each action. The 12:11:56 UTC estimate expired at 12:16:56. A replacement was required. Only one cancellation request was sent. Its USD 454.50 original amount less USD 75.00 matched the USD 379.50 credit. No pending refund, supplier state mismatch or currency mismatch in the read-only join.
- The first direct platform command was attempted in a raw mobile build tree without the API dependencies. The required checks were repeated after the offline locked install. The server and contract cases passed. The standalone developer environment, packaged demonstration, and automated Flutter transports use separate fixture state.

## Packaged restart after the original sample expired

**RC-Q18, Dec 15 07:11–07:31 EST.** Installed build 1215038 from the local source archive for `mock-ca4043b7655eaa9e`. The original restart defect rotated an obsolete held flight while retaining its history. The packaged start now initializes missing sample pointers and leaves existing ones alone. The deliberately separate seed and fixture-repair command still replaces an expired example on request. Reservation history was preserved in both runs.

At 07:17 captured the private ordered row digests after the browser cancellation. The three original sample links pointed to their expected bookings. At 07:30 and again at 07:31 used `python3 infra/local/demo.py stop`, `start` and `check` in the extracted Travel directory. The original risk quote was past expiry. On both restarts every digest matched, including owner, versions, statuses, amounts, currencies, refund destination and supplier and payment references. The expired review fixture stayed held without payment. No new reservations or payments appeared.

| Digest set | Before | Restart 1 | Restart 2 |
| --- | ---: | ---: | ---: |
| Original sample links | 3 | 3 | 3 |
| Bookings | 4 | 4 | 4 |
| Orders | 3 | 3 | 3 |
| Payment intents | 3 | 3 | 3 |
| Refunds | 1 | 1 | 1 |
| Mock payment refunds | 1 | 1 | 1 |

Read-only checks ran against the private local database. Only totals are shared. The two browser deadline tests used no payment. The separate [idle return](SECURITY.md#sample-shop-on-idle-return) completed before either restart.


## Browser and Shop on the packaged build

**Dec 15, 07:34–07:38 EST, 1215038, local mock pair, synthetic A.** Using [the browser pairing script](../../../tests/browser/cross-client.mjs) on the extracted service, reviewed Belize City, March 2–4, two guests, Bay View King. The payment remained disabled until accepting USD 316.00. [Chromium receipt at 1440](../screenshots/desktop_web/RC-20261214/recovery/qa38-book-hotel.png). In Shop for iOS 18 on the SE, reauthenticated A and selected the March booking by name and date, separate from the January fixture. Checked the payment, Belize check-in and check-out, confirmation and voucher controls. Booking help opened receipt guidance. The full topic list included the delayed-refund steps and the link back to My Trips.

On the [estimate](../screenshots/ios/RC-20261214/recovery/qa38-se-march-quote.png) the USD 25.00 fee applied until March 1 at 15:00 Belize time. The December estimate had a separate five-minute expiry. **Keep booking** dismissed the sheet. The next review gave a new expiry. Confirmed the second estimate once. The tracker first showed the cancellation request and USD 0.00 refunded. After reconciliation the last step was [settled at USD 291.00](../screenshots/ios/RC-20261214/recovery/qa38-se-march-settled.png). The browser matched the original private identifier and [reopened the cancelled stay](../screenshots/desktop_web/RC-20261214/recovery/qa38-check-hotel.png). No other site was contacted.

Both cancelled bookings on this copy reconciled to their original payment methods. The March stay and the earlier flight had two orders, two captures totalling USD 770.50 and two refunds totalling USD 670.50. The USD 100 difference equals the two quoted fees. Zero unsettled refunds and zero mismatches. The unmodified seeded examples are excluded.

The separate database run `db-suites-20261215T123416Z` used the same source `mock-ca4043b7655eaa9e` in a fresh cluster. It passed 45 backend checks, isolated encrypted recovery, 10 security checks, 5 reviewer cases and the browser privacy journey, then stopped. These tests are separate from independent human review.


## Android and browser payment verification

**RC-M22, RC-M24, RC-W19. Dec 15, 07:40–07:54 EST, 1215038.** Read-only API 36 ARM64 emulator, standalone, new install. The system's recorded first launch time was 12,356 ms. The waiting shell timed out before the first activity draw. Onboarding then appeared. The scoped Android diagnostic counts showed no application-not-responding event, Flutter exceptions, fatal errors or layout failures. Two skipped-frame notices were recorded. The [installation guide](../../operations/internal-demo.md) now separates the launch commands and explains the possible wait.

A guest chose Home → Flights, Jan 19, YYZ–YVR, one passenger. Seven fares became six refundable options. The economy Air Meridian fare arrived Jan 20 after 4 h 40 min. [Fare and fee](../screenshots/android/RC-20261214/recovery/qa38-and-standalone-fare.png) included USD 396 plus USD 58.50 taxes. Signed in at checkout using synthetic A. [Decline](../screenshots/android/RC-20261214/recovery/qa38-and-standalone-decline.png) cleared the selected method and consent. Requesting verification, unchecking consent and choosing a different method ended the challenge, but the [old message remained](../screenshots/android/RC-20261214/recovery/qa38-and-verify-obsolete.png). Both negative cases left zero new flight bookings, payments and orders for A or B. A new verification still required a separate submission and a completion tap.

At 07:50, submitted the test verification once. The Android receipt changed from authorized with issuance pending to paid and issued, in that order. The owner’s [masked browser receipt](../screenshots/desktop_web/RC-20261214/recovery/qa38-check-flight.png) matched the exact reference. The browser check opened the airline topic and found no active check-in link. The paired ledger showed one distinct attempt, one ticketed flight, one accepted order and one USD 454.50 capture. No reference, personal fields or live card credentials were published.

The [mobile tests](../../../apps/mobile/test/features/checkout/checkout_states_test.dart) reproduced three stale notices. The [browser cases](../../../apps/web/src/features/checkout/checkout-form.test.tsx) reproduced a mismatched payment choice, stale instructions and a previous verification still applied on a new quote. The [local browser rehearsal](../../../tests/browser/payment-verification.mjs) also detected the wrong choice on the first challenge. The clients clear obsolete instructions only when leaving that method. Browser verification is reset for new quotes, and only one focused challenge instruction is shown. The 178 Flutter checkout and conflict tests and 97 web checkout tests passed. Static analysis and web type checking passed. Repeating on the replacement package.


### Verification method repeat

**1215040, `mock-e09dd839e8e5f9d1`, Dec 15 08:03–08:08 EST.** Using the built package websites, Chromium at 320 × 568 and 1440 × 900 with separate newly registered test owners attempted a decline, requested verification, switched to approval without accepting, requested verification again, then completed it after accepting the price. [The check](../../../tests/browser/payment-verification.mjs) verified the actual HTTP refusals, selected method, focused single explanation, consent reset, identical attempt key and absence of a booking through each declined and uncompleted request. Each final ticket had one capture and one accepted order. The read-only aggregate was two paid, ticketed flights for USD 909.00, no surplus orders or mismatches.

On the Android emulator upgraded from the previous rehearsal, standalone cold starts took 6.002 and 4.264 s. Both Shop cold launches on its Trips link took 4.459 and 3.568 s. No shell timeouts. From guest Home the previous flight was quoted again, then signed in using synthetic A. The former [obsolete instruction](../screenshots/android/RC-20261214/recovery/qa38-and-verify-obsolete.png) is absent after [withdrawal and method change](../screenshots/android/RC-20261214/recovery/qa40-and-verify-switch.png). The consent box stayed clear and Pay remained unavailable. A and B had zero new bookings, orders or charges. The two test flights in the separate group above belonged to fresh browser accounts.


The same 1215040 standalone Android test restarted the mock challenge without completing it. [Before the cutoff](../screenshots/android/RC-20261214/recovery/qa40-and-verifying.png) the user still needed to complete verification. The only overnight quote for the paired synthetic A ended at 08:21:25.673 Toronto time. The query at 08:11 found no associated booking.


## Quote expiry during payment verification on build 1215041

Standalone iOS app, iPhone SE 3, synthetic B, Air Meridian USD 454.50, run by the replacement operator.

The final quote was issued at 17:23:41 EST and expired at 17:38. **Test payment with verification** was chosen and consent ticked. Pay at 17:23:56 returned 402 and the app showed [Complete mock payment verification to continue](../screenshots/ios/RC-20261214/e2e-41/07-se-standalone-B-verification-pending.png). The challenge was then left untouched, with no device requests until 17:39:41.

After expiry, the privacy cover hid the checkout, and **Continue** required signing in again. After sign-in, the app requested a new quote (expiring 17:54). The old challenge was gone, the payment method had reset to the default, consent was unticked, and **Pay** was disabled until a fresh approval ([screenshot](../screenshots/ios/RC-20261214/e2e-41/09-se-standalone-B-fresh-approval.png)).

A read-only query found no booking created after 17:20. Payment intents exist only per booking, so there was no authorization, capture or supplier order.

Gap: the app shows the new expiry time but no explicit message that the earlier quote expired. The total was unchanged, so the changed-total approval path was not exercised here; it is covered by the browser checkout re-entry and reprice suites.

The first attempt (17:07) is excluded: the user completed the challenge at 17:17:56, inside the quote window. That produced exactly one ticketed booking `446e9006…` with one USD 454.50 capture, which is the expected result for a completed challenge.

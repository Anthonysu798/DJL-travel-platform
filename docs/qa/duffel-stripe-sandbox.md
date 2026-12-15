# Duffel and Stripe website verification

Local session on 12 December 2026, Toronto time. Task LIVE.1 remains blocked for production. This verifies the local sandbox only.

The final source fingerprint was `mock-7e88a82691e418f1`. The build tool always prefixes local fingerprints with `mock-`. The running API selected Duffel and Stripe in sandbox mode, with synthetic identity and keys. PostgreSQL 16 used the separate `djl_mock_sandbox` database. No live keys, payments, tickets or public webhooks were used. The system clock was unpinned. Searches used 17 January 2027, 35 days from the UTC date of the test.

## Browser and worker

1. In Chromium, sign in as synthetic Traveler A, open a Vancouver to Calgary one-way economy flight, check the final price, fill in synthetic adult details and use Stripe's documented success test card. Expect a new quote, one accepted booking per purchase, supplier confirmation and capture. The first integrated attempt exposed a delay in Stripe metadata search. The test hold was canceled, and the original test record remains in recovery with no supplier order.
2. After migration 036, repeat checkout with the stored intent reference and an independent worker. The development build and built site each produced one ticketed test booking, accepted supplier order, confirmation and captured payment. Verified using booking states only. The API source fingerprint was `05ac10b167e8a5fe`. The browser payment run preceded the last home-only change to country counts, stop labels and card layout. A cold-worker regression test now rejects metadata search on that path.
3. On the final build, the in-app browser followed the Vancouver to Calgary fare to a flight result and itinerary with the final-price action. The [homepage](screenshots/web/LIVE.1/duffel-home.png) showed six fare cards and five photographed destinations in five countries. The [car rate page](screenshots/web/LIVE.1/duffel-car-rates.png) showed seven supplier rates for the explicit test location, zero at Calgary, and no booking action. Home, flights and rates also fit a 390-pixel browser viewport. This is web evidence only.
4. Duffel Stays returned HTTP 403 for a London search. Hotel navigation is disabled in this profile. The local hotel route redirected. The test location is disallowed outside sandbox, and rates are separate from bookable offers. Enable Stays in the account before rebuilding and testing the hotel flow.

## Check results

- Both Next.js builds succeeded. Traveler, staff and API readiness returned HTTP 200. No configured private key was found in either site's static assets.
- API tests passed 696, skipping the opt-in external test. Traveler tests passed 653 and staff tests passed 435. Contract generation and drift checks passed.
- Isolated PostgreSQL checks passed 25 booking tests, encrypted restore and four seed checks.
- Stripe sandbox passed 18 checks with one outage simulation skipped. Duffel sandbox passed 12 checks, including create and cancel. Four checks lacked fixtures or webhook support for outage, ambiguous response, refusal and webhook verification.
- No public webhook delivery test, native journey or independent production review was run. The separate production requirements in PRD.json still apply. See [the sandbox runbook](../operations/switching-modes.md).

## Pay-at-counter follow-up · 12 December 2026

This run supersedes the comparison-only car result above. Contract 1.2.8, migration 037, fingerprint `mock-77f721f98944380b`. The local API used Duffel test mode, Stripe test mode and an isolated PostgreSQL database. The real-time device clock was unpinned. Driver and contact details were synthetic. No customer data, payment tokens or supplier references are included here.

| Check | Expected and observed | Result |
|---|---|---|
| LIVE.1 API, Traveler B and separate Traveler A | Search the test location, quote a postpaid rate, deny a different traveler and an altered total, confirm, replay the same claim, list, deny another traveler's cancellation and cancel as owner. The API returned 404 for other-owner actions and 409 for an altered amount. Replay returned the same reservation. | Pass |
| LIVE.1 Chromium, Traveler A | Search via Try Duffel Test Drive, review the final quote for a 30-year-old synthetic Canadian driver, accept the terms, reserve and cancel through My trips. The supplier confirmed and then canceled the booking. | Pass |
| LIVE.1 Android, Traveler B | Pixel 9 Pro emulator, Android 16 API 36. Open Cars, use Duffel Test Drive, get a final quote, enter synthetic details, accept the total, reserve and return through My Trips to cancel. The reservation showed a supplier confirmation and then cancelled status. An in-app flight search subsequently opened fare details, a final quote and a native Stripe card field. No Android card payment was submitted. | Pass |
| LIVE.1 Android, signed out | Computer Use on the Pixel screen mirror opened Cars and Try Duffel Test Drive. Seven rates were visible and the user was prompted to sign in. No guest could reserve. See [Android rates](screenshots/android/LIVE.1/duffel-rates.png). | Pass |
| LIVE.1 Duffel Stays | Expected accommodation inventory. A fresh London search returned HTTP 403 with the account feature disabled. Obtain Stays access, then enable the flag and verify the supplier's stay quote, order and cancellation. | Blocked |
| LIVE.1 prepaid or guarantee rental | Duffel rejected balance payment on a prepaid test rate. These require a separate Duffel card flow. No Stripe charge is made for a pay-at-counter reservation. | Unverified |

The Android device runner is [duffel_sandbox_test.dart](../../apps/mobile/integration_test/duffel_sandbox_test.dart). The latest run passed in 24 seconds, including the search tab startup fix. The first run had lost focus near consent. The form was changed to preserve field state on scroll. A separate regression test reproduced negative tab widths at startup and passed after the fix.

The API suite passed 699 checks with one opt-in external test skipped. Web passed 653. Gateway policy passed eight. Flutter analysis was clean, 183 targeted mobile regressions passed, and three focused layout checks passed after the zero-width and first-frame fixes. The sandbox database contained six canceled rental records, no active rental and one unused quote. No iOS or production claim is made.

The final [Android Explore screen](screenshots/android/LIVE.1/duffel-explore.png) was captured after a cold start. The regular ARM64 sandbox APK was restored after the native test. Private provider keys were absent from both sites’ static assets and the APK.

## iOS sandbox journey and mobile redesign · 14 December 2026

Build fingerprint `mock-ea24c8fac7c9a22c` (the tool always prefixes local builds with `mock-`). The local API used Duffel test mode, Stripe test mode and the isolated `djl_mock_sandbox` database. The device clock was not pinned. All traveler and driver details were synthetic. No customer data, payment tokens or supplier references are recorded here.

| Check | Expected and observed | Result |
|---|---|---|
| LIVE.1 iOS, Traveler B | iPhone 17 Pro Max simulator, iOS 26.5, runner [duffel_sandbox_test.dart](../../apps/mobile/integration_test/duffel_sandbox_test.dart) with `DJL_PROVIDER_SANDBOX=true`. Steps: Cars, then Try Duffel Test Drive, Check final price, synthetic driver, consent, Reserve car, supplier confirmation, then My Trips, My car reservations, cancel (status cancelled), then a flight search, fare details, and the native Stripe card field. No card was submitted. Passed in 73 seconds. The runner now centres each target before tapping. The first attempt aimed at "Check final price" while the app bar covered it. | Pass |
| Duffel contract, live test mode | `DJL_CONTRACT_LIVE=travel:duffel node --test tests/contract/ports/live-adapters.test.mjs`: 12 pass, 0 fail, 5 skipped. Test mode cannot produce outage, lost response or refusal, so those run against the fake server only (`tests/contract/ports/duffel-failure-modes.test.mjs`, 13 tests). The webhook checks need a Duffel test webhook secret. | Pass, with 5 skipped as described |
| Duffel Stays | `GET /v1/hotels` returns `NOT_SUPPORTED`. The mobile Hotels tab now shows in sandbox, and results show "Hotel inventory isn't enabled on this test account yet." | Blocked on Duffel account access |
| Prepaid or guarantee rental | Needs Duffel's card flow, which Duffel must enable. See [duffel-prepaid-rentals.md](../integrations/duffel-prepaid-rentals.md). | Blocked on Duffel account access |

Mobile suite on the same tree: `flutter analyze lib test` was clean, and `flutter test` passed 5,660 of 5,660, including regenerated goldens for the compact type scale and the redesigned Cars, Hotels, My Trips and Account screens. API `npm test` passed 703 with 3 skipped. No public webhook delivery was tested, because that needs a forwarding tunnel, which requires separate approval. No production claim is made.

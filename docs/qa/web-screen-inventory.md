# Web and staff screen inventory

This index covers the traveler web and staff web portions of QA-UI.2. The primary route inventory follows the Next.js route files in `apps/web/src/app` and `apps/staff/src/app/staff`, and the [staff permission matrix](../../PRD.json). The JSON gateway and the staff root redirect have no standalone visual surface.

## Existing traveler coverage

These are preserved captures from running applications. The 390, 768 and 1440 columns use actual Chromium viewports at those widths. The [responsive browser run](lead-runs.md), [independent evidence](independent-evidence.md) and [privacy run](web-privacy.md) record fixture details and methods.

| Primary screen or state | 390 CSS px | 768 CSS px | 1440 CSS px |
| --- | --- | --- | --- |
| Home and hotel search | [Home](screenshots/mobile_web/layout-390/home.png) | [Home](screenshots/desktop_web/layout-768/home.png) | [Home](screenshots/desktop_web/layout-1440/home.png) |
| Hotel results | [Results](screenshots/mobile_web/layout-390/results.png) | [Results](screenshots/desktop_web/layout-768/results.png) | [Results](screenshots/desktop_web/layout-1440/results.png) |
| Hotel room, prices and policies | [Room](screenshots/mobile_web/layout-390/room.png) | [Room](screenshots/desktop_web/layout-768/room.png) | [Room](screenshots/desktop_web/layout-1440/room.png) |
| Empty hotel search | [Empty](screenshots/mobile_web/layout-390/empty.png) | [Empty](screenshots/desktop_web/layout-768/empty.png) | [Empty](screenshots/desktop_web/layout-1440/empty.png) |
| Flight search and ambiguous airport | [Airport choice](screenshots/mobile_web/layout-390/airport-choice.png) | [Airport choice](screenshots/desktop_web/layout-768/airport-choice.png) | [Airport choice](screenshots/desktop_web/layout-1440/airport-choice.png) |
| Round-trip results | [Results](screenshots/mobile_web/layout-390/round-trip.png) | [Results](screenshots/desktop_web/layout-768/round-trip.png) | [Results](screenshots/desktop_web/layout-1440/round-trip.png) |
| Flight fare and itinerary | [Fare](screenshots/mobile_web/layout-390/flight-fare.png) | [Fare](screenshots/desktop_web/layout-768/flight-fare.png) | [Fare](screenshots/desktop_web/layout-1440/flight-fare.png) |
| Unavailable return and recovery | [Return unavailable](screenshots/mobile_web/layout-390/return-unavailable.png) | [Return unavailable](screenshots/desktop_web/layout-768/return-unavailable.png) | [Return unavailable](screenshots/desktop_web/layout-1440/return-unavailable.png) |

Existing exception evidence includes [changed hotel quote](screenshots/mobile_web/CU03/changed-quote-390.png), [sold out](screenshots/mobile_web/CU03/sold-out-390.png), [inaccessible image fallback](screenshots/desktop_web/integrated-final/image-unavailable.png), [expired flight quote](screenshots/desktop_web/integrated-final/expired-flight-quote.png), [lost purchase response](screenshots/desktop_web/integrated-final/lost-purchase-response.png), [restored checkout](screenshots/desktop_web/integrated-final/restored-checkout.png), [declined payment at 150% text](screenshots/mobile_web/web-privacy/declined-large-text.png), [generic client error](screenshots/mobile_web/web-privacy/recovered-error-boundary.png), [foreign receipt denied](screenshots/mobile_web/web-privacy/foreign-receipt-denied.png), and [ticketed flight receipt status](screenshots/desktop_web/CU02/ticketed.png). These exception captures are from the reported viewport and are not duplicated at the other widths.

## Existing staff outcomes

The [independent staff run](screenshots/staff_web/independent-final/) exercises decisions and their resulting states. The [integration staff run](screenshots/staff_web/integrated-final/) independently covers the same controls at 1280 CSS px. The index reuses these action outcomes at their recorded width.

- Support and manager. [Contact re-masked](screenshots/staff_web/CU09/contact-remasked.png), [former assignment denied](screenshots/staff_web/integrated-final/assignment-denied.png), [refund request sent](screenshots/staff_web/integrated-final/refund-requested.png).
- Risk analyst. [Manager denied](screenshots/staff_web/CU05/manager-denied.png), [release recorded](screenshots/staff_web/integrated-final/risk-released.png), [expired hold recovery](screenshots/staff_web/CU05/expired-hold-recovery.png).
- Finance. [Requester denied](screenshots/staff_web/integrated-final/refund-denied.png), [stale approval denied](screenshots/staff_web/integrated-final/stale-refund-denied.png), [expired step-up](screenshots/staff_web/integrated-final/step-up-expired.png), [worker review](screenshots/staff_web/integrated-final/refund-worker-review.png), [refund settled](screenshots/staff_web/integrated-final/refund-settled.png).
- Administration and audit. [Self-approval hidden](screenshots/staff_web/integrated-final/self-approval-hidden.png), [grant approved](screenshots/staff_web/integrated-final/grant-approved.png), [session revoked](screenshots/staff_web/integrated-final/session-revoked.png), [audit filtered](screenshots/staff_web/integrated-final/audit-filter.png).

Existing staff action captures show only masked contact information, with synthetic fixture references visible in some older images. The supplementary captures mask references as well as personal and credential fields.


## Supplementary route captures

The audit added 37 traveler and 53 staff images in Chromium. The traveler coverage run used disposable source snapshot `mock-e3a3762c3f0d33af` with web `301f2ae4ba548660`, staff `b635aaeb3912f52d`, API `6041c0ca3a0d2ba7`, and contract `ee002f3c8c450387`. Selected public search states were recaptured during investigation of the focus correction. The staff captures used the same staff, API and contract components throughout. The viewport height was 900 CSS px and long forms use full-page captures.

The browser ran on 4 December 2026 in a disposable loopback Next.js and PostgreSQL stack using the local wall clock, reduced motion, and synthetic identities. Traveler B gave and withdrew account consent, purchased a refundable hotel booking, reviewed the quoted fee, and observed the original-tender refund. Staff roles used isolated Chromium contexts with CTAP2 platform authenticator emulation. Only synthetic enrollment, refund request creation and grant request creation were needed for the new captures. Decision outcomes are in the existing integration and independent runs.

### Traveler

| Screen or action | 390 CSS px | 768 CSS px | 1440 CSS px |
| --- | --- | --- | --- |
| Traveler sign-in | [View](screenshots/mobile_web/screen-inventory-390/sign-in.png) | [View](screenshots/desktop_web/screen-inventory-768/sign-in.png) | [View](screenshots/desktop_web/screen-inventory-1440/sign-in.png) |
| Saved traveler details and recorded consent | [View](screenshots/mobile_web/screen-inventory-390/account-consent.png) | [View](screenshots/desktop_web/screen-inventory-768/account-consent.png) | [View](screenshots/desktop_web/screen-inventory-1440/account-consent.png) |
| Withdrawn consent | [View](screenshots/mobile_web/screen-inventory-390/account-consent-withdrawn.png) | — | — |
| Travel support | [View](screenshots/mobile_web/screen-inventory-390/support.png) | [View](screenshots/desktop_web/screen-inventory-768/support.png) | [View](screenshots/desktop_web/screen-inventory-1440/support.png) |
| Delayed hotel search feedback | [View](screenshots/mobile_web/screen-inventory-390/delayed-hotel-search.png) | [View](screenshots/desktop_web/screen-inventory-768/delayed-hotel-search.png) | [View](screenshots/desktop_web/screen-inventory-1440/delayed-hotel-search.png) |
| Hotel results sorted by price | [View](screenshots/mobile_web/screen-inventory-390/hotel-results-sorted.png) | [View](screenshots/desktop_web/screen-inventory-768/hotel-results-sorted.png) | [View](screenshots/desktop_web/screen-inventory-1440/hotel-results-sorted.png) |
| One-way flights filtered to nonstop | [View](screenshots/mobile_web/screen-inventory-390/filtered-one-way-flights.png) | [View](screenshots/desktop_web/screen-inventory-768/filtered-one-way-flights.png) | [View](screenshots/desktop_web/screen-inventory-1440/filtered-one-way-flights.png) |
| Checkout before quote | [View](screenshots/mobile_web/screen-inventory-390/checkout-before-quote.png) | [View](screenshots/desktop_web/screen-inventory-768/checkout-before-quote.png) | [View](screenshots/desktop_web/screen-inventory-1440/checkout-before-quote.png) |
| Checkout final quote and payment | [View](screenshots/mobile_web/screen-inventory-390/checkout-final-quote.png) | [View](screenshots/desktop_web/screen-inventory-768/checkout-final-quote.png) | [View](screenshots/desktop_web/screen-inventory-1440/checkout-final-quote.png) |
| My trips | [View](screenshots/mobile_web/screen-inventory-390/my-trips.png) | [View](screenshots/desktop_web/screen-inventory-768/my-trips.png) | [View](screenshots/desktop_web/screen-inventory-1440/my-trips.png) |
| Confirmed hotel receipt | [View](screenshots/mobile_web/screen-inventory-390/confirmed-receipt.png) | [View](screenshots/desktop_web/screen-inventory-768/confirmed-receipt.png) | [View](screenshots/desktop_web/screen-inventory-1440/confirmed-receipt.png) |
| Cancellation quote | [View](screenshots/mobile_web/screen-inventory-390/cancellation-quote.png) | [View](screenshots/desktop_web/screen-inventory-768/cancellation-quote.png) | [View](screenshots/desktop_web/screen-inventory-1440/cancellation-quote.png) |
| Cancelled and refunded receipt | [View](screenshots/mobile_web/screen-inventory-390/refunded-receipt.png) | [View](screenshots/desktop_web/screen-inventory-768/refunded-receipt.png) | [View](screenshots/desktop_web/screen-inventory-1440/refunded-receipt.png) |

### Staff

| Screen or action | 390 CSS px | 768 CSS px | 1440 CSS px |
| --- | --- | --- | --- |
| Staff sign-in | [View](screenshots/staff_web/screen-inventory-390/sign-in.png) | [View](screenshots/staff_web/screen-inventory-768/sign-in.png) | [View](screenshots/staff_web/screen-inventory-1440/sign-in.png) |
| Passkey enrollment form | [View](screenshots/staff_web/screen-inventory-390/passkey-enrollment.png) | [View](screenshots/staff_web/screen-inventory-768/passkey-enrollment.png) | [View](screenshots/staff_web/screen-inventory-1440/passkey-enrollment.png) |
| Support workspace | [View](screenshots/staff_web/screen-inventory-390/workspace-support.png) | [View](screenshots/staff_web/screen-inventory-768/workspace-support.png) | [View](screenshots/staff_web/screen-inventory-1440/workspace-support.png) |
| Cases queue | [View](screenshots/staff_web/screen-inventory-390/case-queue.png) | [View](screenshots/staff_web/screen-inventory-768/case-queue.png) | [View](screenshots/staff_web/screen-inventory-1440/case-queue.png) |
| Masked case and note form | [View](screenshots/staff_web/screen-inventory-390/masked-case-note-action.png) | [View](screenshots/staff_web/screen-inventory-768/masked-case-note-action.png) | [View](screenshots/staff_web/screen-inventory-1440/masked-case-note-action.png) |
| Masked reveal consent | [View](screenshots/staff_web/screen-inventory-390/masked-reveal-consent.png) | [View](screenshots/staff_web/screen-inventory-768/masked-reveal-consent.png) | [View](screenshots/staff_web/screen-inventory-1440/masked-reveal-consent.png) |
| Manager assignment form | [View](screenshots/staff_web/screen-inventory-390/case-reassignment-action.png) | [View](screenshots/staff_web/screen-inventory-768/case-reassignment-action.png) | [View](screenshots/staff_web/screen-inventory-1440/case-reassignment-action.png) |
| Support refund request form | [View](screenshots/staff_web/screen-inventory-390/refund-request-action.png) | [View](screenshots/staff_web/screen-inventory-768/refund-request-action.png) | [View](screenshots/staff_web/screen-inventory-1440/refund-request-action.png) |
| Risk queue | [View](screenshots/staff_web/screen-inventory-390/risk-queue.png) | [View](screenshots/staff_web/screen-inventory-768/risk-queue.png) | [View](screenshots/staff_web/screen-inventory-1440/risk-queue.png) |
| Risk disposition form | [View](screenshots/staff_web/screen-inventory-390/risk-decision-action.png) | [View](screenshots/staff_web/screen-inventory-768/risk-decision-action.png) | [View](screenshots/staff_web/screen-inventory-1440/risk-decision-action.png) |
| Manager risk denial | [View](screenshots/staff_web/screen-inventory-390/manager-risk-denial.png) | [View](screenshots/staff_web/screen-inventory-768/manager-risk-denial.png) | — |
| Finance refunds queue | [View](screenshots/staff_web/screen-inventory-390/refund-queue.png) | [View](screenshots/staff_web/screen-inventory-768/refund-queue.png) | [View](screenshots/staff_web/screen-inventory-1440/refund-queue.png) |
| Refund settlement and decision form | [View](screenshots/staff_web/screen-inventory-390/refund-decision-action.png) | [View](screenshots/staff_web/screen-inventory-768/refund-decision-action.png) | [View](screenshots/staff_web/screen-inventory-1440/refund-decision-action.png) |
| Access queue and invitation form | [View](screenshots/staff_web/screen-inventory-390/access-queue-invite.png) | [View](screenshots/staff_web/screen-inventory-768/access-queue-invite.png) | [View](screenshots/staff_web/screen-inventory-1440/access-queue-invite.png) |
| Staff account and grant request | [View](screenshots/staff_web/screen-inventory-390/grant-request-action.png) | [View](screenshots/staff_web/screen-inventory-768/grant-request-action.png) | [View](screenshots/staff_web/screen-inventory-1440/grant-request-action.png) |
| Independent access-approval form | [View](screenshots/staff_web/screen-inventory-390/independent-grant-approval-action.png) | [View](screenshots/staff_web/screen-inventory-768/independent-grant-approval-action.png) | [View](screenshots/staff_web/screen-inventory-1440/independent-grant-approval-action.png) |
| Audit queue | [View](screenshots/staff_web/screen-inventory-390/audit-queue.png) | [View](screenshots/staff_web/screen-inventory-768/audit-queue.png) | [View](screenshots/staff_web/screen-inventory-1440/audit-queue.png) |
| Audit record | [View](screenshots/staff_web/screen-inventory-390/audit-detail.png) | [View](screenshots/staff_web/screen-inventory-768/audit-detail.png) | [View](screenshots/staff_web/screen-inventory-1440/audit-detail.png) |

## Interaction and accessibility

- The browser showed loading feedback while the test paused the real hotel response. Releasing it returned the live mock results. The hotel sort ordered the visible fixture totals, the empty query produced a useful empty state, and the one-way flight filter showed only nonstop results. Search queries retained dates and occupancy when returning from detail. Supported date and fare behavior around the DST boundary is in the existing flight listings and detail evidence.
- Keyboard Tab reached both skip links with an outline. The browser accessibility trees exposed the traveler account heading, account chooser, sign-in button, checkout quote and payment controls, and the staff heading, alias textbox, passkey action, case note and action heading. This checks Chromium's accessible roles and names. It does not substitute for spoken feedback.
- No horizontal overflow occurred in the 90 new route and state captures at their reported widths. Reduced-motion mode left hero imagery still. The [150% checkout evidence](web-privacy.md) documents decline messaging and a visible focus target with the name and email fields masked.
- The [shared palette verifier](../../packages/design-tokens/verify.py) passed. It calculated 17.17:1 for body text against paper, 6.78:1 for secondary text, 7.10:1 for errors, 8.11:1 for the focus outline against paper and 12.46:1 for accent text.
- Spoken VoiceOver or another real desktop screen-reader session remains open. The host VoiceOver application is shared with other work and could not be isolated to these Chromium profiles. Other browser engines and release-platform native coverage remain outside this index. The [native specialist evidence](mobile-specialist.md) and [independent evidence](independent-evidence.md) report device coverage separately.

### Keyboard Back after native sort and filter

The initial keyboard test reproduced a lost focus target after native form sorting. Dates, passengers or guests, and search filters survived. The corrected traveler build records only the public offer path in the tab until focus is restored. It omits the query values and clears the marker on sign-out.

The [keyboard regression test](../../tests/browser/focus-after-filter.mjs) passed six cases on compiled snapshot `mock-e261d8803d6a4103` with traveler web `3bc63656bc3607af`, staff `b635aaeb3912f52d`, API `6041c0ca3a0d2ba7`, and contract `ee002f3c8c450387`. It pressed Apply with the keyboard, opened the selected result with Enter, and used browser history Back. The exact link regained focus with an in-viewport outline while the original filter, dates and occupancy stayed selected.

| Keyboard outcome | 390 CSS px | 768 CSS px | 1440 CSS px |
| --- | --- | --- | --- |
| Return to the selected hotel after price sort | [View](screenshots/mobile_web/screen-inventory-390/hotels-keyboard-back.png) | [View](screenshots/desktop_web/screen-inventory-768/hotels-keyboard-back.png) | [View](screenshots/desktop_web/screen-inventory-1440/hotels-keyboard-back.png) |
| Return to a nonstop flight after stops filter and duration sort | [View](screenshots/mobile_web/screen-inventory-390/flights-keyboard-back.png) | [View](screenshots/desktop_web/screen-inventory-768/flights-keyboard-back.png) | [View](screenshots/desktop_web/screen-inventory-1440/flights-keyboard-back.png) |

### Staff refund form at 150% text

On staff `a64c264f0a857175`, the narrow header pushed Sign out beyond the 390 px viewport and expanded the document to 406 px. The small-screen header now lets the wordmark shrink or wrap, keeps the compass icon intact and reserves space for Sign out. No staff authorization or action behavior was changed.

The isolated production rebuild `mock-f03f9839762c49b2` with staff `5e270bca0ea48291`, API `b5212d3cadca335c`, and contract `ee002f3c8c450387` passed at 390, 768 and 1440 CSS px with a 150% root font size. The support case and refund form stayed within the viewport. Tab moved from Refund amount to Reason for the refund and displayed its outline at each width. The narrow Sign out button fits in the viewport. At 768 px, the enlarged Workspace label reaches the sidebar divider and remains fully readable.

- [Staff refund at 150%, 390 px](screenshots/staff_web/screen-inventory-390/refund-request-150percent-text.png)
- [Staff refund at 150%, 768 px](screenshots/staff_web/screen-inventory-768/refund-request-150percent-text.png)
- [Staff refund at 150%, 1440 px](screenshots/staff_web/screen-inventory-1440/refund-request-150percent-text.png)

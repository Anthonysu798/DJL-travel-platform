# Duffel prepaid and guarantee car rentals: implementation plan

Status: plan only, researched 2026-12-13. No code changed. Nothing below is verified against a live Duffel sandbox; items marked **Unverified** need a spike first.

## Findings

| Topic | Finding | Source |
|---|---|---|
| Payment types | `postpaid`: pay at counter, no card. `guarantee`: pay at counter, card details required to reserve, nothing charged at booking, late-cancel or no-show penalty possible. `prepaid`: paid in full at booking, usually non-refundable or cancellable for a penalty. | [Getting started with Cars](https://duffel.com/docs/guides/getting-started-with-cars) |
| Booking request | `POST /cars/bookings` takes `quote_id`, `driver`, optional `payment`, `metadata`. The documented `payment` example is `{method: "card", three_d_secure_session_id}`. No other method is listed, and per-type requirements are not documented. `payment_type` is read from the quote and booking, it is not a request field. | [Cars bookings](https://duffel.com/docs/api/v2/cars-bookings), [create booking](https://duffel.com/docs/api/cars-bookings/cars-create-booking), [Cars quotes](https://duffel.com/docs/api/v2/cars-quotes) |
| Card capture | Duffel's `DuffelCardForm` (`@duffel/components` >= 3.7.22) renders a PCI-compliant form hosted by Duffel and returns a card ID. Card data "never touches your servers". Intents: `to-create-card-for-temporary-use`, `to-save-card`, `to-use-saved-card`. Temporary card IDs last 25 minutes. | [Card form + 3DS](https://duffel.com/docs/guides/card-form-component-with-3dsecure), [Paying with customer cards](https://duffel.com/docs/guides/paying-with-customer-cards) |
| Client key | The form and the 3DS helper need a component client key. It is created server-side and is "safe to use client-side". The endpoint page was not fetchable, so the request shape is **Unverified**. | same |
| 3DS | `createThreeDSecureSession(clientKey, cardId, resourceId, services, cardholderPresent)` (backed by `POST /payments/three_d_secure_sessions` with `card_id`, `resource_id`, `services`, `exception`). Use the session only when its status is `ready_for_payment`. `challenge_required` opens a modal. `failed` and `expired` mean do not pay. | [3DS session API](https://duffel.com/docs/api/v2/threedsecuresession) |
| Duffel holds no funds for cards | For card payment "the Traveller's card details are passed to the travel supplier, and Duffel doesn't move funds. The supplier is the Merchant of Record." The guide lists Flights and Stays only, not Cars. | [Choosing a payment method](https://duffel.com/docs/guides/collecting-and-making-payments) |
| Balance | Documented for Flights and Stays; for Stays only rates paid at checkout are bookable. Cars is not listed. This matches the observed rejection of a balance payment on a prepaid test rate. | same |
| Approval | Card payments need Duffel approval, requested through dashboard support. | [Paying with customer cards](https://duffel.com/docs/guides/paying-with-customer-cards) |
| PCI | Duffel is PCI DSS Level 1. Using their components keeps card data off DJL servers, which reduces obligations (typically SAQ A class). Calling `POST https://api.duffel.cards/payments/cards` directly is restricted to PCI-compliant customers and needs a bearer access token. | [Cards API](https://duffel.com/docs/api/v2/card) |
| Test mode | Test cards (3DS challenge `4242 4242 4242 4242`, challenge code `111-111`; no challenge `4111 1101 1663 8870`) are documented only for Duffel Airways and Duffel Hotel Group, "other suppliers won't run these scenarios". Test Drive (cars) advertises successful bookings for all payment types and a `payment_declined` scenario selected by car name, but names no cards. | [Paying with customer cards](https://duffel.com/docs/guides/paying-with-customer-cards), [Test Drive](https://duffel.com/docs/guides/testing-your-cars-integration-with-duffel-test-drive) |
| Fraud | Opt-in preview returns 422 `fraud_error` / `high_fraud_risk` on cars bookings. Final, never retry. The example also sends `x-duffel-device-ip` and `x-duffel-device-user-agent`. | [Cars bookings](https://duffel.com/docs/api/v2/cars-bookings) |
| Cancel | `POST /cars/bookings/{id}/actions/cancel`. Prepaid refund rules and refund path are not documented. | [create booking](https://duffel.com/docs/api/cars-bookings/cars-create-booking) |
| Flutter | No Flutter component. Only web (`@duffel/components`) and React Native (`@duffel/react-native-components-card-form`). | [card form guide](https://duffel.com/docs/guides/card-form-component-with-3dsecure) |

Not found in public docs: any explicit statement that cars use the card component + 3DS flow, what `resource_id` is for a car quote, and what Duffel Test Drive does with test cards. The booking example (`method: card` + 3DS session) is the only evidence, so the flow is inferred. **Unverified.**

## Recommendation

Use Duffel's card flow as the payment rail for prepaid and guarantee rates, with the card captured by Duffel's hosted form on both web and mobile. Do not route these through Stripe.

- **Prepaid:** the supplier charges the traveler's card at booking through Duffel. DJL never charges Stripe, so there is no Stripe PaymentIntent and no DJL refund to the card. Charging via Stripe and paying Duffel by balance is a dead end (balance rejected for cars prepaid).
- **Guarantee:** same card flow, but no charge. It is only a card on file with the supplier. It must be presented as "nothing charged now" like today's pay-at-counter copy.
- **Web:** `DuffelCardForm` inside the existing reserve step, then `createThreeDSecureSession`.
- **Mobile (iOS/Android):** a hosted checkout page rendered in a platform web view (`webview_flutter` or `flutter_inappwebview`), served from a DJL-controlled origin, running the same Duffel form and 3DS modal, returning only `{cardId, threeDSecureSessionId}` to Flutter through a JS channel. Card fields stay inside Duffel's iframe. Do not call `api.duffel.cards` from Dart: it needs a bearer access token, which must never ship in an app. Do not use the RN package. Alternatively ask Duffel whether a client-key-authenticated card endpoint exists.
- If Duffel declines to enable cards for Cars, prepaid and guarantee stay comparison only, as today.

## Steps by layer

### Contracts (`packages/contracts`)
1. Add `paymentType` (`postpaid | guarantee | prepaid`) to the rental quote model, with the exact total, currency and a quote version already in the model.
2. New operation: create a card-session for a quote. Response is `{clientKey, expiresAt}`, scoped to this quote. New reserve request fields: `cardId`, `threeDSecureSessionId` (opaque ids only, never PAN or CVC). Add error codes: `CARD_SESSION_EXPIRED`, `CARD_AUTH_FAILED`, `CARD_DECLINED`, `FRAUD_REJECTED` (non-retryable).
3. Examples for each payment type, plus the fixtures below. Regenerate TS and Dart clients.

### API (`services/api`)
1. `integrations/travel/duffel-rentals.mjs`: `finalRentalQuote` and `rentalResult` currently reject anything but `postpaid`. Accept `guarantee` and `prepaid`, preserving every other check (live_mode false, dates, totals). Pass `payment:{method:'card', three_d_secure_session_id}` in `reserve` only for those types, plus the `x-duffel-device-ip` / user-agent headers, forwarded by the server from the real request. A reserve call without a session for a non-postpaid quote must fail before reaching Duffel.
2. Add a port method to mint component client keys (Duffel key call stays server-only). The key must be short-lived and not logged.
3. `modules/rentals`: bind the approval to quote id, provider quote, total, currency, payment type and quote version. A changed price, currency or payment type needs a new quote and a fresh approval. The Duffel session id must be single-use and tied to one reservation.
4. Treat a timeout or ambiguous Duffel response as `pending` and reconcile through `lookup` (already keyed by `metadata.djl_booking_id`). Never retry a charge-capable call blindly. A prepaid retry could double charge, so reuse the idempotent lookup first. A `high_fraud_risk` 422 is a terminal failure.
5. Migration `0xx` (number reserved by the integration lead): add `payment_type`, `card_brand`, `card_last4`, `duffel_card_session` outcome only (no card id kept after use) to `rental_reservations`, and keep the existing statuses. Relax the migration 037 assumption "no payment intent, capture or refund": record that money moved at the supplier, with no DJL ledger entry. Store brand and last4 only if the card callback returns them.
6. Cancellation: reuse the cancel action, but prepaid refund timing and amount come from Duffel and the supplier, not DJL. Show them as "refund handled by supplier" until the sandbox shows the response. Capability for prepaid stays `['book','receipt']` until cancel is verified.
7. Audit: log session creation, 3DS outcome and booking result with synthetic ids and no card data. Never log `cardId` beyond a hash.

### Web (`apps/web/src/features/cars`)
1. `reserve-rental.tsx`: for non-postpaid quotes show the card step. Fetch the client key, render `DuffelCardForm` with `createCardForTemporaryUse`, then `createThreeDSecureSession` (handle `challenge_required`, `failed`, `expired`), then submit the reserve request with the ids.
2. Copy: guarantee "Your card holds the car. Nothing is charged now." Prepaid "You pay [currency amount] now. Non-refundable" with the cancellation terms from the quote.
3. Add the Duffel origins to the CSP (`script-src`, `frame-src`, `connect-src`). Confirm the exact origins during the spike. Add a test asserting that no DJL request body contains card fields.
4. Respect reduced motion and keep the checkout readable. Keep the card step free of decorative motion.

### Mobile (`apps/mobile/lib/features/cars`)
1. Add a card-capture screen that hosts the web view page above. Enable only the DJL origin and Duffel origins for navigation. Disable JS-to-file access.
2. Receive `{cardId, threeDSecureSessionId}` through a JS channel, then call the generated client. Handle session expiry (25 min card validity) by re-running capture.
3. Accessibility: web view content must keep labels, focus order and large text working. Test with VoiceOver and TalkBack.
4. Journeys must be run on real iOS and Android targets (per AGENTS.md), not a simulated viewport.

### Tests and evidence
- Contract: fixtures for prepaid, guarantee and postpaid quotes; session `ready_for_payment`, `challenge_required`, `failed`, `expired`; booking confirmed, pending, `payment_declined`, `high_fraud_risk`.
- Security: card-data leakage test on API logs, requests, storage and audit; approval invalidation when price, currency or type changes; session replay across reservations denied; owner isolation.
- Integration: duplicate submit and timeout then reconcile create exactly one booking.
- E2E: web journey, iOS and Android native journeys, recorded in `docs/qa` with sanitized screenshots.
- Update `docs/qa/duffel-stripe-sandbox.md` LIVE.1 and `docs/operations/switching-modes.md` only after evidence exists.

## Spike before building (1 day)
With a Duffel test token that has card payments enabled, against Duffel Test Drive:
1. Search at (-24.38, -128.32), find a `prepaid` and a `guarantee` rate, and create quotes.
2. Create a client key, tokenize a test card, and call `createThreeDSecureSession` with `resource_id` set to the quote id. Record what Duffel accepts as the resource (**Unverified**), and which test cards Test Drive honors.
3. `POST /cars/bookings` with the session id. Record the response, the cancel behavior and the refund fields for prepaid.
4. Confirm whether web view hosting works with the 3DS challenge modal on iOS and Android.
The plan stops here if step 2 or 3 is rejected, and the answer goes back to Duffel support.

## Risks
- Cars may not be covered by card payments at all (docs list Flights and Stays). The spike decides this.
- Test cards may only work with Duffel Airways and Hotel Group, which would leave no way to test cars locally.
- Prepaid cancellation and refund rules are undocumented, so refund copy and capability flags cannot be final.
- A web view is the only Flutter route found. A native card form would require Duffel to expose a client-key card endpoint.
- Moving money outside Stripe breaks the single payment ledger: reconciliation, receipts and refund approvals for these rentals will be supplier-driven. Finance and support need a separate path.
- Double charge risk on prepaid retries. Mitigated by lookup-first reconciliation and a single-use session.
- Temporary cards expire in 25 minutes and quotes expire sooner, so the flow needs tight timeouts.

## Owner actions and decisions
1. Ask Duffel support (dashboard) to enable **card payments** for the account, and to confirm card payments work for **Cars** with prepaid and guarantee rates in test mode. Ask which test cards Test Drive supports, what `resource_id` to use, and the prepaid cancellation and refund model.
2. Ask whether a client-key-authenticated card capture is available for native apps.
3. Decide: accept a supplier-handled (non-Stripe) payment path for these rentals, including refunds and support.
4. Decide scope: guarantee first (no money moves, lower risk), then prepaid.
5. Confirm the PCI self-assessment type with whoever owns compliance (expected SAQ A with hosted fields).
6. Opt in to Duffel's fraud preview if wanted, and provide device IP and user agent forwarding.

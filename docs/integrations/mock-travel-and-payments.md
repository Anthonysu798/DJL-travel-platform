# Travel supplier and payment mapping

The API runs against a deterministic local supplier and payment simulator. The mock ledgers use separate database transactions from DJL's outbox. They persist across API restarts, including when a supplier accepts the order before DJL receives its response. Checkout accepts only fixture payment tokens.

| DJL operation | Local implementation | Duffel operation to validate in a future sandbox |
| --- | --- | --- |
| Search flights | Synthetic route, travel dates, travelers, cabin and baggage | Create an offer request with specified slices and passengers. [Offer requests](https://duffel.com/docs/api/offer-requests) |
| Reprice flights | Recalculate from the server catalog before the traveler accepts the quote | Fetch the current offer and use its amount, currency, services and expiry. [Offers](https://duffel.com/docs/api/offers) |
| Fulfill and reconcile flights | Idempotent booking-key create and lookup with deferred issuance | Create an order. Use instant or hold according to payment requirements. Confirm ambiguous creation through retrieval or provider support before any repeat submission. [Orders](https://duffel.com/docs/api/orders) · [Response handling](https://duffel.com/docs/api/overview/response-handling/order-and-booking-creation) |
| Cancel flights | Supply an exact, bounded cancellation quote, then cancel and settle the eligible amount | Verify current cancellation conditions. Quote and confirm the order cancellation, including currency, expiry and refund recipient. [Order cancellations](https://duffel.com/docs/api/order-cancellations) |
| Search hotel rooms and rates | Synthetic refundable, nonrefundable, repriced and sold-out inventory | Search Stays, fetch rates for the selected result and create a quote for the rate. [Getting started with Stays](https://duffel.com/docs/guides/getting-started-with-stays) |
| Book, look up and cancel a hotel | Persist a single reservation and optional cancellation. The mock charges base and taxes online and lists any separate property fees on the quote and receipt. | Create and retrieve a stay booking, then use the cancellation action where available. Validate pay-now, pay-at-property, fee and refund splits. [Stays bookings](https://duffel.com/docs/api/bookings/create-booking) · [Response handling](https://duffel.com/docs/api/overview/response-handling) |

The supported capability names are book, receipt, cancel and refund. Changes, extras, airline-driven changes, split payments and inventory management are outside this mock implementation. The cancellation cutoff is returned in local time and UTC. Monetary values are integer minor units. All current fixtures use USD with exponent 2.

| Scenario | Fixture |
| --- | --- |
| Refundable hotel with a $25 fee | hotel-refund |
| Nonrefundable hotel | hotel-nonrefundable |
| Price increases by $12 before checkout, with a 45-second quote | hotel-reprice |
| Quote unavailable | hotel-sold-out |
| Supplier accepts before connection loss | hotel-timeout |
| Authorization succeeds but the supplier definitively refuses the order | hotel-unavailable |
| Refund outage drill | hotel-refund-outage (and car-refund-outage): the refund processor is down for that booking from the start, for traveler, staff and compensation refunds alike, until `scenario.py restore-refunds` clears it |
| Overnight flight | flight-overnight |
| Manual review or decline | flight-risk or flight-risk-decline |

Mock payment tokens are tok_mock_success, tok_mock_decline, tok_mock_step_up and tok_mock_step_up_complete. Step-up is scripted. Checkout verifies the token with the payment port before risk review (read-only, nothing is held); every authorization names the verified token, and the mock port refuses an authorization without one (INVALID_INPUT) instead of authorizing it. The processor locks the original intent while settling each refund and caps combined refunds at the captured amount. A signed callback requests reconciliation against persisted provider state. It carries an opaque reference and event metadata.

Future certification needs a server-held Duffel test token, v2 API versioning, a signed test webhook endpoint, an independently scoped environment and processor sandbox credentials. Duffel's test airline and designated test properties support predictable scenarios. Supplier credential enrollment, real settlement and production activation remain separate release gates. [Duffel test mode](https://duffel.com/docs/api/overview/test-mode) · [Request headers](https://duffel.com/docs/api/overview/making-requests) · [Test hotels](https://duffel.com/docs/guides/test-hotels) · [Duffel webhooks](https://duffel.com/docs/api/webhooks)

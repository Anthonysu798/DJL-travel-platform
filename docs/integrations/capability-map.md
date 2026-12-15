# Capability map

Adapters declare what they can do using canonical capability names only (`services/api/src/integrations/capabilities.mjs`). `assertPort` rejects any other name. Clients show an action only when the offer and the provider both carry every capability that action needs, so a provider that cannot cancel never shows a cancel button. Unknown actions and missing inputs fail closed to no actions.

## Travel capabilities

| Capability | Meaning | Port methods involved |
|---|---|---|
| `search` | Returns offers for a kind and criteria | `search` |
| `reprice` | Confirms the current price before quoting | `reprice` |
| `book` | Creates an order, idempotent by DJL booking id | `create`, `lookup` |
| `hold` | Holds inventory before payment (pay later) | `create` with a hold flag (future) |
| `receipt` | Provides a confirmed booking reference for the receipt | `lookup` |
| `cancel` | Cancels a booked order | `cancel` |
| `cancel_quote` | Quotes the fee, currency and deadline before cancelling | `quoteCancellation` (required when declared) |
| `refund` | Supplier-side refund on cancellation | `cancel` result |
| `partial_refund` | Supplier refunds less than the amount paid | `cancel` result |
| `change` | Changes dates or travelers on a booked order | future port method |
| `webhooks` | Sends signed events | `verifyWebhook` (required when declared) |
| `reconcile_list` | Lists orders by DJL reference for reconciliation sweeps | future port method |
| `pay_later` | Some of the price is paid at the property or counter | `propertyFeeMinor` on offers |

## Payment capabilities

| Capability | Meaning | Port methods involved |
|---|---|---|
| `authorize` | Authorizes the exact amount and currency, idempotent by booking id | `authorize`, `lookup` |
| `capture` | Captures an authorization before it expires | `capture` |
| `void` | Releases an uncaptured authorization | `void` |
| `refund` | Refunds to the original tender, idempotent by refund id | `refund`, `lookupRefund` |
| `partial_refund` | Multiple refunds up to the captured amount | `refund` |
| `step_up` | The processor may require 3-D Secure or another customer step | `authorize` returns `action_required` |
| `webhooks` | Signed payment and refund events | `verifyWebhook` |
| `reconcile_list` | Lists payments by DJL reference | future port method |
| `pay_later` | Deferred payment methods | future |

## Actions shown to travelers and staff

| Action | Requires |
|---|---|
| `book` | `book` |
| `hold` | `hold` |
| `receipt` | `receipt` |
| `cancel` | `cancel` |
| `cancellation_quote` | `cancel` and `cancel_quote` |
| `refund` | `refund` |
| `partial_refund` | `refund` and `partial_refund` |
| `change` | `change` |

`visibleActions({ offerCapabilities, providerCapabilities })` returns the allowed actions. API response models should carry the result so clients never infer it.

## Current adapters

| Adapter | Kinds | Travel capabilities | Payment capabilities |
|---|---|---|---|
| `mock` travel (registry) | hotel, flight | search, reprice, book, receipt, cancel, cancel_quote, refund, webhooks. Refundable offers carry `book, receipt, cancel, refund`; nonrefundable offers carry `book, receipt`. Flights never carry `change`. | n/a |
| `mock` payments (`payments/mock-port.mjs`) | n/a | n/a | authorize, capture, void, refund, partial_refund, step_up, webhooks |
| Car | not served yet | `capabilities('car')` and `search('car')` throw `NOT_SUPPORTED` | n/a |

## Candidate live providers

These rows are planning notes. Verify each against the provider's current documentation and sandbox before registering an adapter.

| Provider type | Documented feature → canonical capability | Notes |
|---|---|---|
| Duffel flights | offer requests → `search`; get offer → `reprice`; create order → `book`, `receipt`; hold orders → `hold`; order cancellations (quote then confirm) → `cancel_quote`, `cancel`, `refund`; order change requests → `change`; webhooks → `webhooks` | Ambiguous order creation is confirmed by retrieval before any repeat (see [mock-travel-and-payments.md](mock-travel-and-payments.md)). |
| Duffel Stays | search and rates → `search`; quote → `reprice`; bookings → `book`, `receipt`; cancellation → `cancel`, `cancel_quote` where offered; pay at property → `pay_later` | Fee and refund splits must be validated in sandbox. |
| Card processor | manual-capture payment → `authorize`; capture → `capture`; cancel authorization → `void`; refunds → `refund`, `partial_refund`; 3-D Secure → `step_up`; signed events → `webhooks` | The client tokenizes with the processor. Card data never reaches DJL servers. |
| Car supplier | unknown until a supplier is chosen | `docs/integrations/car-rentals-spec.md` defines the car offer shape. Map only documented features. |

Build mappings with `capabilityMapper(vocabulary, { providerFeature: 'canonical' })`. Undocumented features are ignored, so they never surface an action.

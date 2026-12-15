# Live adapter guide

How to connect the real travel supplier, payment processor, key service and identity provider once their APIs and sandbox credentials are available. Use sandbox credentials only. Never put credentials or customer data in code, fixtures, docs, logs or tests.

## 1. What already exists

| Piece | File | Purpose |
|---|---|---|
| Ports | `services/api/src/integrations/ports.mjs` | JSDoc types for `TravelSupplier`, `PaymentProvider`, `KeyService`, plus `assertPort` (travel and payments) and a re-export of the key provider contract |
| Key provider port | `services/api/src/integrations/keys/port.mjs` | The one `KeyService` contract: `KEY_PROVIDER_PORT`, `assertKeyProvider`, `keyFailure` and the key error codes |
| Key providers | `services/api/src/integrations/keys/` | `env-local.mjs` (synthetic emulator, refused in production), `unconfigured.mjs` (fails closed), `index.mjs` (`keyProviderFor`), `boot.mjs` (`installKeyProvider`, `keyProviderHealth`) |
| Error taxonomy | `services/api/src/integrations/errors.mjs` | `ProviderUnavailableError`, `ProviderRejectedError`, `ProviderUncertainError`, `classifyProviderError`, `providerErrorForStatus` |
| Capabilities | `services/api/src/integrations/capabilities.mjs` | Canonical names, `capabilityMapper`, `visibleActions`, `assertSupportedKind` |
| Registry | `services/api/src/integrations/registry.mjs` | `travelProvider(config, deps)`, `paymentsProvider(config, deps)`, `LIVE_ADAPTERS`; calls each factory as `factory(config, { db, mode, settings })` |
| Provider catalog | `services/api/src/config/providers.mjs` | `LIVE_PROVIDERS`: the variables, secrets and test and live key patterns of each adapter; `providerMode` (mock, sandbox, live) |
| Credential guard | `services/api/src/config/provider-credentials.mjs` | Reads a selected provider's settings and refuses a live credential in sandbox and a test credential in live mode |
| Sandbox loader | `services/api/src/config/sandbox.mjs` | The local environment with a registered travel or payment provider, every synthetic check kept |
| Template | `services/api/src/integrations/live-template.mjs` | Skeleton adapters, `requestJson` (timeout, idempotency key, taxonomy mapping), `verifyHmacWebhook` |
| Contract harness | `tests/contract/ports/*.contract.mjs` | `describeTravelSupplier`, `describePaymentProvider` |

## 2. Steps for a new adapter

1. Copy `live-template.mjs` to `services/api/src/integrations/travel/<id>.mjs` or `services/api/src/integrations/payments/<id>.mjs`. Replace every `MAP` block with the provider's documented API.
2. Add one factory line to `LIVE_ADAPTERS` in `registry.mjs`. The registry calls it as `factory(config, { db, mode, settings, fetch })`, where `settings` holds the catalog entry's variables and secrets by name and `mode` is `sandbox` or `live`, for example `travel: { duffel: duffelTravelFactory }` and `payments: { stripe: createStripePaymentProvider }`. An adapter never reads `process.env` itself and refuses to build without a `mode`.
3. Add one catalog line to `LIVE_PROVIDERS` in `config/providers.mjs` naming the adapter's variables, secrets and the provider's documented credential prefixes, for example `duffel: { variables: ['DJL_DUFFEL_BASE_URL'], secrets: ['DJL_DUFFEL_ACCESS_TOKEN'], optionalSecrets: ['DJL_DUFFEL_WEBHOOK_SECRET'], keyVariable: 'DJL_DUFFEL_ACCESS_TOKEN', testKeyPattern: /^duffel_test_\S+$/, liveKeyPattern: /^duffel_live_\S+$/ }`. Without both patterns a travel or payment provider cannot run in sandbox or live mode, and the catalog test fails. The adapter does not repeat the prefix check; it may add checks the catalog cannot express (Duffel refuses a response whose `live_mode` contradicts its mode).
4. Declare each variable in `services/api/src/config/schema.mjs` (`local: 'optional'`, `production: 'optional'`, `provider: '<id>'`; credentials also `secret: true`, `file: true`), add it to `services/api/.env.example` with an empty value, and list it in [provider-configuration.md](provider-configuration.md).
5. Add a `describeTravelSupplier(...)` or `describePaymentProvider(...)` call with sandbox fixtures to `tests/contract/ports/live-adapters.test.mjs`, then run:

   ```sh
   node --test tests/contract/ports                                  # mocks (always) + live (skipped)
   DJL_CONTRACT_LIVE=travel:<id> node --test tests/contract/ports    # with sandbox credentials exported
   ```

6. Record the sandbox run (build, fixture, clock, outcome) as evidence for LIVE.1. Keep raw provider payloads out of the evidence.

Adding the car kind follows the same pattern: a supplier declares `kinds: ['car']` and its capabilities. No other code path needs a car branch, and an undeclared kind fails with `NOT_SUPPORTED`.

## 3. Rules every method follows

- **Money:** integer minor units with an upper-case ISO 4217 currency. `totalMinor = baseMinor + taxMinor` is the amount charged now. Amounts paid later (property or counter fees) go in `propertyFeeMinor` and are never added to `totalMinor`.
- **Idempotency:** the provider idempotency key is the DJL booking id (orders, payments) or refund id (refunds). Derived keys use a fixed prefix (`cancel-<bookingId>`, `capture-<bookingId>`). A released risk hold whose checkout authorization was voided is authorized again under `<bookingId>:release:<release decision version>`, so one booking can have two payments; a void is therefore keyed by the payment it cancels (`void-<bookingId>:<providerRef>`, read by lookup first), never by the booking id alone, or the processor would replay the first void and leave the new hold open.
- **Lost responses:** a timeout, reset or 5xx on a mutating call is `OUTCOME_UNKNOWN`. Record a pending operation and reconcile with `lookup` by DJL reference. Never retry a create blindly and never report failure.
- **Errors:** throw only taxonomy errors. Use `withProviderErrors` or `requestJson`. Messages are fixed strings. Never include provider bodies, headers, credentials or traveler data.
- **Timeouts:** honour the caller's `AbortSignal` and a per-call timeout. `requestJson` combines both.
- **URLs:** pass a path that starts with `/` and encode every interpolated id with `encodeURIComponent`. `requestJson` keeps the base path (`https://host/v2` + `/orders` is `https://host/v2/orders`), refuses http, credentials in the base URL, dot segments and anything that would leave the provider origin, and refuses a declared response larger than 1 MiB before reading it.
- **Webhooks:** verify the signature over the raw body with a constant-time comparison and a replay window before parsing anything. Then `parseWebhook` turns the verified body into the inbox envelope `{ id, bookingId, kind, occurredAt }` (travel kind `booking_updated`; payment kinds `payment_updated`, `refund_updated`), with the provider's event id and creation time so a redelivery is recognised, or returns `null` for an event DJL does not act on. The provider endpoint is `POST /internal/provider-webhooks/travel` or `/payment` on the API origin. It reads bodies up to 256 KiB (provider events carry whole objects; Duffel documents no size); every other route keeps 16 KiB.
- **Modes:** the same adapter serves sandbox and live; only its settings differ. Never branch on `mode` to change behaviour, and never fall back to a mock.
- **Offer ids:** a supplier offer id that reaches clients is `<kind>-<reference>` and matches `^[a-z0-9-]{1,80}$`; catalog and quote validation take the kind from that prefix. The Duffel adapter encodes each mixed-case id body as its lower-case form plus a base-36 mask of its upper-case positions (`flightOfferId`, `stayOfferId`, `parseOfferId` in `services/api/src/integrations/travel/duffel.mjs`): reversible, no server state, 34 characters for a documented flight offer and 61 for a stay. An offer whose id would not fit is dropped, never truncated. `details` follows the kind's shape in `services/api/src/integrations/travel/kinds/`, or the offer is shown without a cancellation tier.
- **Capabilities:** declare only what the provider documents, via `capabilityMapper`.

### Registered adapters

| Port | Id | File | Notes |
|---|---|---|---|
| TravelSupplier | `duffel` | `services/api/src/integrations/travel/duffel.mjs` | kinds `flight` and `hotel`; no idempotency key in the Duffel API, so `create` looks the booking up by `metadata.djl_booking_id` first; webhooks only with `DJL_DUFFEL_WEBHOOK_SECRET` |
| PaymentProvider | `stripe` | `services/api/src/integrations/payments/stripe.mjs` | manual-capture PaymentIntents, `Idempotency-Key` per the rules above, refunds found by listing the payment's refunds; Stripe-Signature webhooks |

Each runs the port contract against a local fake of its documented API on every `node --test tests/contract/ports` (`duffel-fake.test.mjs`, `stripe-adapter.test.mjs`), and against its sandbox with `DJL_CONTRACT_LIVE=travel:duffel` or `payments:stripe` (`live-adapters.test.mjs`).

## 4. Port reference

Errors list the taxonomy codes a method may raise in addition to `PROVIDER_UNAVAILABLE` (retryable), `RATE_LIMITED` (retryable), `PROVIDER_MISCONFIGURED` and `INVALID_INPUT`.

### TravelSupplier

| Method | Input | Output | Errors | Idempotency |
|---|---|---|---|---|
| `capabilities(kind)` | product kind | canonical travel capabilities | `NOT_SUPPORTED` for an undeclared kind | n/a |
| `search(kind, criteria, {signal})` | kind, criteria | `NormalizedOffer[]` | `NOT_SUPPORTED` | read |
| `getOffer(offerRef, criteria, {signal})` | offer reference | `NormalizedOffer` | `NOT_FOUND`, `SOLD_OUT` | read |
| `reprice(offer, {signal})` | offer | `NormalizedOffer` (same total) | `PRICE_CHANGED`, `SOLD_OUT` | read; deterministic |
| `carRates(criteria, {signal})` | Same-location rental, dates, driver age and residence | Indicative rates without offer IDs | `NOT_SUPPORTED` | read |
| `quoteCancellation(offer, {signal})` | offer or booked offer | `{feeMinor, currency, deadline}`, fee ≤ amount paid | `NOT_CANCELLABLE` | read |
| `create({bookingId, offer, travelers, contact}, {signal, now})` | DJL booking id, offer | `SupplierOrder {bookingId, providerRef, status}` | `OUTCOME_UNKNOWN`, `SOLD_OUT`, `PRICE_CHANGED`, `SUPPLIER_REJECTED` | key = `bookingId`; a repeat returns the same order |
| `lookup({bookingId, providerRef?}, {signal})` | DJL booking id | `SupplierOrder` or `null` | none beyond the defaults | read |
| `cancel({bookingId, providerRef}, {signal})` | references | `SupplierOrder` with `status: 'cancelled'` | `OUTCOME_UNKNOWN`, `NOT_CANCELLABLE` | key = `cancel-<bookingId>`; a repeat returns the same result |
| `verifyWebhook(raw, headers)` | raw body, headers | boolean | none (returns false) | n/a |
| `parseWebhook(raw, headers)` | a body `verifyWebhook` accepted | `{id, bookingId, kind: 'booking_updated', occurredAt}` or `null` | none (a throw is answered 400) | n/a |
| `health()` | none | `{ok}` | none | read |

### PaymentProvider

| Method | Input | Output | Errors | Idempotency |
|---|---|---|---|---|
| `capabilities()` | none | canonical payment capabilities | none | n/a |
| `authorize({bookingId, amountMinor, currency, paymentMethodRef, idempotencyKey?}, {signal, now})` | exact amount and processor token | `PaymentIntent` with `authorized` or `action_required` | `PAYMENT_DECLINED`, `IDEMPOTENCY_CONFLICT` (changed amount or currency), `OUTCOME_UNKNOWN` | key = `idempotencyKey` when the worker names one (a released hold), else `bookingId` |
| `capture({bookingId}, {signal, now})` | booking id | `PaymentIntent` `captured` | `AUTHORIZATION_EXPIRED`, `OUTCOME_UNKNOWN` | a repeat returns the captured intent |
| `void({bookingId}, {signal})` | booking id | `PaymentIntent` `voided`, or `null` if already captured | `OUTCOME_UNKNOWN` | key = `void-<bookingId>:<providerRef>` of the payment being voided; a repeat is harmless |
| `refund({refundId, bookingId, amountMinor, currency, beneficiary: 'original_tender'}, {signal})` | bound refund | `PaymentRefund` | `REFUND_REJECTED` (state, currency, aggregate cap), `IDEMPOTENCY_CONFLICT` (changed binding), `OUTCOME_UNKNOWN` | key = `refundId` |
| `lookup({bookingId, providerRef?})`, `lookupRefund({refundId, bookingId?})` | references | record or `null` | none beyond the defaults | read; the order worker and the drift pass both pass the refund's booking id (`lookupPostedRefund` in `services/api/src/modules/providers.mjs`), which a processor that lists refunds per payment (Stripe) needs |
| `verifyPaymentMethod({paymentMethodRef, amountMinor, currency, bookingId}, {signal})` | processor token, exact amount | `PaymentMethodCheck {status: usable, action_required or declined, methodRef?}` | `INVALID_INPUT` (malformed or unknown reference) | read; never authorizes or holds funds. Optional on the port, but checkout refuses a purchase (`PROVIDER_UNAVAILABLE`) without it |
| `verifyWebhook(raw, headers)` | raw body, headers | boolean | none | n/a |
| `parseWebhook(raw, headers)` | a body `verifyWebhook` accepted | `{id, bookingId, kind: 'payment_updated' or 'refund_updated', occurredAt}` or `null` | none (a throw is answered 400) | n/a |
| `health()` | none | `{ok}` | none | read |

### KeyService

The one contract is `services/api/src/integrations/keys/port.mjs`: `KEY_PROVIDER_PORT` lists the methods and `assertKeyProvider` checks an adapter against them. `ports.mjs` documents the same shape as its `KeyService` typedef and re-exports both; it does not check key providers with `assertPort`. Field encryption (`services/api/src/security/core.mjs`) makes a fresh 256-bit data key per field, encrypts the value locally with AES-256-GCM and asks the provider to wrap the data key under a versioned key-encryption key, so only the provider ever holds key-encryption key material.

An adapter is an object with a short lower-case `name` (for example `env-local`) and these methods. Every method is synchronous; an adapter for a remote KMS loads or caches what it needs in `init()` before serving.

| Method | Input | Output | Errors | Notes |
|---|---|---|---|---|
| `activeVersion()` | none | version label for new envelopes (`v1`, `v2`, ...) | `KEY_CONTEXT_INVALID` (the configured label is malformed) | rotation changes it; older versions must still unwrap |
| `wrap({version, dataKey, context})` | version, 32-byte data key, opaque context string | box `{nonce, tag, ciphertext}` (base64 strings) | `KEY_CONTEXT_INVALID` (bad version label), `KEY_UNAVAILABLE` | the context binds the box to its record, field and version |
| `unwrap({version, box, context})` | version, box, the same context | data key `Buffer` | `KEY_CONTEXT_INVALID` (box does not authenticate), `KEY_UNAVAILABLE` (version retired or missing) | the caller zeroes the returned buffer |
| `status()` | none | `{ok, code?}` | none | readiness only; never key material |
| `init()` (optional) | none | `Promise<void>` | reported through `status()` | run once at boot by `installKeyProvider` |

Failures are errors with `{status, code}` (503): `KEY_CONTEXT_INVALID`, `KEY_UNAVAILABLE`, `KEY_PROVIDER_UNCONFIGURED` (no usable provider, fails closed) and `MOCK_DISABLED` (the emulator outside synthetic mode). The port declares no capabilities.

The synthetic emulator already sits behind this port in `services/api/src/integrations/keys/env-local.mjs`; nothing in `security/core.mjs` needs porting. To add a production key service:

1. Write `services/api/src/integrations/keys/<id>.mjs` returning an adapter that passes `assertKeyProvider`.
2. Return it from `keyProviderFor` in `services/api/src/integrations/keys/index.mjs` when `DJL_KEY_PROVIDER` (`config.providers.keys`) is `<id>`. Today every id other than `env-local` resolves to the fail-closed provider.
3. Add `<id>` under `LIVE_PROVIDERS.keys` in `config/providers.mjs` with its variables and secrets, and the variables to [provider-configuration.md](provider-configuration.md).
4. Prove it the way `tests/security/unit/keys-port.test.mjs` proves `env-local`: a data key round-trips bound to its context, a changed context or tampered box is `KEY_CONTEXT_INVALID`, a retired version is `KEY_UNAVAILABLE`, and envelopes written under an older version still open after rotation.

### Identity

Traveler sign-in and staff passkeys are owned by the security team. Production needs a real identity provider id in `DJL_IDENTITY_PROVIDER`, the WebAuthn RP id and origins from config (`config.webauthn`), and removal of the `localOnly()` guards from production paths.

## 5. Error mapping cheatsheet

| Upstream signal | Read operation | Mutating operation |
|---|---|---|
| Connection refused, DNS failure, TLS verification failure | `PROVIDER_UNAVAILABLE` | `PROVIDER_UNAVAILABLE` (nothing was sent) |
| Timeout, reset, abort after sending | `PROVIDER_UNAVAILABLE` | `OUTCOME_UNKNOWN` |
| HTTP 5xx or 408 | `PROVIDER_UNAVAILABLE` | `OUTCOME_UNKNOWN` |
| HTTP 429 | `RATE_LIMITED` (honour `Retry-After`) | `RATE_LIMITED` |
| HTTP 401 or 403 | `PROVIDER_MISCONFIGURED` | `PROVIDER_MISCONFIGURED` |
| HTTP 402 | n/a | `PAYMENT_DECLINED` |
| HTTP 404 | `NOT_FOUND` (`lookup` returns `null`) | `NOT_FOUND` |
| HTTP 409 | `SUPPLIER_REJECTED` | `SUPPLIER_REJECTED`, or map to `SOLD_OUT` or `PRICE_CHANGED` when documented |
| HTTP 400 or 422 | `INVALID_INPUT` | `INVALID_INPUT` |
| 2xx with an unreadable body | `PROVIDER_UNAVAILABLE` | `OUTCOME_UNKNOWN` |

## 6. Sandbox variables

Name provider variables `DJL_<PROVIDER>_<SETTING>`, for example `DJL_DUFFEL_BASE_URL`, `DJL_DUFFEL_ACCESS_TOKEN`, `DJL_DUFFEL_WEBHOOK_SECRET`. Secrets go through `NAME_FILE` in deployed environments. Sandbox and production refuse to start until every listed variable is present, report missing ones by name, and refuse a credential of the wrong mode. [../operations/switching-modes.md](../operations/switching-modes.md) is the operator's procedure.

Build the adapter for the live contract run with `sandboxContractAdapter(process.env.DJL_CONTRACT_LIVE)` from `tests/contract/ports/live-selection.mjs`. It reads the provider's settings and applies the same sandbox guard, so `DJL_CONTRACT_LIVE=travel:<id> node --test tests/contract/ports` runs only with the provider's test credentials exported (or as `NAME_FILE`), never live ones.

## 7. Production checklist link

[../operations/go-live-checklist.md](../operations/go-live-checklist.md) maps these steps to PRD checks LIVE.1 and LIVE.2.

# Travel API v1.5 (1.5.0)

v1.5.0 adds the staff support inbox at `/v1/staff/support`: support and manager roles in the traveler's org and team list cases, read the thread, reply (`reply_support_case` with `message`, which sets the case to awaiting_traveler) and resolve (`resolve_support_case`). Staff replies reach the traveler as "Support team"; the staff alias is never shown.

v1.4.0 adds the traveler support desk: owner-scoped cases (`/v1/support/cases`, replies and close) and `POST /v1/support/assistant`, which answers from the help topics and a summary of the traveler's own bookings. Provider keys stay on the API; with no provider configured it answers from the grounded mock. A closed case refuses replies with 409 CASE_CLOSED.

Internal clients check [GET /v1/capabilities](examples/capabilities.json) before using the service and send `X-DJL-Require-Profile` on each request. The header accepts `mock` for the local synthetic pair or `sandbox` for local Duffel with test Stripe. Invalid or mismatched pins return 409 NOT_SUPPORTED before dispatch. Absence of the route is never evidence of mock mode. This pin grants no access. Session, ownership and provider checks remain mandatory. The two rental paths are distinct. The regular car catalog is synthetic in this release. The counter rental flow is available only through the local supplier adapter when configured.

Discovery and private platform operations are additive. See platform_contract.py. Guest requests use X-DJL-Guest. An authenticated bearer takes priority. A merge requires both credentials and explicit consent. Public image URLs refer to immutable WebP files, delivered outside the generated JSON transport.

A rate with a rateKey can request a final quote. Version 1.2.8 adds authenticated pay-at-counter quote, reservation, list and free cancellation endpoints. The accepted currency, amount and driver are bound to a single quote. No digital payment applies.

Version 1.2.7 adds `GET /v1/car-rates` for read-only supplier rate comparisons. See [the response example](examples/car-rates.json). Rates without a rateKey are comparison only.

Use the OpenAPI 3.1 document and the generated TypeScript and Dart transports across all clients. Rebuild using `python3 infra/local/stack.py generate` (it runs `build-contract.py`, then `generate.py`). CI regenerates the document and both bindings, checks for differences, compiles the TypeScript and analyzes the Dart package.

## Files and checks

| File | Role |
| --- | --- |
| `build-contract.py` | Source of `openapi.json`. `--check` reports drift without writing. |
| `limits.json` | Field limits (names, emails, passwords, counts, page size, seats, rental days, counter hours, the 550-day booking horizon, the 100-character hotel destination, counted as sent). The contract build publishes them; `tests/contract/limits-parity.test.mjs` checks the API, web and mobile constants against them. |
| `generate.py` | Writes `generated/client.ts` and `generated/dart`. `--check` reports drift. |
| `examples/*.json` | Example payloads. Each top-level key names its schema (`offer`, `quoteRequest`, `quote`, `purchase`, `trip`, `unknownOutcome`, `cancellationQuote`, `cancellationStatus`, or `carsQuery` for the `GET /v1/cars` query). Offers are real adapter output; `car-cancellation.json` is what the servicing service and trip routes return for the example car trip in its late window. |
| `schema-validator.mjs` | Dependency-free validator for the JSON Schema subset the document uses. It rejects keywords it does not implement. |

`tests/contract/openapi-conformance.test.mjs` validates every example, and the API's real output (catalog pages, offers and repriced offers for every registered kind, quotes, trips, cancellation quotes, `details.cancellation` in every tier through the trip routes, and the probes) against the schemas. It also checks that enums, `QuoteRequest` and `Purchase` fields mirror the server, that every client-facing error code the API sends is listed in `Error.error.x-error-codes` with its status, that validation errors name `Error.error.field`, and that the documented `Retry-After` values are the server's. Run it with `node --test tests/contract/openapi-conformance.test.mjs tests/contract/limits-parity.test.mjs`.

## What changed in v1.2.6

Additive; no new required fields. Regenerate with the documented command; `contractVersion` and the Dart package version are now `1.2.6`, and the generated clients gain `TravelerRequirements`, `PurchaseTraveler`, `SupplierReferences`, `SupplierDocument` and the `TravelerTitle`, `TravelerGender`, `TravelerDetailField`, `ContactDetailField` and `SupplierDocumentType` enums. `generate.py` now writes `?.map` for an optional list of models in Dart `toJson` (`Purchase.travelers` is the first one). `examples/supplier-details.json` shows a quote, purchase and trip.

- `Quote.travelerRequirements` (optional): what the quote's supplier needs to book, declared by the travel adapter from the supplier's documented order rules. Duffel flights: every passenger's `title`, `givenName`, `familyName`, `gender` and `bornOn` (adults, 18 or older on the first travel date: `bornOnLatest`), plus `contactEmail` and `contactPhone`. Duffel Stays: the lead guest's names plus `contactEmail` and `contactPhone`; never a date of birth. Mock offers send none, so mock checkout is unchanged. Ask only for what is listed.
- `Purchase.travelers` (`PurchaseTraveler[]`, exactly `travelerRequirements.travelers` entries in order) and `Purchase.contactPhone` (E.164 as sent: `+` and digits; clients remove spaces and punctuation first). A missing or invalid value is `400 INVALID_TRAVELER` with `error.field` `travelers`, `travelers[<index>].<field>`, `contactEmail` or `contactPhone`; travelers sent for a quote without requirements are refused the same way. Both join the request identity only when sent, so earlier bookings still replay. The server stores them envelope-encrypted for the booking, hands them to the supplier when the order is placed, and deletes them once the supplier has the booking or it can no longer be fulfilled; they are never returned or shown to staff. The lead traveler's name becomes the trip's `passengerName`.
- `Trip.supplierReferences` (optional, owner views only: `GET /v1/trips/{id}`, `/receipt`, purchase and cancel responses; never list rows): `confirmationCode` (airline record locator, hotel or rental confirmation) and `documents` (`e_ticket` numbers, `voucher` references), saved when the supplier confirms. Mock mode returns synthetic values. Show them on the receipt with a copy action; never put them in a URL, a log or analytics.
- `limits.json` gains `travelerNamePart` (1-60) and `contactPhone` (8-16).

## What changed in v1.2.5

Additive; no new required fields. Regenerate with the documented command; `contractVersion` and the Dart package version are now `1.2.5`, and the generated clients gain `paymentConfig()`, `PaymentConfig`, the `CheckoutPaymentProvider` enum and `ApiErrorBody.error.clientSecret`.

- `GET /v1/payment-config` (public, read-only, no secret): `provider` is `mock` (the synthetic `tok_mock_` choices, unchanged), `stripe` with `publishableKey` (the deployment's `pk_test_` key in a sandbox, `pk_live_` in live mode, from `DJL_STRIPE_PUBLISHABLE_KEY`), or `unavailable`. Read it before showing the payment step; treat an unknown value as `unavailable`.
- `Purchase.paymentToken` is accepted per provider: `tok_mock_` fixtures in mock mode; in stripe mode only a Stripe ConfirmationToken id (`ctoken_`, the web Payment Element) or PaymentMethod id (`pm_`, the mobile card field). Anything else is `400 INVALID_PAYMENT_TOKEN`. Card data is never sent.
- `402 PAYMENT_STEP_UP_REQUIRED` carries `error.clientSecret` (the PaymentIntent `client_secret`) when the provider is stripe. Complete the 3-D Secure step with `handleNextAction` (Stripe.js or the Stripe mobile SDK) and resubmit the same purchase with the same `Idempotency-Key` and `paymentToken`: the server books the intent the step was completed on. Never store, log or show the secret. In mock mode the response is unchanged (no `clientSecret`).

## What changed in v1.2.4

Patch, wording only: no new fields and no change in API behaviour (PM decision 64). Regenerate with the documented command; `contractVersion` and the Dart package version are now `1.2.4`, and the generated clients change only there.

- The hotel destination limit (`limits.json` `hotelDestination`, `max` 100) and the hidden-character rule apply to the value as sent. The API counts the UTF-16 code units of the destination it receives, and looks for control and format characters (Unicode Cc or Cf) in that same value, without trimming it first: a destination padded with spaces past 100 code units is refused even when its trimmed text is shorter, and a trailing line break is a hidden character. Clients trim before sending, and refuse both before sending with the API's sentences ("Enter a destination of up to 100 characters." and "Remove hidden characters from the destination."). v1.2.3 said "after trimming"; `limits.json`, `openapi.json` and this file now say "as sent".
- `GET /v1/offers/{id}` publishes the same rules for hotel offers: `destination` and its alias `q` carry `maxLength` 100 and both sentences, with `error.field` `destination` or `q`. The API already checked them there (a hotel offer's query goes through the hotel search rules); the hotel offer itself does not depend on them. Flight offers read `destination` as the arrival airport code, and car offers ignore both.
- The `INVALID_QUERY` entry of `Error.error.x-error-codes` names both routes.
- A Dart app that depends on the package records its version in its `pubspec.lock`, which moves to `1.2.4` at its next `pub get`.

## What changed in v1.2.3

Patch, additive; no new fields. Regenerate with the documented command; `contractVersion` and the Dart package version are now `1.2.3`, and the generated clients change only there.

- `limits.json` gains `hotelDestination` (`max` 100): the hotel destination is at most 100 UTF-16 code units (PM decision 56; v1.2.3 said after trimming, v1.2.4 corrects it to the value as sent). `GET /v1/hotels` publishes it as `maxLength` 100 on `destination` and on its alias `q`. Past it the API answers `400 INVALID_QUERY` "Enter a destination of up to 100 characters." with `error.field` `destination` (or `q`).
- A hotel destination with a control or format character (Unicode Cc or Cf: line breaks, tabs, zero-width and bidi characters, soft hyphens) is refused with `400 INVALID_QUERY` "Remove hidden characters from the destination." (`error.field` `destination` or `q`), checked before the length (PM decision 55). Both clients refuse it before sending, with the same sentence; `tests/contract/limits-parity.test.mjs` compares the API, the web and mobile.

## What changed in v1.2.2

Additive; no new required fields. Regenerate with the documented command; `contractVersion` and the Dart package version are now `1.2.2`.

- `details.cancellation` (`CancellationStatus`, the same schema and rule as `Trip.details.cancellation`) on offer details: every item of `GET /v1/hotels`, `/v1/flights` and `/v1/cars`, and `GET /v1/offers/{id}` (published as `Offer.details` `x-detail-schemas` and as the optional `CarDetails.cancellation`). It is computed by the server for the request instant from the counter-local pick-up (cars) or the property or airline deadline (hotels, flights). Inside 24 hours of a car pick-up a refundable rate is `{ tier: 'late', feeMinor: 1500, deadlineAt: <pick-up>, lateFeeMinor: 1500 }`. A nonrefundable rate is `{ tier: 'none' }`. On offers and quotes `feeMinor` is not capped.
- `Quote.details.cancellation` (new optional `Quote.details`, schema `QuoteDetails`): the tier in force when the quote was issued, from the supplier's terms. Omitted when they do not arrive within 1.5 seconds (or the adapter has none); show the generic terms then.
- A cancellation deadline that has already passed (`cancellationDeadline`, `cancellationTimeZone`, `cancellationDeadlineAt`) is omitted from offers and from the quoted offer the booking stores. Never show a passed deadline, or a "Free cancellation until" step, before purchase.
- Copy: refundable terms name the currency ("costs USD 15.00", "less a USD 25.00 fee", "less a USD 75.00 fee", never "$") and car messages say "pick-up".
- Staff car rows: `fields.pickup` / `fields.dropoff` read `YYZ · Mon, Jan 11, 2027 · 10:00 (Toronto time)` (was `YYZ 2027-01-11 10:00 local`).
- `PUT /v1/account` sends `Error.error.field` `name` or `email` with `INVALID_DETAILS`; an unsupported field sends none.
- `POST /v1/session` (synthetic sign-in) refuses a traveler alias that has a password, with the same `401 SESSION_UNAVAILABLE` as an unknown alias; those accounts use `POST /v1/session/password`.
- `examples/car-quote.json` shows `details.cancellation` in the free window.
- `Quote.expiresAt` is never later than the end of the tier the quote shows (`details.cancellation.deadlineAt`, or the offer's `cancellationDeadlineAt`): a quote issued shortly before a free or fee deadline (or a car's pick-up) expires at it, so it cannot be bought after that promise has ended. A purchase then gets `409 QUOTE_EXPIRED`; request a fresh quote, which shows the tier in force. Cancellation quotes already used the same bound.
- Wording only, same version and schemas, generated clients unchanged: `POST /v1/bookings` documents its `409` (`IDEMPOTENCY_CONFLICT`, `QUOTE_USED`, `QUOTE_EXPIRED`, `PRICE_CHANGED`) and the order of checks. Unknown body fields are refused with `400 INVALID_REQUEST` before the key lookup. The quote id and the Idempotency-Key are checked next. Under the owner lock, a key that already has a booking replays it when the cleaned fields match and returns `409 IDEMPOTENCY_CONFLICT` when any field fails validation or differs. A key without a booking keeps the `400` validation errors. `GET /v1/cars` requires a drop-off date and time. `GET /v1/offers/{id}` for a car with no drop-off date and no drop-off time drops off 72 hours after pick-up.

## What changed in v1.2.1

Additive documentation only; no new required fields, no new fields. Regenerate with the documented command; `contractVersion` and the Dart package version are now `1.2.1`.

- `CancellationQuote.expiresAt` is published as `format: date-time` (an absolute UTC instant; it already was one on the wire).
- `CarDetails`: counter amounts (`depositMinor`, `extraKmMinor`) are in `depositCurrency`, which can differ from the offer currency. Show them in `depositCurrency`, never in `Offer.currency`. `youngDriverFeeMinor` and `oneWayFeeMinor` are charged online in the offer currency as part of `totalMinor`.
- `POST /v1/bookings`: the payment-method verification outcomes are spelled out (400 `INVALID_PAYMENT_TOKEN` also for a token the provider does not recognise; 402 `PAYMENT_DECLINED` / `PAYMENT_STEP_UP_REQUIRED` record nothing, so the same Idempotency-Key can retry with a new payment decision; 503 `PROVIDER_UNAVAILABLE`, `MOCK_PROVIDER_OUTAGE` in synthetic drills or `PROVIDER_MISCONFIGURED` for an unconfigured live method check). The 202 trip reports `paymentStatus` `authorized` when checkout authorized the exact total (`not_started` while an unknown outcome awaits reconciliation, and for held purchases) and `supplierStatus` `not_started` until fulfilment a few seconds later. `confirmed`/`ticketed` always come with `captured` and `accepted`.
- `Trip.details.cancellation` is omitted when supplier terms do not arrive within 1.5 seconds; the trip view is returned on time without it.
- Staff case and refund rows carry `fields.kind` (risk rows already did), so staff screens can label a row by product.

## What changed in v1.2

- Cancellation tiers: `CancellationTier` (`free`, `fee`, `late`, `none`). `CancellationQuote` adds required `tier` (only `free`, `fee` or `late`; past the last deadline the request returns `CANCELLATION_DEADLINE`) and `deadlineAt`, and optional `lateFeeMinor` for refundable car rates. `CancellationStatus` is sent as `Trip.details.cancellation` on `GET /v1/trips/{id}`, `GET /v1/trips/{id}/receipt` (now in the contract) and `POST /v1/trips/{id}/cancel`, and omitted when supplier terms are unavailable. Its `feeMinor` is capped at the remaining refundable balance, so it equals what a cancellation quote at the same instant charges. Hide the cancel action for `none`; for `late`, show the late fee until `deadlineAt` (the pickup).
- `Error.error.field` is sent on 4xx validation errors. Car quote dates name `pickupDate`/`dropoffDate`. A request that used `startDate`/`endDate` gets those keys for the format, past-date, horizon, matching-date and rental-length checks, but a drop-off that is not after pickup still names `dropoffDate` and a pickup instant that has passed still names `pickupDate`, so map both keys of each pair to the same input. A car purchase whose pickup started after the quote names `pickupDate`.
- `Retry-After` (integer seconds, 1-86400) on 429 and 503: `RATE_LIMITED` 60 by default, `SERVICE_BUSY` 1, `TOO_MANY_ATTEMPTS` the seconds left on the lock (at most 900), and provider 503s that carry a hint.
- `POST /v1/bookings` verifies the payment method on every purchase before risk review: `402 PAYMENT_DECLINED`, `402 PAYMENT_STEP_UP_REQUIRED` and `400 INVALID_PAYMENT_TOKEN` now also apply to purchases risk would hold or decline; `400 INVALID_DATES` (field `pickupDate`) when a car pickup started between quote and purchase; `503 PROVIDER_UNAVAILABLE` when the payments provider cannot verify methods.
- Password routes document `403 PASSWORD_AUTH_DISABLED` (available in the synthetic environment and wherever `config.identity.passwordAuth` is true), `PUT /v1/account` documents `400 INVALID_DETAILS` and `CONSENT_REQUIRED`, and `limits.json` adds `bookingHorizonDays` (550).

## What changed in v1.1

- Car rentals: `GET /v1/cars` (required `pickup`, `pickupDate`, `pickupTime`, `dropoffDate`, `dropoffTime`), product kind `car`, `CarDetails` for `Offer.details`, the car `QuoteRequest` fields and the optional `Offer.refundable`. Offer detail (`GET /v1/offers/{id}`) takes the same rental fields.
- `QuoteRequest.startDate` is required; hotels and cars also need an end date. `origin`, `destination` and `cabin` apply to flights only.
- Documented error codes, including `INVALID_QUERY`, `UNSUPPORTED_KIND`, `INVALID_ROUTE`, `OUTSIDE_COUNTER_HOURS` and `DRIVER_AGE_UNSUPPORTED`; `429 RATE_LIMITED` on the throttled identity routes and `503 SERVICE_BUSY` on the password routes, both with `Retry-After`; an optional `Error.error.field`. The provider failure codes the API passes through (`OUTCOME_UNKNOWN`, `NOT_SUPPORTED`, `RATE_LIMITED` at 503 for upstream throttling, the synthetic `MOCK_PROVIDER_OUTAGE`, ...) are listed too. Any code not in `x-error-codes` is sent only with a 5xx status: treat it as unavailable.
- Probes `GET /health`, `/livez` and `/readyz` outside `/v1`; every response carries `X-Correlation-ID`, and a gateway may send one.

## Enums in the clients

Named enums (`ProductKind`, `TripStatus`, `VehicleClass`, `DriverAgeBand`, ...) become TypeScript union types with a `...Values` list, and Dart enums with `value` and `tryParse`. Dart model fields keep the wire string, so a value added in a later minor version never fails parsing; read it through the generated getter, for example `trip.kindValue` (null for an unknown kind). Show a generic row for an unknown kind instead of treating it as another kind. Parse a car offer's details with `CarDetails.fromJson(offer.details)`.

Local hotel wall dates have no UTC offset. A flight segment's departure and arrival each carry an airport-local timestamp and an IANA time zone. The elapsed duration includes the offset transition. A quote expiry or cancellation deadline is an absolute instant. Money is integer minor units in a single currency per booking. Current mock inventory uses USD with exponent 2. A car's pickup and drop-off each carry a local wall time and an IANA zone; the counter deposit is in the pickup country's currency, held at the counter and never part of `totalMinor`.

| Operation | Behavior |
| --- | --- |
| Traveler sign-up | `POST /v1/travelers` takes only an email and a password, creates a traveler (never staff) in the default service region and opens a traveler session. The email is kept only as a keyed HMAC lookup token, and the password only as a salted scrypt verifier. A reused email returns `EMAIL_UNAVAILABLE`; a password shorter than 15 characters, or a predictable one, returns `INVALID_DETAILS`. |
| Password sign-in | `POST /v1/session/password` opens a session for a self-created traveler. Ten consecutive failures lock sign-in for 15 minutes (`TOO_MANY_ATTEMPTS`). The local build has no email delivery, so there is no password reset. |
| Purchase | Persist the same random idempotency key until the outcome is known. A changed payload on that key conflicts. Query My Trips after interruption. A car needs the lead driver's name as on their licence (1-80 characters); hotels and flights take an optional name of 2-90 characters. |
| Quote | Send the travel dates (`startDate`, plus `endDate` for hotels and cars) and, for a car, the rental fields. Show the final amount and terms for explicit acceptance. Expiry, sold-out inventory and a changed total require a new decision. |
| Fulfillment | Pending, held and recovery-required states are durable. Workers look up prior supplier and payment effects before retry. |
| Cancellation | Show `details.cancellation` (the tier in force now). Request a fresh owner-scoped quote; it names its tier, `deadlineAt` and fee. Confirm its exact quote ID and version before its deadline. Pending and settled refunds have distinct states. |
| Staff queries | The API applies current role and assignment or organization/team scope before lookup, list and pagination. Client roles only affect presentation. |
| Sensitive decisions | Send the record version displayed to the approver. The service validates the beneficiary, currency, balance, maker/checker identity, scope and current grants. |

The mock login returns a bearer credential to native transports or server-side web gateways. The gateway uses a separate HTTP-only browser cookie for each audience and verifies request origin on mutation. Session credentials and personal fields must stay out of URLs, analytics and shared evidence.

For a hotel, `totalMinor` is the exact online amount and `propertyFeeMinor` is due at the property. `details.stayTotalMinor` includes both. A cancellation quote reserves the amount left after prior credits and the applicable cancellation fee. The original tender is the only eligible refund destination.

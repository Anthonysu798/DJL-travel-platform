# Car rentals: product and contract spec (v1.1)

Owner: product manager (integration lead). Every team builds against this document: API, contract, web, staff, mobile and QA. Change it only through the integration lead.

## Scope this release

Travelers search, compare, book, view and cancel a rental car the same way they book a hotel or flight today. Car rentals are an independent transaction. There is no bundling with flights or hotels. The supplier and payment simulators stay mock. All prices, fees, eligibility, risk decisions and authorization stay on the server.

Later releases, not now: airport transfers (they reuse this module), activities, protection add-ons (these need a licensed partner), extra drivers, child seats and loyalty numbers.

## Product kind

- The kind is `car`. The collection route is `cars` (`/v1/cars`, web `/cars`, checkout `kind=cars`).
- A kind registry replaces every `hotel ? … : flight` branch. Each kind declares:
  - catalog path, search parser, offer builder, filters and sort;
  - cancellation terms;
  - fulfilled status (`confirmed` for cars);
  - party size and the time zone for deadlines;
  - required traveler fields;
  - the sold-out message.
- An unknown kind fails closed with `UNSUPPORTED_KIND` (HTTP 400). It is never treated as a flight.

## Locations

Rental counters: YYZ, YVR, YYC, YUL, BZE, JFK, MIA, LHR. Each has a label, an IANA zone, counter hours 07:00–23:00 local time, and a country code.

## Search: `GET /v1/cars`

| Query | Rule |
|---|---|
| `pickup` | Required. A supported location code. |
| `dropoff` | Optional. Defaults to `pickup`. Must be in the same country as `pickup`, otherwise `INVALID_ROUTE`. |
| `pickupDate`, `pickupTime` | Required. `YYYY-MM-DD` and `HH:MM`, interpreted in the pickup zone. Must be in the future. Must fall within counter hours, otherwise `OUTSIDE_COUNTER_HOURS`. |
| `dropoffDate`, `dropoffTime` | Required. Interpreted in the drop-off zone. Must be after pickup. |
| rental length | 1–30 days, rounded up per 24h started. |
| `driverAge` | An age band: `21_24`, `25_69` or `70_plus`. The default is `25_69`. Under 21 is not offered (`DRIVER_AGE_UNSUPPORTED`). We never collect a date of birth. |
| `vehicleClass` | Optional filter: economy, compact, midsize, fullsize, suv, premium, minivan. |
| `transmission` | Optional filter: automatic or manual. |
| `refundable` | Optional filter: `true`. |
| `sort` | `recommended`, `price` or `price_desc`. |

The response uses the same page shape as hotels and flights.

## Car offer (kind `car`)

Base fields are the same as the other offers: `id`, `kind`, `title`, `subtitle`, `totalMinor`, `currency`, `refundable`, `terms`, `capabilities` and `details`.

- **title:** the vehicle, for example "Toyota Corolla or similar".
- **subtitle:** the supplier and the pickup label.
- **details:**
  - pickup and drop-off: `pickup` and `dropoff` codes, `pickupLabel`, `dropoffLabel`, `pickupLocal` and `dropoffLocal` (ISO local date-times), `pickupZone`, `dropoffZone`;
  - dates (used for retention): `startDate` (the pickup local date) and `endDate` (the drop-off local date);
  - the vehicle: `rentalDays`, `vehicleClass`, `vehicleName`, `seats`, `bags`, `doors`, `transmission`, `fuelPolicy` (`full_to_full`), `airConditioning` (boolean);
  - mileage: `mileage` (`unlimited` or `limited`), `includedKm` (null when unlimited), `extraKmMinor`;
  - the counter: `counter` (`in_terminal` or `shuttle`), `supplier`, `driverAgeBand`, `drivers` (1);
  - fees: `depositMinor` and `depositCurrency`, `youngDriverFeeMinor`, `oneWayFeeMinor`;
  - the price breakdown: `baseMinor`, `taxMinor`, `feeMinor`.
- **Pricing**, in integer minor units:
  - `base = dailyRate × rentalDays`;
  - `youngDriverFee = 2500 × rentalDays` for band `21_24`;
  - `oneWayFee = 7500` when drop-off is a different location;
  - `total = base + youngDriverFee + oneWayFee + tax`, charged online in the offer currency (the young-driver and one-way fees are part of the online total, never collected at the counter);
  - the deposit is a counter hold and is never captured online.
- **Counter currency (product decision, contract v1.2.1):** every pay-at-counter amount, `depositMinor` and `extraKmMinor`, is in `details.depositCurrency`, which can differ from the offer currency. Clients show those amounts in `depositCurrency` and never in `Offer.currency`; only the online amounts (`baseMinor`, `feeMinor`, `taxMinor`, `totalMinor` and the cancellation fees) use the offer currency.
- **Cancellation:** refundable offers are free until 24 elapsed hours before pick-up (in the pick-up zone), then cost 1500 until pick-up. Non-refundable (prepaid) offers have capabilities `['book','receipt']`.
- **Cancellation tier on offers and quotes (product decision, contract v1.2.2):** search results (`GET /v1/cars`), offer detail (`GET /v1/offers/{id}`) and quotes (`POST /v1/quotes`, as `Quote.details.cancellation`) carry `details.cancellation`, a `CancellationStatus` computed by the server for the request instant with the same rule as `Trip.details.cancellation` (`integrations/travel/shared/cancellation.mjs`, from the counter-local pick-up):
  - more than 24 hours before pick-up: `{ tier: 'free', feeMinor: 0, deadlineAt: <pick-up − 24h>, lateFeeMinor: 1500 }`;
  - inside 24 hours of pick-up: `{ tier: 'late', feeMinor: 1500, deadlineAt: <pick-up>, lateFeeMinor: 1500 }`, and the passed free-cancellation fields (`cancellationDeadline`, `cancellationTimeZone`, `cancellationDeadlineAt`) are omitted from the offer and from the stored quote, so no "Free cancellation until" step can be shown;
  - at or after pick-up (offers only reach this in tests; search refuses a started pick-up): `{ tier: 'none', lateFeeMinor: 1500 }`;
  - prepaid rates: `{ tier: 'none' }`.
  Hotels and flights carry the same object (`tier: 'fee'` with their fixed fee until the property or airline deadline, `none` once it has passed). On offers and quotes `feeMinor` is never capped (nothing is refunded yet). The field is optional: a quote omits it when the supplier's terms do not arrive within 1.5 seconds, and clients then show the generic terms, never a passed deadline as a promise. Clients render the tier and compute no rules.
  A quote never outlives the tier it shows: `Quote.expiresAt` is the usual 15 minutes, or the tier's `deadlineAt` (the free or fee deadline, or a car's pick-up) when that comes first, the same bound cancellation quotes use. A car quoted 10 minutes before its free deadline therefore expires at that deadline and cannot be bought under a passed "Free cancellation until" promise; the fresh quote shows the late tier (`modules/bookings/service.mjs quoteExpiry`).
- **Traveler copy from the API (contract v1.2.2):** terms name the currency and say pick-up: "Free cancellation until 24 hours before pick-up. After that, cancelling before pick-up costs USD 15.00. The deposit is held at the counter and is not charged online." (prepaid: "This prepaid rate is nonrefundable. The deposit is held at the counter and is not charged online."). Hotel and flight terms read "Cancel before the deadline for a refund less a USD 25.00 fee." / "... less a USD 75.00 fee.". Validation messages say "pick-up" (for example "Choose a pick-up location.", "Choose a drop-off after pick-up.", "Return the car in the same country as pick-up.", "Pick-up counters are open 07:00–23:00 local time.").

## Fixtures (synthetic, fictional suppliers)

The suppliers are Maple Drive, Northbound Rentals and Harbour Car Hire. The fixtures mirror the hotel and flight scenarios:

| id | Purpose |
|---|---|
| `car-refundable` | Economy, refundable. |
| `car-nonrefundable` | Compact, prepaid. |
| `car-reprice` | Scenario `rate_changes_then_expires`. |
| `car-sold-out` | Scenario `sold_out`: "This vehicle class is no longer available." |
| `car-timeout` | Scenario `accept_then_timeout`. |
| `car-unavailable` | Scenario `provider_unavailable`. |
| `car-risk-hold` | Scenario `risk_hold`. |
| `car-refund-outage` | Scenario `refund_processor_unavailable`: the synthetic refund processor is down for this booking from the start, for every refund (traveler cancellation, finance-approved staff refund or compensation). Refunds stay pending with attempts and a next check, then go to review, until `scenario.py restore-refunds` clears the outage (`refund-outage` arms it again). |

Normal SUV, minivan, premium, electric-style midsize and manual-compact offers fill the catalog.

## Quotes and bookings

`QuoteRequest` gains `pickup`, `dropoff`, `pickupDate`, `pickupTime`, `dropoffDate`, `dropoffTime` and `driverAge` for kind `car`. The server rebuilds the offer from these values and never trusts client prices. A booking needs the lead driver's name (as written on their licence, 1–80 characters) and an optional contact email. There is one driver, and the passenger count is 1.

The database is changed only by an additive migration, `033-car-rentals.sql`:
- the kind check becomes `hotel | flight | car`;
- `travel_quotes.kind` is added;
- a `travel_car_rentals` detail row is added for each car booking, with checks on codes, classes, the age band, fees ≥ 0, and pickup before drop-off.

Migration numbers are reserved by the integration lead. `034-payment-intent-idempotency.sql` (backend, contract v1.2.2 wave) adds the synthetic payment ledger's `idempotency_key` column so a released velocity-race hold can be authorized again under a fresh key; it does not touch the car tables.

## Clients

- **Web:**
  - `/cars` results, with filters for class, transmission, supplier, free cancellation and seats;
  - `/cars/[id]` detail: specs, what is included and what is not, the deposit and pay-at-counter fees, pickup instructions, a cancellation timeline and a price card;
  - a car mode in the search form: pickup, an optional different drop-off, date and time pairs, the driver age band, and inline validation;
  - checkout `kind=cars` and a trip display.
  - No personal data goes in URLs. The age is a band.
- **Staff:** case, risk and refund records show car facts (pickup, drop-off, class, supplier) through the existing projection with minimal fields. Since contract v1.2.2 `fields.pickup` and `fields.dropoff` read `<counter code> · <Mon, Jan 11, 2027> · <HH:MM> (<place> time)`, for example `YYZ · Mon, Jan 11, 2027 · 10:00 (Toronto time)`: the counter's own wall time (24-hour) and its zone as a place, never an ISO date, an IANA id or "local".
- **Mobile:** a Cars tab, search, results, detail, checkout and trip, built on the regenerated Dart client.

## Tests every team adds

- Unit tests: kind registry, car pricing, every validation rule (past pickup, counter hours, >30 days, cross-country one-way, age band) and cancellation deadline math.
- Contract tests: the car adapter passes the shared adapter harness, and the OpenAPI examples validate.
- UI: component tests for the car search form validation and car result rendering, plus a browser journey covering search → detail → checkout → trip → cancel.

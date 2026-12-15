// Duffel travel adapter: Duffel flights (kind 'flight') and Duffel Stays (kind 'hotel') behind the TravelSupplier
// port, built from live-template.mjs. It translates only: prices, travelers, cancellation terms and errors are mapped
// into DJL shapes and every business decision stays in the domain services.
//
// Documentation this file follows (fetched 2026-12; each mapping below cites its page):
//   Requests (Bearer token, Duffel-Version v2, JSON under "data")  https://duffel.com/docs/api/overview/making-requests
//   Test and live mode (test tokens start duffel_test_)              https://duffel.com/docs/api/overview/test-mode
//   Status codes, errors, rate limits, order and booking creation    https://duffel.com/docs/api/overview/response-handling
//   Pagination (meta.after cursors, limit 1-200)                     https://duffel.com/docs/api/overview/pagination
//   Offer requests, offers                                           https://duffel.com/docs/api/v2/offer-requests
//                                                                    https://duffel.com/docs/api/v2/offers
//   Orders (create, get, list with offer_id and sort filters)        https://duffel.com/docs/api/v2/orders
//   Order cancellations (pending quote, then confirm)                https://duffel.com/docs/api/v2/order-cancellations
//   Stays search, search results (fetch all rates), rates            https://duffel.com/docs/api/v2/search
//                                                                    https://duffel.com/docs/api/v2/search-result
//                                                                    https://duffel.com/docs/api/v2/accommodation
//   Stays quotes, bookings (create, get, list, cancel)               https://duffel.com/docs/api/v2/quotes
//                                                                    https://duffel.com/docs/api/v2/bookings
//   Places suggestions (destination text to coordinates)             https://duffel.com/docs/api/v2/places
//   Webhooks and the X-Duffel-Signature scheme                       https://duffel.com/docs/api/v2/webhooks
//                                                                    https://duffel.com/docs/guides/receiving-webhooks
//
// What Duffel does not document, and how the adapter handles it (see the open questions in the lane report):
//   - No idempotency key on any endpoint (the errors page warns that retrying a 202 may duplicate a booking). The DJL
//     booking id is stored in order and booking metadata (djl_booking_id); create looks the booking up first and returns
//     the existing order, and lookup finds it again by scanning the documented list endpoints.
//   - No lookup by client reference. Flights: GET /air/orders?offer_id= (exact) or sort=-created_at within a window.
//     Stays: GET /stays/bookings has no filter or sort, so the scan is bounded and an incomplete scan is retryable,
//     never a null that could start a second booking.
//   - No change, hold or partial-refund flow is wired, so 'change', 'hold' and 'partial_refund' are not declared.
//   - Car rates are read-only. A rate is not a bookable offer and cannot enter checkout.
import { isDeepStrictEqual } from 'node:util';
import { capabilityMapper, assertSupportedKind } from '../capabilities.mjs';
import { ProviderError, ProviderRejectedError, ProviderUncertainError, ProviderUnavailableError, providerErrorForStatus,
  withProviderErrors } from '../errors.mjs';
import { requestJson, verifyHmacWebhook } from '../live-template.mjs';
import { assertPort } from '../ports.mjs';
import { rentalOperations } from './duffel-rentals.mjs';
import { supplierPolicy } from './shared/offer-policy.mjs';
import { localInstant, offerExpiryMs } from './shared/time.mjs';

export const DUFFEL_ID = 'duffel';
export const DUFFEL_KINDS = Object.freeze(['flight', 'hotel']);
// https://duffel.com/docs/api/overview/making-requests: "Duffel-Version: v2" on every request.
const API_VERSION = 'v2';
// https://duffel.com/docs/api/overview/response-handling ("Order and booking creation"): creation can take up to
// 120 s, "You must set a HTTP client timeout of at least 130s".
const CREATE_TIMEOUT_MS = 130_000;
const READ_TIMEOUT_MS = 15_000;
const SEARCH_TIMEOUT_MS = 30_000;
// https://duffel.com/docs/api/v2/offer-requests: supplier_timeout in ms, 2 to 60 seconds, default 20000.
const SUPPLIER_TIMEOUT_MS = 20_000;
// Search, list and fetch-all-rates responses carry full itineraries and room data, so they may exceed the template's
// 1 MiB default; the cap stays finite.
const LARGE_RESPONSE_BYTES = 8 * 1024 * 1024;
const ERROR_BODY_BYTES = 64 * 1024;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
// Duffel ids are a resource prefix and an alphanumeric body (examples on every API page: off_, orq_, ord_, ore_, srr_,
// rat_, quo_, bok_, acc_).
const DUFFEL_REF = prefix => new RegExp('^' + prefix + '_[A-Za-z0-9]{1,64}$');
const OFFER_REF = DUFFEL_REF('off');
const ORDER_REF = DUFFEL_REF('ord');
const SEARCH_RESULT_REF = DUFFEL_REF('srr');
const RATE_REF = DUFFEL_REF('rat');
const BOOKING_REF = DUFFEL_REF('bok');
const ACCOMMODATION_REF = DUFFEL_REF('acc');
// DJL's public offer ids are /^[a-z0-9-]{1,80}$/ and '<kind>-<reference>' (validation/schema.mjs offerId,
// validation/requests.mjs offerKindModule); Duffel ids are mixed case. See "offer ids" below.
const PUBLIC_OFFER_ID_MAX = 80;
const DUFFEL_BODY = /^[A-Za-z0-9]{1,64}$/;
// Metadata key for the DJL booking id. https://duffel.com/docs/api/v2/orders (create body, metadata): string pairs,
// keys at most 40 characters of letters, digits, dashes or underscores; "You should not store sensitive information".
export const BOOKING_METADATA_KEY = 'djl_booking_id';
const DATE = /^\d{4}-\d{2}-\d{2}$/;
const IATA = /^[A-Z]{3}$/;
const E164 = /^\+[1-9][0-9]{6,14}$/;
const EMAIL = /^[^\s@]{1,64}@[^\s@]{1,190}$/;

// ---------------------------------------------------------------------------------------------- money
// Duffel amounts are decimal strings with a separate ISO 4217 currency
// (https://duffel.com/docs/api/v2/offers: total_amount "45.00", total_currency "GBP"). DJL uses integer minor units,
// so the exponent comes from ISO 4217; every currency not listed has two decimals.
const EXPONENTS = new Map([
  ...['BIF', 'CLP', 'DJF', 'GNF', 'ISK', 'JPY', 'KMF', 'KRW', 'PYG', 'RWF', 'UGX', 'UYI', 'VND', 'VUV', 'XAF', 'XOF', 'XPF']
    .map(code => [code, 0]),
  ...['BHD', 'IQD', 'JOD', 'KWD', 'LYD', 'OMR', 'TND'].map(code => [code, 3]),
  ['CLF', 4], ['UYW', 4],
]);

export const currencyExponent = currency => EXPONENTS.get(currency) ?? 2;
const isCurrency = value => typeof value === 'string' && /^[A-Z]{3}$/.test(value);

/** "123.45" in USD -> 12345. Undefined for anything that is not an exact, non-negative amount in that currency. */
export function toMinor(amount, currency) {
  if (!isCurrency(currency) || typeof amount !== 'string' || !/^\d{1,15}(?:\.\d{1,8})?$/.test(amount)) return undefined;
  const exponent = currencyExponent(currency);
  const [whole, fraction = ''] = amount.split('.');
  if (/[1-9]/.test(fraction.slice(exponent))) return undefined;
  const minor = Number(whole + fraction.slice(0, exponent).padEnd(exponent, '0'));
  return Number.isSafeInteger(minor) ? minor : undefined;
}

/** 12345 in USD -> "123.45" (the exact string Duffel expects back, for example a balance payment amount). */
export function fromMinor(minor, currency) {
  const exponent = currencyExponent(currency);
  const digits = String(minor).padStart(exponent + 1, '0');
  return exponent ? digits.slice(0, -exponent) + '.' + digits.slice(-exponent) : digits;
}

const moneyText = (currency, minor) => currency + ' ' + fromMinor(minor, currency);
const text = (value, max = 200) => typeof value === 'string' && value.length <= max ? value : undefined;
const instant = value => {
  const time = typeof value === 'string' ? Date.parse(value) : NaN;
  return Number.isFinite(time) ? new Date(time).toISOString() : undefined;
};

// ---------------------------------------------------------------------------------------------- errors
// https://duffel.com/docs/api/overview/response-handling (Errors): {errors: [{type, code, title, message,
// documentation_url}], meta: {request_id, status}}. Only the code and type are read; titles and messages never leave
// this function. Codes and their meanings are from the same page's tables.
const CODE_MAP = Object.freeze({
  // Offer or rate gone.
  offer_no_longer_available: 'SOLD_OUT', offer_expired: 'SOLD_OUT', rate_unavailable: 'SOLD_OUT',
  result_no_longer_available: 'SOLD_OUT',
  price_changed: 'PRICE_CHANGED',
  // Cancellation.
  order_not_cancellable: 'NOT_CANCELLABLE', too_late_to_cancel: 'NOT_CANCELLABLE', already_cancelled: 'NOT_CANCELLABLE',
  // "Pending cancellation expired": nothing was cancelled, a fresh pending cancellation may be created.
  expired_confirmation: 'PROVIDER_UNAVAILABLE',
  // A booking for this search, offer or quote was already attempted or confirmed ("a webhook will follow"): the outcome
  // of an earlier attempt is unknown to this call, so reconcile, never report failure.
  offer_request_already_booked: 'OUTCOME_UNKNOWN', order_creation_already_attempted: 'OUTCOME_UNKNOWN',
  booking_already_attempted: 'OUTCOME_UNKNOWN', booking_already_confirmed: 'OUTCOME_UNKNOWN',
  booking_exists_for_specified_quote: 'OUTCOME_UNKNOWN',
  // Definitive refusals. insufficient_balance and payment_declined concern DJL's Duffel balance, not the traveler's card.
  order_not_created: 'SUPPLIER_REJECTED', duplicate_booking: 'SUPPLIER_REJECTED', insufficient_balance: 'SUPPLIER_REJECTED',
  payment_declined: 'SUPPLIER_REJECTED', high_fraud_risk: 'SUPPLIER_REJECTED',
  // Configuration of this integration.
  invalid_version_header: 'PROVIDER_MISCONFIGURED', missing_version_header: 'PROVIDER_MISCONFIGURED',
  unsupported_version: 'PROVIDER_MISCONFIGURED', unavailable_in_version: 'PROVIDER_MISCONFIGURED',
  invalid_content_type_header: 'PROVIDER_MISCONFIGURED', missing_content_type_header: 'PROVIDER_MISCONFIGURED',
  unsupported_format: 'PROVIDER_MISCONFIGURED', missing_data_param: 'PROVIDER_MISCONFIGURED',
  invalid_data_param: 'PROVIDER_MISCONFIGURED',
  not_found: 'NOT_FOUND',
});
const TYPE_MAP = Object.freeze({
  validation_error: 'INVALID_INPUT', airline_error: 'SUPPLIER_REJECTED', invalid_state_error: 'SUPPLIER_REJECTED',
  fraud_error: 'SUPPLIER_REJECTED', authentication_error: 'PROVIDER_MISCONFIGURED',
});

/**
 * Map one Duffel error response to the taxonomy.
 * @param {number} status HTTP status
 * @param {{type?: unknown, code?: unknown}|undefined} error first entry of the documented errors array
 * @param {{provider?: string, operation: string, retryAfterSeconds?: number}} context
 */
export function duffelError(status, error, context) {
  const code = typeof error?.code === 'string' && /^[a-z_]{2,64}$/.test(error.code) ? error.code : undefined;
  const type = typeof error?.type === 'string' && /^[a-z_]{2,64}$/.test(error.type) ? error.type : undefined;
  const options = { ...context, ...(code ? { providerCode: code.toUpperCase() } : {}) };
  // 503: "We know for sure that no booking was created in the supplier systems ... you can retry", on every endpoint.
  if (status === 503) return new ProviderUnavailableError(options);
  // 429 rate_limit_exceeded: "retry your request after the time specified in the ratelimit-reset header".
  if (status === 429 || type === 'rate_limit_error') return new ProviderUnavailableError({ ...options, code: 'RATE_LIMITED' });
  // 500 and 502 ("You should not retry", airline_internal among them) and 504: whatever the body says, a mutating call
  // may have landed, so the template's rule decides (OUTCOME_UNKNOWN on a mutation, retryable on a read).
  if (status >= 500) return providerErrorForStatus(status, options);
  const mapped = (code && CODE_MAP[code]) ?? (type && TYPE_MAP[type]);
  if (mapped === 'OUTCOME_UNKNOWN') return new ProviderUncertainError(options);
  if (mapped === 'PROVIDER_UNAVAILABLE') return new ProviderUnavailableError(options);
  if (mapped) return new ProviderRejectedError(mapped, options);
  // 401, 403, 404 and anything undocumented: the template's status rules.
  return providerErrorForStatus(status, options);
}

// https://duffel.com/docs/api/overview/response-handling (Rate limiting): ratelimit-reset is an RFC 2616 date.
export function retryAfterFromReset(headers, now) {
  const reset = Date.parse(headers?.get?.('ratelimit-reset') ?? '');
  if (!Number.isFinite(reset)) return undefined;
  return Math.min(3600, Math.max(1, Math.ceil((reset - now.getTime()) / 1000)));
}

// Statuses whose documented error body decides the taxonomy code. 404 is left to requestJson (a lookup returns null)
// and other 5xx to its mutating/read rule.
const BODY_MAPPED = new Set([400, 409, 422, 429, 503]);

function duffelFetch(fetchImpl, context, clock) {
  return async (url, init) => {
    const response = await fetchImpl(url, init);
    if (response.ok || !BODY_MAPPED.has(response.status)) return response;
    let first;
    try {
      const declared = Number(response.headers?.get?.('content-length'));
      if (!(Number.isFinite(declared) && declared > ERROR_BODY_BYTES)) {
        const body = await response.text();
        if (Buffer.byteLength(body) <= ERROR_BODY_BYTES) {
          const errors = JSON.parse(body)?.errors;
          if (Array.isArray(errors)) first = errors[0];
        }
      }
    } catch { /* an unreadable error body maps by status alone */ }
    const retryAfterSeconds = response.status === 429 ? retryAfterFromReset(response.headers, clock()) : undefined;
    throw duffelError(response.status, first, { ...context, ...(retryAfterSeconds ? { retryAfterSeconds } : {}) });
  };
}

// ---------------------------------------------------------------------------------------------- flights mapping
const FLIGHT_CAPABILITIES = ['book', 'receipt'];

function flightLeg(slice) {
  const segments = Array.isArray(slice?.segments) ? slice.segments : [];
  const first = segments[0];
  const last = segments.at(-1);
  if (!first || !last) return undefined;
  const departureLocal = text(first.departing_at, 40);
  const arrivalLocal = text(last.arriving_at, 40);
  const origin = text(first.origin?.iata_code, 3);
  const destination = text(last.destination?.iata_code, 3);
  if (!departureLocal || !arrivalLocal || !origin || !destination) return undefined;
  const duration = /^P(?:(\d+)D)?T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$/.exec(slice.duration);
  const minutes = duration && (Number(duration[1] || 0) * 1440 + Number(duration[2] || 0) * 60 +
    Number(duration[3] || 0) + Math.round(Number(duration[4] || 0) / 60));
  const dayOffset = (Date.parse(arrivalLocal.slice(0, 10)) - Date.parse(departureLocal.slice(0, 10))) / 86400000;
  return {
    ...(Number.isSafeInteger(minutes) && minutes > 0 ? { durationMinutes: minutes } : {}),
    ...(Number.isInteger(dayOffset) ? { dayOffset } : {}),
    origin, destination, originLabel: text(first.origin?.name), destinationLabel: text(last.destination?.name),
    departureLocal, arrivalLocal, departureTimeZone: text(first.origin?.time_zone, 64), arrivalTimeZone: text(last.destination?.time_zone, 64),
    duration: text(slice.duration, 40), stops: segments.length - 1,
    flights: segments.map(segment => ({
      carrier: text(segment.marketing_carrier?.iata_code, 3), number: text(segment.marketing_carrier_flight_number, 8),
      origin: text(segment.origin?.iata_code, 3), destination: text(segment.destination?.iata_code, 3),
      departureLocal: text(segment.departing_at, 40), arrivalLocal: text(segment.arriving_at, 40),
    })),
  };
}

// departing_at is the origin's local time without an offset; the origin carries its tz database zone
// (https://duffel.com/docs/api/v2/offers, slices[].segments[]).
function localToInstant(local, zone) {
  if (!local || !zone) return undefined;
  try {
    const value = localInstant(local.replace(/(\.\d+)?Z?$/, ''), zone);
    return Number.isFinite(value?.getTime()) ? value.toISOString() : undefined;
  } catch {
    return undefined;
  }
}

/**
 * Duffel offer -> NormalizedOffer. Undefined when the price cannot be expressed exactly (unknown currency exponent,
 * a split in another currency, or neither base nor tax given).
 * https://duffel.com/docs/api/v2/offers: total_amount includes taxes; base_amount excludes them; tax_amount and
 * tax_currency are nullable. conditions.refund_before_departure is {allowed, penalty_amount, penalty_currency} or null;
 * penalty_amount is null when not allowed or unknown.
 */
export function mapFlightOffer(raw) {
  // This checkout does not collect identity documents. Do not offer a
  // fare that would require them at order creation.
  if (raw?.passenger_identity_documents_required === true) return undefined;
  const id = flightOfferId(raw?.id);
  if (!id || offerExpiryMs(raw.expires_at) === -Infinity) return undefined;
  const currency = raw.total_currency;
  const totalMinor = toMinor(raw.total_amount, currency);
  if (totalMinor === undefined) return undefined;
  const base = raw.base_currency === currency ? toMinor(raw.base_amount, currency) : undefined;
  const tax = raw.tax_currency === currency ? toMinor(raw.tax_amount, currency) : undefined;
  let baseMinor;
  if (base !== undefined && base <= totalMinor) baseMinor = base;
  else if (tax !== undefined && tax <= totalMinor) baseMinor = totalMinor - tax;
  else return undefined;
  const legs = (Array.isArray(raw.slices) ? raw.slices : []).map(flightLeg);
  if (!legs.length || legs.some(leg => !leg)) return undefined;
  const departureAt = localToInstant(legs[0].departureLocal, legs[0].departureTimeZone);
  const rule = raw.conditions?.refund_before_departure;
  const penaltyMinor = rule?.allowed === true && rule.penalty_currency === currency ? toMinor(rule.penalty_amount, currency) : undefined;
  const refundable = penaltyMinor !== undefined && penaltyMinor <= totalMinor && departureAt !== undefined;
  const carrier = text(raw.owner?.name) ?? 'Flight';
  const cabin = text(raw.slices?.[0]?.segments?.[0]?.passengers?.[0]?.cabin_class, 40) ?? null;
  const passengers = Array.isArray(raw.passengers) ? raw.passengers.length : 0;
  return {
    id, kind: 'flight', propertyFeeMinor: 0, unitMinor: Math.round(totalMinor / Math.max(1, passengers)), title: carrier, subtitle: legs[0].origin + ' · ' + legs[0].destination, currency,
    baseMinor, taxMinor: totalMinor - baseMinor, totalMinor,
    capabilities: refundable ? [...FLIGHT_CAPABILITIES, 'cancel', 'refund'] : [...FLIGHT_CAPABILITIES],
    terms: refundable
      ? 'Refundable before departure less a ' + moneyText(currency, penaltyMinor) + ' airline fee.'
      : 'This fare is nonrefundable.',
    details: {
      origin: legs[0].origin, destination: legs[0].destination, startDate: legs[0].departureLocal.slice(0, 10),
      ...(legs.length > 1 ? { endDate: legs.at(-1).departureLocal.slice(0, 10) } : {}),
      passengers, carrier, carrierCode: text(raw.owner?.iata_code, 3) ?? null, cabin, segments: legs,
      ...(legs.every(leg => leg.durationMinutes) ? { durationMinutes: legs.reduce((sum, leg) => sum + leg.durationMinutes, 0) } : {}),
      departureAt: departureAt ?? null, expiresAt: instant(raw.expires_at) ?? null,
      refundBeforeDeparture: { allowed: rule?.allowed === true ? true : rule?.allowed === false ? false : null,
        penaltyMinor: penaltyMinor ?? null },
      ...(refundable ? { cancellationDeadlineAt: departureAt } : {}),
      identityDocumentsRequired: raw.passenger_identity_documents_required === true,
      requiresInstantPayment: raw.payment_requirements?.requires_instant_payment !== false,
      ...(passengers >= 1 && passengers <= 9 ? { travelerRequirements: flightRequirements(passengers) } : {}),
    },
  };
}

// ---------------------------------------------------------------------------------------------- stays mapping
const paymentMethods = rate => (Array.isArray(rate?.available_payment_methods) ? rate.available_payment_methods.flat() : []);

/**
 * True when DJL can sell the rate as it charges today: the whole price now, paid from DJL's Duffel balance.
 * https://duffel.com/docs/api/v2/accommodation (rates): payment_type pay_now | deposit | guarantee;
 * available_payment_methods "balance" can be paid with the Duffel Balance. Deposit and guarantee rates split payment
 * with the property and are not offered (open question).
 */
export const bookableRate = rate => rate?.payment_type === 'pay_now' && paymentMethods(rate).includes('balance');

/**
 * https://duffel.com/docs/api/v2/accommodation (rates): total_amount "always equals base_amount + tax_amount +
 * fee_amount"; base and tax are null when unknown; due_at_accommodation_amount is "not included in the total_amount".
 * cancellation_timeline: [{refund_amount, currency, before}] in ascending order; "In the event we get no cancellation
 * information for a rate, we return these as non-refundable".
 */
function stayPrice(source) {
  const currency = source.total_currency;
  const totalMinor = toMinor(source.total_amount, currency);
  if (totalMinor === undefined) return undefined;
  const amount = (value, unit) => value === null || value === undefined ? null : unit === currency ? toMinor(value, currency) : undefined;
  const fee = amount(source.fee_amount, source.fee_currency ?? currency);
  const base = amount(source.base_amount, source.base_currency ?? currency);
  const tax = amount(source.tax_amount, source.tax_currency ?? currency);
  if (fee === undefined || base === undefined || tax === undefined) return undefined;
  let baseMinor;
  if (base !== null) baseMinor = base;
  else if (tax !== null) baseMinor = totalMinor - tax - (fee ?? 0);
  else return undefined;
  if (!(baseMinor >= 0 && baseMinor <= totalMinor)) return undefined;
  const due = source.due_at_accommodation_amount;
  const dueCurrency = source.due_at_accommodation_currency ?? currency;
  const dueMinor = due === null || due === undefined ? undefined : toMinor(due, dueCurrency);
  return { currency, totalMinor, baseMinor, taxMinor: totalMinor - baseMinor, dueMinor, dueCurrency, dueKnown: dueMinor !== undefined };
}

function stayTimeline(entries, currency, totalMinor) {
  if (!Array.isArray(entries)) return [];
  const tiers = [];
  for (const entry of entries) {
    const refundMinor = entry?.currency === currency ? toMinor(entry.refund_amount, currency) : undefined;
    const before = instant(entry?.before);
    // One unreadable tier makes the whole timeline unknown, which Duffel itself treats as non-refundable.
    if (refundMinor === undefined || refundMinor > totalMinor || !before) return [];
    tiers.push({ refundMinor, before });
  }
  return tiers.sort((a, b) => Date.parse(a.before) - Date.parse(b.before));
}

// ---------------------------------------------------------------------------------------------- offer ids
// The public API and both clients accept offer ids of the form <kind>-<reference> in lower case, at most 80
// characters. Duffel ids are a resource prefix and a mixed-case alphanumeric body (off_0000A3tQSmKyqOrcySrGbo), so the
// adapter encodes them reversibly and in lower case, with no server-side state:
//   body      -> lower-case body '-' bitmask of the upper-case positions in base 36 (canonical, no leading zeros)
//   flight    -> 'flight-' + encode(offer body)                                    (prefix off_ implied)
//   hotel     -> 'hotel-' + encode(search result body) + '-' + encode(rate body)  (prefixes srr_ and rat_ implied)
// Duffel's documented ids have a 22-character body (examples on https://duffel.com/docs/api/v2/offers and
// https://duffel.com/docs/api/v2/search-result), which encodes to 35 characters for a flight and 63 for a stay. An id
// that would exceed 80 characters is not offered (the offer is dropped from search), never truncated.

/** 'A1b' -> 'a1b-1': lower-case body and the bitmask of its upper-case positions (base 36). */
export function encodeDuffelBody(body) {
  if (typeof body !== 'string' || !DUFFEL_BODY.test(body)) return undefined;
  let mask = 0n;
  for (let index = body.length - 1; index >= 0; index--) mask = (mask << 1n) | (/[A-Z]/.test(body[index]) ? 1n : 0n);
  return body.toLowerCase() + '-' + mask.toString(36);
}

/** The inverse of encodeDuffelBody; undefined unless `lower` and `maskText` are exactly what it would produce. */
export function decodeDuffelBody(lower, maskText) {
  if (typeof lower !== 'string' || !/^[a-z0-9]{1,64}$/.test(lower) || typeof maskText !== 'string' ||
      !/^(?:0|[1-9a-z][0-9a-z]{0,13})$/.test(maskText)) return undefined;
  let mask = 0n;
  for (const digit of maskText) mask = mask * 36n + BigInt(parseInt(digit, 36));
  let body = '';
  for (let index = 0; index < lower.length; index++) {
    const upper = ((mask >> BigInt(index)) & 1n) === 1n;
    if (upper && !/[a-z]/.test(lower[index])) return undefined;
    body += upper ? lower[index].toUpperCase() : lower[index];
  }
  return mask >> BigInt(lower.length) === 0n ? body : undefined;
}

const bodyOf = (ref, prefix) => typeof ref === 'string' && ref.startsWith(prefix + '_') ? ref.slice(prefix.length + 1) : undefined;
const withinLimit = id => id !== undefined && id.length <= PUBLIC_OFFER_ID_MAX ? id : undefined;

/** Duffel offer id (off_...) -> public offer id 'flight-...'; undefined when it cannot be encoded within 80 characters. */
export function flightOfferId(offerId) {
  if (!OFFER_REF.test(offerId ?? '')) return undefined;
  return withinLimit('flight-' + encodeDuffelBody(bodyOf(offerId, 'off')));
}

/** Duffel search result and rate ids -> public offer id 'hotel-...'; undefined when it cannot fit in 80 characters. */
export function stayOfferId(searchResultId, rateId) {
  if (!SEARCH_RESULT_REF.test(searchResultId ?? '') || !RATE_REF.test(rateId ?? '')) return undefined;
  return withinLimit('hotel-' + encodeDuffelBody(bodyOf(searchResultId, 'srr')) + '-' + encodeDuffelBody(bodyOf(rateId, 'rat')));
}

/**
 * Public offer id -> {kind: 'flight', offerId} or {kind: 'hotel', searchResultId, rateId} with the original Duffel ids;
 * undefined for anything this adapter did not issue.
 */
export function parseOfferId(publicId) {
  if (typeof publicId !== 'string' || publicId.length > PUBLIC_OFFER_ID_MAX) return undefined;
  const [kind, ...parts] = publicId.split('-');
  if (kind === 'flight' && parts.length === 2) {
    const body = decodeDuffelBody(parts[0], parts[1]);
    return body ? { kind, offerId: 'off_' + body } : undefined;
  }
  if (kind === 'hotel' && parts.length === 4) {
    const searchBody = decodeDuffelBody(parts[0], parts[1]);
    const rateBody = decodeDuffelBody(parts[2], parts[3]);
    return searchBody && rateBody ? { kind, searchResultId: 'srr_' + searchBody, rateId: 'rat_' + rateBody } : undefined;
  }
  return undefined;
}

/**
 * One Duffel Stays rate -> NormalizedOffer.
 * @param {{id: string, check_in_date?: string, check_out_date?: string, rooms?: number, guests?: unknown[]}} result
 *   the search result the rate belongs to (https://duffel.com/docs/api/v2/search-result)
 * @param {object} accommodation result.accommodation
 * @param {object} room accommodation.rooms[n]
 * @param {object} rate room.rates[n]; amounts may be overridden by a quote's top-level amounts
 */
export function mapStayRate(result, accommodation, room, rate) {
  const id = stayOfferId(result?.id, rate?.id);
  if (!id || !bookableRate(rate) || offerExpiryMs(rate.expires_at) === -Infinity) return undefined;
  const price = stayPrice(rate);
  if (!price) return undefined;
  const { currency, totalMinor, baseMinor, taxMinor } = price;
  const tiers = stayTimeline(rate.cancellation_timeline, currency, totalMinor);
  const refundable = tiers.some(tier => tier.refundMinor > 0);
  const propertyFeeMinor = price.dueKnown && price.dueCurrency === currency ? price.dueMinor : undefined;
  const name = text(accommodation?.name) ?? 'Hotel';
  const roomName = text(room?.name) ?? null;
  const first = tiers.find(tier => tier.refundMinor > 0);
  let terms = refundable
    ? (first.refundMinor === totalMinor
      ? 'Cancel before ' + first.before + ' for a full refund.'
      : 'Cancel before ' + first.before + ' for a refund of ' + moneyText(currency, first.refundMinor) + '.')
    : 'This rate is nonrefundable.';
  if (propertyFeeMinor) terms += ' Pay ' + moneyText(currency, propertyFeeMinor) + ' separately at the property.';
  else if (price.dueKnown && price.dueMinor) terms += ' Pay ' + moneyText(price.dueCurrency, price.dueMinor) + ' separately at the property.';
  return {
    id, kind: 'hotel', title: name,
    subtitle: [roomName, text(rate.name)].filter(Boolean).join(' · ') || name,
    currency, baseMinor, taxMinor, totalMinor, ...(propertyFeeMinor !== undefined ? { propertyFeeMinor } : {}),
    capabilities: refundable ? ['book', 'receipt', 'cancel', 'refund'] : ['book', 'receipt'],
    terms,
    details: {
      accommodationId: text(accommodation?.id, 80) ?? null, accommodationName: name,
      city: text(accommodation?.location?.address?.city_name) ?? null, countryCode: text(accommodation?.location?.address?.country_code, 2) ?? null,
      checkIn: text(result.check_in_date, 10) ?? null, checkOut: text(result.check_out_date, 10) ?? null,
      rooms: Number.isInteger(result.rooms) ? result.rooms : null, guests: Array.isArray(result.guests) ? result.guests.length : null,
      roomName, rateName: text(rate.name) ?? null, boardType: text(rate.board_type, 40) ?? null,
      expiresAt: instant(rate.expires_at) ?? null,
      cancellationTimeline: tiers,
      ...(refundable ? { cancellationDeadlineAt: tiers.filter(tier => tier.refundMinor > 0).at(-1).before } : {}),
      ...(propertyFeeMinor !== undefined ? { propertyFeeMinor, propertyFeeCurrency: currency } : {}),
      ...(price.dueKnown && price.dueCurrency !== currency ? { dueAtProperty: { amountMinor: price.dueMinor, currency: price.dueCurrency } } : {}),
      dueAtPropertyKnown: price.dueKnown,
      travelerRequirements: stayRequirements(),
    },
  };
}

/** Every bookable rate of one search result, as offers. */
function stayOffers(result) {
  const accommodation = result?.accommodation;
  const offers = [];
  for (const room of Array.isArray(accommodation?.rooms) ? accommodation.rooms : []) {
    for (const rate of Array.isArray(room?.rates) ? room.rates : []) {
      const offer = mapStayRate(result, accommodation, room, rate);
      if (offer) offers.push(offer);
    }
  }
  return offers;
}

// ---------------------------------------------------------------------------------------------- orders mapping
const metadataBookingId = raw => typeof raw?.metadata?.[BOOKING_METADATA_KEY] === 'string' ? raw.metadata[BOOKING_METADATA_KEY] : undefined;

/**
 * Duffel order or stays booking -> SupplierOrder.
 * Orders (https://duffel.com/docs/api/v2/orders): cancelled_at is set only once cancelled; an instant order that exists
 * is booked. Bookings (https://duffel.com/docs/api/v2/bookings): status "confirmed" or "cancelled".
 */
export function mapSupplierOrder(raw) {
  const bookingId = metadataBookingId(raw);
  if (!bookingId || typeof raw?.id !== 'string') return null;
  if (ORDER_REF.test(raw.id)) {
    return { bookingId, providerRef: raw.id, status: raw.cancelled_at ? 'cancelled' : 'accepted', ...orderReferences(raw.booking_reference, raw.documents) };
  }
  if (BOOKING_REF.test(raw.id)) {
    const status = raw.status === 'cancelled' || raw.cancelled_at ? 'cancelled' : raw.status === 'confirmed' ? 'accepted' : 'pending';
    return { bookingId, providerRef: raw.id, status, ...orderReferences(raw.reference) };
  }
  return null;
}

// Supplier references (contract v1.2.6). Orders (https://duffel.com/docs/api/v2/orders): booking_reference is the airline's
// record locator; documents[] lists issued documents, type electronic_ticket with the ticket number in unique_identifier
// (EMD types are not tickets and are left out). Stays bookings (https://duffel.com/docs/api/v2/bookings): reference is the
// booking reference to use with the accommodation (nullable); Duffel documents no voucher. Only printable values of at most
// 64 characters are kept, and a key is present only when it has a value.
const PRINTABLE_REFERENCE = /^[!-~]([ -~]{0,62}[!-~])?$/;
const TICKET_NUMBER = /^[!-~]{1,64}$/;
function orderReferences(reference, documents) {
  const tickets = (Array.isArray(documents) ? documents : [])
    .filter(document => document?.type === 'electronic_ticket' && typeof document.unique_identifier === 'string' && TICKET_NUMBER.test(document.unique_identifier))
    .map(document => ({ type: 'e_ticket', reference: document.unique_identifier }));
  return {
    ...(typeof reference === 'string' && PRINTABLE_REFERENCE.test(reference) ? { reference } : {}),
    ...(tickets.length ? { documents: tickets } : {}),
  };
}

// ---------------------------------------------------------------------------------------------- traveler requirements
// What create() needs, declared on each offer so checkout asks for it (contract v1.2.6 Quote.travelerRequirements; the
// domain computes the date-of-birth range). Orders: every passenger needs title, given_name, family_name, gender, born_on,
// email and phone_number (https://duffel.com/docs/api/v2/orders; the quick-start guide: "each passenger's name, date of
// birth, gender, email and phone number"); passengers are searched as type adult, so 18 or older. Stays bookings: guests
// with given_name and family_name (at least one) plus the lead guest's email and phone_number; no date of birth
// (https://duffel.com/docs/api/v2/bookings).
const FLIGHT_TRAVELER_FIELDS = Object.freeze(['title', 'givenName', 'familyName', 'gender', 'bornOn']);
const STAY_TRAVELER_FIELDS = Object.freeze(['givenName', 'familyName']);
const CONTACT_FIELDS = Object.freeze(['contactEmail', 'contactPhone']);
const ADULT_AGE = 18;
const flightRequirements = passengers => ({ travelers: passengers, fields: [...FLIGHT_TRAVELER_FIELDS], contact: [...CONTACT_FIELDS], minimumAge: ADULT_AGE });
const stayRequirements = () => ({ travelers: 1, fields: [...STAY_TRAVELER_FIELDS], contact: [...CONTACT_FIELDS] });

// ---------------------------------------------------------------------------------------------- travelers
/**
 * DJL travelers -> Duffel order passengers. https://duffel.com/docs/api/v2/orders (create body, passengers): id (from
 * the offer), given_name, family_name, gender (m|f), title (mr|ms|mrs|miss|dr), born_on, email and phone_number
 * (E.164) are all required. Nothing is guessed: a missing field is INVALID_INPUT before any booking call.
 */
export function flightPassengers(offerPassengers, travelers, contact, context) {
  const invalid = () => new ProviderRejectedError('INVALID_INPUT', { ...context, providerCode: 'TRAVELER_DETAILS_REQUIRED' });
  if (!Array.isArray(offerPassengers) || !Array.isArray(travelers) || travelers.length !== offerPassengers.length) throw invalid();
  return offerPassengers.map((passenger, index) => {
    const traveler = travelers[index] ?? {};
    const email = traveler.email ?? contact?.email;
    const phone = traveler.phoneNumber ?? contact?.phoneNumber;
    const fields = {
      id: passenger?.id, given_name: traveler.givenName, family_name: traveler.familyName, born_on: traveler.bornOn,
      gender: traveler.gender, title: traveler.title, email, phone_number: phone,
    };
    if (typeof fields.id !== 'string' || !/^pas_[A-Za-z0-9]{1,64}$/.test(fields.id) ||
        typeof fields.given_name !== 'string' || !fields.given_name.trim() || fields.given_name.length > 100 ||
        typeof fields.family_name !== 'string' || !fields.family_name.trim() || fields.family_name.length > 100 ||
        typeof fields.born_on !== 'string' || !DATE.test(fields.born_on) || !['m', 'f'].includes(fields.gender) ||
        !['mr', 'ms', 'mrs', 'miss', 'dr'].includes(fields.title) || typeof email !== 'string' || !EMAIL.test(email) ||
        typeof phone !== 'string' || !E164.test(phone)) {
      throw invalid();
    }
    return fields;
  });
}

/**
 * DJL travelers -> Duffel Stays guests plus the lead guest's contact. https://duffel.com/docs/api/v2/bookings (create
 * body): guests [{given_name, family_name}] (at least one), email and phone_number (E.164) required.
 */
export function stayGuests(travelers, contact, context) {
  const invalid = () => new ProviderRejectedError('INVALID_INPUT', { ...context, providerCode: 'TRAVELER_DETAILS_REQUIRED' });
  if (!Array.isArray(travelers) || !travelers.length) throw invalid();
  const guests = travelers.map(traveler => {
    if (typeof traveler?.givenName !== 'string' || !traveler.givenName.trim() || traveler.givenName.length > 100 ||
        typeof traveler?.familyName !== 'string' || !traveler.familyName.trim() || traveler.familyName.length > 100) throw invalid();
    return { given_name: traveler.givenName, family_name: traveler.familyName };
  });
  const email = travelers[0].email ?? contact?.email;
  const phone = travelers[0].phoneNumber ?? contact?.phoneNumber;
  if (typeof email !== 'string' || !EMAIL.test(email) || typeof phone !== 'string' || !E164.test(phone)) throw invalid();
  return { guests, email, phone_number: phone };
}

// ---------------------------------------------------------------------------------------------- search criteria
const CABINS = new Set(['economy', 'premium_economy', 'business', 'first']);

function count(value, min, max, context) {
  const number = value === undefined || value === null || value === '' ? 1 : Number(value);
  if (!Number.isInteger(number) || number < min || number > max) throw new ProviderRejectedError('INVALID_INPUT', context);
  return number;
}

/**
 * DJL flight criteria -> offer request body. https://duffel.com/docs/api/v2/offer-requests: slices [{origin,
 * destination, departure_date}], passengers [{type: 'adult'}] (or {age}), cabin_class economy | premium_economy |
 * business | first, max_connections (default 1). Airlines accept at most 9 passengers per order
 * (https://duffel.com/docs/api/v2/orders).
 */
export function offerRequestBody(criteria = {}, context = {}) {
  const origin = String(criteria.origin ?? '').toUpperCase();
  const destination = String(criteria.destination ?? '').toUpperCase();
  const departure = criteria.startDate ?? criteria.departureDate;
  const back = criteria.endDate ?? criteria.returnDate;
  const invalid = () => new ProviderRejectedError('INVALID_INPUT', context);
  if (!IATA.test(origin) || !IATA.test(destination) || origin === destination || typeof departure !== 'string' || !DATE.test(departure)) throw invalid();
  if (back !== undefined && (typeof back !== 'string' || !DATE.test(back) || back <= departure)) throw invalid();
  const passengers = count(criteria.quantity ?? criteria.passengers ?? criteria.guests, 1, 9, context);
  const cabin = typeof criteria.cabin === 'string' ? criteria.cabin.trim().toLowerCase().replace(/ /g, '_') : undefined;
  if (cabin && cabin !== 'any' && !CABINS.has(cabin)) throw invalid();
  const stops = criteria.stops === undefined ? undefined : Number(criteria.stops);
  if (stops !== undefined && ![0, 1, 2].includes(stops)) throw invalid();
  return {
    slices: [{ origin, destination, departure_date: departure }, ...(back ? [{ origin: destination, destination: origin, departure_date: back }] : [])],
    passengers: Array.from({ length: passengers }, () => ({ type: 'adult' })),
    ...(cabin && cabin !== 'any' ? { cabin_class: cabin } : {}),
    ...(stops !== undefined ? { max_connections: stops } : {}),
  };
}

/**
 * DJL hotel criteria -> stays search body, without the location. https://duffel.com/docs/api/v2/search: check_in_date,
 * check_out_date (up to 99 nights), rooms, guests [{type: 'adult'}], and either location {geographic_coordinates,
 * radius 1-100 km} or accommodation {ids, fetch_rates}.
 */
export function staySearchBody(criteria = {}, context = {}) {
  const checkIn = criteria.startDate ?? criteria.checkIn;
  const checkOut = criteria.endDate ?? criteria.checkOut;
  const invalid = () => new ProviderRejectedError('INVALID_INPUT', context);
  if (typeof checkIn !== 'string' || !DATE.test(checkIn) || typeof checkOut !== 'string' || !DATE.test(checkOut) || checkOut <= checkIn) throw invalid();
  const guests = count(criteria.quantity ?? criteria.guests, 1, 20, context);
  const rooms = count(criteria.rooms, 1, guests, context);
  const body = { check_in_date: checkIn, check_out_date: checkOut, rooms, guests: Array.from({ length: guests }, () => ({ type: 'adult' })) };
  if (Array.isArray(criteria.accommodationIds)) {
    if (!criteria.accommodationIds.length || criteria.accommodationIds.length > 10 ||
        criteria.accommodationIds.some(id => typeof id !== 'string' || !ACCOMMODATION_REF.test(id))) throw invalid();
    return { ...body, accommodation: { ids: [...criteria.accommodationIds], fetch_rates: true } };
  }
  const radius = criteria.radiusKm === undefined ? 5 : Number(criteria.radiusKm);
  if (!Number.isInteger(radius) || radius < 1 || radius > 100) throw invalid();
  if (criteria.latitude !== undefined || criteria.longitude !== undefined) {
    const latitude = Number(criteria.latitude);
    const longitude = Number(criteria.longitude);
    if (!(Math.abs(latitude) <= 90) || !(Math.abs(longitude) <= 180)) throw invalid();
    return { ...body, location: { geographic_coordinates: { latitude, longitude }, radius } };
  }
  return { ...body, radius };
}

// ---------------------------------------------------------------------------------------------- webhooks
/**
 * X-Duffel-Signature: "t=<unix seconds>,v1=<lower-case hex HMAC-SHA256>" over "<t>.<raw body>", keyed with the secret
 * returned when the webhook was created (https://duffel.com/docs/guides/receiving-webhooks). Duffel documents no
 * replay window; DJL applies its own (default 300 s) and the inbox also dedupes on the event idempotency_key.
 */
export function verifyDuffelSignature({ secret, raw, header, now = new Date(), toleranceSeconds = 300 }) {
  if (typeof secret !== 'string' || !secret || typeof header !== 'string' || header.length > 512) return false;
  const pairs = Object.fromEntries(header.split(',').map(part => {
    const index = part.indexOf('=');
    return index > 0 ? [part.slice(0, index).trim(), part.slice(index + 1).trim()] : ['', ''];
  }));
  return verifyHmacWebhook({ secret, raw, signature: pairs.v1, timestamp: pairs.t, now, toleranceSeconds });
}

// Events DJL acts on, all translated to the inbox kind booking_updated (the worker then reconciles the booking by
// lookup; the event itself is never trusted for state). Types from https://duffel.com/docs/api/v2/webhook-events/schema.
// Order cancellation, payment, airline credit, cars and ping events are acknowledged and dropped (null): their object is
// not an order or booking carrying DJL's metadata, and DJL's own cancel and reconciliation paths already cover them.
export const DUFFEL_WEBHOOK_EVENTS = Object.freeze(['order.created', 'order.creation_failed', 'order.airline_initiated_change_detected',
  'air.order.changed', 'stays.booking.created', 'stays.booking.cancelled', 'stays.booking_creation_failed']);
const WEBHOOK_EVENT_ID = /^wev_[A-Za-z0-9]{1,64}$/;

/**
 * A verified Duffel webhook -> the DJL inbox envelope {id, bookingId, kind, occurredAt}, or null for an event DJL does
 * not act on. Envelope fields (id wev_..., type, created_at, live_mode, data.object) from
 * https://duffel.com/docs/api/v2/webhooks and the webhook events schema. Duffel does not document the full contents of
 * data.object, so the DJL booking id is read only from the order or booking metadata DJL set (djl_booking_id); an event
 * without it is dropped and the booking is still reconciled by the outbox and the lookup drift pass. An event from the
 * other mode (live_mode) is dropped. Never throws.
 * @param {Buffer|string} raw
 * @param {{mode: 'sandbox'|'live'}} options
 */
export function parseDuffelWebhook(raw, { mode }) {
  let event;
  try {
    event = JSON.parse(Buffer.isBuffer(raw) ? raw.toString('utf8') : String(raw));
  } catch {
    return null;
  }
  if (!event || typeof event !== 'object' || !DUFFEL_WEBHOOK_EVENTS.includes(event.type)) return null;
  if (typeof event.id !== 'string' || !WEBHOOK_EVENT_ID.test(event.id) || event.id.length > 80) return null;
  if (typeof event.live_mode === 'boolean' && event.live_mode !== (mode === 'live')) return null;
  const occurredAt = instant(event.created_at);
  const bookingId = metadataBookingId(event.data?.object);
  if (!occurredAt || !bookingId || !UUID.test(bookingId)) return null;
  return { id: event.id, bookingId: bookingId.toLowerCase(), kind: 'booking_updated', occurredAt };
}

const headerValue = (headers, name) => {
  if (!headers || typeof headers !== 'object') return undefined;
  const key = Object.keys(headers).find(candidate => candidate.toLowerCase() === name);
  const value = key === undefined ? undefined : headers[key];
  return Array.isArray(value) ? undefined : value;
};

// ---------------------------------------------------------------------------------------------- capabilities
// Documented Duffel features -> canonical capabilities. Flights: offer requests (search), get a single offer for the
// latest price (reprice), orders (book, receipt), order cancellations with a refund to the balance (cancel, refund),
// offer conditions.refund_before_departure (cancel_quote). Stays: search, quotes (reprice), bookings, booking cancel,
// rate cancellation_timeline (cancel_quote). Webhooks need a configured secret.
const duffelFeatures = capabilityMapper('travel', {
  offer_requests: 'search', offer_refresh: 'reprice', stays_search: 'search', stays_quotes: 'reprice',
  orders: ['book', 'receipt'], stays_bookings: ['book', 'receipt'],
  order_cancellations: ['cancel', 'refund'], stays_booking_cancel: ['cancel', 'refund'],
  refund_conditions: 'cancel_quote', cancellation_timeline: 'cancel_quote', webhooks: 'webhooks',
});
const KIND_FEATURES = Object.freeze({
  flight: ['offer_requests', 'offer_refresh', 'orders', 'order_cancellations', 'refund_conditions'],
  hotel: ['stays_search', 'stays_quotes', 'stays_bookings', 'stays_booking_cancel', 'cancellation_timeline'],
});

// Compare only the bookable selection and the cancellation terms, not
// volatile provider metadata. Never send these values to a log or error.
function selectionOf(offer) {
  const d = offer.details;
  if (offer.kind === 'hotel') {
    return [d.accommodationId, d.accommodationName, d.checkIn, d.checkOut, d.rooms, d.guests,
      d.roomName, d.rateName, d.boardType, d.cancellationTimeline];
  }
  return [d.passengers, d.carrierCode, d.cabin, d.identityDocumentsRequired, d.refundBeforeDeparture,
    d.segments.map(leg => [leg.origin, leg.destination, leg.departureLocal, leg.arrivalLocal,
      leg.departureTimeZone, leg.arrivalTimeZone, leg.stops,
      leg.flights.map(f => [f.carrier, f.number, f.origin, f.destination, f.departureLocal, f.arrivalLocal])])];
}

// ---------------------------------------------------------------------------------------------- adapter
/**
 * @param {object} _config unused; the registry passes mode and settings (duffelTravelFactory)
 * @param {{fetch?: typeof fetch, baseUrl: string, accessToken: string, webhookSecret?: string, mode: 'sandbox'|'live',
 *   clock?: () => Date, lookupWindowDays?: number, lookupMaxPages?: number, searchLimit?: number}} options
 * @returns {import('../ports.mjs').TravelSupplier}
 */
export function createDuffelSupplier(_config, { fetch: fetchImpl = globalThis.fetch, baseUrl, accessToken, webhookSecret, mode, stays = true,
  clock = () => new Date(), lookupWindowDays = 30, lookupMaxPages = 20, searchLimit = 20 } = {}) {
  const provider = DUFFEL_ID;
  const misconfigured = providerCode => new ProviderRejectedError('PROVIDER_MISCONFIGURED', { provider, operation: 'configure', providerCode });
  if (mode !== 'sandbox' && mode !== 'live') throw misconfigured('MODE_REQUIRED');
  if (typeof baseUrl !== 'string' || !baseUrl.startsWith('https://')) throw misconfigured('BASE_URL_REQUIRED');
  // The token's prefix was already checked against the mode by the config loader and again by the registry
  // (config/provider-credentials.mjs, LIVE_PROVIDERS.travel.duffel); here it only has to be present.
  if (typeof accessToken !== 'string' || !accessToken) throw misconfigured('ACCESS_TOKEN_REQUIRED');
  // Every resource carries live_mode (https://duffel.com/docs/api/v2/orders, offers, order-cancellations); a response
  // from the other mode means the token or account is not the one this mode expects.
  const expectLiveMode = mode === 'live';
  const signing = typeof webhookSecret === 'string' && webhookSecret.length > 0 ? webhookSecret : undefined;
  // Duffel Stays needs separate access from Duffel. Without it the adapter declares flights only, so hotel
  // requests fail closed with NOT_SUPPORTED and the clients hide hotels, and lookups never scan stays bookings.
  const kinds = Object.freeze(stays ? [...DUFFEL_KINDS] : ['flight']);
  const capabilityByKind = Object.fromEntries(kinds.map(kind =>
    [kind, duffelFeatures([...KIND_FEATURES[kind], ...(signing ? ['webhooks'] : [])])]));

  async function call(operation, { path, method = 'GET', body, signal, timeoutMs = READ_TIMEOUT_MS, large = false, emptyPost = false }) {
    const context = { provider, operation };
    const result = await requestJson({
      fetch: duffelFetch(fetchImpl, context, clock), baseUrl, path, method, signal, timeoutMs, provider, operation,
      body: body === undefined ? undefined : { data: body },
      headers: { authorization: 'Bearer ' + accessToken, 'duffel-version': API_VERSION,
        ...(emptyPost ? { 'content-type': 'application/json' } : {}) },
      ...(large ? { maxResponseBytes: LARGE_RESPONSE_BYTES } : {}),
    });
    const items = Array.isArray(result?.data) ? result.data : [result?.data];
    if (items.some(item => item && typeof item.live_mode === 'boolean' && item.live_mode !== expectLiveMode)) {
      throw new ProviderRejectedError('PROVIDER_MISCONFIGURED', { ...context, providerCode: 'LIVE_MODE_MISMATCH' });
    }
    return result;
  }
  const guarded = (operation, run) => withProviderErrors({ provider, operation }, run);
  const rejected = (code, operation, providerCode) => new ProviderRejectedError(code, { provider, operation, ...(providerCode ? { providerCode } : {}) });
  const requireBookingId = (bookingId, operation) => {
    if (typeof bookingId !== 'string' || !UUID.test(bookingId)) throw rejected('INVALID_INPUT', operation);
    return bookingId;
  };
  const kindOfOffer = offerRef => parseOfferId(offerRef)?.kind;

  // ------------------------------------------------------------------ reads
  async function fetchFlightOffer(offerId, operation, signal) {
    // GET /air/offers/{id}: "you should always use data (e.g prices, service IDs) from the latest call to this endpoint
    // when booking an offer" (https://duffel.com/docs/api/v2/offers).
    const body = await call(operation, { path: '/air/offers/' + encodeURIComponent(offerId) + '?return_available_services=false', signal, large: true });
    const offer = mapFlightOffer(body?.data);
    if (!offer) throw rejected('SUPPLIER_REJECTED', operation, 'UNMAPPABLE_OFFER');
    if (body.data.id !== offerId) throw rejected('SUPPLIER_REJECTED', operation, 'REFERENCE_MISMATCH');
    return { raw: body.data, offer };
  }

  async function fetchStayOffer(offerRef, operation, signal) {
    const { searchResultId } = parseOfferId(offerRef);
    // POST /stays/search_results/{id}/actions/fetch_all_rates: complete room and rate information for one result.
    const body = await call(operation, { method: 'POST', emptyPost: true, signal, large: true,
      path: '/stays/search_results/' + encodeURIComponent(searchResultId) + '/actions/fetch_all_rates' });
    const offer = stayOffers(body?.data).find(item => item.id === offerRef);
    if (!offer) throw rejected('SOLD_OUT', operation, 'RATE_NOT_FOUND');
    return offer;
  }

  /** POST /stays/quotes {rate_id}: "the final price and availability check" (https://duffel.com/docs/api/v2/quotes). */
  async function quoteStay(offer, operation, signal) {
    const { searchResultId, rateId } = parseOfferId(offer.id);
    const body = await call(operation, { method: 'POST', path: '/stays/quotes', body: { rate_id: rateId }, signal, timeoutMs: SEARCH_TIMEOUT_MS, large: true });
    const quote = body?.data;
    if (!quote || !/^quo_[A-Za-z0-9]{1,64}$/.test(quote.id ?? '')) throw rejected('SUPPLIER_REJECTED', operation, 'UNMAPPABLE_QUOTE');
    const accommodation = quote.accommodation ?? {};
    // A refreshed quote can provide a new nested rate ID. Only accept
    // that substitution when unambiguous and the stay still matches.
    const candidates = (Array.isArray(accommodation.rooms) ? accommodation.rooms : []).flatMap(room =>
      (Array.isArray(room?.rates) ? room.rates : []).map(rate => ({ room, rate })));
    const matches = candidates.filter(candidate => candidate.rate?.id === rateId);
    const selected = matches.length === 1 ? matches[0] : candidates.length === 1 ? candidates[0] : undefined;
    if (!selected || !RATE_REF.test(selected.rate?.id ?? '')) {
      throw rejected('SUPPLIER_REJECTED', operation, 'UNMAPPABLE_QUOTE');
    }
    const { room } = selected;
    const rate = { ...selected.rate, id: rateId };
    // The quote's top-level amounts are the bookable price; they equal the rate's (quotes schema).
    for (const field of ['total_amount', 'total_currency', 'base_amount', 'base_currency', 'tax_amount', 'tax_currency', 'fee_amount',
      'fee_currency', 'due_at_accommodation_amount', 'due_at_accommodation_currency']) {
      if (Object.hasOwn(quote, field)) rate[field] = quote[field];
    }
    const repriced = mapStayRate({ id: searchResultId, check_in_date: quote.check_in_date, check_out_date: quote.check_out_date,
      rooms: quote.rooms, guests: quote.guests }, accommodation, room, rate);
    if (!repriced) throw rejected('SUPPLIER_REJECTED', operation, 'UNMAPPABLE_QUOTE');
    return { quoteId: quote.id, offer: repriced };
  }

  function checkRefresh(original, latest, operation) {
    if (original.totalMinor !== latest.totalMinor || original.currency !== latest.currency ||
        original.propertyFeeMinor !== latest.propertyFeeMinor ||
        original.details.dueAtPropertyKnown !== latest.details.dueAtPropertyKnown ||
        !isDeepStrictEqual(original.details.dueAtProperty, latest.details.dueAtProperty)) {
      throw rejected('PRICE_CHANGED', operation);
    }
    if (original.id !== latest.id || !isDeepStrictEqual(selectionOf(original), selectionOf(latest))) {
      throw rejected('SUPPLIER_REJECTED', operation, 'SELECTION_CHANGED');
    }
    const end = Math.min(offerExpiryMs(original.details.expiresAt), offerExpiryMs(latest.details.expiresAt));
    if (operation === 'create' && !(end > clock().getTime())) {
      throw rejected('SUPPLIER_REJECTED', operation, 'OFFER_EXPIRED');
    }
    return end;
  }

  // ------------------------------------------------------------------ lookup by DJL booking id
  async function* pages(path, signal) {
    let after;
    for (let page = 0; page < lookupMaxPages; page++) {
      const body = await call('lookup', { path: path + (after ? '&after=' + encodeURIComponent(after) : ''), signal, large: true });
      yield Array.isArray(body?.data) ? body.data : [];
      after = typeof body?.meta?.after === 'string' && body.meta.after ? body.meta.after : undefined;
      if (!after) return;
    }
    // More pages remain: the booking may be on one of them, so "not found" cannot be claimed.
    throw new ProviderUnavailableError({ provider, operation: 'lookup', providerCode: 'LOOKUP_INCOMPLETE' });
  }

  async function findFlightOrder(bookingId, offerId, signal) {
    // GET /air/orders filters by offer_id (exact) and sorts by created_at (https://duffel.com/docs/api/v2/orders).
    if (offerId) {
      for await (const items of pages('/air/orders?limit=50&offer_id=' + encodeURIComponent(offerId), signal)) {
        const match = items.find(item => metadataBookingId(item) === bookingId);
        if (match) return match;
      }
      return null;
    }
    // Newest first; once a page reaches orders older than the window the booking is not among them.
    const oldest = clock().getTime() - lookupWindowDays * 86_400_000;
    for await (const items of pages('/air/orders?limit=50&sort=-created_at', signal)) {
      const match = items.find(item => metadataBookingId(item) === bookingId);
      if (match) return match;
      if (items.some(item => Date.parse(item?.created_at) < oldest)) return null;
    }
    return null;
  }

  async function findStayBooking(bookingId, signal) {
    // GET /stays/bookings has only cursor and user_id parameters (https://duffel.com/docs/api/v2/bookings).
    for await (const items of pages('/stays/bookings?limit=50', signal)) {
      const match = items.find(item => metadataBookingId(item) === bookingId);
      if (match) return match;
    }
    return null;
  }

  async function getByReference(providerRef, signal) {
    const path = ORDER_REF.test(providerRef) ? '/air/orders/' : BOOKING_REF.test(providerRef) ? '/stays/bookings/' : undefined;
    if (!path) throw rejected('INVALID_INPUT', 'lookup');
    const body = await call('lookup', { path: path + encodeURIComponent(providerRef), signal, large: true });
    return body?.data ?? null;
  }

  async function findRaw({ bookingId, providerRef, offerRef, kind }, signal) {
    const parsed = parseOfferId(offerRef);
    if (parsed) assertSupportedKind(parsed.kind, kinds);
    if (providerRef !== undefined) {
      const product = BOOKING_REF.test(providerRef) ? 'hotel' : 'flight';
      assertSupportedKind(product, kinds);
      if ((kind && kind !== product) || (parsed && parsed.kind !== product)) {
        throw rejected('IDEMPOTENCY_CONFLICT', 'lookup', 'REFERENCE_MISMATCH');
      }
      const raw = await getByReference(providerRef, signal);
      if (!raw) return null;
      if (raw.id !== providerRef || metadataBookingId(raw) !== bookingId) {
        throw rejected('IDEMPOTENCY_CONFLICT', 'lookup', 'REFERENCE_MISMATCH');
      }
      return raw;
    }
    const hinted = kind ?? parsed?.kind;
    if (hinted !== 'hotel') {
      const order = await findFlightOrder(bookingId, hinted === 'flight' && parsed?.kind === 'flight' ? parsed.offerId : undefined, signal);
      if (order || hinted === 'flight') return order;
    }
    return stays ? findStayBooking(bookingId, signal) : null;
  }

  // ------------------------------------------------------------------ cancellation
  async function cancelFlight(raw, bookingId, minimumRefund, signal) {
    const done = { bookingId, providerRef: raw.id, status: 'cancelled' };
    if (raw.cancelled_at) return done;
    // POST /air/order_cancellations creates a pending cancellation: a quote with refund_amount, refund_currency and
    // expires_at that cancels nothing until confirmed (https://duffel.com/docs/api/v2/order-cancellations). Creating it
    // is safe to repeat, so it is classified as a read.
    const pending = (await call('cancel_quote', { method: 'POST', path: '/air/order_cancellations', body: { order_id: raw.id }, signal,
      timeoutMs: CREATE_TIMEOUT_MS }))?.data;
    if (!pending || !/^ore_[A-Za-z0-9]{1,64}$/.test(pending.id ?? '')) throw rejected('SUPPLIER_REJECTED', 'cancel', 'UNMAPPABLE_CANCELLATION');
    if (minimumRefund) {
      // An approval bound to a refund is not confirmed against a smaller or unknown one (refund_amount may be null).
      const refund = pending.refund_currency === minimumRefund.currency ? toMinor(pending.refund_amount, pending.refund_currency) : undefined;
      if (refund === undefined || refund < minimumRefund.amountMinor) throw rejected('PRICE_CHANGED', 'cancel', 'REFUND_CHANGED');
    }
    try {
      await call('cancel', { method: 'POST', emptyPost: true, signal, timeoutMs: CREATE_TIMEOUT_MS,
        path: '/air/order_cancellations/' + encodeURIComponent(pending.id) + '/actions/confirm' });
    } catch (error) {
      if (error?.providerCode === 'ALREADY_CANCELLED') return done;
      throw error;
    }
    return done;
  }

  async function cancelStay(raw, bookingId, signal) {
    const done = { bookingId, providerRef: raw.id, status: 'cancelled' };
    if (raw.status === 'cancelled' || raw.cancelled_at) return done;
    // POST /stays/bookings/{id}/actions/cancel cancels at once; too_late_to_cancel and already_cancelled are documented.
    let body;
    try {
      body = await call('cancel', { method: 'POST', emptyPost: true, signal, timeoutMs: CREATE_TIMEOUT_MS,
        path: '/stays/bookings/' + encodeURIComponent(raw.id) + '/actions/cancel' });
    } catch (error) {
      if (error?.providerCode === 'ALREADY_CANCELLED') return done;
      throw error;
    }
    const order = mapSupplierOrder({ ...body?.data, metadata: { [BOOKING_METADATA_KEY]: bookingId } });
    if (order?.status !== 'cancelled') throw new ProviderUncertainError({ provider, operation: 'cancel' });
    return done;
  }

  // ------------------------------------------------------------------ the port
  return assertPort('TravelSupplier', {
    id: provider,
    kinds: [...kinds],
    capabilities(kind) {
      assertSupportedKind(kind, kinds);
      return [...capabilityByKind[kind]];
    },

    // https://duffel.com/docs/guides/testing-your-cars-integration-with-duffel-test-drive
    rentals: rentalOperations({call,pages,toMinor,mode}),
    async carRates({ pickup, pickupDate, dropoffDate, age, residence }, { signal } = {}) {
      return guarded('search', async () => {
        let coordinates;
        if (pickup === 'TEST') {
          if (mode !== 'sandbox') throw rejected('NOT_SUPPORTED', 'search');
          coordinates = { latitude: -24.38, longitude: -128.32 };
        } else {
          const places = await call('search', { path: '/places/suggestions?query=' + encodeURIComponent(pickup), signal });
          const airport = places?.data?.find(place => place.type === 'airport' && place.iata_code === pickup);
          if (!Number.isFinite(airport?.latitude) || !Number.isFinite(airport?.longitude)) return [];
          coordinates = { latitude: airport.latitude, longitude: airport.longitude };
        }
        const location = { geographic_coordinates: coordinates, radius: 5 };
        const found = await call('search', { method: 'POST', path: '/cars/search', signal, large: true,
          timeoutMs: SEARCH_TIMEOUT_MS, body: {
            pickup_location: location, dropoff_location: location, pickup_date: pickupDate, dropoff_date: dropoffDate,
            pickup_time: '10:00', dropoff_time: '10:00', driver: { age, residence_country_code: residence },
          } });
        if (!Array.isArray(found?.data?.rates)) throw rejected('SUPPLIER_REJECTED', 'search');
        return found.data.rates.flatMap(rate => {
          const totalMinor = toMinor(rate?.total_amount, rate?.total_currency);
          const supplier = text(rate?.supplier?.name), vehicle = text(rate?.car?.name);
          const seats = rate?.car?.max_passengers;
          if (totalMinor === undefined || !vehicle || !supplier || !Number.isInteger(seats) || seats < 1 ||
              !['prepaid', 'postpaid', 'guarantee'].includes(rate.payment_type)) return [];
          const reservable = mode === 'sandbox' && rate.payment_type === 'postpaid' && /^rae_[a-zA-Z0-9]+$/.test(rate.id);
          return [{ ...(reservable ? { providerRate: rate.id } : {}), supplier, vehicle, category: text(rate.car.category) ?? '', transmission: text(rate.car.transmission) ?? '',
            seats, currency: rate.total_currency, totalMinor, paymentType: rate.payment_type }];
        });
      });
    },

    async search(kind, criteria = {}, { signal } = {}) {
      return guarded('search', async () => {
        assertSupportedKind(kind, kinds);
        signal?.throwIfAborted();
        const context = { provider, operation: 'search' };
        if (kind === 'flight') {
          const request = offerRequestBody(criteria, context);
          // POST /air/offer_requests?return_offers=false, then GET /air/offers?offer_request_id=&sort=total_amount
          // (https://duffel.com/docs/api/v2/offer-requests, https://duffel.com/docs/api/v2/offers "List offers").
          const created = await call('search', { method: 'POST', path: '/air/offer_requests?return_offers=false&supplier_timeout=' + SUPPLIER_TIMEOUT_MS,
            body: request, signal, timeoutMs: SEARCH_TIMEOUT_MS });
          const requestId = created?.data?.id;
          if (typeof requestId !== 'string' || !/^orq_[A-Za-z0-9]{1,64}$/.test(requestId)) throw rejected('SUPPLIER_REJECTED', 'search', 'UNMAPPABLE_SEARCH');
          const listed = await call('search', { signal, timeoutMs: SEARCH_TIMEOUT_MS, large: true,
            path: '/air/offers?offer_request_id=' + encodeURIComponent(requestId) + '&sort=total_amount&limit=' + searchLimit +
              (request.max_connections !== undefined ? '&max_connections=' + request.max_connections : '') });
          return (Array.isArray(listed?.data) ? listed.data : []).map(mapFlightOffer).filter(Boolean);
        }
        let body = staySearchBody(criteria, context);
        if (!body.location && !body.accommodation) {
          // A destination name resolves through Places suggestions (https://duffel.com/docs/api/v2/places): the first
          // place with coordinates is the search centre. See the open question on destination resolution.
          const query = typeof criteria.destination === 'string' ? criteria.destination.trim() : '';
          if (query.length < 2 || query.length > 100) throw rejected('INVALID_INPUT', 'search', 'LOCATION_REQUIRED');
          const places = await call('search', { path: '/places/suggestions?query=' + encodeURIComponent(query), signal });
          const place = (Array.isArray(places?.data) ? places.data : [])
            .flatMap(item => [item, ...(Array.isArray(item?.airports) ? item.airports : [])])
            .find(item => Number.isFinite(item?.latitude) && Number.isFinite(item?.longitude));
          if (!place) return [];
          const { radius, ...rest } = body;
          body = { ...rest, location: { geographic_coordinates: { latitude: place.latitude, longitude: place.longitude }, radius } };
        }
        // POST /stays/search: each result carries the accommodation with its cheapest rates
        // (https://duffel.com/docs/api/v2/search).
        const found = await call('search', { method: 'POST', path: '/stays/search', body, signal, timeoutMs: SEARCH_TIMEOUT_MS, large: true });
        const results = Array.isArray(found?.data?.results) ? found.data.results : [];
        return results.flatMap(result => {
          const offers = stayOffers(result).sort((a, b) => a.totalMinor - b.totalMinor);
          return offers.length ? [offers[0]] : [];
        });
      });
    },

    async getOffer(offerRef, _criteria, { signal } = {}) {
      return guarded('getOffer', async () => {
        const kind = kindOfOffer(offerRef);
        if (!kind) throw rejected('INVALID_INPUT', 'getOffer');
        assertSupportedKind(kind, kinds);
        return kind === 'flight' ? (await fetchFlightOffer(parseOfferId(offerRef).offerId, 'getOffer', signal)).offer
          : fetchStayOffer(offerRef, 'getOffer', signal);
      });
    },

    async reprice(offer, { signal } = {}) {
      return guarded('reprice', async () => {
        const kind = kindOfOffer(offer?.id);
        if (!kind || offer.kind !== kind) throw rejected('INVALID_INPUT', 'reprice');
        assertSupportedKind(kind, kinds);
        const latest = kind === 'flight' ? (await fetchFlightOffer(parseOfferId(offer.id).offerId, 'reprice', signal)).offer
          : (await quoteStay(offer, 'reprice', signal)).offer;
        // An unchanged price does not extend the validity of either read.
        const end = checkRefresh(offer, latest, 'reprice');
        if (end === -Infinity) throw rejected('SOLD_OUT', 'reprice', 'INVALID_EXPIRY');
        const expiresAt = Number.isFinite(end) ? new Date(end).toISOString() : null;
        return { ...latest, details: { ...latest.details, expiresAt } };
      });
    },

    async quoteCancellation(offer, { now = clock(), signal } = {}) {
      return guarded('quoteCancellation', async () => {
        signal?.throwIfAborted();
        assertSupportedKind(offer?.kind, kinds);
        const terms = supplierPolicy(offer, now);
        if (!terms) throw rejected('NOT_CANCELLABLE', 'quoteCancellation');
        return terms;
      });
    },

    /**
     * Idempotent by bookingId: the booking is looked up first (Duffel has no idempotency key) and an existing order is
     * returned. travelers: [{givenName, familyName, bornOn, gender, title, email, phoneNumber}], contact {email,
     * phoneNumber}; flights need every field per passenger, stays the names plus the lead guest's email and phone.
     */
    async create({ bookingId, offer, travelers, contact } = {}, { signal } = {}) {
      requireBookingId(bookingId, 'create');
      const kind = kindOfOffer(offer?.id);
      if (!kind || offer.kind !== kind) throw rejected('INVALID_INPUT', 'create');
      assertSupportedKind(kind, kinds);
      return guarded('create', async () => {
        const context = { provider, operation: 'create' };
        const existing = await findRaw({ bookingId, offerRef: offer.id, kind }, signal);
        if (existing) return mapSupplierOrder(existing);
        const metadata = { [BOOKING_METADATA_KEY]: bookingId };
        let created;
        if (kind === 'flight') {
          const duffelOfferId = parseOfferId(offer.id).offerId;
          const { raw, offer: latest } = await fetchFlightOffer(duffelOfferId, 'reprice', signal);
          checkRefresh(offer, latest, 'create');
          const passengers = flightPassengers(raw.passengers, travelers, contact, context);
          // POST /air/orders, type instant, paid from the Duffel balance with the offer's exact total
          // (https://duffel.com/docs/api/v2/orders: payments [{type: balance, amount, currency}]).
          created = await call('create', { method: 'POST', path: '/air/orders', signal, timeoutMs: CREATE_TIMEOUT_MS, large: true, body: {
            type: 'instant', selected_offers: [duffelOfferId], passengers, metadata,
            payments: [{ type: 'balance', amount: fromMinor(latest.totalMinor, latest.currency), currency: latest.currency }],
          } });
        } else {
          const lead = stayGuests(travelers, contact, context);
          const { quoteId, offer: latest } = await quoteStay(offer, 'reprice', signal);
          checkRefresh(offer, latest, 'create');
          // POST /stays/bookings {quote_id, guests, email, phone_number, metadata}; "When you want to pay using the
          // balance payment method, [payment] must be omitted" (https://duffel.com/docs/api/v2/bookings).
          created = await call('create', { method: 'POST', path: '/stays/bookings', signal, timeoutMs: CREATE_TIMEOUT_MS, large: true,
            body: { quote_id: quoteId, ...lead, metadata } });
        }
        // 201 returns the resource. 200 ({data: {message}}) and 202 mean the booking is pending or made but not yet
        // retrievable, "You should not retry": the outcome is reconciled by lookup (response-handling, creation).
        const order = mapSupplierOrder(created?.data ? { ...created.data, metadata: created.data.metadata ?? metadata } : undefined);
        if (!order) throw new ProviderUncertainError(context);
        if (order.bookingId !== bookingId) throw rejected('IDEMPOTENCY_CONFLICT', 'create', 'REFERENCE_MISMATCH');
        return order;
      });
    },

    /**
     * Find the supplier order for a DJL booking. providerRef (ord_ or bok_) is a direct read; otherwise the documented
     * list endpoints are scanned for metadata.djl_booking_id. Optional hints: offerRef (a flight offer narrows the scan
     * to GET /air/orders?offer_id=), kind ('flight' or 'hotel').
     */
    async lookup({ bookingId, providerRef, offerRef, kind } = {}, { signal } = {}) {
      requireBookingId(bookingId, 'lookup');
      if (providerRef !== undefined && (typeof providerRef !== 'string' || !(ORDER_REF.test(providerRef) || BOOKING_REF.test(providerRef)))) {
        throw rejected('INVALID_INPUT', 'lookup');
      }
      if (kind !== undefined && !DUFFEL_KINDS.includes(kind)) throw rejected('INVALID_INPUT', 'lookup');
      if (kind !== undefined && !kinds.includes(kind)) throw rejected('NOT_SUPPORTED', 'lookup');
      return guarded('lookup', async () => mapSupplierOrder(await findRaw({ bookingId, providerRef, offerRef, kind }, signal)));
    },

    /**
     * Idempotent: an order or booking already cancelled is returned as cancelled. minimumRefund ({amountMinor,
     * currency}, optional) refuses to confirm a flight cancellation whose quoted refund is smaller (PRICE_CHANGED).
     */
    async cancel({ bookingId, providerRef, minimumRefund } = {}, { signal } = {}) {
      requireBookingId(bookingId, 'cancel');
      if (providerRef !== undefined && (typeof providerRef !== 'string' || !(ORDER_REF.test(providerRef) || BOOKING_REF.test(providerRef)))) {
        throw rejected('INVALID_INPUT', 'cancel');
      }
      if (minimumRefund !== undefined && (!Number.isSafeInteger(minimumRefund?.amountMinor) || minimumRefund.amountMinor < 0 ||
          !isCurrency(minimumRefund.currency))) {
        throw rejected('INVALID_INPUT', 'cancel');
      }
      return guarded('cancel', async () => {
        const raw = await findRaw({ bookingId, providerRef }, signal);
        if (!raw) throw rejected('NOT_FOUND', 'cancel');
        return ORDER_REF.test(raw.id) ? cancelFlight(raw, bookingId, minimumRefund, signal) : cancelStay(raw, bookingId, signal);
      });
    },

    verifyWebhook(raw, headers) {
      try {
        return verifyDuffelSignature({ secret: signing, raw, header: headerValue(headers, 'x-duffel-signature'), now: clock() });
      } catch {
        return false;
      }
    },

    /** Runs only after verifyWebhook returned true (routes/webhooks.mjs). */
    parseWebhook(raw) {
      return parseDuffelWebhook(raw, { mode });
    },

    async health({ signal } = {}) {
      try {
        // GET /air/airlines (a cheap authenticated read; https://duffel.com/docs/api/v2/airlines).
        await call('health', { path: '/air/airlines?limit=1', signal, timeoutMs: 5_000 });
        return { ok: true };
      } catch (error) {
        if (error instanceof ProviderError) return { ok: false };
        throw error;
      }
    },
  });
}

/**
 * Registry factory (LIVE_ADAPTERS.travel.duffel). The registry calls it as factory(config, {...dependencies, mode,
 * settings}): `mode` is 'sandbox' or 'live' and `settings` holds the LIVE_PROVIDERS.travel.duffel variables and secrets
 * by name, already read (NAME or NAME_FILE) and mode-checked by the config loader and the registry. There is no
 * environment fallback: the live contract run builds the adapter the same way (tests/contract/ports/live-selection.mjs).
 * @param {object} config
 * @param {{mode: 'sandbox'|'live', settings: Record<string, string>, fetch?: typeof fetch, clock?: () => Date}} dependencies
 */
/** DJL_DUFFEL_STAYS: on or off, default off (Duffel Stays access is granted separately). */
function staysSwitch(value) {
  if (value === undefined || value === '' || value === 'off') return false;
  if (value === 'on') return true;
  throw new ProviderRejectedError('PROVIDER_MISCONFIGURED', { provider: 'duffel', operation: 'configure', providerCode: 'DUFFEL_STAYS_SWITCH' });
}

export function duffelTravelFactory(config, { mode, settings = {}, fetch, clock } = {}) {
  return createDuffelSupplier(config, {
    fetch, baseUrl: settings.DJL_DUFFEL_BASE_URL, accessToken: settings.DJL_DUFFEL_ACCESS_TOKEN,
    webhookSecret: settings.DJL_DUFFEL_WEBHOOK_SECRET, mode, stays: staysSwitch(settings.DJL_DUFFEL_STAYS),
    ...(clock ? { clock } : {}),
  });
}

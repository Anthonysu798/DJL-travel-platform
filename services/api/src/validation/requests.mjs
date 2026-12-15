import { unavailable } from '../errors.mjs';
import { kindModule, offerRecord, quoteFieldUnion, registeredKinds, sharedQuoteFields } from '../integrations/travel/kinds/index.mjs';
import { maxPageSize, sortKeys } from '../modules/catalog/page.mjs';
import { assertNotPast, assertTravelWindow } from './dates.mjs';
import { assertBoundedQuery } from './query.mjs';
import {
  invalid, offerId, optionalEnum, optionalInteger, optionalRecordId, optionalString, recordId, strictFields,
} from './schema.mjs';

// Per-endpoint request parsers. Routes call these after authentication; the server stays authoritative and
// clients mirror the same rules for inline messages.

const quantityRule = { code: 'INVALID_QUANTITY', message: 'Enter a valid traveler count.', min: 1, max: 9 };
const pageRule = { field: 'limit', code: 'INVALID_PAGE', message: 'Enter a page size from 1 to 50.', min: 1, max: maxPageSize };

const firstPresent = (source, keys) => keys.find(key => source[key] !== undefined && source[key] !== null);

// The handler already bounds every query (validation/query.mjs); routes re-check the parsed object so a parser
// called without the handler (tests, workers) is bounded the same way.
function boundedQuery(query) {
  assertBoundedQuery(Object.entries(query ?? {}));
}

// Shared date and party rules for a kind's search or offer query. Absent dates browse the sample defaults,
// unless the kind's parser requires them for its catalog (cars).
function travelQuery(module, query, now, purpose) {
  const { start, end, party } = module.searchFields;
  const startKey = firstPresent(query, start);
  const endKey = firstPresent(query, end);
  if (startKey) {
    assertTravelWindow({
      start: query[startKey], end: endKey ? query[endKey] : undefined, now, maxSpanDays: module.maxSpanDays,
      spanMessage: module.spanMessage, startField: startKey, endField: endKey,
    });
  } else if (endKey) {
    assertTravelWindow({ start: query[endKey], now, startField: endKey });
  }
  for (const key of party) optionalInteger(query[key], { ...quantityRule, field: key });
  module.parseSearch(query, { now, purpose });
}

/** GET /v1/{collection}: validates and returns the catalog query. Unknown keys are ignored, as before. */
export function catalogQuery(kind, query, now) {
  const module = kindModule(kind);
  boundedQuery(query);
  travelQuery(module, query, now, 'catalog');
  optionalInteger(query.limit, pageRule);
  if (query.cursor !== undefined && query.cursor !== '') offerId(query.cursor);
  optionalEnum(query.sort, module.sortKeys ?? sortKeys, { field: 'sort', code: 'INVALID_QUERY', message: 'Choose a supported sort order.' });
  optionalEnum(query.refundable, ['true', 'false'], { field: 'refundable', code: 'INVALID_QUERY', message: 'Choose refundable or any rate.' });
  return query;
}

/**
 * The kind module for an offer id. The synthetic catalog resolves its fixture ids. A sandbox or live supplier
 * (`external`) returns offer ids of the form <kind>-<reference> (the offer id pattern, lower case), so the kind is
 * the id's prefix; any other id is unavailable.
 */
export function offerKindModule(id, { external = false } = {}) {
  if (!external) return offerRecord(offerId(id)).module;
  const value = offerId(id);
  const module = registeredKinds().find(candidate => value.startsWith(candidate.kind + '-') && value.length > candidate.kind.length + 1);
  if (!module) throw unavailable();
  return module;
}

/**
 * GET /v1/offers/:id: resolves the offer's kind (unknown ids are unavailable) and validates its query.
 * @param {{external?: boolean}} [options] external: the travel port runs a sandbox or live supplier (offerKindModule)
 */
export function offerQuery(id, query, now, { external = false } = {}) {
  const module = offerKindModule(id, { external });
  boundedQuery(query);
  travelQuery(module, query, now, 'offer');
  return { kind: module.kind, query };
}

/** True when the query names a start date for its kind (browsing defaults are never checked against today). */
export function chosenStart(kind, query) {
  return kindModule(kind).searchFields.start.some(key => query[key] !== undefined);
}

/**
 * A chosen start date must not have passed in the offer's own zone (the hotel's, or the departure airport's).
 * The search parsers apply the looser check that the date has passed everywhere.
 */
export function assertOfferNotStarted(offer, now) {
  const module = kindModule(offer.kind);
  // A kind that starts at a precise local time (a car pickup) checks the instant itself.
  if (module.assertNotStarted) return module.assertNotStarted(offer.details, now);
  const zone = module.deadlineZone(offer.details);
  assertNotPast(offer.details.startDate, now, { zone, field: 'startDate' });
}

// Another kind's quote field is accepted for compatibility (the mobile client sends a hotel's area as
// `destination`), bounded to this length, and dropped.
const maxIgnoredQuoteValue = 120;

/**
 * POST /v1/quotes body. Dates are required: a quote never falls back to sample dates.
 * Returns a normalized body for bookings.quote.
 */
export function quoteBody(body, now, { external = false } = {}) {
  strictFields(body, ['offerId', ...quoteFieldUnion()]);
  const module = offerKindModule(body.offerId, { external });
  const startDate = quoteDate(body, module, 'startDate');
  const endDate = quoteDate(body, module, 'endDate');
  if (!startDate) throw invalid('INVALID_DATES', 'Choose travel dates before requesting a quote.', module.quoteDateFields?.startDate ?? 'startDate');
  if (!endDate && module.quoteRequiresEndDate) {
    throw invalid('INVALID_DATES', 'Choose an end date before requesting a quote.', module.quoteDateFields?.endDate ?? 'endDate');
  }
  for (const [field, rule] of Object.entries(module.quoteRequiredFields ?? {})) {
    if (body[field] === undefined || body[field] === null || body[field] === '') throw invalid(rule.code, rule.message, field);
  }
  // Date errors name the field the client sent: the kind's own date field (a car's pickupDate/dropoffDate) or
  // the shared startDate/endDate it stands in for.
  assertTravelWindow({
    start: startDate, end: endDate, now, maxSpanDays: module.maxSpanDays, spanMessage: module.spanMessage,
    startField: quoteDateField(body, module, 'startDate'), endField: quoteDateField(body, module, 'endDate'),
  });
  const quantity = optionalInteger(body.quantity, { ...quantityRule, field: 'quantity' });
  const parsed = { offerId: body.offerId, startDate };
  for (const [key, value] of Object.entries({ endDate, quantity })) {
    if (value !== undefined) parsed[key] = value;
  }
  // Kind-specific fields are parsed with the offer's own kind rules; other kinds' fields are bounded and dropped.
  for (const key of quoteFieldUnion()) {
    if (Object.hasOwn(module.quoteRules, key)) {
      const value = optionalString(body[key], { ...module.quoteRules[key], field: key });
      if (value !== undefined) parsed[key] = value;
    } else if (!sharedQuoteFields.includes(key)) {
      optionalString(body[key], { field: key, max: maxIgnoredQuoteValue });
    }
  }
  return parsed;
}

// The request key a quote date came from: the kind's own field when the body sent it (or sent neither), else
// the shared field.
function quoteDateField(body, module, shared) {
  const alias = module.quoteDateFields?.[shared];
  if (!alias) return shared;
  return body[alias] === undefined || body[alias] === null ? (body[shared] === undefined || body[shared] === null ? alias : shared) : alias;
}

// A shared quote date, or the kind's own field that stands in for it (a car's pickupDate). When both are
// sent they must name the same day.
function quoteDate(body, module, shared) {
  const dateRule = field => ({ field, code: 'INVALID_DATES', message: 'Enter valid local travel dates.', max: 10 });
  const value = optionalString(body[shared], dateRule(shared));
  const alias = module.quoteDateFields?.[shared];
  if (!alias) return value;
  const own = optionalString(body[alias], { ...module.quoteRules[alias], field: alias });
  if (value !== undefined && own !== undefined && value !== own) {
    throw invalid('INVALID_DATES', `Send matching ${shared} and ${alias} values.`, shared);
  }
  return own ?? value;
}

export const purchaseFields = Object.freeze(['quoteId', 'acceptedTotalMinor', 'paymentToken', 'passengerName', 'contactEmail', 'contactPhone', 'travelers']);

/** POST /v1/bookings body shape. Value rules live with the bookings domain (modules/bookings/validation.mjs). */
export function purchaseBody(body) {
  return strictFields(body, purchaseFields);
}

/** GET /v1/trips query. */
export function tripsQuery(query) {
  boundedQuery(query);
  return { cursor: optionalRecordId(query.cursor), limit: optionalInteger(query.limit, pageRule) };
}

/** POST /v1/trips/:id/cancellation-quote takes no fields. */
export function cancellationQuoteBody(body) {
  return strictFields(body, []);
}

/** POST /v1/trips/:id/cancel binds to a cancellation quote. */
export function cancelBody(body) {
  strictFields(body, ['quoteId']);
  return { quoteId: recordId(body.quoteId) };
}

/** POST /internal/mock-webhooks/:source envelope. Signature and event rules live in workers/inbox.mjs. */
export function webhookBody(body) {
  return strictFields(body, ['id', 'bookingId', 'kind', 'occurredAt']);
}

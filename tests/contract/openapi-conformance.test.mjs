// OpenAPI conformance: the published examples and the API's real output (catalog adapters for every
// registered kind, quotes, trips, cancellation quotes and tiers, and probes) validate against
// packages/contracts/openapi.json, and the contract's enums, required fields, error codes, error fields and
// Retry-After values agree with the server. Runs without PostgreSQL.
import assert from 'node:assert/strict';
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { createValidator, schemaNodes, unsupportedKeywords } from '../../packages/contracts/schema-validator.mjs';
import { PROVIDER_ERROR_CODES } from '../../services/api/src/integrations/errors.mjs';
import { cancellationTerms, getOffer, offerAt, reprice } from '../../services/api/src/integrations/travel/catalog.mjs';
import { carSortKeys, driverAgeBands, suppliers, transmissions, vehicleClasses } from '../../services/api/src/integrations/travel/kinds/car.mjs';
import { quoteFieldUnion, registeredKinds } from '../../services/api/src/integrations/travel/kinds/index.mjs';
import { catalogPage, sortKeys } from '../../services/api/src/modules/catalog/page.mjs';
import { bookingsService, quoteExpiry } from '../../services/api/src/modules/bookings/service.mjs';
import { cancellationTiers, servicingService } from '../../services/api/src/modules/servicing/service.mjs';
import { errorResponse, retryAfterDefaults, retryAfterHeaders } from '../../services/api/src/http/respond.mjs';
import { catalogRoutes } from '../../services/api/src/routes/catalog.mjs';
import { healthRoutes } from '../../services/api/src/routes/health.mjs';
import { tripRoutes, withCancellation } from '../../services/api/src/routes/trips.mjs';
import { createTemplatePaymentProvider } from '../../services/api/src/integrations/live-template.mjs';
import { mockPaymentProvider } from '../../services/api/src/integrations/payments/mock-port.mjs';
import { providerCall } from '../../services/api/src/modules/providers.mjs';
import { readAccountUpdate, requirePasswordAuth } from '../../services/api/src/security/core.mjs';
import { lockedOut } from '../../services/api/src/security/travelers.mjs';
import { kindModule } from '../../services/api/src/integrations/travel/kinds/index.mjs';
import { maxAheadDays } from '../../services/api/src/validation/dates.mjs';
import { assertOfferNotStarted, catalogQuery, purchaseBody, purchaseFields, quoteBody } from '../../services/api/src/validation/requests.mjs';

const root = fileURLToPath(new URL('../../', import.meta.url));
const openapi = JSON.parse(readFileSync(join(root, 'packages/contracts/openapi.json'), 'utf8'));
const schemas = openapi.components.schemas;
const validate = createValidator(openapi);
const now = new Date('2026-12-07T12:00:00Z');

function conforms(schemaName, value, label = schemaName) {
  const errors = validate({ $ref: '#/components/schemas/' + schemaName }, value, label);
  assert.deepEqual(errors, [], `${label} does not conform to ${schemaName}`);
}

// Offer.details is an open object; kinds listed in x-kind-schemas must match their own details schema.
const kindSchemas = schemas.Offer.properties.details['x-kind-schemas'];
const detailsSchema = kind => kindSchemas[kind]?.split('/').at(-1);
const tripOnlyDetails = ['capabilities', 'passengerName', 'refundStatus', 'cancellation'];
const tripDetailSchemas = schemas.Trip.properties.details['x-detail-schemas'];

const offerDetailSchemas = schemas.Offer.properties.details['x-detail-schemas'];

function offerConforms(offer, label) {
  conforms('Offer', offer, label);
  // Server-computed detail fields with their own schema (details.cancellation, v1.2.2) are validated on their own.
  for (const [key, reference] of Object.entries(offerDetailSchemas)) {
    if (Object.hasOwn(offer.details ?? {}, key)) conforms(reference.split('/').at(-1), offer.details[key], `${label}.details.${key}`);
  }
  const name = detailsSchema(offer.kind);
  if (name) conforms(name, offer.details, label + '.details');
}

function tripConforms(trip, label) {
  conforms('Trip', trip, label);
  // Trip-only detail fields with their own schema (details.cancellation) are validated on their own.
  for (const [key, reference] of Object.entries(tripDetailSchemas)) {
    if (Object.hasOwn(trip.details ?? {}, key)) conforms(reference.split('/').at(-1), trip.details[key], `${label}.details.${key}`);
  }
  const name = detailsSchema(trip.kind);
  if (!name) return;
  const details = Object.fromEntries(Object.entries(trip.details).filter(([key]) => !tripOnlyDetails.includes(key)));
  conforms(name, details, label + '.details');
}

// One valid catalog request per registered kind. A new kind must add its own row here.
const catalogRequests = {
  hotel: { destination: 'Belize City', startDate: '2027-02-06', endDate: '2027-02-08', guests: '2' },
  flight: { origin: 'YYZ', destination: 'BZE', startDate: '2027-02-07', endDate: '2027-02-12', passengers: '2' },
  car: { pickup: 'YYZ', pickupDate: '2027-02-06', pickupTime: '10:00', dropoffDate: '2027-02-09', dropoffTime: '10:00' },
};
const offerRequests = {
  hotel: [{}, { startDate: '2027-02-06', endDate: '2027-02-09', guests: '2' }],
  flight: [{}, { origin: 'YYZ', destination: 'BZE', startDate: '2027-02-07' }, catalogRequests.flight],
  car: [{}, catalogRequests.car, { ...catalogRequests.car, dropoff: 'YUL', driverAge: '21_24' },
    { pickup: 'LHR', pickupDate: '2027-03-27', pickupTime: '07:00', dropoffDate: '2027-03-29', dropoffTime: '23:30', driverAge: '70_plus' }],
};
const quoteRequests = {
  hotel: { offerId: 'hotel-refund', quantity: 2, startDate: '2027-02-06', endDate: '2027-02-08' },
  flight: { offerId: 'flight-overnight', quantity: 1, startDate: '2027-02-07', endDate: '2027-02-12', origin: 'YYZ', destination: 'BZE' },
  car: { offerId: 'car-refundable', startDate: '2027-02-06', pickup: 'YYZ', dropoff: 'YUL', pickupDate: '2027-02-06', pickupTime: '10:00',
    dropoffDate: '2027-02-09', dropoffTime: '10:00', driverAge: '21_24' },
};

const examplesDir = join(root, 'packages/contracts/examples');
const exampleSchemas = { capabilities: 'TravelCapabilities', carRates: 'RentalRates', rentalQuoteRequest: 'RentalQuoteRequest', offer: 'Offer', quoteRequest: 'QuoteRequest', quote: 'Quote', purchase: 'Purchase', trip: 'Trip', unknownOutcome: 'Trip',
  cancellationQuote: 'CancellationQuote', cancellationStatus: 'CancellationStatus' };
const exampleQueries = { carsQuery: ['get', '/v1/cars'] };
const examples = Object.fromEntries(readdirSync(examplesDir).filter(name => name.endsWith('.json'))
  .map(name => [name, JSON.parse(readFileSync(join(examplesDir, name), 'utf8'))]));

// Validates a query object against an operation's query parameters (values are strings on the wire).
function queryErrors(method, path, query) {
  const parameters = openapi.paths[path][method].parameters.filter(parameter => parameter.in === 'query');
  const errors = [];
  for (const parameter of parameters) {
    if (parameter.required && !Object.hasOwn(query, parameter.name)) errors.push(`missing required query ${parameter.name}`);
  }
  for (const [name, raw] of Object.entries(query)) {
    const parameter = parameters.find(row => row.name === name);
    if (!parameter) { errors.push(`unknown query ${name}`); continue; }
    const schema = parameter.schema.$ref ? schemas[parameter.schema.$ref.split('/').at(-1)] : parameter.schema;
    const value = schema.type === 'integer' && /^\d+$/.test(raw) ? Number(raw) : raw;
    errors.push(...validate(parameter.schema, value, `query.${name}`));
  }
  return errors;
}

function memoryDatabase() {
  const state = { quotes: [], bookings: [], cancellationQuotes: [], refundedMinor: 0 };
  const rows = list => ({ rows: list, rowCount: list.length });
  async function query(sql, params = []) {
    const text = sql.replace(/\s+/g, ' ').trim();
    if (['BEGIN', 'COMMIT', 'ROLLBACK'].includes(text)) return rows([]);
    if (text.startsWith('INSERT INTO travel_cancellation_quotes(id,booking_id,booking_version,fee_minor,refund_minor,currency,deadline,expires_at)')) {
      state.cancellationQuotes.push(params);
      return rows([]);
    }
    if (text.startsWith('INSERT INTO travel_quotes(id,owner_id,offer_id,offer,scenario,expires_at,kind)')) {
      const [id, owner_id, offer_id, offer, scenario, expires_at, kind] = params;
      const quote = { id, owner_id, offer_id, offer, scenario, expires_at, kind };
      state.quotes.push(quote);
      return rows([quote]);
    }
    if (text.startsWith('SELECT * FROM travel_bookings WHERE id=$1 AND owner_id=$2')) {
      return rows(state.bookings.filter(row => row.id === params[0] && row.owner_id === params[1]));
    }
    if (text.startsWith('SELECT COALESCE(SUM(amount_minor),0)::integer AS amount FROM travel_refunds')) return rows([{ amount: state.refundedMinor }]);
    if (text.startsWith('SELECT status FROM travel_refunds')) return rows([]);
    throw new Error('Unexpected statement in the conformance pool double: ' + text.slice(0, 80));
  }
  return { state, query, connect: async () => ({ query, release() {} }) };
}

// The service resolves its travel port from the registry; the catalog functions are the synthetic adapter.
// quoteCancellation mirrors the mock registry adapter (integrations/registry.mjs).
const travelPort = {
  getOffer: async (id, criteria, { now: at } = {}) => getOffer(id, criteria, { now: at }), reprice: async offer => reprice(offer),
  quoteCancellation: async (offer, { now: at } = {}) => {
    const terms = cancellationTerms(offer, at ?? new Date());
    return { feeMinor: terms.feeMinor, currency: offer.currency, deadline: terms.deadline };
  },
};
function bookingsDouble(travel = travelPort) {
  const database = memoryDatabase();
  const security = { decryptField: async () => 'Ada Driver' };
  const bookings = bookingsService(database, security, { idempotencyKey: Buffer.alloc(32, 7) }, { travel });
  return { database, bookings, servicing: servicingService(database, security, bookings, { travel }) };
}

// A stored booking for a quoted offer, as the purchase path writes it.
function storedBooking(database, quote, id, state = {}) {
  const booking = {
    id, owner_id: 'traveler_A', quote_id: quote.id, kind: quote.offer.kind, offer: quote.offer, scenario: quote.scenario,
    total_minor: quote.offer.totalMinor, currency: quote.offer.currency, traveler_fields: { passengerName: { sealed: 'passengerName' } },
    status: 'pending', supplier_state: 'not_started', payment_state: 'not_started', risk_state: 'allow', version: 1, created_at: now, ...state,
  };
  database.state.bookings.push(booking);
  return booking;
}

test('every schema uses only keywords the validator implements, and every reference resolves', () => {
  let count = 0;
  for (const [path, schema] of schemaNodes(openapi)) {
    count++;
    assert.deepEqual(unsupportedKeywords(schema), [], path);
    if (schema.$ref) assert.ok(schemas[schema.$ref.split('/').at(-1)], `${path} references ${schema.$ref}`);
  }
  assert.ok(count > 100, 'the audit walks the whole document');
  for (const operations of Object.values(openapi.paths)) {
    for (const operation of Object.values(operations)) {
      for (const parameter of operation.parameters ?? []) {
        if (parameter.$ref) assert.ok(openapi.components.parameters[parameter.$ref.split('/').at(-1)], parameter.$ref);
      }
    }
  }
});

test('negative fixtures: the validator rejects payloads that break the contract', () => {
  const offer = examples['car-offer.json'].offer;
  const broken = [
    [{ ...offer, kind: 'boat' }, 'Offer', /not one of hotel, flight, car/],
    [{ ...offer, totalMinor: 12.5 }, 'Offer', /expected integer/],
    [{ ...offer, totalMinor: -1 }, 'Offer', /below 0/],
    [{ ...offer, currency: 'usd' }, 'Offer', /does not match/],
    [{ ...offer, surprise: true }, 'Offer', /unexpected property surprise/],
    [Object.fromEntries(Object.entries(offer).filter(([key]) => key !== 'terms')), 'Offer', /missing required terms/],
    [{ ...offer.details, includedKm: '200' }, 'CarDetails', /expected integer or null/],
    [{ ...offer.details, vehicleClass: 'van' }, 'CarDetails', /not one of/],
    [{ ...offer.details, pickupLocal: '2027-02-06 10:00' }, 'CarDetails', /does not match/],
    [{ ...offer.details, cancellationDeadlineAt: 'tomorrow' }, 'CarDetails', /not a valid date-time/],
    [{ ...examples['car-trip.json'].trip, status: 'lost' }, 'Trip', /not one of/],
    [{ offerId: 'hotel-refund', quantity: 1 }, 'QuoteRequest', /missing required startDate/],
    [{ ...examples['car-quote.json'].quoteRequest, driverAge: '18_20' }, 'QuoteRequest', /not one of/],
    [{ ...examples['car-quote.json'].quoteRequest, pickupTime: '24:00' }, 'QuoteRequest', /does not match/],
    [{ ...examples['car-trip.json'].purchase, passengerName: 'x'.repeat(91) }, 'Purchase', /longer than 90/],
  ];
  for (const [value, name, pattern] of broken) {
    const errors = validate({ $ref: '#/components/schemas/' + name }, value);
    assert.ok(errors.some(error => pattern.test(error)), `${name}: expected ${pattern} in ${JSON.stringify(errors)}`);
  }
  assert.throws(() => validate({ type: 'string', oneOf: [] }, 'x'), /Unsupported schema keyword/);
  assert.ok(queryErrors('get', '/v1/cars', { pickup: 'YYZ' }).some(error => /missing required query pickupDate/.test(error)));
  assert.ok(queryErrors('get', '/v1/cars', { ...catalogRequests.car, seats: '12' }).some(error => /above 9/.test(error)));
});

test('every example payload validates against its schema', () => {
  assert.deepEqual(Object.keys(examples).sort(), ['booking.json', 'capabilities.json', 'car-cancellation.json', 'car-offer.json', 'car-quote.json', 'car-rates.json', 'car-trip.json', 'supplier-details.json']);
  for (const [file, example] of Object.entries(examples)) {
    for (const [key, value] of Object.entries(example)) {
      const label = `${file} ${key}`;
      if (exampleQueries[key]) {
        assert.deepEqual(queryErrors(...exampleQueries[key], value), [], label);
      } else {
        assert.ok(exampleSchemas[key], `${label}: map this example key to a schema`);
        if (exampleSchemas[key] === 'Offer') offerConforms(value, label);
        else if (exampleSchemas[key] === 'Trip') tripConforms(value, label);
        else conforms(exampleSchemas[key], value, label);
      }
    }
  }
});

test('example offers are exactly what the adapter returns, and example requests pass the server parsers', () => {
  const { carsQuery, offer } = examples['car-offer.json'];
  assert.deepEqual(catalogQuery('car', { ...carsQuery }, now), carsQuery);
  const { sort, ...criteria } = carsQuery;
  assert.equal(sort, 'price');
  assert.deepEqual(getOffer(offer.id, criteria, { now }), offer);
  assert.ok(catalogPage('car', carsQuery, { now }).items.some(item => JSON.stringify(item) === JSON.stringify(offer)));
  const booking = examples['booking.json'];
  // The hotel example predates some detail fields; every field it publishes must still match the adapter.
  const live = getOffer(booking.offer.id, { startDate: booking.offer.details.startDate, endDate: booking.offer.details.endDate });
  const { details, ...top } = booking.offer;
  for (const [key, value] of Object.entries(top)) assert.deepEqual(live[key], value, 'booking.json offer.' + key);
  for (const [key, value] of Object.entries(details)) assert.deepEqual(live.details[key], value, 'booking.json offer.details.' + key);
  for (const file of ['booking.json', 'car-quote.json']) {
    const request = examples[file].quoteRequest;
    assert.equal(quoteBody(structuredClone(request), now).offerId, request.offerId, file);
  }
  for (const file of ['booking.json', 'car-trip.json', 'supplier-details.json']) assert.equal(purchaseBody(examples[file].purchase), examples[file].purchase, file);
  const quote = examples['car-quote.json'].quote;
  assert.deepEqual([quote.totalMinor, quote.terms], [offer.totalMinor, offer.terms]);
});

test('catalog and offer output for every registered kind conforms, including car details', () => {
  const kinds = registeredKinds().map(module => module.kind);
  assert.deepEqual(Object.keys(catalogRequests).sort(), [...kinds].sort(), 'every registered kind has a conformance request');
  for (const module of registeredKinds()) {
    const query = catalogQuery(module.kind, { ...catalogRequests[module.kind], limit: '50' }, now);
    const page = catalogPage(module.kind, query, { now });
    conforms('OfferPage', page, `${module.collection} page`);
    assert.ok(page.items.length > 0, `${module.collection} returns offers`);
    page.items.forEach((offer, index) => offerConforms(offer, `${module.collection}[${index}]`));
    for (const record of module.fixtures) {
      for (const [index, criteria] of offerRequests[module.kind].entries()) {
        // Browse requests ({}) are dated from the request clock (today + 35 days in the offer's zone).
        const offer = getOffer(record.id, structuredClone(criteria), { now });
        offerConforms(offer, `${record.id} #${index}`);
        let repriced;
        try { repriced = reprice(offer); } catch (error) {
          assert.ok(['SOLD_OUT', 'RETURN_UNAVAILABLE'].includes(error.code), `${record.id} reprice: ${error.code}`);
          assert.ok(schemas.Error.properties.error['x-error-codes'][error.code], `${error.code} is documented`);
          continue;
        }
        offerConforms(repriced, `${record.id} #${index} repriced`);
      }
    }
  }
});

test('car details publish every field the adapter sends', () => {
  const fields = new Set();
  for (const record of registeredKinds().find(module => module.kind === 'car').fixtures) {
    // Offer responses carry details.cancellation (offerAt, the route's view at the request instant).
    for (const criteria of offerRequests.car) for (const key of Object.keys(offerAt(getOffer(record.id, structuredClone(criteria), { now }), now).details)) fields.add(key);
  }
  assert.deepEqual([...fields].sort(), Object.keys(schemas.CarDetails.properties).sort());
  const optional = Object.keys(schemas.CarDetails.properties).filter(key => !schemas.CarDetails.required.includes(key));
  const prepaid = getOffer('car-nonrefundable', catalogRequests.car);
  assert.deepEqual(optional.filter(key => Object.hasOwn(prepaid.details, key)), [], 'prepaid rates omit the cancellation fields');
  assert.equal(prepaid.refundable, false);
});

test('quote and trip responses conform for every kind, and the car trip example matches the service', async () => {
  const { database, bookings } = bookingsDouble();
  for (const [kind, request] of Object.entries(quoteRequests)) {
    conforms('QuoteRequest', request, `${kind} quote request`);
    const quote = await bookings.quote('traveler_A', quoteBody(structuredClone(request), now), now);
    conforms('Quote', quote, `${kind} quote`);
    // PM decision 9: clients render the quote's own tier, so every kind's quote carries it when terms are readable.
    assert.ok(quote.details?.cancellation, `${kind} quote carries details.cancellation`);
    conforms('CancellationStatus', quote.details.cancellation, `${kind} quote details.cancellation`);
    const stored = database.state.quotes.at(-1);
    assert.equal(stored.kind, kind);
    const id = `00000000-0000-4000-8000-00000000000${Object.keys(quoteRequests).indexOf(kind)}`;
    storedBooking(database, stored, id);
    const trip = await bookings.trip('traveler_A', id);
    tripConforms(trip, `${kind} trip`);
    assert.equal(trip.kind, kind);
    if (kind === 'car') {
      const example = examples['car-trip.json'].trip;
      assert.deepEqual({ ...trip, id: example.id }, example);
      assert.equal(quote.totalMinor, examples['car-quote.json'].quote.totalMinor);
    }
  }
});

test('contract enums, fields and required values mirror the API', () => {
  const enumOf = name => schemas[name].enum;
  const queryEnum = (path, name) => {
    const schema = openapi.paths[path].get.parameters.find(parameter => parameter.name === name).schema;
    return schema.$ref ? enumOf(schema.$ref.split('/').at(-1)) : schema.enum;
  };
  assert.deepEqual(enumOf('ProductKind'), registeredKinds().map(module => module.kind));
  assert.deepEqual(enumOf('VehicleClass'), [...vehicleClasses]);
  assert.deepEqual(enumOf('Transmission'), [...transmissions]);
  assert.deepEqual(enumOf('DriverAgeBand'), [...driverAgeBands]);
  assert.deepEqual(enumOf('RentalSupplier'), Object.keys(suppliers));
  assert.deepEqual(queryEnum('/v1/cars', 'sort'), [...carSortKeys]);
  assert.deepEqual(queryEnum('/v1/hotels', 'sort'), [...sortKeys]);
  assert.deepEqual(queryEnum('/v1/flights', 'sort'), [...sortKeys]);
  for (const module of registeredKinds()) assert.ok(openapi.paths['/v1/' + module.collection]?.get, `GET /v1/${module.collection} is published`);
  assert.deepEqual(Object.keys(schemas.QuoteRequest.properties).sort(), ['offerId', ...quoteFieldUnion()].sort());
  assert.deepEqual(Object.keys(schemas.Purchase.properties).sort(), [...purchaseFields].sort());
  assert.deepEqual(schemas.QuoteRequest.required, ['offerId', 'startDate']);
  assert.deepEqual(openapi.paths['/v1/cars'].get.parameters.filter(parameter => parameter.required).map(parameter => parameter.name),
    ['pickup', 'pickupDate', 'pickupTime', 'dropoffDate', 'dropoffTime']);
  assert.equal(openapi.info.version, '1.5.0');
  assert.deepEqual(enumOf('CancellationTier'), [...cancellationTiers]);
  assert.deepEqual(schemas.CancellationQuote.required, ['id', 'tripId', 'currency', 'feeMinor', 'refundMinor', 'expiresAt', 'tier', 'deadlineAt']);
  assert.equal(schemas.CancellationQuote.additionalProperties, false);
  assert.deepEqual(schemas.CancellationStatus.required, ['tier']);
  assert.equal(schemas.CancellationStatus.additionalProperties, false);
  assert.deepEqual(tripDetailSchemas, { cancellation: '#/components/schemas/CancellationStatus' });
  assert.deepEqual(schemas.Offer.properties.details['x-detail-schemas'], { cancellation: '#/components/schemas/CancellationStatus' });
  assert.deepEqual(schemas.CarDetails.properties.cancellation, { ...schemas.CarDetails.properties.cancellation, $ref: '#/components/schemas/CancellationStatus' });
  assert.equal(schemas.CarDetails.required.includes('cancellation'), false, 'details.cancellation is optional on offers');
  assert.equal(schemas.Quote.required.includes('details'), false, 'Quote.details is optional');
  assert.deepEqual(schemas.QuoteDetails.properties.cancellation, { $ref: '#/components/schemas/CancellationStatus' });
  assert.match(schemas.CancellationStatus.description, /GET \/v1\/trips\/\{id\}, GET \/v1\/trips\/\{id\}\/receipt and POST \/v1\/trips\/\{id\}\/cancel/);
  assert.match(schemas.CancellationStatus.properties.feeMinor.description, /remaining refundable balance/);
  assert.match(schemas.CarDetails.description, /capabilities, passengerName .*refundStatus and cancellation/);
  for (const path of ['/v1/trips/{id}', '/v1/trips/{id}/receipt']) assert.ok(openapi.paths[path].get, `GET ${path} is published`);
  assert.match(schemas.QuoteRequest.properties.startDate.description, new RegExp(`at most ${maxAheadDays} days ahead`));
});

test('the server refuses the requests the contract marks as incomplete', () => {
  assert.throws(() => quoteBody({ offerId: 'hotel-refund', quantity: 1 }, now), { code: 'INVALID_DATES' });
  assert.throws(() => quoteBody({ offerId: 'hotel-refund', startDate: '2027-02-06' }, now), { code: 'INVALID_DATES' });
  const { pickupTime: _time, ...withoutTime } = quoteRequests.car;
  assert.throws(() => quoteBody(withoutTime, now), { code: 'INVALID_DATES' });
  const { pickup: _pickup, ...withoutPickup } = quoteRequests.car;
  assert.throws(() => quoteBody(withoutPickup, now), { code: 'INVALID_ROUTE' });
  for (const name of ['pickupDate', 'pickupTime', 'dropoffDate', 'dropoffTime', 'pickup']) {
    const { [name]: _omitted, ...query } = catalogRequests.car;
    assert.throws(() => catalogQuery('car', query, now), error => ['INVALID_DATES', 'INVALID_ROUTE'].includes(error.code), name);
  }
});

function sourceFiles(directory) {
  return readdirSync(directory).flatMap(name => {
    const path = join(directory, name);
    return statSync(path).isDirectory() ? sourceFiles(path) : path.endsWith('.mjs') ? [path] : [];
  });
}

// Deployment misconfiguration (synthetic identity outside the local environment, a missing or unreadable key).
// A client can receive these, but only as 5xx, which the Error description says to treat as unavailable; an
// operator fixes them. Worker and webhook-inbox codes live under src/workers/, which the scan skips.
const operatorCodes = new Set(['MOCK_DISABLED', 'KEY_CONTEXT_INVALID', 'KEY_UNAVAILABLE']);

test('every client-facing error code the API sends is documented with its status', () => {
  const documented = schemas.Error.properties.error['x-error-codes'];
  const statuses = code => [documented[code].status].flat();
  const sent = new Map();
  const note = (code, status, file) => {
    if (!sent.has(code)) sent.set(code, new Set());
    if (status) sent.get(code).add(`${Number(status)} ${file}`);
  };
  for (const file of sourceFiles(join(root, 'services/api/src'))) {
    const relative = file.slice(root.length);
    if (relative.includes('/src/config/') || relative.includes('/src/workers/')) continue;
    const text = readFileSync(file, 'utf8');
    for (const match of text.matchAll(/ServiceError\(\s*'([A-Z][A-Z_]+)'\s*(?:,\s*(\d{3}))?/g)) note(match[1], match[2], relative);
    for (const match of text.matchAll(/\b(?:fail|httpError)\(\s*(\d{3})\s*,\s*'([A-Z][A-Z_]+)'/g)) note(match[2], match[1], relative);
    for (const match of text.matchAll(/\binvalid\(\s*'([A-Z][A-Z_]+)'/g)) note(match[1], 400, relative);
  }
  for (const module of registeredKinds()) {
    for (const rule of [...Object.values(module.quoteRules), ...Object.values(module.quoteRequiredFields ?? {})]) if (rule.code) note(rule.code, 400, module.kind);
  }
  // Provider failures extend ServiceError, and modules/providers.mjs domainError passes unmapped taxonomy codes
  // (a payment OUTCOME_UNKNOWN, a provider RATE_LIMITED at 503, NOT_SUPPORTED) straight to the response.
  for (const [code, spec] of Object.entries(PROVIDER_ERROR_CODES)) note(code, spec.status, 'integrations/errors.mjs PROVIDER_ERROR_CODES');
  assert.ok(sent.size > 40, 'the scan finds the API error codes');
  const operatorUses = [...sent].filter(([code]) => operatorCodes.has(code)).flatMap(([code, uses]) => [...uses].map(use => `${code} ${use}`));
  assert.ok(operatorUses.length > 0, 'the scan still finds the operator-only codes');
  assert.deepEqual(operatorUses.filter(use => Number(use.split(' ')[1]) < 500), [], 'operator-only codes are sent only as 5xx');
  const missing = [...sent.keys()].filter(code => !operatorCodes.has(code) && !documented[code]);
  assert.deepEqual(missing, [], 'document these codes in build-contract.py error_codes');
  const wrongStatus = [...sent].filter(([code]) => documented[code])
    .flatMap(([code, uses]) => [...uses].filter(use => !statuses(code).includes(Number(use.split(' ')[0]))).map(use => `${code} ${use}`));
  assert.deepEqual(wrongStatus, []);
  for (const code of ['INVALID_QUERY', 'UNSUPPORTED_KIND', 'INVALID_ROUTE', 'OUTSIDE_COUNTER_HOURS', 'DRIVER_AGE_UNSUPPORTED', 'RATE_LIMITED', 'SERVICE_BUSY']) {
    assert.ok(documented[code], code);
  }
  assert.deepEqual(statuses('RATE_LIMITED'), [429, 503]);
  assert.deepEqual(statuses('SERVICE_BUSY'), [503]);
  // Client-reachable codes once mislabelled internal: a purchase during a synthetic payment outage, a
  // cancellation quote from a supplier without cancellation terms, an uncertain payment authorization.
  for (const code of ['MOCK_PROVIDER_OUTAGE', 'NOT_SUPPORTED', 'OUTCOME_UNKNOWN', 'SUPPLIER_OUTCOME_UNKNOWN']) assert.ok(documented[code], code);
});

test('throttled identity routes document 429 and the password routes 503, with Retry-After', () => {
  const throttled = ['/v1/travelers', '/v1/session/password', '/v1/session', '/v1/session/challenge', '/v1/session/step-up'];
  for (const path of throttled) {
    const response = openapi.paths[path].post.responses['429'];
    assert.ok(response, `POST ${path} documents 429`);
    assert.match(response.description, /RATE_LIMITED/);
    assert.ok(response.headers['Retry-After'], `POST ${path} 429 carries Retry-After`);
  }
  for (const path of ['/v1/travelers', '/v1/session/password']) {
    const busy = openapi.paths[path].post.responses['503'];
    assert.match(busy.description, /SERVICE_BUSY/);
    assert.ok(busy.headers['Retry-After']);
    assert.match(openapi.paths[path].post.responses['403'].description, /PASSWORD_AUTH_DISABLED/);
  }
  assert.equal(openapi.paths['/v1/hotels'].get.responses['429'], undefined, 'catalog routes are not throttled');
  for (const operations of Object.values(openapi.paths)) {
    for (const operation of Object.values(operations)) {
      assert.ok(operation.parameters.some(parameter => parameter.$ref === '#/components/parameters/CorrelationId'), operation.operationId);
      for (const response of Object.values(operation.responses)) assert.ok(response.headers['X-Correlation-ID'], operation.operationId);
    }
  }
});

test('probe responses from the health routes conform to Health, Liveness and Readiness', async () => {
  const database = { query: async sql => ({ rows: sql.includes('ORDER BY name DESC') ? [{ name: '033-car-rentals.sql' }] : [{}], rowCount: 1 }) };
  const config = { environment: 'local', build: 'local-build-1' };
  const ready = healthRoutes({ database, config, health: { expectedHead: '033-car-rentals.sql' } });
  const health = await ready({ method: 'GET', path: '/health' });
  conforms('Health', health.body, 'GET /health');
  const live = await ready({ method: 'GET', path: '/livez' });
  assert.equal(live.status, 200);
  conforms('Liveness', live.body, 'GET /livez');
  const readiness = await ready({ method: 'GET', path: '/readyz' });
  assert.equal(readiness.status, 200);
  conforms('Readiness', readiness.body, 'GET /readyz');
  const behind = healthRoutes({ database, config, health: { expectedHead: '034-later.sql' } });
  const notReady = await behind({ method: 'GET', path: '/readyz' });
  assert.equal(notReady.status, 503);
  conforms('Readiness', notReady.body, 'GET /readyz (not ready)');
  for (const [path, status] of [['/livez', '2XX'], ['/readyz', '2XX'], ['/readyz', '503'], ['/health', '2XX']]) {
    assert.ok(openapi.paths[path].get.responses[status], `${path} ${status}`);
    assert.deepEqual(openapi.paths[path].get.security, []);
  }
});

// A confirmed, captured car trip as the order worker leaves it: the state in which cancellation tiers apply.
const serviceableState = { status: 'confirmed', supplier_state: 'accepted', payment_state: 'captured' };
const carTripId = '00000000-0000-4000-8000-0000000000c1';
const lateWindow = new Date('2027-02-06T03:00:00Z'); // after the free window (2027-02-05T15:00Z), before pickup (15:00Z)
const afterPickup = new Date('2027-02-06T16:00:00Z');

async function carTripRoutes({ travel, offerId = 'car-refundable', state = serviceableState } = {}) {
  const double = bookingsDouble(travel);
  const quote = await double.bookings.quote('traveler_A', quoteBody({ ...structuredClone(quoteRequests.car), offerId }, now), now);
  storedBooking(double.database, double.database.state.quotes.at(-1), carTripId, state);
  const security = { authenticate: async () => ({ id: 'traveler_A' }) };
  const route = tripRoutes({ security, database: double.database, bookings: double.bookings, servicing: double.servicing });
  const call = (method, suffix, at, body = {}) => route({ request: {}, method, path: `/v1/trips/${carTripId}${suffix}`, query: {}, body, now: at });
  return { ...double, quote, call };
}

test('trip routes send details.cancellation as CancellationStatus for a car trip in each tier', async () => {
  const { call } = await carTripRoutes();
  // Free window: no fee until 24 hours before pickup; the late fee is announced.
  for (const suffix of ['', '/receipt']) {
    const { status, body } = await call('GET', suffix, now);
    assert.equal(status, 200);
    tripConforms(body, `GET trip${suffix} (free)`);
    assert.deepEqual(body.details.cancellation, { tier: 'free', feeMinor: 0, deadlineAt: '2027-02-05T15:00:00.000Z', lateFeeMinor: 1500 });
  }
  // Late window: the published example is exactly what the route sends.
  const late = await call('GET', '', lateWindow);
  tripConforms(late.body, 'GET trip (late)');
  assert.deepEqual(late.body.details.cancellation, examples['car-cancellation.json'].cancellationStatus);
  // Past pickup: tier none, nothing to pay or wait for, and no cancellation quote.
  const past = await call('GET', '/receipt', afterPickup);
  tripConforms(past.body, 'GET receipt (past pickup)');
  assert.deepEqual(past.body.details.cancellation, { tier: 'none', lateFeeMinor: 1500 });
  await assert.rejects(call('POST', '/cancellation-quote', afterPickup), { code: 'CANCELLATION_DEADLINE', status: 409 });
  assert.ok(schemas.Error.properties.error['x-error-codes'].CANCELLATION_DEADLINE);
});

// v1.2.2: offers (search results and offer detail) and quotes carry details.cancellation, the tier in force at the
// request instant, with the same rule as the trip view. A passed free deadline is never sent before purchase.
const deadlineKeys = ['cancellationDeadline', 'cancellationTimeZone', 'cancellationDeadlineAt'];
const hasDeadline = details => deadlineKeys.some(key => Object.hasOwn(details, key));
const lateTerms = { tier: 'late', feeMinor: 1500, deadlineAt: '2027-02-06T15:00:00.000Z', lateFeeMinor: 1500 };
const catalogCall = (path, query, at) => catalogRoutes({ config: {} })({ method: 'GET', path, query: structuredClone(query), now: at });

test('offer detail and search results carry details.cancellation in each tier, and no passed free deadline', async () => {
  // Free window: the free deadline is a promise, shown with its fields.
  const free = await catalogCall('/v1/offers/car-refundable', catalogRequests.car, now);
  assert.equal(free.status, 200);
  offerConforms(free.body, 'car offer (free)');
  assert.deepEqual(free.body.details.cancellation, { tier: 'free', feeMinor: 0, deadlineAt: '2027-02-05T15:00:00.000Z', lateFeeMinor: 1500 });
  assert.equal(free.body.details.cancellationDeadlineAt, '2027-02-05T15:00:00.000Z');
  // Inside 24 hours of pick-up: tier late with the late fee until pick-up, and the passed free deadline is gone.
  const late = await catalogCall('/v1/offers/car-refundable', catalogRequests.car, lateWindow);
  offerConforms(late.body, 'car offer (late)');
  assert.deepEqual(late.body.details.cancellation, lateTerms);
  assert.equal(hasDeadline(late.body.details), false, 'no free-cancellation deadline once it has passed');
  assert.equal(late.body.details.lateCancellationFeeMinor, 1500);
  assert.match(late.body.terms, /costs USD 15\.00\./);
  // Nonrefundable: tier none, nothing else.
  const prepaid = await catalogCall('/v1/offers/car-nonrefundable', catalogRequests.car, now);
  offerConforms(prepaid.body, 'car offer (prepaid)');
  assert.deepEqual(prepaid.body.details.cancellation, { tier: 'none' });
  // Hotels and flights keep a fixed fee until their deadline; a passed hotel deadline is tier none without the deadline.
  const hotel = await catalogCall('/v1/offers/hotel-refund', offerRequests.hotel[1], now);
  offerConforms(hotel.body, 'hotel offer (fee)');
  assert.deepEqual(hotel.body.details.cancellation, { tier: 'fee', feeMinor: 2500, deadlineAt: hotel.body.details.cancellationDeadlineAt });
  assert.match(hotel.body.terms, /less a USD 25\.00 fee\./);
  const flight = await catalogCall('/v1/offers/flight-overnight', offerRequests.flight[1], now);
  offerConforms(flight.body, 'flight offer (fee)');
  assert.equal(flight.body.details.cancellation.tier, 'fee');
  assert.equal(flight.body.details.cancellation.feeMinor, 7500);
  const hotelPast = await catalogCall('/v1/offers/hotel-refund', offerRequests.hotel[1], new Date('2027-02-05T22:00:00Z'));
  offerConforms(hotelPast.body, 'hotel offer (past deadline)');
  assert.deepEqual(hotelPast.body.details.cancellation, { tier: 'none' });
  assert.equal(hasDeadline(hotelPast.body.details), false);
  // Search results: every car carries its tier; none shows a passed deadline in the late window.
  const page = await catalogCall('/v1/cars', catalogRequests.car, lateWindow);
  assert.equal(page.status, 200);
  for (const offer of page.body.items) {
    offerConforms(offer, `GET /v1/cars ${offer.id} (late)`);
    assert.deepEqual(offer.details.cancellation, offer.capabilities.includes('cancel') ? lateTerms : { tier: 'none' }, offer.id);
    assert.equal(hasDeadline(offer.details), false, offer.id);
  }
  for (const [kind, request] of Object.entries(catalogRequests)) {
    const results = await catalogCall('/v1/' + registeredKinds().find(module => module.kind === kind).collection, request, now);
    for (const offer of results.body.items) {
      offerConforms(offer, `GET ${kind} ${offer.id}`);
      assert.ok(cancellationTiers.includes(offer.details.cancellation.tier), offer.id);
    }
  }
});

test('quotes carry details.cancellation in each tier, omit it when supplier terms are unavailable, and never store a passed deadline', async () => {
  const quote = async (request, at, travel) => {
    const double = bookingsDouble(travel);
    const body = await double.bookings.quote('traveler_A', quoteBody(structuredClone(request), at), at);
    conforms('Quote', body, `quote ${request.offerId}`);
    return { body, stored: double.database.state.quotes.at(-1) };
  };
  const free = await quote(quoteRequests.car, now);
  assert.deepEqual(free.body.details, examples['car-quote.json'].quote.details);
  assert.deepEqual(free.body.details.cancellation, { tier: 'free', feeMinor: 0, deadlineAt: '2027-02-05T15:00:00.000Z', lateFeeMinor: 1500 });
  assert.equal(Object.hasOwn(free.stored.offer.details, 'cancellation'), false, 'the tier is computed per response, never stored');
  const late = await quote(quoteRequests.car, lateWindow);
  assert.deepEqual(late.body.details.cancellation, lateTerms);
  assert.equal(hasDeadline(late.stored.offer.details), false, 'a quote in the late window stores no passed free deadline');
  const prepaid = await quote({ ...quoteRequests.car, offerId: 'car-nonrefundable' }, now);
  assert.deepEqual(prepaid.body.details.cancellation, { tier: 'none' });
  const hotel = await quote(quoteRequests.hotel, now);
  assert.equal(hotel.body.details.cancellation.tier, 'fee');
  assert.equal(hotel.body.details.cancellation.feeMinor, 2500);
  assert.match(hotel.body.terms, /less a USD 25\.00 fee\./);
  // Absent: a supplier error, an adapter without cancellation terms, or no answer in time.
  const failing = { ...travelPort, quoteCancellation: async () => { throw new Error('supplier down'); } };
  const { quoteCancellation: _terms, ...withoutTerms } = travelPort;
  const silent = { ...travelPort, quoteCancellation: () => new Promise(() => {}) };
  for (const [label, travel] of [['error', failing], ['no terms', withoutTerms], ['timeout', silent]]) {
    const absent = await quote(quoteRequests.car, now, travel);
    assert.equal(Object.hasOwn(absent.body, 'details'), false, label);
    assert.equal(absent.body.totalMinor, free.body.totalMinor, label);
  }
});

test('a quote never outlives the cancellation tier it shows, so a passed free deadline cannot be bought as a promise', async () => {
  const quote = async (request, at) => {
    const double = bookingsDouble();
    const body = await double.bookings.quote('traveler_A', quoteBody(structuredClone(request), at), at);
    conforms('Quote', body, `quote ${request.offerId} at ${at.toISOString()}`);
    return { body, stored: double.database.state.quotes.at(-1) };
  };
  const freeDeadline = '2027-02-05T15:00:00.000Z';
  // Far from the deadline: the usual 15 minutes.
  const early = await quote(quoteRequests.car, now);
  assert.equal(early.body.expiresAt, new Date(now.getTime() + 15 * 60_000).toISOString());
  // Ten minutes before the free deadline: the quote shows free and expires at that deadline, not 5 minutes after it.
  const close = await quote(quoteRequests.car, new Date(Date.parse(freeDeadline) - 10 * 60_000));
  assert.equal(close.body.details.cancellation.tier, 'free');
  assert.equal(close.body.details.cancellation.deadlineAt, freeDeadline);
  assert.equal(close.body.expiresAt, freeDeadline, 'expires with the free tier it shows');
  assert.equal(close.stored.expires_at.toISOString(), freeDeadline, 'the purchase check reads the clamped expiry');
  // One second after the deadline a fresh quote shows the late tier and lives its usual 15 minutes again.
  const after = new Date(Date.parse(freeDeadline) + 1000);
  const fresh = await quote(quoteRequests.car, after);
  assert.equal(fresh.body.details.cancellation.tier, 'late');
  assert.equal(fresh.body.expiresAt, new Date(after.getTime() + 15 * 60_000).toISOString());
  // Inside 15 minutes of a car's pick-up the late tier ends at pick-up, and so does the quote.
  const pickupAt = '2027-02-06T15:00:00.000Z';
  const nearPickup = await quote(quoteRequests.car, new Date(Date.parse(pickupAt) - 5 * 60_000)).catch(error => error);
  if (nearPickup.body) assert.equal(nearPickup.body.expiresAt, pickupAt);
  else assert.ok(nearPickup.code, 'a refused pick-up is an API error, never a quote past pick-up');
  // A hotel's fee deadline (15:00 Belize time the day before check-in = 21:00Z) bounds its quote the same way.
  const hotelDeadline = '2027-02-05T21:00:00.000Z';
  const hotel = await quote(quoteRequests.hotel, new Date(Date.parse(hotelDeadline) - 3 * 60_000));
  assert.equal(hotel.body.details.cancellation.tier, 'fee');
  assert.equal(hotel.body.expiresAt, hotelDeadline);
  // A nonrefundable rate has no deadline: the usual lifetime.
  const prepaid = await quote({ ...quoteRequests.car, offerId: 'car-nonrefundable' }, new Date(Date.parse(freeDeadline) - 10 * 60_000));
  assert.equal(prepaid.body.expiresAt, new Date(Date.parse(freeDeadline) + 5 * 60_000).toISOString());
});

test('quoteExpiry keeps the usual end unless a later-than-now deadline comes first', () => {
  const at = new Date('2027-02-05T14:50:00Z');
  const usual = at.getTime() + 15 * 60_000;
  assert.equal(quoteExpiry(usual, at, []), usual);
  assert.equal(quoteExpiry(usual, at, [undefined, null, '', 'tomorrow', 42]), usual, 'absent or unreadable deadlines are ignored');
  assert.equal(quoteExpiry(usual, at, ['2027-02-05T14:50:00.000Z']), usual, 'a deadline at now is not a future bound');
  assert.equal(quoteExpiry(usual, at, ['2027-02-05T14:00:00.000Z']), usual, 'a passed deadline is not a bound');
  assert.equal(quoteExpiry(usual, at, ['2027-02-05T16:00:00.000Z']), usual, 'a later deadline leaves the usual end');
  assert.equal(quoteExpiry(usual, at, ['2027-02-05T15:00:00.000Z', '2027-02-05T14:55:00.000Z']), Date.parse('2027-02-05T14:55:00.000Z'));
});

test('cancellation quotes conform, match the example and charge what the trip view shows at the same instant', async () => {
  const { call, database } = await carTripRoutes();
  const free = await call('POST', '/cancellation-quote', now);
  assert.equal(free.status, 201);
  conforms('CancellationQuote', free.body, 'cancellation quote (free)');
  assert.deepEqual([free.body.tier, free.body.feeMinor, free.body.refundMinor, free.body.deadlineAt, free.body.lateFeeMinor],
    ['free', 0, 30171, '2027-02-05T15:00:00.000Z', 1500]);
  const late = await call('POST', '/cancellation-quote', lateWindow);
  conforms('CancellationQuote', late.body, 'cancellation quote (late)');
  const example = examples['car-cancellation.json'].cancellationQuote;
  assert.deepEqual({ ...late.body, id: example.id, tripId: example.tripId }, example);
  assert.equal(late.body.tripId, carTripId);
  assert.ok(['free', 'fee', 'late'].includes(late.body.tier), 'a quote never has tier none');
  // A prior refund leaves less than the late fee refundable: both views cap the fee at the remaining balance.
  database.state.refundedMinor = 29000;
  const status = (await call('GET', '', lateWindow)).body.details.cancellation;
  const capped = await call('POST', '/cancellation-quote', lateWindow);
  conforms('CancellationQuote', capped.body, 'cancellation quote (capped)');
  assert.deepEqual([status.feeMinor, capped.body.feeMinor, capped.body.refundMinor], [1171, 1171, 0]);
});

test('details.cancellation is tier none when a trip cannot be cancelled, and omitted when terms are unavailable', async () => {
  const prepaid = await carTripRoutes({ offerId: 'car-nonrefundable' });
  const nonrefundable = await prepaid.call('GET', '', now);
  tripConforms(nonrefundable.body, 'nonrefundable car trip');
  assert.deepEqual(nonrefundable.body.details.cancellation, { tier: 'none' });
  const pending = await carTripRoutes({ state: {} });
  assert.deepEqual((await pending.call('GET', '', now)).body.details.cancellation, { tier: 'none', lateFeeMinor: 1500 });
  const unavailable = { ...travelPort, quoteCancellation: async () => { throw new Error('supplier down'); } };
  const down = await carTripRoutes({ travel: unavailable });
  const trip = await down.call('GET', '', now);
  assert.equal(trip.status, 200);
  tripConforms(trip.body, 'car trip without supplier terms');
  assert.equal(Object.hasOwn(trip.body.details, 'cancellation'), false);
  // Hotels and flights have a fixed fee until their deadline.
  const hotel = bookingsDouble();
  await hotel.bookings.quote('traveler_A', quoteBody(structuredClone(quoteRequests.hotel), now), now);
  storedBooking(hotel.database, hotel.database.state.quotes.at(-1), carTripId, serviceableState);
  const hotelStatus = await hotel.servicing.cancellationStatus('traveler_A', carTripId, now);
  conforms('CancellationStatus', hotelStatus, 'hotel cancellation status');
  assert.equal(hotelStatus.tier, 'fee');
  assert.equal(Object.hasOwn(hotelStatus, 'lateFeeMinor'), false);
  const broken = [
    [{ tier: 'later' }, 'CancellationStatus', /not one of free, fee, late, none/],
    [{ feeMinor: 0 }, 'CancellationStatus', /missing required tier/],
    [{ tier: 'free', deadlineAt: 'soon' }, 'CancellationStatus', /not a valid date-time/],
    [{ tier: 'late', lateFeeMinor: -1 }, 'CancellationStatus', /below 0/],
    [{ tier: 'free', refundMinor: 1 }, 'CancellationStatus', /unexpected property refundMinor/],
    [{ ...examples['car-cancellation.json'].cancellationQuote, tier: undefined }, 'CancellationQuote', /missing required tier/],
    [Object.fromEntries(Object.entries(examples['car-cancellation.json'].cancellationQuote).filter(([key]) => key !== 'deadlineAt')), 'CancellationQuote', /missing required deadlineAt/],
  ];
  for (const [value, name, pattern] of broken) {
    const clean = JSON.parse(JSON.stringify(value));
    const errors = validate({ $ref: '#/components/schemas/' + name }, clean);
    assert.ok(errors.some(error => pattern.test(error)), `${name}: expected ${pattern} in ${JSON.stringify(errors)}`);
  }
});

test('4xx validation errors carry Error.error.field naming the car date the request used', () => {
  const fieldOf = (request, parse = value => quoteBody(value, now)) => {
    try { parse(structuredClone(request)); } catch (error) {
      const { status, body } = errorResponse(error, { includeField: true });
      conforms('Error', body, 'error envelope');
      return [status, body.error.code, body.error.field];
    }
    assert.fail('expected a validation error');
  };
  const past = { pickupDate: '2026-12-01', startDate: '2026-12-01' };
  assert.deepEqual(fieldOf({ ...quoteRequests.car, ...past }), [400, 'INVALID_DATES', 'pickupDate']);
  const { pickupDate: _pickup, dropoffDate: _dropoff, ...sharedKeys } = quoteRequests.car;
  assert.deepEqual(fieldOf({ ...sharedKeys, startDate: '2026-12-01', endDate: '2026-12-04' }), [400, 'INVALID_DATES', 'startDate']);
  // The booking horizon: a pickup more than maxAheadDays ahead.
  assert.deepEqual(fieldOf({ ...quoteRequests.car, startDate: '2028-07-01', pickupDate: '2028-07-01', dropoffDate: '2028-07-03' }), [400, 'INVALID_DATES', 'pickupDate']);
  assert.deepEqual(fieldOf({ ...catalogRequests.car, seats: '12' }, query => catalogQuery('car', query, now)), [400, 'INVALID_QUERY', 'seats']);
  assert.deepEqual(fieldOf({ ...catalogRequests.car, pickupDate: '2026-12-01' }, query => catalogQuery('car', query, now)), [400, 'INVALID_DATES', 'pickupDate']);
  // A car purchase after pickup started names pickupDate too.
  const details = examples['car-trip.json'].trip.details;
  assert.throws(() => kindModule('car').assertNotStarted(details, afterPickup), error => error.code === 'INVALID_DATES' && error.details?.field === 'pickupDate');
  kindModule('car').assertNotStarted(details, lateWindow);
  // 5xx never names a field, and the field is not rendered unless the handler asks for it.
  const fieldless = errorResponse(Object.assign(new Error('x'), { status: 503, code: 'PROVIDER_UNAVAILABLE', details: { field: 'pickupDate' } }), { includeField: true });
  assert.equal(fieldless.body.error.field, undefined);
  assert.match(schemas.Error.properties.error.properties.field.description, /map pickupDate and startDate to the pickup date input, and dropoffDate and endDate to the drop-off input/);
});

test('Error.error.field documents which key each car quote date check names, on the full quote path', async () => {
  // The quote route: quoteBody, then the supplier rebuilds the offer (rentalPlan) and the start is checked.
  const fieldOf = async request => {
    try {
      const parsed = quoteBody(structuredClone(request), now);
      assertOfferNotStarted(reprice(getOffer(parsed.offerId, parsed)), now);
    } catch (error) {
      const { status, body } = errorResponse(error, { includeField: true });
      conforms('Error', body, 'error envelope');
      return [status, body.error.code, body.error.field];
    }
    assert.fail('expected a validation error');
  };
  const { pickupDate: _pickup, dropoffDate: _dropoff, ...shared } = quoteRequests.car;
  const own = quoteRequests.car;
  // Checks that name the key the request used.
  assert.deepEqual(await fieldOf({ ...shared, startDate: '2026-12-01', endDate: '2026-12-04' }), [400, 'INVALID_DATES', 'startDate']);
  assert.deepEqual(await fieldOf({ ...shared, endDate: '2027-03-20' }), [400, 'INVALID_DATES', 'endDate']);
  assert.deepEqual(await fieldOf({ ...own, dropoffDate: '2027-03-20' }), [400, 'INVALID_DATES', 'dropoffDate']);
  assert.deepEqual(await fieldOf({ ...own, startDate: '2027-02-07' }), [400, 'INVALID_DATES', 'startDate']);
  // Checks that name the car's own key whatever the request used.
  for (const request of [{ ...shared, endDate: '2027-02-05' }, { ...own, dropoffDate: '2027-02-05' }]) {
    assert.deepEqual(await fieldOf(request), [400, 'INVALID_DATES', 'dropoffDate']);
  }
  const todayEarly = { startDate: '2026-12-07', pickupTime: '07:00' };
  for (const request of [{ ...shared, ...todayEarly, endDate: '2026-12-09' }, { ...own, ...todayEarly, pickupDate: '2026-12-07', dropoffDate: '2026-12-09' }]) {
    assert.deepEqual(await fieldOf(request), [400, 'INVALID_DATES', 'pickupDate']);
  }
  const text = schemas.Error.properties.error.properties.field.description;
  assert.doesNotMatch(text, /or startDate or endDate when the request used those keys;/, 'the contract must not promise the shared key for every car date error');
  assert.match(text, /a drop-off that is not after pickup still names dropoffDate and a pickup instant that has passed still names pickupDate/);
});

test('Retry-After is documented with the values the server sends', () => {
  const header = openapi.components.headers.RetryAfter;
  assert.deepEqual([header.schema.type, header.schema.minimum, header.schema.maximum], ['integer', 1, 86400]);
  for (const [code, seconds] of Object.entries(retryAfterDefaults)) {
    assert.match(header.description, new RegExp(code), code);
    assert.deepEqual(retryAfterHeaders({ code }, schemas.Error.properties.error['x-error-codes'][code].status === 503 ? 503 : 429, code), { 'Retry-After': String(seconds) });
  }
  assert.match(header.description, /RATE_LIMITED defaults to 60, SERVICE_BUSY to 1 and TOO_MANY_ATTEMPTS is the time left on the lock \(at most 900\)/);
  assert.deepEqual([retryAfterDefaults.RATE_LIMITED, retryAfterDefaults.SERVICE_BUSY, retryAfterDefaults.TOO_MANY_ATTEMPTS], [60, 1, 900]);
  // Bounds: 1-86400 only, and only on 429 and 503.
  assert.deepEqual(retryAfterHeaders({ retryAfterSeconds: 86400 }, 503, 'PROVIDER_UNAVAILABLE'), { 'Retry-After': '86400' });
  assert.deepEqual(retryAfterHeaders({ retryAfterSeconds: 86401 }, 503, 'PROVIDER_UNAVAILABLE'), {});
  assert.deepEqual(retryAfterHeaders({ retryAfterSeconds: 0 }, 503, 'PROVIDER_UNAVAILABLE'), {});
  assert.deepEqual(retryAfterHeaders({ code: 'RATE_LIMITED' }, 400), {});
  // TOO_MANY_ATTEMPTS: the seconds left on the lock, never more than 900.
  const at = new Date('2026-12-07T12:00:00Z');
  assert.equal(lockedOut(new Date(at.getTime() + 120_500), at).headers['Retry-After'], '121');
  assert.equal(lockedOut(new Date(at.getTime() + 86_400_000), at).headers['Retry-After'], '900');
  // Every 429 and 503 response (and the default) carries the header.
  for (const [path, operations] of Object.entries(openapi.paths)) {
    for (const operation of Object.values(operations)) {
      for (const [status, response] of Object.entries(operation.responses)) {
        if (['429', '503', 'default'].includes(status) && path.startsWith('/v1/')) assert.ok(response.headers['Retry-After'], `${operation.operationId} ${status}`);
      }
    }
  }
  assert.match(openapi.paths['/v1/session/password'].post.responses['429'].description, /TOO_MANY_ATTEMPTS/);
});

test('identity, account and purchase routes document the responses the server sends', () => {
  const responses = (path, method) => openapi.paths[path][method].responses;
  // Password routes: refused where password sign-in is off, available where it is on.
  assert.throws(() => requirePasswordAuth({ identity: { passwordAuth: false } }), { code: 'PASSWORD_AUTH_DISABLED', status: 403 });
  assert.doesNotThrow(() => requirePasswordAuth({ identity: { passwordAuth: true } }));
  for (const path of ['/v1/travelers', '/v1/session/password']) {
    assert.match(responses(path, 'post')['403'].description, /PASSWORD_AUTH_DISABLED/);
    assert.match(openapi.paths[path].post.description, /config\.identity\.passwordAuth is true/);
  }
  assert.doesNotMatch(openapi.paths['/v1/travelers'].post.description, /synthetic identity provider/);
  assert.match(responses('/v1/travelers', 'post')['400'].description, /INVALID_DETAILS/);
  assert.match(responses('/v1/session', 'post')['429'].description, /RATE_LIMITED/);
  assert.ok(responses('/v1/session', 'post')['429'].headers['Retry-After']);
  // PUT /v1/account: consent and details rules.
  const account = responses('/v1/account', 'put')['400'].description;
  assert.match(account, /CONSENT_REQUIRED/);
  assert.match(account, /INVALID_DETAILS/);
  assert.throws(() => readAccountUpdate({ name: 'Ada' }), { code: 'CONSENT_REQUIRED', status: 400 });
  assert.throws(() => readAccountUpdate({ saved: true, name: 'A'.repeat(255), email: 'ada@example.test' }), { code: 'INVALID_DETAILS', status: 400 });
  assert.throws(() => readAccountUpdate({ saved: true, name: 'Ada', email: 'ada@example.test', role: 'admin' }), { code: 'INVALID_DETAILS' });
  const saved = readAccountUpdate({ saved: true, name: 'A'.repeat(schemas.Account.properties.name.maxLength), email: 'ada@example.test' });
  assert.equal(saved.name.length, 254);
  conforms('Account', { saved: true, name: saved.name, email: saved.email }, 'saved account');
  assert.ok(validate({ $ref: '#/components/schemas/Account' }, { saved: true, name: 'A'.repeat(255) }).some(error => /longer than 254/.test(error)));
  // POST /v1/bookings: payment checks run for every purchase.
  const purchase = responses('/v1/bookings', 'post');
  assert.match(purchase['402'].description, /PAYMENT_DECLINED/);
  assert.match(purchase['402'].description, /PAYMENT_STEP_UP_REQUIRED/);
  assert.match(purchase['400'].description, /INVALID_PAYMENT_TOKEN/);
  assert.match(purchase['400'].description, /INVALID_DATES \(field pickupDate/);
  assert.match(purchase['503'].description, /PROVIDER_UNAVAILABLE/);
  assert.match(openapi.paths['/v1/bookings'].post.description, /Every purchase verifies the payment method/);
  assert.doesNotMatch(JSON.stringify(openapi), /skip(s|ped)? (the )?payment/i, 'no text says held purchases skip payment checks');
  for (const [code, status] of [['PAYMENT_DECLINED', 402], ['PAYMENT_STEP_UP_REQUIRED', 402], ['INVALID_PAYMENT_TOKEN', 400], ['INVALID_DATES', 400], ['PROVIDER_UNAVAILABLE', 503]]) {
    assert.ok([schemas.Error.properties.error['x-error-codes'][code].status].flat().includes(status), code);
  }
});

// v1.2.1: a car trip run through routes/trips.mjs withCancellation() conforms with details.cancellation in each tier,
// and without it when the supplier is slow or failing (the trip is still a valid Trip).
test('withCancellation() adds a conforming CancellationStatus to a car trip, and omits it on a slow or failing supplier', async () => {
  const { bookings, servicing } = await carTripRoutes();
  const trip = await bookings.trip('traveler_A', carTripId);
  tripConforms(trip, 'car trip before withCancellation');
  for (const [at, tier] of [[now, 'free'], [lateWindow, 'late'], [afterPickup, 'none']]) {
    const viewed = await withCancellation(servicing, trip, 'traveler_A', carTripId, at);
    tripConforms(viewed, 'car trip (' + tier + ')');
    conforms('CancellationStatus', viewed.details.cancellation, 'details.cancellation (' + tier + ')');
    assert.equal(viewed.details.cancellation.tier, tier);
    assert.equal(Object.hasOwn(trip.details, 'cancellation'), false, 'the input trip is not mutated');
  }
  const logged = [];
  const log = { warn: code => logged.push(code) };
  const slowTravel = { ...travelPort, quoteCancellation: (offer, { signal } = {}) => new Promise((resolve, reject) => {
    signal?.addEventListener('abort', () => reject(signal.reason));
  }) };
  const slow = await carTripRoutes({ travel: slowTravel });
  const slowTrip = await slow.bookings.trip('traveler_A', carTripId);
  const timedOut = await withCancellation(slow.servicing, slowTrip, 'traveler_A', carTripId, now, { deadlineMs: 25, log });
  tripConforms(timedOut, 'car trip after a supplier timeout');
  assert.equal(Object.hasOwn(timedOut.details, 'cancellation'), false);
  assert.deepEqual(logged, ['TRIP_CANCELLATION_TIMEOUT']);
  assert.match(schemas.CancellationStatus.description, /no answer within 1\.5 seconds/);
});

test('v1.2.1 documents expiresAt, counter currency and the purchase payment-method responses', async () => {
  // CancellationQuote.expiresAt is an absolute date-time (additive: no new required fields).
  assert.equal(schemas.CancellationQuote.properties.expiresAt.format, 'date-time');
  assert.deepEqual(schemas.CancellationQuote.required, ['id', 'tripId', 'currency', 'feeMinor', 'refundMinor', 'expiresAt', 'tier', 'deadlineAt']);
  assert.ok(validate({ $ref: '#/components/schemas/CancellationQuote' },
    { ...examples['car-cancellation.json'].cancellationQuote, expiresAt: 'in five minutes' }).some(error => /not a valid date-time/.test(error)));
  // Counter amounts are in depositCurrency (PM decision); young-driver and one-way fees are charged online.
  const car = schemas.CarDetails.properties;
  assert.match(car.extraKmMinor.description, /depositCurrency/);
  assert.match(car.depositCurrency.description, /never in Offer\.currency/);
  assert.match(car.youngDriverFeeMinor.description, /online .*totalMinor/);
  assert.match(car.oneWayFeeMinor.description, /online .*totalMinor/);
  assert.match(schemas.CarDetails.description, /Counter amounts \(depositMinor, extraKmMinor\) are in depositCurrency/);
  assert.deepEqual(schemas.CarDetails.required.includes('depositCurrency'), true);
  // POST /v1/bookings: every documented verification outcome is what the adapters actually raise.
  const purchase = openapi.paths['/v1/bookings'].post;
  assert.match(purchase.responses['503'].description, /MOCK_PROVIDER_OUTAGE/);
  assert.match(purchase.responses['503'].description, /PROVIDER_MISCONFIGURED/);
  assert.match(purchase.description, /paymentStatus authorized when checkout authorized the exact total/);
  assert.match(purchase.description, /confirmed or ticketed is only ever sent together with supplierStatus accepted and paymentStatus captured/);
  const codes = schemas.Error.properties.error['x-error-codes'];
  const raised = async (adapter, ref) => providerCall('payments', () => adapter.verifyPaymentMethod(
    { paymentMethodRef: ref, bookingId: '00000000-0000-4000-8000-0000000000d1', amountMinor: 1000, currency: 'USD' })).catch(error => error);
  const ledger = { query: async sql => (/mock_provider_health/.test(sql) ? { rows: [{ available: true }], rowCount: 1 } : { rows: [], rowCount: 0 }) };
  const mock = mockPaymentProvider({ db: ledger });
  assert.deepEqual(await mock.verifyPaymentMethod({ paymentMethodRef: 'tok_mock_decline', bookingId: '00000000-0000-4000-8000-0000000000d1', amountMinor: 1000, currency: 'USD' }), { status: 'declined' });
  const unknown = await raised(mock, 'tok_mock_unknown');
  const unconfigured = await raised(createTemplatePaymentProvider({}, { baseUrl: 'https://sandbox.provider.example', apiKey: 'k', webhookSecret: 'w' }), 'pm_x');
  for (const [error, status, response] of [[unknown, 400, '400'], [unconfigured, 503, '503']]) {
    assert.equal(error.status, status, error.code);
    assert.ok([codes[error.code].status].flat().includes(status), error.code + ' documented with ' + status);
    assert.match(purchase.responses[response].description, new RegExp(error.code));
    const { body } = errorResponse(error);
    conforms('Error', body, error.code + ' envelope');
  }
  assert.ok([codes.MOCK_PROVIDER_OUTAGE.status].flat().includes(503));
  assert.match(schemas.Trip.properties.paymentStatus.description, /authorized from the purchase response on/);
  assert.match(schemas.StaffItem.properties.fields.description, /Case, risk and refund rows carry kind/);
});

// PM decision 31 locks decision 28: POST /v1/bookings documents its 409 codes and the order of its checks as the
// route and bookingsService.purchase() actually run them, and GET /v1/offers/{id} documents the 72-hour car default.
const purchaseDoc = () => openapi.paths['/v1/bookings'].post;
const bookingsSource = () => readFileSync(join(root, 'services/api/src/modules/bookings/service.mjs'), 'utf8');
const purchaseSource = () => {
  const src = bookingsSource();
  const start = src.indexOf('async purchase(');
  assert.ok(start >= 0, 'bookingsService.purchase() not found');
  return src.slice(start, src.indexOf('// 2. Verify, assess, authorize.', start));
};
// Index of each fragment in text, asserting each is present and the indexes ascend.
function inOrder(text, fragments, label) {
  const at = fragments.map(fragment => [fragment, text.indexOf(fragment)]);
  for (const [fragment, index] of at) assert.ok(index >= 0, `${label}: "${fragment}" is missing`);
  for (let i = 1; i < at.length; i += 1) {
    assert.ok(at[i][1] > at[i - 1][1], `${label}: "${at[i][0]}" must come after "${at[i - 1][0]}"`);
  }
}

// The quote checks purchase() step 1 runs after the key lookup, in source order (unavailable = lockedQuote()).
// Comment lines are skipped. Every other line from lockedQuote() to `return { quote, module }` must be a known check
// or one of the structural lines below; anything else (a new inline throw, a new helper call) is reported as
// "unclassified: <line>" so the guard fails instead of the documented order going stale.
const quoteStepStructure = [/^const module = kindModule\(quote\.offer\.kind\);$/, /^if \(quote\.offer\.totalMinor !== body\.acceptedTotalMinor\) \{$/, /^\}$/];
const quoteValidityCall = 'requireValidQuote(quote.offer, quote.expires_at, currentTime(now));';
function quoteCheckOrderInSource(src = purchaseSource()) {
  const step = src.slice(src.indexOf('// 1. Validate.'));
  const order = [];
  let quoteChecks = false;
  for (const raw of step.split('\n')) {
    const line = raw.trim();
    if (!line || line.startsWith('//')) continue;
    if (line.includes('lockedQuote(connection)')) { order.push('unavailable'); quoteChecks = true; continue; }
    if (!quoteChecks) continue;
    if (line.startsWith('return { quote')) break;
    const before = order.length;
    if (line.includes('travelerName(')) order.push('INVALID_TRAVELER');
    if (line.includes('quoteTravelerRequirements(')) order.push('TRAVELER_DETAILS');
    if (line === quoteValidityCall) order.push('QUOTE_EXPIRED');
    if (line.includes('assertNotStarted')) order.push('INVALID_DATES');
    if (line.includes("'PRICE_CHANGED'")) order.push('PRICE_CHANGED');
    if (line.includes('assertUnused(')) order.push('QUOTE_USED');
    if (order.length === before && !quoteStepStructure.some(pattern => pattern.test(line))) order.push('unclassified: ' + line);
  }
  return order;
}
const withoutLineComments = src => src.split('\n').filter(line => !line.trim().startsWith('//')).join('\n');
// The route hands purchase() the strictly parsed body (purchaseBody), in code rather than in a comment.
const routeParsesPurchaseBody = src =>
  /bookings\.purchase\(owner\.id, purchaseBody\(body\), request\.headers\['idempotency-key'\]/.test(withoutLineComments(src));
// The documented sentence for each source check, as the description words it.
const quoteCheckText = {
  unavailable: 'a quote this traveler cannot read gets the uniform unavailable response',
  INVALID_TRAVELER: "a passengerName the quote's kind refuses (a car needs the lead driver's name) 400 INVALID_TRAVELER",
  TRAVELER_DETAILS: "traveler details that do not match the quote's travelerRequirements",
  QUOTE_EXPIRED: 'an expired quote 409 QUOTE_EXPIRED',
  INVALID_DATES: 'a car whose pickup has started 400 INVALID_DATES (field pickupDate)',
  PRICE_CHANGED: 'an accepted total that differs from the quote 409 PRICE_CHANGED',
  QUOTE_USED: 'a quote that already belongs to a booking under another key 409 QUOTE_USED',
};

test('decision 31: POST /v1/bookings 409 lists IDEMPOTENCY_CONFLICT, QUOTE_USED, QUOTE_EXPIRED and PRICE_CHANGED as the API raises them', () => {
  const conflict = purchaseDoc().responses['409'].description;
  const codes = schemas.Error.properties.error['x-error-codes'];
  const source = bookingsSource();
  for (const code of ['IDEMPOTENCY_CONFLICT', 'QUOTE_USED', 'QUOTE_EXPIRED', 'PRICE_CHANGED']) {
    assert.match(conflict, new RegExp(`\\b${code}: `), `409 description explains ${code}`);
    assert.equal(codes[code].status, 409, `${code} is documented as 409`);
    assert.match(source, new RegExp(`new ServiceError\\('${code}', 409`), `purchase raises ${code} as 409`);
  }
  assert.match(conflict, /no booking is created by this request/);
  assert.match(conflict, /IDEMPOTENCY_CONFLICT: the Idempotency-Key already has a booking and this request's cleaned fields differ from it or fail validation/);
  // The code table says the same thing: the key already bought, and this request differs or does not validate.
  assert.match(codes.IDEMPOTENCY_CONFLICT.description, /already has a booking/);
  assert.match(codes.IDEMPOTENCY_CONFLICT.description, /differs from it or fails validation/);
  assert.equal(openapi.info.version, '1.5.0');
});

test('decision 31: the purchase description puts unknown fields, then the quote id and key, then the key lookup first, as the route and purchase() do', () => {
  const description = purchaseDoc().description;
  inOrder(description, [
    'unknown body fields are refused with 400 INVALID_REQUEST before the key lookup',
    'the quote id and the Idempotency-Key are checked first',
    'a key that already has a booking replays that booking',
    'returns 409 IDEMPOTENCY_CONFLICT when any field fails validation',
    'A key without a booking keeps the 400 validation errors',
    'Only then is the quote checked, in this order',
  ], 'POST /v1/bookings description');
  // The route parses the body (purchaseBody, strict fields) before purchase() ever sees the key.
  const route = readFileSync(join(root, 'services/api/src/routes/quotes-bookings.mjs'), 'utf8');
  assert.ok(routeParsesPurchaseBody(route), 'the route calls bookings.purchase(owner.id, purchaseBody(body), ...)');
  const valid = examples['car-trip.json'].purchase;
  assert.deepEqual(purchaseBody(structuredClone(valid)), valid, 'allowed: the published purchase body passes');
  assert.throws(() => purchaseBody({ ...structuredClone(valid), couponCode: 'X' }), { code: 'INVALID_REQUEST', status: 400 },
    'denied: an unknown field is refused by the body parser, before any key lookup');
  // purchase(): quote id, then key, then (under the owner lock) the prior booking, then the field refusal, then the quote.
  inOrder(purchaseSource(), [
    'requireId(body.quoteId)',
    'idempotencyKey(requestKey)',
    'await ownerLock(connection)',
    'await priorBooking(connection)',
    'if (fieldError) throw fieldError',
    'await lockedQuote(connection)',
  ], 'bookingsService.purchase()');
});

test('decision 31: the documented quote-check order is the order purchase() runs the checks', () => {
  // The same clock gate is used at issuance, initial purchase and again
  // before authorization. Check the helper as well as the step-one call.
  const expiry = withoutLineComments(bookingsSource()).match(/function requireValidQuote\([^)]*\) \{([\s\S]*?)\n\}/)?.[1];
  assert.ok(expiry);
  assert.match(expiry, /expiresAt > now && offerExpiryMs\(offer\.details\?\.expiresAt\) > now\.getTime\(\)/);
  assert.match(expiry, /throw new ServiceError\('QUOTE_EXPIRED', 409,/);
  // Guards the source parser: a new or moved check must update both the contract and this list.
  assert.deepEqual(quoteCheckOrderInSource(), ['unavailable', 'INVALID_TRAVELER', 'TRAVELER_DETAILS', 'QUOTE_EXPIRED', 'INVALID_DATES', 'PRICE_CHANGED', 'QUOTE_USED']);
  const description = purchaseDoc().description;
  const tail = description.slice(description.indexOf('Only then is the quote checked'), description.indexOf('Every purchase verifies'));
  assert.ok(tail.length > 0, 'the quote-check sentence is present');
  inOrder(tail, quoteCheckOrderInSource().map(check => quoteCheckText[check]), 'quote-check order');
});

test('decision 31 guards: an undocumented quote check or a route call left only in a comment is caught', () => {
  const expected = ['unavailable', 'INVALID_TRAVELER', 'TRAVELER_DETAILS', 'QUOTE_EXPIRED', 'INVALID_DATES', 'PRICE_CHANGED', 'QUOTE_USED'];
  const src = purchaseSource();
  const replaceOnce = (text, from, to) => {
    assert.equal(text.split(from).length, 2, `exactly one "${from.trim()}"`);
    return text.replace(from, to);
  };
  const anchor = 'module.assertNotStarted?.(quote.offer.details, now);';
  assert.ok(!quoteCheckOrderInSource(replaceOnce(src, quoteValidityCall, '// ' + quoteValidityCall)).includes('QUOTE_EXPIRED'));
  const stale = 'requireValidQuote(quote.offer, quote.expires_at, now);';
  assert.ok(quoteCheckOrderInSource(replaceOnce(src, quoteValidityCall, stale)).includes('unclassified: ' + stale));
  // Denied: a new inline check between INVALID_DATES and PRICE_CHANGED is flagged, so the guard list cannot pass.
  const inline = "if (quote.offer.soldOut) throw new ServiceError('SOLD_OUT', 409, 'Sold out.');";
  assert.deepEqual(quoteCheckOrderInSource(replaceOnce(src, anchor, `${anchor}\n        ${inline}`)),
    ['unavailable', 'INVALID_TRAVELER', 'TRAVELER_DETAILS', 'QUOTE_EXPIRED', 'INVALID_DATES', 'unclassified: ' + inline, 'PRICE_CHANGED', 'QUOTE_USED']);
  // Denied: a new check behind a helper call is flagged too.
  assert.ok(quoteCheckOrderInSource(replaceOnce(src, anchor, `${anchor}\n        await checkStock(connection, quote);`))
    .includes('unclassified: await checkStock(connection, quote);'));
  // A commented-out check is not a check; a comment line does not count as one.
  assert.deepEqual(quoteCheckOrderInSource(replaceOnce(src, '        await assertUnused(connection, quote);', '        // await assertUnused(connection, quote);')),
    expected.slice(0, -1));
  assert.deepEqual(quoteCheckOrderInSource(replaceOnce(src, anchor, `${anchor}\n        // 'PRICE_CHANGED' is next`)), expected);
  // Route: allowed as shipped; denied when the strict parser is bypassed and the old call survives only in a comment.
  const route = readFileSync(join(root, 'services/api/src/routes/quotes-bookings.mjs'), 'utf8');
  const call = "bookings.purchase(owner.id, purchaseBody(body), request.headers['idempotency-key']";
  const bypassed = replaceOnce(route, call, "bookings.purchase(owner.id, body, request.headers['idempotency-key']") + `\n// ${call}\n`;
  assert.equal(routeParsesPurchaseBody(route), true);
  assert.equal(routeParsesPurchaseBody(bypassed), false);
});

test('decision 31: /v1/offers/{id} documents the 72-hour car drop-off default and GET /v1/cars requires a drop-off', () => {
  const offerDoc = openapi.paths['/v1/offers/{id}'].get;
  const carsDoc = openapi.paths['/v1/cars'].get;
  assert.match(offerDoc.description, /A car with no drop-off date and no drop-off time drops off 72 hours after pick-up \(3 rental days, across clock changes\)/);
  assert.match(offerDoc.description, /with only a drop-off date it drops off at the pick-up time, and with only a drop-off time it drops off 3 calendar days after the pick-up date/);
  assert.match(carsDoc.description, /a search never falls back to sample dates, so a search without dropoffDate or dropoffTime returns INVALID_DATES/);
  assert.match(carsDoc.description, /Only where the drop-off is optional \(GET \/v1\/offers\/\{id\}\) does a car with no drop-off date and no drop-off time drop off 72 hours after pick-up/);
  const required = (doc, name) => doc.parameters.find(parameter => parameter.name === name)?.required === true;
  for (const name of ['dropoffDate', 'dropoffTime']) {
    assert.equal(required(carsDoc, name), true, `GET /v1/cars requires ${name}`);
    assert.equal(required(offerDoc, name), false, `GET /v1/offers/{id} leaves ${name} optional`);
  }
  // Allowed: offer detail with no drop-off adds 72 elapsed hours, including across the March clock change in Toronto.
  const pickup = { pickup: 'YYZ', pickupDate: '2027-02-06', pickupTime: '10:00' };
  for (const [criteria, dropoffLocal] of [[pickup, '2027-02-09T10:00:00'], [{ ...pickup, pickupDate: '2027-03-12' }, '2027-03-15T11:00:00']]) {
    const { details } = getOffer('car-refundable', structuredClone(criteria), { now });
    assert.deepEqual([details.dropoffLocal, details.rentalDays], [dropoffLocal, 3], criteria.pickupDate);
  }
  // Only a drop-off date: drops off at the pick-up time on that date.
  assert.equal(getOffer('car-refundable', { ...pickup, dropoffDate: '2027-02-08' }, { now }).details.dropoffLocal, '2027-02-08T10:00:00');
  // Denied: the car search refuses a missing drop-off instead of defaulting it.
  for (const name of ['dropoffDate', 'dropoffTime']) {
    const { [name]: _omitted, ...query } = catalogRequests.car;
    assert.throws(() => catalogQuery('car', query, now), { code: 'INVALID_DATES' }, name);
  }
});

// PM decision 64 (contract v1.2.4): hotel offers on GET /v1/offers/{id} publish the GET /v1/hotels destination rules,
// both apply to the value as sent, and the route's real answers follow them in the documented error envelope.
test('decision 64: GET /v1/offers/{id} publishes the hotel destination rules and the route enforces them on the value as sent', async () => {
  const offerDoc = openapi.paths['/v1/offers/{id}'].get;
  const hotelsDoc = openapi.paths['/v1/hotels'].get;
  const parameter = (doc, name) => doc.parameters.find(entry => entry.name === name);
  // The rule text after each route's own label ("Hotels: " or "Hotel offers: ") up to the version marker.
  const rules = text => text.slice(text.indexOf('at most'), text.indexOf('(v1.2.4).'));
  for (const name of ['destination', 'q']) {
    assert.deepEqual(parameter(offerDoc, name).schema, { type: 'string', maxLength: 100 }, name);
    assert.deepEqual(parameter(offerDoc, name).schema, parameter(hotelsDoc, name).schema, name);
    assert.equal(parameter(offerDoc, name).required, undefined, `${name} stays optional on offer detail`);
    assert.ok(rules(parameter(offerDoc, name).description).length > 100, name);
    assert.equal(rules(parameter(offerDoc, name).description), rules(parameter(hotelsDoc, name).description), name);
  }
  assert.match(parameter(offerDoc, 'destination').description, /^Hotel offers: at most 100 UTF-16 code units/);
  assert.match(parameter(offerDoc, 'destination').description, /Flight offers read it as the arrival airport code; car offers ignore it\.$/);
  assert.match(parameter(offerDoc, 'q').description, /^Alias of destination\. Hotel offers: .* Other kinds ignore it\.$/);
  const max = parameter(offerDoc, 'destination').schema.maxLength;
  const refusal = async (path, query) => {
    try { await catalogCall(path, query, now); } catch (error) {
      const { status, body } = errorResponse(error, { includeField: true });
      conforms('Error', body, 'error envelope');
      return [status, body.error.code, body.error.field, body.error.message];
    }
    return null;
  };
  for (const name of ['destination', 'q']) {
    // Allowed: at the limit, the hotel offer is answered and conforms.
    const ok = await catalogCall('/v1/offers/hotel-refund', { ...offerRequests.hotel[1], [name]: 'B'.repeat(max) }, now);
    assert.equal(ok.status, 200);
    offerConforms(ok.body, `hotel offer with ${name} at the limit`);
    // Denied, on the value as sent: past the limit, padding that only trimming would remove, and a hidden character.
    const published = parameter(offerDoc, name).description;
    for (const [value, sentence] of [['B'.repeat(max + 1), 'Enter a destination of up to 100 characters.'],
      ['  ' + 'B'.repeat(max - 1), 'Enter a destination of up to 100 characters.'],
      ['Belize\u200bCity', 'Remove hidden characters from the destination.'], ['Belize City\n', 'Remove hidden characters from the destination.']]) {
      const answer = await refusal('/v1/offers/hotel-refund', { ...offerRequests.hotel[1], [name]: value });
      assert.deepEqual(answer, [400, 'INVALID_QUERY', name, sentence], `${name} ${JSON.stringify(value.slice(0, 12))}`);
      assert.ok(published.includes(`'${sentence}'`), `the ${name} description publishes "${sentence}"`);
    }
  }
  const invalidQuery = schemas.Error.properties.error['x-error-codes'].INVALID_QUERY;
  assert.equal(invalidQuery.status, 400);
  assert.match(invalidQuery.description, /A hotel destination \(GET \/v1\/hotels, and a hotel offer on GET \/v1\/offers\/\{id\}\) over 100 characters as sent/);
  // Denied scope: other kinds' offers never apply the hotel rules (the published maxLength is the hotel bound).
  const car = await catalogCall('/v1/offers/car-refundable', { ...catalogRequests.car, destination: 'B'.repeat(150), q: 'a\u200bb' }, now);
  assert.equal(car.status, 200);
  const flight = await catalogCall('/v1/offers/flight-overnight', { ...offerRequests.flight[1], q: 'B'.repeat(150) }, now);
  assert.equal(flight.status, 200);
  // The version and the document's summary of the change.
  assert.equal(openapi.info.version, '1.5.0');
  // v1.2.6 and v1.2.5 prepend their own entries; the v1.2.4 entry follows them unchanged.
  assert.match(openapi.info.description, /(?:^|\. )v1\.2\.4 documents \(wording only; no new fields, API behaviour unchanged\): the hotel destination limit and the hidden-character refusal apply to the value as sent/);
});

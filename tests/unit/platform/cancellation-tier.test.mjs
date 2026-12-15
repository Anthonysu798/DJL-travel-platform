import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { ProviderRejectedError, ProviderUnavailableError } from '../../../services/api/src/integrations/errors.mjs';
import { getOffer } from '../../../services/api/src/integrations/travel/mock.mjs';
import { domainProviders } from '../../../services/api/src/modules/providers.mjs';
import { cancellationTier, cancellationTiers, servicingService } from '../../../services/api/src/modules/servicing/service.mjs';
import { cancellationDeadlineMs, tripRoutes, withCancellation } from '../../../services/api/src/routes/trips.mjs';

// The current cancellation tier: the quote and the trip view say whether cancelling now is free, costs the fixed
// fee, costs a car's late fee, or is no longer possible. Synthetic fixtures and clocks only.

const owner = 'traveler_A';
const carCriteria = { pickup: 'YYZ', pickupDate: '2027-02-06', pickupTime: '10:00', dropoffDate: '2027-02-09', dropoffTime: '10:00' };
// Explicit stay dates (check-in 2027-02-06): offers never browse defaults here.
const sampleStay = { startDate: '2027-02-06', endDate: '2027-02-07' };
// Pickup 2027-02-06 10:00 Toronto is 15:00Z; free cancellation ends 24 elapsed hours earlier.
const early = new Date('2027-01-10T12:00:00Z');
const late = new Date('2027-02-05T16:00:00Z');
const afterPickup = new Date('2027-02-06T15:00:00Z');

function bookingRow(offer, overrides = {}) {
  return { id: randomUUID(), owner_id: owner, status: 'confirmed', payment_state: 'captured', supplier_state: 'accepted', version: 3,
    offer, currency: offer.currency, total_minor: offer.totalMinor, ...overrides };
}

function database(booking) {
  const quotes = [];
  async function query(sql, params = []) {
    const text = sql.replace(/\s+/g, ' ').trim();
    if (['BEGIN', 'COMMIT', 'ROLLBACK'].includes(text)) return { rows: [], rowCount: 0 };
    if (text.startsWith('SELECT * FROM travel_bookings WHERE id=$1 AND owner_id=$2')) {
      const rows = params[0] === booking.id && params[1] === booking.owner_id ? [booking] : [];
      return { rows, rowCount: rows.length };
    }
    if (text.startsWith('SELECT COALESCE(SUM(amount_minor),0)::integer AS amount FROM travel_refunds')) return { rows: [{ amount: 0 }], rowCount: 1 };
    if (text.startsWith('INSERT INTO travel_cancellation_quotes')) { quotes.push(params); return { rows: [], rowCount: 1 }; }
    throw new Error('Unexpected statement: ' + text.slice(0, 80));
  }
  return { quotes, query, connect: async () => ({ query, release() {} }) };
}

// Through the provider registry (the synthetic supplier) unless a supplier double is given.
const service = (db, travel) => servicingService(db, {}, { providers: domainProviders({ environment: 'local' }, db, travel ? { travel } : {}) });

test('the tier vocabulary and the pure rule: free, fee, late, none', () => {
  assert.deepEqual([...cancellationTiers], ['free', 'fee', 'late', 'none']);
  const car = getOffer('car-refundable', carCriteria);
  const hotel = getOffer('hotel-refund', sampleStay);
  const ahead = new Date(early.getTime() + 60_000);
  assert.equal(cancellationTier(car, { feeMinor: 0, deadline: ahead }, early), 'free');
  assert.equal(cancellationTier(car, { feeMinor: 1500, deadline: ahead }, early), 'late');
  assert.equal(cancellationTier(hotel, { feeMinor: 2500, deadline: ahead }, early), 'fee');
  assert.equal(cancellationTier(hotel, { feeMinor: 0, deadline: ahead }, early), 'free');
  for (const terms of [{ feeMinor: 0, deadline: early }, { feeMinor: 0, deadline: new Date(early.getTime() - 1) }, { feeMinor: 0, deadline: 'x' }, null]) {
    assert.equal(cancellationTier(car, terms, early), 'none', JSON.stringify(terms));
  }
  assert.equal(cancellationTier(car, { feeMinor: 0, deadline: ahead }, 'now'), 'none');
});

test('a car cancellation quote names its tier, the end of that tier and the late fee', async () => {
  const offer = getOffer('car-refundable', carCriteria);
  const booking = bookingRow(offer);
  const free = await service(database(booking)).quote(owner, booking.id, early);
  assert.deepEqual([free.tier, free.feeMinor, free.deadlineAt, free.lateFeeMinor], ['free', 0, '2027-02-05T15:00:00.000Z', 1500]);
  assert.equal(free.refundMinor, offer.totalMinor);
  const lateQuote = await service(database(booking)).quote(owner, booking.id, late);
  assert.deepEqual([lateQuote.tier, lateQuote.feeMinor, lateQuote.deadlineAt, lateQuote.lateFeeMinor], ['late', 1500, '2027-02-06T15:00:00.000Z', 1500]);
  assert.equal(lateQuote.refundMinor, offer.totalMinor - 1500);
  await assert.rejects(service(database(booking)).quote(owner, booking.id, afterPickup), { code: 'CANCELLATION_DEADLINE', status: 409 });
});

test('a hotel cancellation quote is in the fee tier and carries no late fee', async () => {
  const booking = bookingRow(getOffer('hotel-refund', sampleStay));
  const quote = await service(database(booking)).quote(owner, booking.id, early);
  assert.equal(quote.tier, 'fee');
  assert.equal(quote.feeMinor, 2500);
  assert.equal('lateFeeMinor' in quote, false);
  assert.match(quote.deadlineAt, /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/);
});

test('the trip view status follows the clock: free, then late until pickup, then none; nothing is stored', async () => {
  const booking = bookingRow(getOffer('car-refundable', carCriteria));
  const db = database(booking);
  const servicing = service(db);
  assert.deepEqual(await servicing.cancellationStatus(owner, booking.id, early),
    { tier: 'free', feeMinor: 0, deadlineAt: '2027-02-05T15:00:00.000Z', lateFeeMinor: 1500 });
  assert.deepEqual(await servicing.cancellationStatus(owner, booking.id, late),
    { tier: 'late', feeMinor: 1500, deadlineAt: '2027-02-06T15:00:00.000Z', lateFeeMinor: 1500 });
  assert.deepEqual(await servicing.cancellationStatus(owner, booking.id, afterPickup), { tier: 'none', lateFeeMinor: 1500 });
  assert.equal(db.quotes.length, 0, 'reading the status never creates a cancellation quote');
});

test('the trip view fee never exceeds the refundable balance, matching the cancellation quote', async () => {
  const offer = getOffer('car-refundable', carCriteria);
  const booking = bookingRow(offer);
  for (const [refunded, expectedFee] of [[offer.totalMinor - 1000, 1000], [offer.totalMinor, 0], [100, 1500]]) {
    const db = database(booking);
    const query = db.query;
    db.query = async (sql, params) => sql.includes('FROM travel_refunds') ? { rows: [{ amount: refunded }], rowCount: 1 } : query(sql, params);
    db.connect = async () => ({ query: db.query, release() {} });
    const status = await service(db).cancellationStatus(owner, booking.id, late);
    const quote = await service(db).quote(owner, booking.id, late);
    assert.deepEqual([status.tier, status.feeMinor], ['late', expectedFee], `refunded ${refunded}`);
    assert.equal(status.feeMinor, quote.feeMinor, 'trip view and quote agree on the fee');
  }
});

test('nonrefundable, unserviceable and other owners\' trips are never offered a cancellation', async () => {
  const prepaid = bookingRow(getOffer('car-nonrefundable', carCriteria));
  assert.deepEqual(await service(database(prepaid)).cancellationStatus(owner, prepaid.id, early), { tier: 'none' });
  for (const overrides of [{ status: 'cancellation_pending' }, { status: 'cancelled' }, { payment_state: 'authorized' }, { status: 'pending' }]) {
    const booking = bookingRow(getOffer('car-refundable', carCriteria), overrides);
    assert.deepEqual(await service(database(booking)).cancellationStatus(owner, booking.id, early), { tier: 'none', lateFeeMinor: 1500 },
      JSON.stringify(overrides));
  }
  const booking = bookingRow(getOffer('hotel-refund', sampleStay));
  await assert.rejects(service(database(booking)).cancellationStatus('traveler_B', booking.id, early), { code: 'NOT_FOUND' });
  await assert.rejects(service(database(booking)).cancellationStatus(owner, 'not-a-uuid', early), { status: 404 });
});

test('a supplier refusal reads as none; an outage or invalid terms leave the status unknown (undefined)', async () => {
  const booking = bookingRow(getOffer('hotel-refund', sampleStay));
  const refusing = { quoteCancellation: async () => { throw new ProviderRejectedError('NOT_CANCELLABLE', { operation: 'quoteCancellation' }); } };
  assert.deepEqual(await service(database(booking), refusing).cancellationStatus(owner, booking.id, early), { tier: 'none' });
  assert.deepEqual(await service(database(booking), {}).cancellationStatus(owner, booking.id, early), { tier: 'none' }, 'no quoteCancellation');
  const down = { quoteCancellation: async () => { throw new ProviderUnavailableError({ operation: 'quoteCancellation' }); } };
  assert.equal(await service(database(booking), down).cancellationStatus(owner, booking.id, early), undefined);
  const broken = { quoteCancellation: async () => ({ feeMinor: -1, deadline: 'tomorrow' }) };
  assert.equal(await service(database(booking), broken).cancellationStatus(owner, booking.id, early), undefined);
});

function tripHarness(servicing) {
  const trip = { id: 'trip', kind: 'car', details: { pickup: 'YYZ', capabilities: ['book', 'cancel'] } };
  const routes = tripRoutes({
    security: { authenticate: async () => ({ id: owner }) },
    database: {},
    bookings: { trip: async () => structuredClone(trip), list: async () => ({ items: [] }) },
    servicing,
  });
  const tripId = '6f1c1b0e-3d55-4a0e-9a59-2d3c4b5a6f70';
  return (method, action = '', body = {}) => routes({ request: { headers: {} }, method, path: `/v1/trips/${tripId}${action}`, query: {}, body, now: late });
}

test('GET /v1/trips/:id adds details.cancellation; failures and older services leave the trip unchanged', async () => {
  const seen = [];
  const status = { tier: 'late', feeMinor: 1500, deadlineAt: '2027-02-06T15:00:00.000Z', lateFeeMinor: 1500 };
  const call = tripHarness({
    cancellationStatus: async (ownerId, id, at) => { seen.push([ownerId, id, at]); return status; },
    cancel: async () => ({ id: 'trip', kind: 'car', status: 'cancellation_pending', details: { pickup: 'YYZ' } }),
  });
  for (const action of ['', '/receipt']) {
    const response = await call('GET', action);
    assert.equal(response.status, 200);
    assert.deepEqual(response.body.details, { pickup: 'YYZ', capabilities: ['book', 'cancel'], cancellation: status }, action);
  }
  assert.deepEqual(seen[0], [owner, '6f1c1b0e-3d55-4a0e-9a59-2d3c4b5a6f70', late]);
  const cancelled = await call('POST', '/cancel', { quoteId: '0f8fad5b-d9cb-469f-a165-70867728950e' });
  assert.equal(cancelled.status, 202);
  assert.deepEqual(cancelled.body.details.cancellation, status);

  for (const servicing of [
    { cancellationStatus: async () => { throw new Error('database canary'); } },
    { cancellationStatus: async () => undefined },
    {},
  ]) {
    const response = await tripHarness(servicing)('GET');
    assert.deepEqual(response.body.details, { pickup: 'YYZ', capabilities: ['book', 'cancel'] });
    assert.equal(JSON.stringify(response.body).includes('canary'), false);
  }
});

// Handoff: every trip view asks the supplier for its cancellation terms. A slow supplier must not slow or fail the trip:
// after the deadline the trip is returned without details.cancellation, the supplier call is aborted and a safe code is
// logged.
test('a slow supplier leaves details.cancellation out after the deadline, aborts the call and logs a safe code', async () => {
  assert.equal(cancellationDeadlineMs, 1500);
  const car = getOffer('car-refundable', carCriteria);
  const booking = bookingRow(car);
  const signals = [];
  const slow = {
    quoteCancellation: (offer, { signal } = {}) => new Promise((resolve, reject) => {
      signals.push(signal);
      const timer = setTimeout(() => resolve({ feeMinor: 0, currency: offer.currency, deadline: new Date('2027-02-05T15:00:00Z') }), 5_000);
      signal?.addEventListener('abort', () => { clearTimeout(timer); reject(signal.reason); });
    }),
  };
  const logged = [];
  const log = { warn: (code, fields) => logged.push([code, fields]) };
  const servicing = service(database(booking), slow);
  const trip = { id: booking.id, kind: 'car', details: { pickup: 'YYZ' } };
  const started = Date.now();
  const result = await withCancellation(servicing, trip, owner, booking.id, early, { deadlineMs: 40, log });
  const elapsed = Date.now() - started;
  assert.deepEqual(result, trip, 'returned unchanged, without details.cancellation');
  assert.ok(elapsed < 1_000, 'bounded by the deadline, not the supplier (' + elapsed + ' ms)');
  assert.equal(signals.length, 1);
  assert.equal(signals[0].aborted, true, 'the supplier call was aborted');
  assert.deepEqual(logged, [['TRIP_CANCELLATION_TIMEOUT', { reason: 'deadline' }]]);
  assert.ok(!JSON.stringify(logged).includes(booking.id) && !JSON.stringify(logged).includes(owner), 'no identifiers in the log');

  // Through the route: the same trip view, the default deadline option wired from the deps.
  const routes = tripRoutes({
    security: { authenticate: async () => ({ id: owner }) }, database: {},
    bookings: { trip: async () => structuredClone(trip), list: async () => ({ items: [] }) },
    servicing, log, cancellationDeadline: 30,
  });
  const response = await routes({ request: { headers: {} }, method: 'GET', path: '/v1/trips/' + booking.id + '/receipt', query: {}, body: {}, now: early });
  assert.equal(response.status, 200);
  assert.equal('cancellation' in response.body.details, false);
  assert.equal(logged.at(-1)[0], 'TRIP_CANCELLATION_TIMEOUT');
});

test('a provider error is omitted with TRIP_CANCELLATION_UNAVAILABLE; a timely supplier still adds the tier', async () => {
  const car = getOffer('car-refundable', carCriteria);
  const booking = bookingRow(car);
  const logged = [];
  const log = { warn: (code, fields) => logged.push([code, fields]) };
  const trip = { id: booking.id, kind: 'car', details: { pickup: 'YYZ' } };
  const down = { quoteCancellation: async () => { throw new ProviderUnavailableError({ operation: 'quoteCancellation' }); } };
  assert.deepEqual(await withCancellation(service(database(booking), down), trip, owner, booking.id, early, { log }), trip);
  const throwing = { cancellationStatus: async () => { throw new Error('database canary'); } };
  assert.deepEqual(await withCancellation(throwing, trip, owner, booking.id, early, { log }), trip);
  assert.deepEqual(logged, [['TRIP_CANCELLATION_UNAVAILABLE', { reason: 'provider' }], ['TRIP_CANCELLATION_UNAVAILABLE', { reason: 'error' }]]);
  assert.ok(!JSON.stringify(logged).includes('canary'));
  // A logger that throws never fails the trip view.
  assert.deepEqual(await withCancellation(throwing, trip, owner, booking.id, early, { log: { warn() { throw new Error('sink down'); } } }), trip);

  logged.length = 0;
  const timely = { quoteCancellation: async (offer, { signal } = {}) => {
    assert.ok(signal instanceof AbortSignal, 'the supplier receives the deadline signal');
    return { feeMinor: 0, currency: offer.currency, deadline: new Date('2027-02-05T15:00:00Z') };
  } };
  const result = await withCancellation(service(database(booking), timely), trip, owner, booking.id, early, { log });
  assert.equal(result.details.cancellation.tier, 'free');
  assert.deepEqual(logged, []);
});

// v1.2.2: offers carry the same tier (Offer.details.cancellation), computed for the request instant, and a free
// deadline that has passed is never sent before purchase.
test('offers carry the tier in force now with the trip rule, and drop a passed free deadline', async () => {
  const { offerAt } = await import('../../../services/api/src/integrations/travel/catalog.mjs');
  const { cancellationStatus, withoutPassedDeadline } = await import('../../../services/api/src/integrations/travel/shared/cancellation.mjs');
  const car = getOffer('car-refundable', carCriteria);
  const free = offerAt(car, early);
  assert.deepEqual(free.details.cancellation, { tier: 'free', feeMinor: 0, deadlineAt: '2027-02-05T15:00:00.000Z', lateFeeMinor: 1500 });
  assert.equal(free.details.cancellationDeadlineAt, '2027-02-05T15:00:00.000Z');
  // Inside 24 hours of pick-up: late, the late fee until pick-up, and no free-cancellation fields at all.
  const lateOffer = offerAt(car, late);
  assert.deepEqual(lateOffer.details.cancellation, { tier: 'late', feeMinor: 1500, deadlineAt: '2027-02-06T15:00:00.000Z', lateFeeMinor: 1500 });
  for (const key of ['cancellationDeadline', 'cancellationTimeZone', 'cancellationDeadlineAt']) assert.equal(Object.hasOwn(lateOffer.details, key), false, key);
  // At or after pick-up: none (the late fee is still announced, as on trips).
  assert.deepEqual(offerAt(car, afterPickup).details.cancellation, { tier: 'none', lateFeeMinor: 1500 });
  // Nonrefundable: none, nothing else. Hotels: the fixed fee until the property deadline.
  assert.deepEqual(offerAt(getOffer('car-nonrefundable', carCriteria), early).details.cancellation, { tier: 'none' });
  const hotel = offerAt(getOffer('hotel-refund', { startDate: '2027-02-06', endDate: '2027-02-08' }), early);
  assert.deepEqual(hotel.details.cancellation, { tier: 'fee', feeMinor: 2500, deadlineAt: hotel.details.cancellationDeadlineAt });
  // The input offer is never changed (the catalog builds it once per request), and no clock means no tier.
  assert.equal(Object.hasOwn(car.details, 'cancellation'), false);
  assert.equal(car.details.cancellationDeadlineAt, '2027-02-05T15:00:00.000Z');
  assert.equal(offerAt(car, undefined), car);
  // The shared rule matches the trip view: a remaining balance caps the fee only when given.
  const terms = { feeMinor: 1500, deadline: new Date('2027-02-06T15:00:00Z') };
  assert.deepEqual(cancellationStatus(car, terms, late), { tier: 'late', feeMinor: 1500, deadlineAt: '2027-02-06T15:00:00.000Z', lateFeeMinor: 1500 });
  assert.equal(cancellationStatus(car, terms, late, { remainingMinor: 900 }).feeMinor, 900);
  assert.equal(cancellationStatus(car, terms, late, { remainingMinor: -5 }).feeMinor, 0);
  assert.deepEqual(cancellationStatus(car, null, late), { tier: 'none', lateFeeMinor: 1500 });
  assert.equal(cancellationTier(car, terms, late), 'late');
  // withoutPassedDeadline keeps a future deadline and copies instead of mutating.
  assert.equal(withoutPassedDeadline(car, early), car);
  assert.notEqual(withoutPassedDeadline(car, late), car);
  assert.equal(withoutPassedDeadline({ id: 'x', details: {} }, late).details.cancellationDeadlineAt, undefined);
});

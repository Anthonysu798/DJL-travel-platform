import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { ProviderRejectedError } from '../../../services/api/src/integrations/errors.mjs';
import { cancellationTerms, getOffer } from '../../../services/api/src/integrations/travel/mock.mjs';
import { domainProviders } from '../../../services/api/src/modules/providers.mjs';
import { servicingService } from '../../../services/api/src/modules/servicing/service.mjs';

// Cancellation quotes take their terms from the supplier port (quoteCancellation), in force at the request clock.

const now = new Date('2027-01-10T12:00:00Z');
// Explicit stay dates: offers never browse defaults here (they would be dated from a request clock).
const sampleStay = { startDate: '2027-02-06', endDate: '2027-02-07' };
const owner = 'traveler_A';
const carCriteria = { pickup: 'YYZ', dropoff: 'YUL', pickupDate: '2027-02-06', pickupTime: '10:00', dropoffDate: '2027-02-09', dropoffTime: '10:00', driverAge: '21_24' };

function bookingRow(offer) {
  return { id: randomUUID(), owner_id: owner, status: 'confirmed', payment_state: 'captured', supplier_state: 'accepted', version: 3,
    offer, currency: offer.currency, total_minor: offer.totalMinor };
}

function database(booking) {
  const quotes = [];
  async function query(sql, params = []) {
    const text = sql.replace(/\s+/g, ' ').trim();
    if (['BEGIN', 'COMMIT', 'ROLLBACK'].includes(text)) return { rows: [], rowCount: 0 };
    if (text.startsWith('SELECT * FROM travel_bookings WHERE id=$1 AND owner_id=$2 FOR UPDATE')) {
      const rows = params[0] === booking.id && params[1] === booking.owner_id ? [booking] : [];
      return { rows, rowCount: rows.length };
    }
    if (text.startsWith('SELECT COALESCE(SUM(amount_minor),0)::integer AS amount FROM travel_refunds')) return { rows: [{ amount: 0 }], rowCount: 1 };
    if (text.startsWith('INSERT INTO travel_cancellation_quotes')) { quotes.push(params); return { rows: [], rowCount: 1 }; }
    throw new Error('Unexpected statement: ' + text.slice(0, 80));
  }
  return { quotes, query, connect: async () => ({ query, release() {} }) };
}

const service = (db, travel) => servicingService(db, {}, { providers: domainProviders({ environment: 'local' }, db, travel ? { travel } : {}) });

test('the cancellation quote asks the supplier for terms with the booked offer and the request clock', async () => {
  const offer = getOffer('hotel-refund', sampleStay);
  const booking = bookingRow(offer);
  const db = database(booking);
  const seen = [];
  const travel = {
    async quoteCancellation(value, context) {
      seen.push([value.id, context.now]);
      return { feeMinor: 2500, currency: value.currency, deadline: new Date(now.getTime() + 86_400_000) };
    },
  };
  const quote = await service(db, travel).quote(owner, booking.id, now);
  assert.deepEqual(seen, [['hotel-refund', now]]);
  assert.deepEqual([quote.feeMinor, quote.refundMinor, quote.currency], [2500, offer.totalMinor - 2500, offer.currency]);
  assert.equal(db.quotes.length, 1);
});

test('a car late cancellation is priced by the tier in force at the request clock', async () => {
  // A supplier port that honours context.now, as the TravelSupplier port documents.
  const travel = { quoteCancellation: async (offer, { now: at }) => ({ ...cancellationTerms(offer, at), currency: offer.currency }) };
  const offer = getOffer('car-refundable', carCriteria);
  const booking = bookingRow(offer);
  const early = await service(database(booking), travel).quote(owner, booking.id, now);
  assert.equal(early.feeMinor, 0);
  const lateClock = new Date('2027-02-05T16:00:00Z');
  const late = await service(database(booking), travel).quote(owner, booking.id, lateClock);
  assert.equal(late.feeMinor, offer.details.lateCancellationFeeMinor);
});

test('through the registry, a nonrefundable booking keeps its NOT_CANCELLABLE error and a refundable hotel is quoted', async () => {
  const nonrefundable = bookingRow(getOffer('hotel-nonrefundable', sampleStay));
  await assert.rejects(service(database(nonrefundable)).quote(owner, nonrefundable.id, now),
    { code: 'NOT_CANCELLABLE', status: 409, message: 'This booking is nonrefundable.' });
  const refundable = bookingRow(getOffer('hotel-refund', sampleStay));
  const quote = await service(database(refundable)).quote(owner, refundable.id, now);
  assert.equal(quote.feeMinor, cancellationTerms(refundable.offer, now).feeMinor);
});

test('a supplier without quoteCancellation, an invalid quote or a provider refusal never produces a quote', async () => {
  const booking = bookingRow(getOffer('hotel-refund', sampleStay));
  await assert.rejects(service(database(booking), {}).quote(owner, booking.id, now), { code: 'NOT_SUPPORTED', status: 409 });
  const broken = { quoteCancellation: async () => ({ feeMinor: -1, deadline: 'tomorrow' }) };
  await assert.rejects(service(database(booking), broken).quote(owner, booking.id, now), { code: 'PROVIDER_UNAVAILABLE', status: 503 });
  const refusing = { quoteCancellation: async () => { throw new ProviderRejectedError('NOT_CANCELLABLE', { operation: 'quoteCancellation' }); } };
  const db = database(booking);
  await assert.rejects(service(db, refusing).quote(owner, booking.id, now), { code: 'NOT_CANCELLABLE', status: 409 });
  assert.equal(db.quotes.length, 0);
});

test('through the registry, a car late cancellation is priced at the late tier', async () => {
  const offer = getOffer('car-refundable', carCriteria);
  const booking = bookingRow(offer);
  const late = await service(database(booking)).quote(owner, booking.id, new Date('2027-02-05T16:00:00Z'));
  assert.equal(late.feeMinor, offer.details.lateCancellationFeeMinor);
});

for (const [label, override] of [
  ['a different currency', { currency: 'EUR' }],
  ['no currency', { currency: undefined }],
  ['an invalid deadline', { deadline: new Date(NaN) }],
]) {
  test('does not store a cancellation price with ' + label, async () => {
    const booking = bookingRow(getOffer('hotel-refund', sampleStay));
    const db = database(booking);
    const travel = { quoteCancellation: async () => ({
      currency: booking.currency, deadline: new Date(now.getTime() + 60_000), feeMinor: 2500, ...override,
    }) };
    await assert.rejects(service(db, travel).quote(owner, booking.id, now),
      { code: 'PROVIDER_UNAVAILABLE', status: 503 });
    assert.equal(db.quotes.length, 0);
  });
}

test('a slow cancellation read must not store a tier after its deadline', async () => {
  const booking = bookingRow(getOffer('hotel-refund', sampleStay));
  const db = database(booking);
  let at = now;
  const deadline = new Date(now.getTime() + 1_000);
  const travel = { quoteCancellation: async () => {
    at = deadline;
    return { currency: booking.currency, deadline, feeMinor: 2500 };
  } };
  const servicing = servicingService(db, {}, {}, { travel, now: () => at });
  await assert.rejects(servicing.quote(owner, booking.id, now), { code: 'CANCELLATION_DEADLINE', status: 409 });
  assert.equal(db.quotes.length, 0);
});

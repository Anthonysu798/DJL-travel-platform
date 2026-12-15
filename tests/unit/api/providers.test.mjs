import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { ServiceError } from '../../../services/api/src/errors.mjs';
import {
  ProviderRejectedError, ProviderUnavailableError, ProviderUncertainError, classifyProviderError,
} from '../../../services/api/src/integrations/errors.mjs';
import { getOffer } from '../../../services/api/src/integrations/travel/mock.mjs';
import { bookingProviderCalls, domainError, domainProviders, providerCall } from '../../../services/api/src/modules/providers.mjs';
import { memoryPool } from '../../contract/ports/memory-pool.mjs';

// Domain code reaches suppliers and payments only through modules/providers.mjs: the registry adapters,
// called in the port shapes, with taxonomy errors resolved to the platform codes the domain records.

const now = new Date('2027-02-01T12:00:00Z');
const local = { environment: 'local', webhookSecret: Buffer.alloc(32, 5) };
// Browsing defaults are dated from the request clock (today + 35 days in the offer's zone).
const offer = (id, criteria = {}) => getOffer(id, criteria, { now });

function stored(offerId, overrides = {}) {
  const value = offer(offerId);
  return { id: randomUUID(), offer: value, total_minor: value.totalMinor, currency: value.currency, ...overrides };
}

const rejection = async promise => {
  try {
    await promise;
  } catch (error) {
    return error;
  }
  assert.fail('expected a rejection');
};

test('providers resolve lazily through the registry, once, and fail closed without the local environment', () => {
  const db = memoryPool();
  const providers = domainProviders(local, db);
  assert.equal(providers.travel.id, 'mock');
  assert.equal(providers.travel, providers.travel, 'resolved once');
  assert.equal(providers.payments.id, 'mock');
  // Building is free; the refusal surfaces on first use, as a retryable provider error.
  const refused = domainProviders({ webhookSecret: local.webhookSecret }, db);
  assert.throws(() => refused.travel, ProviderUnavailableError);
  assert.throws(() => domainProviders({ environment: 'production', providers: { payments: 'mock' } }, db).payments, ProviderUnavailableError);
  const travel = { id: 'fake' };
  assert.equal(domainProviders({}, db, { travel }).travel, travel, 'an injected adapter replaces the registry');
});

test('platform errors the synthetic adapters raise keep their code, status, message and details', async () => {
  const db = memoryPool();
  const calls = bookingProviderCalls(domainProviders(local, db));

  const unknown = await rejection(calls.createOrder(stored('hotel-timeout'), now));
  assert.deepEqual([unknown.code, unknown.status, unknown.disposition], ['SUPPLIER_OUTCOME_UNKNOWN', 503, 'reconcile']);
  assert.ok(unknown instanceof ServiceError);

  const refused = await rejection(calls.createOrder(stored('hotel-unavailable'), now));
  assert.deepEqual([refused.code, refused.status, refused.message, refused.disposition],
    ['SUPPLIER_UNAVAILABLE', 409, 'The supplier cannot fulfill this booking.', 'definitive']);

  db.setAvailable('travel', false);
  const outage = await rejection(calls.lookupOrder(randomUUID()));
  assert.deepEqual([outage.code, outage.status, outage.disposition], ['MOCK_PROVIDER_OUTAGE', 503, 'retryable']);
  db.setAvailable('travel', true);

  const booking = stored('hotel-refund');
  await calls.authorize(booking, 'tok_mock_success', now);
  const late = new Date(now.getTime() + 20 * 60_000);
  const expired = await rejection(calls.capture(booking.id, late));
  assert.deepEqual([expired.code, expired.status], ['AUTHORIZATION_EXPIRED', 409]);

  const paid = stored('hotel-refund');
  await calls.authorize(paid, 'tok_mock_success', now);
  await calls.capture(paid.id, now);
  const refund = { id: randomUUID(), booking_id: paid.id, amount_minor: paid.total_minor + 1, currency: paid.currency, beneficiary: 'original_tender' };
  assert.equal((await rejection(calls.refund(refund))).code, 'REFUND_LIMIT');
  const first = { ...refund, amount_minor: 100 };
  await calls.refund(first);
  assert.equal((await rejection(calls.refund({ ...first, amount_minor: 101 }))).code, 'REFUND_BINDING_CHANGED');

  const quoteError = await rejection(providerCall('travel', async () => domainProviders(local, db).travel.getOffer('hotel-missing')));
  assert.deepEqual([quoteError.code, quoteError.status, quoteError.message], ['NOT_FOUND', 404, 'This record is unavailable.']);
});

test('taxonomy errors without a platform cause map per port; anything else passes through unchanged', () => {
  const travel = code => domainError(code === 'OUTCOME_UNKNOWN' ? new ProviderUncertainError({ operation: 'create' })
    : new ProviderRejectedError(code, { operation: 'create' }), 'travel');
  assert.deepEqual([travel('OUTCOME_UNKNOWN').code, travel('OUTCOME_UNKNOWN').status, travel('OUTCOME_UNKNOWN').disposition],
    ['SUPPLIER_OUTCOME_UNKNOWN', 503, 'reconcile']);
  assert.deepEqual([travel('SUPPLIER_REJECTED').code, travel('SUPPLIER_REJECTED').status], ['SUPPLIER_UNAVAILABLE', 409]);
  assert.equal(travel('SOLD_OUT').code, 'SOLD_OUT');

  const payment = code => domainError(new ProviderRejectedError(code, { operation: 'authorize' }), 'payments');
  assert.deepEqual([payment('PAYMENT_DECLINED').code, payment('PAYMENT_DECLINED').status, payment('PAYMENT_DECLINED').message],
    ['PAYMENT_DECLINED', 402, 'Payment was declined. You can try again.']);
  assert.deepEqual([payment('PAYMENT_ACTION_REQUIRED').code, payment('PAYMENT_ACTION_REQUIRED').status], ['PAYMENT_STEP_UP_REQUIRED', 402]);
  assert.equal(payment('REFUND_REJECTED').code, 'INVALID_REFUND');
  assert.equal(payment('IDEMPOTENCY_CONFLICT').code, 'IDEMPOTENCY_CONFLICT');
  // A lost payment response stays OUTCOME_UNKNOWN (reconcile); it is never a supplier code.
  const lost = domainError(new ProviderUncertainError({ operation: 'capture' }), 'payments');
  assert.deepEqual([lost.code, lost.disposition], ['OUTCOME_UNKNOWN', 'reconcile']);

  const unavailable = new ProviderUnavailableError({ operation: 'search' });
  assert.equal(domainError(unavailable, 'travel'), unavailable);
  const plain = new TypeError('x');
  assert.equal(domainError(plain, 'travel'), plain);
  // An upstream error carrying a code but no platform error is never unwrapped into that code.
  const upstream = classifyProviderError(Object.assign(new Error('upstream text'), { code: 'SOMETHING_ODD' }), { operation: 'create' });
  const resolved = domainError(upstream, 'travel');
  assert.equal(resolved.code, 'SUPPLIER_OUTCOME_UNKNOWN');
  assert.ok(!resolved.message.includes('upstream text'));
});

test('worker calls use the port shapes keyed by the DJL booking and refund ids, for hotel, flight and car', async () => {
  const criteria = {
    'car-refundable': { pickup: 'YYZ', dropoff: 'YUL', pickupDate: '2027-02-06', pickupTime: '10:00', dropoffDate: '2027-02-09', dropoffTime: '10:00', driverAge: '21_24' },
  };
  for (const offerId of ['hotel-refund', 'flight-direct', 'car-refundable']) {
    const db = memoryPool();
    const calls = bookingProviderCalls(domainProviders(local, db));
    const value = offer(offerId, criteria[offerId]);
    const booking = { id: randomUUID(), offer: value, total_minor: value.totalMinor, currency: value.currency };
    assert.equal(await calls.lookupIntent(booking.id), null, offerId);
    assert.equal(await calls.lookupOrder(booking.id), null);
    const intent = await calls.authorize(booking, 'tok_mock_success', now);
    assert.deepEqual([intent.bookingId, intent.status, intent.amountMinor, intent.currency], [booking.id, 'authorized', value.totalMinor, value.currency]);
    assert.ok(intent.expiresAt instanceof Date && intent.expiresAt > now);
    const order = await calls.createOrder(booking, now);
    assert.deepEqual([order.bookingId, order.status, typeof order.providerRef], [booking.id, 'accepted', 'string']);
    assert.deepEqual(await calls.lookupOrder(booking.id), order);
    assert.equal((await calls.capture(booking.id, now)).status, 'captured');
    const refund = { id: randomUUID(), booking_id: booking.id, amount_minor: 500, currency: value.currency, beneficiary: 'original_tender' };
    assert.equal(await calls.lookupRefund(refund.id), null);
    const posted = await calls.refund(refund);
    assert.deepEqual(posted, { refundId: refund.id, bookingId: booking.id, amountMinor: 500, currency: value.currency });
    assert.deepEqual(await calls.lookupRefund(refund.id), posted);
    assert.equal((await calls.cancelOrder(booking.id)).status, 'cancelled');
  }
});

test('an adapter without lookupRefund reads as no posted refund, so the idempotent refund is posted', async () => {
  const payments = { refund: async request => ({ ...request, posted: true }) };
  const calls = bookingProviderCalls(domainProviders({}, null, { payments }));
  assert.equal(await calls.lookupRefund(randomUUID()), null);
  const posted = await calls.refund({ id: 'r1', booking_id: 'b1', amount_minor: 1, currency: 'USD', beneficiary: 'original_tender' });
  assert.deepEqual(posted, { refundId: 'r1', bookingId: 'b1', amountMinor: 1, currency: 'USD', beneficiary: 'original_tender', posted: true });
});

test('the shared authorize call passes the payment method, and the mock port refuses an authorization without one', async () => {
  const seen = [];
  const recording = { authorize: async (request, context) => { seen.push([request, context]); return { status: 'authorized' }; } };
  const booking = { id: randomUUID(), total_minor: 1200, currency: 'CAD' };
  await bookingProviderCalls(domainProviders({}, null, { payments: recording })).authorize(booking, 'tok_mock_success', now);
  assert.deepEqual(seen, [[{ bookingId: booking.id, amountMinor: 1200, currency: 'CAD', paymentMethodRef: 'tok_mock_success' }, { now }]]);

  const db = memoryPool();
  const calls = bookingProviderCalls(domainProviders(local, db));
  for (const method of [undefined, null, '']) {
    const refused = await rejection(calls.authorize(stored('hotel-refund'), method, now));
    assert.deepEqual([refused.code, refused.status, refused.disposition], ['INVALID_INPUT', 400, 'definitive'], String(method));
  }
  const direct = await rejection(domainProviders(local, db).payments.authorize({ bookingId: randomUUID(), amountMinor: 100, currency: 'USD' }, { now }));
  assert.equal(direct.code, 'INVALID_INPUT');
  assert.ok(!db.statements.some(text => text.startsWith('INSERT INTO mock_payment_intents')), 'nothing is authorized without a method');
  // A declined method is refused by the provider; a usable one authorizes the bound amount.
  assert.equal((await rejection(calls.authorize(stored('hotel-refund'), 'tok_mock_decline', now))).code, 'PAYMENT_DECLINED');
  const allowed = stored('hotel-refund');
  assert.equal((await calls.authorize(allowed, 'tok_mock_success', now)).status, 'authorized');
});

// Handoff: the refund_processor_unavailable fixture applies to every refund of the booking (traveler, staff or
// compensation), not only when a drill toggles the per-booking override. The override still wins both ways.
test('the refund-outage fixture refuses every refund of its booking until the override clears it', async () => {
  const criteria = { 'car-refund-outage': { pickup: 'YYZ', dropoff: 'YYZ', pickupDate: '2027-02-06', pickupTime: '10:00', dropoffDate: '2027-02-09', dropoffTime: '10:00', driverAge: '25_69' } };
  for (const offerId of ['hotel-refund-outage', 'car-refund-outage']) {
    const db = memoryPool();
    const calls = bookingProviderCalls(domainProviders(local, db));
    const value = offer(offerId, criteria[offerId] ?? {});
    assert.equal(value.scenario, 'refund_processor_unavailable', offerId);
    const booking = { id: randomUUID(), offer: value, total_minor: value.totalMinor, currency: value.currency };
    await calls.authorize(booking, 'tok_mock_success', now);
    await calls.createOrder(booking, now);
    await calls.capture(booking.id, now);
    const refund = source => ({ id: randomUUID(), booking_id: booking.id, amount_minor: 100, currency: value.currency, beneficiary: 'original_tender', source });
    for (const source of ['traveler', 'staff', 'compensation']) {
      const refused = await rejection(calls.refund(refund(source)));
      assert.deepEqual([refused.code, refused.status, refused.disposition], ['PROVIDER_UNAVAILABLE', 503, 'retryable'], offerId + ' ' + source);
    }
    db.setRefundOutage(booking.id, false);
    const settled = refund('staff');
    assert.deepEqual(await calls.refund(settled), { refundId: settled.id, bookingId: booking.id, amountMinor: 100, currency: value.currency });
  }
  // Any other booking refunds normally, unless the override arms the outage for it.
  const db = memoryPool();
  const calls = bookingProviderCalls(domainProviders(local, db));
  const booking = stored('hotel-refund');
  await calls.authorize(booking, 'tok_mock_success', now);
  await calls.createOrder(booking, now);
  await calls.capture(booking.id, now);
  const first = { id: randomUUID(), booking_id: booking.id, amount_minor: 100, currency: booking.currency, beneficiary: 'original_tender' };
  assert.equal((await calls.refund(first)).refundId, first.id);
  db.setRefundOutage(booking.id, true);
  assert.equal((await rejection(calls.refund({ ...first, id: randomUUID() }))).code, 'PROVIDER_UNAVAILABLE');
});

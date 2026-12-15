import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ServiceError } from '../../../services/api/src/errors.mjs';
import { composeRoutes } from '../../../services/api/src/http/router.mjs';
import { apiRoutes } from '../../../services/api/src/routes/index.mjs';
import { mockWebhookSignature } from '../../../services/api/src/integrations/payments/mock-signature.mjs';

const now = new Date('2026-12-07T12:00:00Z');
const tripId = '6f1c1b0e-3d55-4a0e-9a59-2d3c4b5a6f70';

// Route modules receive every I/O dependency, so they run here without PostgreSQL.
const webhookSecret = Buffer.alloc(32, 3);

function harness({ authenticated = true, securityResult = null, catalogDelayMs = 0, providers } = {}) {
  const calls = [];
  const record = (name, value) => { calls.push([name, value]); return value; };
  const deps = {
    database: { query: async sql => { record('query', sql.split(/\s+/)[0]); return { rows: [], rowCount: 0 }; } },
    // The webhook route resolves the synthetic adapters through the provider registry, which needs local mode.
    config: { environment: 'local', catalogDelayMs, webhookSecret },
    security: {
      securityRoute: async ({ path }) => (path === '/v1/session' ? securityResult : null),
      authenticate: async () => {
        record('authenticate', true);
        if (!authenticated) throw new ServiceError('SESSION_REQUIRED', 401, 'Sign in to continue.');
        return { id: 'traveler_A' };
      },
    },
    bookings: {
      quote: async (ownerId, body, at) => record('quote', { ownerId, body, at }),
      purchase: async (ownerId, body, key) => record('purchase', { id: tripId, ownerId, body, key }),
      list: async (ownerId, cursor, limit) => record('list', { ownerId, cursor, limit }),
      trip: async (ownerId, id) => record('trip', { ownerId, id }),
      ...(providers ? { providers } : {}),
    },
    servicing: {
      quote: async (ownerId, id) => record('cancellationQuote', { ownerId, id }),
      cancel: async (ownerId, id, quoteId) => record('cancel', { ownerId, id, quoteId }),
    },
    services: {},
    inbox: { acceptWebhook: async (database, input) => record('webhook', { source: input.source, raw: input.raw.toString(), verified: input.verify(input.raw) }) },
  };
  const route = composeRoutes(apiRoutes(deps));
  const call = ({ method = 'GET', path, query = {}, body = {}, headers = {} }) =>
    route({ request: { headers }, method, path, query, body, raw: Buffer.from(JSON.stringify(body)), now });
  return { call, calls };
}

test('health checks the schema; identity routes keep precedence over product routes', async () => {
  const { call, calls } = harness({ securityResult: { status: 200, body: { alias: 'a' } } });
  assert.deepEqual(await call({ path: '/health' }), { status: 200, body: { status: 'ok', mode: 'synthetic' } });
  assert.deepEqual(await call({ path: '/healthz' }), { status: 200, body: { status: 'ok', mode: 'synthetic' } });
  assert.deepEqual(calls[0], ['query', 'SELECT']);
  assert.deepEqual(await call({ path: '/v1/session' }), { status: 200, body: { alias: 'a' } });
  await assert.rejects(call({ path: '/v1/unknown' }), { code: 'NOT_FOUND' });
  await assert.rejects(call({ method: 'POST', path: '/health' }), { code: 'NOT_FOUND' });
});

test('catalog routes serve each registered collection and validate queries; unregistered collections are unavailable', async () => {
  const { call } = harness();
  const hotels = await call({ path: '/v1/hotels', query: { startDate: '2027-02-06', endDate: '2027-02-08', guests: '2', limit: '3' } });
  assert.equal(hotels.status, 200);
  assert.equal(hotels.body.items.length, 3);
  assert.ok(hotels.body.items.every(offer => offer.kind === 'hotel'));
  const flights = await call({ path: '/v1/flights', query: { origin: 'YYZ', destination: 'BZE', startDate: '2027-02-07' } });
  assert.ok(flights.body.items.every(offer => offer.kind === 'flight'));
  const cars = await call({ path: '/v1/cars', query: { pickup: 'YYZ', pickupDate: '2027-02-06', pickupTime: '10:00', dropoffDate: '2027-02-09', dropoffTime: '10:00' } });
  assert.equal(cars.status, 200);
  assert.ok(cars.body.items.length > 0 && cars.body.items.every(offer => offer.kind === 'car'));
  await assert.rejects(call({ path: '/v1/cars' }), { code: 'INVALID_ROUTE', details: { field: 'pickup' } });
  await assert.rejects(call({ path: '/v1/boats' }), { code: 'NOT_FOUND' });
  await assert.rejects(call({ path: '/v1/hotels', query: { startDate: '2026-12-01' } }), { code: 'INVALID_DATES' });
  await assert.rejects(call({ path: '/v1/flights', query: { stops: '3' } }), { code: 'INVALID_QUERY' });
  await assert.rejects(call({ method: 'POST', path: '/v1/hotels' }), { code: 'NOT_FOUND' });
});

test('offer detail resolves by id and rejects a start date already past in the offer zone', async () => {
  const { call } = harness();
  const offer = await call({ path: '/v1/offers/hotel-refund', query: { startDate: '2027-02-06', endDate: '2027-02-09', guests: '2' } });
  assert.equal(offer.body.totalMinor, 47400);
  // Browsing defaults come from the request clock: 2026-12-07 in Belize + 35 days.
  assert.equal((await call({ path: '/v1/offers/hotel-refund' })).body.details.startDate, '2027-01-11');
  await assert.rejects(call({ path: '/v1/offers/hotel-missing' }), { code: 'NOT_FOUND' });
  await assert.rejects(call({ path: '/v1/offers/flight-business', query: { cabin: 'economy' } }), { code: 'CABIN_UNAVAILABLE' });
  // 2026-12-07 is still today in Tokyo at 12:00Z, and already yesterday there at 16:00Z.
  const tokyo = { path: '/v1/offers/hotel-tokyo-garden', query: { startDate: '2026-12-07', endDate: '2026-12-08' } };
  assert.equal((await harness().call(tokyo)).status, 200);
  const later = composeRoutes(apiRoutes({ config: {}, security: { securityRoute: async () => null } }));
  await assert.rejects(later({ request: { headers: {} }, method: 'GET', ...tokyo, body: {}, now: new Date('2026-12-07T16:00:00Z') }),
    { code: 'INVALID_DATES' });
});

test('quotes authenticate before reading the body, require dates and pass a normalized body', async () => {
  const anonymous = harness({ authenticated: false });
  await assert.rejects(anonymous.call({ method: 'POST', path: '/v1/quotes', body: { offerId: 'hotel-refund', bogus: true } }), { status: 401 });
  const { call, calls } = harness();
  await assert.rejects(call({ method: 'POST', path: '/v1/quotes', body: { offerId: 'hotel-refund' } }), { code: 'INVALID_DATES', status: 400 });
  await assert.rejects(call({ method: 'POST', path: '/v1/quotes', body: { offerId: 'hotel-refund', bogus: true } }), { code: 'INVALID_REQUEST' });
  const result = await call({ method: 'POST', path: '/v1/quotes', body: { offerId: 'hotel-refund', startDate: '2027-02-06', endDate: '2027-02-09', quantity: '2' } });
  assert.equal(result.status, 201);
  assert.deepEqual(result.body, {
    ownerId: 'traveler_A', at: now, body: { offerId: 'hotel-refund', startDate: '2027-02-06', endDate: '2027-02-09', quantity: 2 },
  });
  assert.ok(calls.findIndex(([name]) => name === 'authenticate') < calls.findIndex(([name]) => name === 'quote'));
});

test('bookings check fields after authentication and forward the idempotency key', async () => {
  const anonymous = harness({ authenticated: false });
  await assert.rejects(anonymous.call({ method: 'POST', path: '/v1/bookings', body: { cardNumber: '4111' } }), { status: 401 });
  const { call } = harness();
  await assert.rejects(call({ method: 'POST', path: '/v1/bookings', body: { cardNumber: '4111' } }), { code: 'INVALID_REQUEST' });
  const body = { quoteId: tripId, acceptedTotalMinor: 100, paymentToken: 'tok_mock_success' };
  const result = await call({ method: 'POST', path: '/v1/bookings', body, headers: { 'idempotency-key': 'key-12345' } });
  assert.equal(result.status, 202);
  assert.equal(result.dropResponse, false);
  assert.deepEqual(result.body, { id: tripId, ownerId: 'traveler_A', body, key: 'key-12345' });
});

test('trips are owner-scoped and validate paging and cancellation bodies', async () => {
  const { call } = harness();
  assert.deepEqual((await call({ path: '/v1/trips', query: { limit: '5' } })).body, { ownerId: 'traveler_A', cursor: undefined, limit: 5 });
  await assert.rejects(call({ path: '/v1/trips', query: { limit: '500' } }), { code: 'INVALID_PAGE' });
  assert.deepEqual((await call({ path: `/v1/trips/${tripId}` })).body, { ownerId: 'traveler_A', id: tripId });
  assert.equal((await call({ path: `/v1/trips/${tripId}/receipt` })).status, 200);
  assert.equal((await call({ method: 'POST', path: `/v1/trips/${tripId}/cancellation-quote` })).status, 201);
  await assert.rejects(call({ method: 'POST', path: `/v1/trips/${tripId}/cancellation-quote`, body: { feeMinor: 0 } }), { code: 'INVALID_REQUEST' });
  const cancelled = await call({ method: 'POST', path: `/v1/trips/${tripId}/cancel`, body: { quoteId: tripId } });
  assert.deepEqual(cancelled, { status: 202, body: { ownerId: 'traveler_A', id: tripId, quoteId: tripId } });
  await assert.rejects(call({ method: 'POST', path: `/v1/trips/${tripId}/cancel`, body: { quoteId: 'nope' } }), { code: 'NOT_FOUND' });
  await assert.rejects(call({ method: 'DELETE', path: `/v1/trips/${tripId}` }), { code: 'NOT_FOUND' });
  await assert.rejects(harness({ authenticated: false }).call({ path: `/v1/trips/${tripId}` }), { status: 401 });
});

test('webhooks check the envelope and hand the inbox the raw bytes and the configured provider\'s verifier', async () => {
  const { call } = harness();
  const body = { id: 'evt-1', bookingId: tripId, kind: 'booking_updated', occurredAt: now.toISOString() };
  const raw = JSON.stringify(body);
  const signed = source => ({ 'x-mock-signature': mockWebhookSignature(webhookSecret, source, raw) });
  const travel = await call({ method: 'POST', path: '/internal/mock-webhooks/travel', body, headers: signed('travel') });
  assert.deepEqual(travel, { status: 202, body: { source: 'travel', raw, verified: true } });
  const payment = await call({ method: 'POST', path: '/internal/mock-webhooks/payment', body, headers: signed('payment') });
  assert.deepEqual(payment.body, { source: 'payment', raw, verified: true });
  // A signature for the other source, a wrong value or none at all fails the provider's own check.
  for (const headers of [signed('payment'), { 'x-mock-signature': 'f'.repeat(64) }, {}]) {
    assert.equal((await call({ method: 'POST', path: '/internal/mock-webhooks/travel', body, headers })).body.verified, false);
  }
  await assert.rejects(call({ method: 'POST', path: '/internal/mock-webhooks/travel', body: { ...body, extra: 1 } }), { code: 'INVALID_REQUEST' });
  await assert.rejects(call({ method: 'POST', path: '/internal/mock-webhooks/other', body }), { code: 'NOT_FOUND' });
});

test('webhook verification uses the bookings service adapters, and an adapter without verifyWebhook rejects every callback', async () => {
  const seen = [];
  const providers = {
    travel: {},
    payments: { verifyWebhook: (raw, headers) => { seen.push([raw.toString(), headers['x-provider-signature']]); return true; } },
  };
  const { call } = harness({ providers });
  const body = { id: 'evt-2', bookingId: tripId, kind: 'payment_updated', occurredAt: now.toISOString() };
  const payment = await call({ method: 'POST', path: '/internal/mock-webhooks/payment', body, headers: { 'x-provider-signature': 'abc' } });
  assert.equal(payment.body.verified, true);
  assert.deepEqual(seen, [[JSON.stringify(body), 'abc']]);
  const travel = await call({ method: 'POST', path: '/internal/mock-webhooks/travel', body: { ...body, kind: 'booking_updated' } });
  assert.equal(travel.body.verified, false);
});

test('without a local environment the webhook route refuses the synthetic adapters (fail closed)', async () => {
  const deps = { database: {}, config: { webhookSecret }, inbox: { acceptWebhook: async () => ({ accepted: true }) },
    security: { securityRoute: async () => null } };
  const route = composeRoutes(apiRoutes(deps));
  const body = { id: 'evt-3', bookingId: tripId, kind: 'booking_updated', occurredAt: now.toISOString() };
  await assert.rejects(route({ request: { headers: {} }, method: 'POST', path: '/internal/mock-webhooks/travel', body,
    raw: Buffer.from(JSON.stringify(body)), now }), { code: 'PROVIDER_UNAVAILABLE', status: 503 });
});

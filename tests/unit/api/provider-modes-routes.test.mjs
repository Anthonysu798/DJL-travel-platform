// Webhook ingress and catalog browsing per provider mode, through the real route modules without PostgreSQL.
// Mock mode keeps the synthetic route and catalog; sandbox and live run the selected adapter (the stub providers in
// tests/unit/support/stub-providers.mjs, registered only here): its verifyWebhook before anything is read, its
// parseWebhook for the inbox envelope, and its search and getOffer for browsing.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ServiceError } from '../../../services/api/src/errors.mjs';
import { composeRoutes } from '../../../services/api/src/http/router.mjs';
import { mockWebhookSignature } from '../../../services/api/src/integrations/payments/mock-signature.mjs';
import { domainProviders } from '../../../services/api/src/modules/providers.mjs';
import { apiRoutes } from '../../../services/api/src/routes/index.mjs';
import { offerKindModule, quoteBody } from '../../../services/api/src/validation/requests.mjs';
import { PROVIDER_EVENT_MAX_AGE_MS, checkEventEnvelope, providerEventEnvelope } from '../../../services/api/src/workers/webhook-events.mjs';
import { STUB_WEBHOOK_SECRET, stubProviders, stubSignature } from '../support/stub-providers.mjs';

const now = new Date('2027-01-10T12:00:00Z');
const bookingId = '6f1c1b0e-3d55-4a0e-9a59-2d3c4b5a6f70';
const webhookSecret = Buffer.alloc(32, 3);

function harness({ providers: selected = {}, stub = stubProviders() } = {}) {
  const calls = [];
  const config = { environment: 'local', catalogDelayMs: 0, webhookSecret, providers: { travel: 'mock', payments: 'mock', ...selected } };
  Object.defineProperty(config, 'providerSettings', { value: {
    travel: { DJL_STUB_TRAVEL_WEBHOOK_SECRET: STUB_WEBHOOK_SECRET }, payments: { DJL_STUB_PAY_WEBHOOK_SECRET: STUB_WEBHOOK_SECRET },
  } });
  const providers = domainProviders(config, {}, { liveAdapters: stub.liveAdapters });
  const deps = {
    database: { query: async () => ({ rows: [], rowCount: 0 }) },
    config,
    security: { securityRoute: async () => null, authenticate: async () => ({ id: 'traveler_A' }) },
    bookings: { providers, quote: async (ownerId, body) => { calls.push(['quote', body]); return body; } },
    servicing: {}, services: {},
    inbox: {
      acceptWebhook: async (database, input) => { calls.push(['envelope', input.source, input.verify(input.raw)]); return { accepted: true }; },
      // The inbox's acceptProviderWebhook without PostgreSQL: the same envelope rules, then a recorded insert.
      acceptProviderWebhook: async (database, input) => {
        const body = providerEventEnvelope(input);
        if (!body) return { accepted: false, ignored: true };
        checkEventEnvelope(body, input.source, input.now, PROVIDER_EVENT_MAX_AGE_MS);
        calls.push(['inbox', body.id, input.source, body.bookingId, body.kind]);
        return { accepted: true, duplicate: false };
      },
    },
  };
  const route = composeRoutes(apiRoutes(deps));
  const call = ({ method = 'GET', path, query = {}, body = {}, raw, headers = {} }) =>
    route({ request: { headers }, method, path, query, body, raw: raw ?? Buffer.from(JSON.stringify(body)), now });
  return { call, calls, seen: stub.seen };
}

const stripeLike = (overrides = {}) => JSON.stringify({ id: 'evt_stub_1', type: 'payment_intent.amount_capturable_updated',
  created: Math.floor(now.getTime() / 1000) - 3600, data: { object: { metadata: { djl_booking_id: bookingId } } }, ...overrides });
const signed = raw => ({ 'x-stub-signature': stubSignature(STUB_WEBHOOK_SECRET, raw) });

test('mock mode: the provider endpoint behaves like the synthetic route (DJL envelope, mock signature)', async () => {
  const { call, calls } = harness();
  const body = { id: 'evt-1', bookingId, kind: 'booking_updated', occurredAt: now.toISOString() };
  const raw = JSON.stringify(body);
  const headers = { 'x-mock-signature': mockWebhookSignature(webhookSecret, 'travel', raw) };
  assert.equal((await call({ method: 'POST', path: '/internal/provider-webhooks/travel', body, headers })).status, 202);
  assert.equal((await call({ method: 'POST', path: '/internal/mock-webhooks/travel', body, headers })).status, 202);
  assert.deepEqual(calls, [['envelope', 'travel', true], ['envelope', 'travel', true]]);
  await assert.rejects(call({ method: 'POST', path: '/internal/provider-webhooks/travel', body: { ...body, extra: 1 } }), { code: 'INVALID_REQUEST' });
});

test('sandbox: the adapter verifies the raw body before parsing, then its event reaches the inbox (allowed)', async () => {
  const { call, calls } = harness({ providers: { payments: 'stub-pay' } });
  const raw = stripeLike();
  const result = await call({ method: 'POST', path: '/internal/provider-webhooks/payment', raw: Buffer.from(raw), headers: signed(raw) });
  assert.deepEqual(result, { status: 202, body: { accepted: true, duplicate: false } });
  const inbox = calls.find(entry => entry[0] === 'inbox');
  assert.deepEqual(inbox.slice(1, 5), ['evt_stub_1', 'payment', bookingId, 'payment_updated']);
});

test('sandbox: a bad or missing signature is refused before the body is parsed; irrelevant events are acknowledged (denied)', async () => {
  const { call, calls } = harness({ providers: { payments: 'stub-pay', travel: 'stub-travel' } });
  const raw = stripeLike();
  for (const headers of [{}, { 'x-stub-signature': 'f'.repeat(64) }, signed(raw + ' ')]) {
    await assert.rejects(call({ method: 'POST', path: '/internal/provider-webhooks/payment', raw: Buffer.from(raw), headers }),
      { code: 'INVALID_SIGNATURE', status: 401 });
  }
  // A well-signed body that is not JSON: parse fails after verification, as a 400.
  await assert.rejects(call({ method: 'POST', path: '/internal/provider-webhooks/payment', raw: Buffer.from('nope'), headers: signed('nope') }),
    { code: 'INVALID_EVENT', status: 400 });
  const other = stripeLike({ type: 'customer.created' });
  assert.deepEqual(await call({ method: 'POST', path: '/internal/provider-webhooks/payment', raw: Buffer.from(other), headers: signed(other) }),
    { status: 202, body: { accepted: false, ignored: true } });
  // The travel adapter's own scheme and event shape.
  const order = JSON.stringify({ id: 'wev_stub_2', type: 'order.updated', created_at: now.toISOString(), data: { reference: bookingId } });
  assert.equal((await call({ method: 'POST', path: '/internal/provider-webhooks/travel', raw: Buffer.from(order), headers: signed(order) })).status, 202);
  assert.deepEqual(calls.filter(entry => entry[0] === 'inbox').map(entry => entry.slice(2)), [['travel', bookingId, 'booking_updated']]);
  // The synthetic route is closed while the port runs a provider.
  await assert.rejects(call({ method: 'POST', path: '/internal/mock-webhooks/payment', body: {} }), { code: 'NOT_FOUND', status: 404 });
});

test('provider events: a redelivery within a week is accepted, an older or future-dated one is refused; synthetic keeps five minutes', () => {
  const body = occurredAt => ({ id: 'evt_age', bookingId, kind: 'payment_updated', occurredAt: occurredAt.toISOString() });
  const at = offset => new Date(now.getTime() + offset);
  assert.deepEqual(checkEventEnvelope(body(at(-PROVIDER_EVENT_MAX_AGE_MS + 60_000)), 'payment', now, PROVIDER_EVENT_MAX_AGE_MS), at(-PROVIDER_EVENT_MAX_AGE_MS + 60_000));
  assert.throws(() => checkEventEnvelope(body(at(-PROVIDER_EVENT_MAX_AGE_MS - 60_000)), 'payment', now, PROVIDER_EVENT_MAX_AGE_MS), { code: 'INVALID_EVENT' });
  assert.throws(() => checkEventEnvelope(body(at(10 * 60_000)), 'payment', now, PROVIDER_EVENT_MAX_AGE_MS), { code: 'INVALID_EVENT' });
  // The synthetic envelope's window is unchanged: five minutes either side.
  assert.ok(checkEventEnvelope(body(at(-4 * 60_000)), 'payment', now));
  assert.throws(() => checkEventEnvelope(body(at(-6 * 60_000)), 'payment', now), { code: 'INVALID_EVENT' });
  assert.throws(() => checkEventEnvelope({ ...body(now), kind: 'booking_updated' }, 'payment', now), { code: 'INVALID_EVENT' });
  const input = { source: 'payment', raw: 'x', verify: () => true, parse: () => body(now) };
  assert.equal(providerEventEnvelope(input).id, 'evt_age');
  let parsed = false;
  assert.throws(() => providerEventEnvelope({ ...input, verify: () => false, parse: () => { parsed = true; return body(now); } }), { code: 'INVALID_SIGNATURE' });
  assert.equal(parsed, false, 'nothing is parsed before the signature is verified');
  assert.throws(() => providerEventEnvelope({ ...input, source: 'other' }), { code: 'INVALID_SIGNATURE' });
  assert.throws(() => providerEventEnvelope({ ...input, parse: () => 'text' }), { code: 'INVALID_EVENT' });
  assert.equal(providerEventEnvelope({ ...input, parse: () => null }), null);
});

test('without the inbox\'s provider intake the provider route fails closed', async () => {
  const stub = stubProviders();
  const config = { environment: 'local', webhookSecret, providers: { travel: 'mock', payments: 'stub-pay' } };
  const providers = domainProviders(config, {}, { liveAdapters: stub.liveAdapters });
  const route = composeRoutes(apiRoutes({ database: {}, config, security: { securityRoute: async () => null }, bookings: { providers },
    inbox: { acceptWebhook: async () => ({}) } }));
  await assert.rejects(route({ request: { headers: {} }, method: 'POST', path: '/internal/provider-webhooks/payment', body: {}, raw: Buffer.from('{}'), now }),
    { code: 'PROVIDER_UNAVAILABLE', status: 503 });
});

test('offer ids: the synthetic catalog resolves fixtures; a supplier id names its kind as a prefix', () => {
  assert.equal(offerKindModule('hotel-refund').kind, 'hotel');
  assert.throws(() => offerKindModule('hotel-stub-a'), { code: 'NOT_FOUND' });
  assert.equal(offerKindModule('hotel-stub-a', { external: true }).kind, 'hotel');
  assert.equal(offerKindModule('flight-0abc', { external: true }).kind, 'flight');
  for (const id of ['boat-1', 'hotel-', 'Hotel-1', 'hotel_1', '']) assert.throws(() => offerKindModule(id, { external: true }), { code: 'NOT_FOUND' }, id);
  const body = { offerId: 'hotel-stub-a', startDate: '2027-02-06', endDate: '2027-02-08' };
  assert.equal(quoteBody(body, now, { external: true }).offerId, 'hotel-stub-a');
  assert.throws(() => quoteBody(body, now), { code: 'NOT_FOUND' });
});

test('sandbox browsing goes through travel.search and travel.getOffer; an undeclared kind fails closed', async () => {
  const { call, calls, seen } = harness({ providers: { travel: 'stub-travel' } });
  const page = await call({ path: '/v1/hotels', query: { sort: 'price', limit: '1' } });
  assert.equal(page.status, 200);
  assert.deepEqual(page.body.items.map(offer => offer.id), ['hotel-stub-a']);
  assert.equal(page.body.nextCursor, 'hotel-stub-a');
  const detail = await call({ path: '/v1/offers/flight-stub-x' });
  assert.deepEqual([detail.body.id, detail.body.kind], ['flight-stub-x', 'flight']);
  assert.deepEqual(seen.calls.map(entry => entry.operation), ['search', 'getOffer']);
  // Cars are undeclared by this supplier: NOT_SUPPORTED, never the synthetic catalog.
  await assert.rejects(call({ path: '/v1/cars', query: { pickup: 'YYZ', pickupDate: '2027-02-06', pickupTime: '10:00', dropoffDate: '2027-02-09',
    dropoffTime: '10:00', driverAge: '25_69' } }), error => error instanceof ServiceError && error.code === 'NOT_SUPPORTED');
  // A fixture id is not a supplier offer.
  await assert.rejects(call({ path: '/v1/offers/hotel' }), { code: 'NOT_FOUND' });
  await call({ method: 'POST', path: '/v1/quotes', body: { offerId: 'hotel-stub-a', startDate: '2027-02-06', endDate: '2027-02-08' } });
  assert.equal(calls.find(entry => entry[0] === 'quote')[1].offerId, 'hotel-stub-a');
});

test('mock browsing never resolves a provider', async () => {
  const { call, seen } = harness();
  assert.equal((await call({ path: '/v1/hotels', query: { limit: '2' } })).status, 200);
  assert.equal((await call({ path: '/v1/offers/hotel-refund' })).body.id, 'hotel-refund');
  assert.deepEqual(seen.factories, []);
});

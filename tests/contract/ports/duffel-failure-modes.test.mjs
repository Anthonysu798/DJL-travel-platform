// Duffel failure modes against the local fake Duffel API, beyond the shared contract: outage kinds, ambiguous create
// responses, refusals and webhook verification/parsing. Fake-only on purpose: Duffel test mode cannot be made to drop a
// response, return a 5xx on demand or send a signed webhook to a test process, so the live run (live-adapters.test.mjs)
// covers only what test mode genuinely produces and reports the rest as fake-only.
// Safety rules under test (AGENTS.md): an uncertain create is pending and reconciled by lookup, never resubmitted;
// a refusal books nothing; an outage on a mutation that provably did not land is retryable.
import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';
import { after, describe, test } from 'node:test';
import { createDuffelSupplier, flightOfferId, stayOfferId, BOOKING_METADATA_KEY } from '../../../services/api/src/integrations/travel/duffel.mjs';
import { classifyProviderError } from '../../../services/api/src/integrations/errors.mjs';
import { signDuffelWebhook, startFakeDuffel, syntheticDuffelToken, syntheticOrder } from './duffel-fake-server.mjs';

const token = syntheticDuffelToken();
const webhookSecret = randomBytes(24).toString('base64');
const server = await startFakeDuffel({ token });
after(() => server.close());

const make = (fetch = server.fetch, extra = {}) => createDuffelSupplier({}, { fetch, baseUrl: server.origin, accessToken: token,
  webhookSecret, mode: 'sandbox', stays: true, ...extra });
const adapter = make();
const criteria = { origin: 'YYZ', destination: 'BZE', departureDate: server.dates.departure, returnDate: server.dates.back, passengers: 1 };
const offerOf = (ref, a = adapter) => a.getOffer(flightOfferId(ref));
const orderPosts = () => server.requests.filter(r => r.method === 'POST' && (r.path === '/air/orders' || r.path === '/stays/bookings')).length;
const fail = async promise => { try { await promise; } catch (error) { return error; } assert.fail('expected a rejection'); };
const classify = (error, operation = 'create') => classifyProviderError(error, { operation });
// A fetch that lets the real request through (so the order exists) and then loses the answer.
const timeoutError = () => Object.assign(new Error('The operation was aborted due to timeout'), { name: 'TimeoutError' });
const networkError = () => Object.assign(new TypeError('fetch failed'), { cause: Object.assign(new Error('socket hang up'), { code: 'ECONNRESET' }) });
const failing = (match, thrower) => (url, init) => (match(String(url), init) ? Promise.reject(thrower()) : server.fetch(url, init));

describe('duffel outage', () => {
  test('a 503 on search, offer reads and create is retryable PROVIDER_UNAVAILABLE and books nothing', async () => {
    const offer = await offerOf('off_0000Refundable');
    const before = server.orders.length;
    server.setAvailable(false);
    try {
      const search = await fail(adapter.search('flight', criteria));
      assert.deepEqual([classify(search, 'search').disposition, classify(search, 'search').code], ['retryable', 'PROVIDER_UNAVAILABLE']);
      const read = await fail(adapter.getOffer(flightOfferId('off_0000Refundable')));
      assert.equal(classify(read, 'search').disposition, 'retryable');
      const create = await fail(adapter.create({ bookingId: randomUUID(), offer, ...syntheticOrder }));
      assert.deepEqual([classify(create).disposition, classify(create).code], ['retryable', 'PROVIDER_UNAVAILABLE']);
    } finally { server.setAvailable(true); }
    assert.equal(server.orders.length, before);
  });

  test('network errors and timeouts on reads are retryable; on a mutation they are pending (reconcile), never a booking', async () => {
    const offer = await offerOf('off_0000Refundable');
    for (const thrower of [timeoutError, networkError]) {
      const read = await fail(make(failing(url => url.includes('/air/offer_requests'), thrower)).search('flight', criteria));
      assert.equal(classify(read, 'search').disposition, 'retryable', thrower.name);
      const before = server.orders.length;
      const create = await fail(make(failing(url => url.endsWith('/air/orders'), thrower)).create({ bookingId: randomUUID(), offer, ...syntheticOrder }));
      assert.equal(classify(create).disposition, 'reconcile', 'a lost request may have landed');
      assert.equal(classify(create).code, 'OUTCOME_UNKNOWN');
      assert.equal(server.orders.length, before, 'the fake never saw the request, so nothing was booked');
    }
  });

  test('500, 502 and 504 on a read are retryable; on create they are pending, not failure', async () => {
    const offer = await offerOf('off_0000Refundable');
    for (const status of [500, 502, 504]) {
      server.failNext('POST', '/air/offer_requests', { status, body: 'upstream' });
      const read = await fail(adapter.search('flight', criteria));
      assert.equal(classify(read, 'search').disposition, 'retryable', String(status));
      server.failNext('POST', '/air/orders', { status, body: 'upstream' });
      const create = await fail(adapter.create({ bookingId: randomUUID(), offer, ...syntheticOrder }));
      assert.equal(classify(create).disposition, 'reconcile', String(status));
    }
  });
});

describe('duffel ambiguous create', () => {
  test('a dropped connection after acceptance is pending; reconcile finds the order; a retry never posts a second order', async () => {
    const bookingId = randomUUID();
    const offer = await offerOf('off_0000Lost');
    const posts = orderPosts();
    const error = await fail(adapter.create({ bookingId, offer, ...syntheticOrder }));
    assert.deepEqual([classify(error).disposition, classify(error).code], ['reconcile', 'OUTCOME_UNKNOWN']);
    assert.equal(orderPosts(), posts + 1);
    const found = await adapter.lookup({ bookingId });
    assert.equal(found.status, 'accepted');
    assert.equal(found.bookingId, bookingId);
    // Retrying under the same booking id reuses the supplier order: no second POST, the same providerRef.
    const again = await adapter.create({ bookingId, offer, ...syntheticOrder });
    assert.equal(again.providerRef, found.providerRef);
    assert.equal(orderPosts(), posts + 1, 'no resubmission');
    assert.equal(server.orders.filter(o => o.metadata?.[BOOKING_METADATA_KEY] === bookingId).length, 1);
  });

  test('a malformed (truncated) 201 body after acceptance is pending and reconciles by lookup', async () => {
    const bookingId = randomUUID();
    const offer = await offerOf('off_0000Garbled');
    const error = await fail(adapter.create({ bookingId, offer, ...syntheticOrder }));
    assert.deepEqual([classify(error).disposition, classify(error).code], ['reconcile', 'OUTCOME_UNKNOWN']);
    assert.equal((await adapter.lookup({ bookingId })).status, 'accepted');
    const posts = orderPosts();
    await adapter.create({ bookingId, offer, ...syntheticOrder });
    assert.equal(orderPosts(), posts, 'no resubmission');
  });

  test('"already attempted" answers (Duffel refuses a second order for an offer) are pending, not failure', async () => {
    for (const code of ['order_creation_already_attempted', 'offer_request_already_booked']) {
      server.failNext('POST', '/air/orders', { status: 422, body: { errors: [{ type: 'invalid_state_error', code, title: 'x', message: 'x' }], meta: { status: 422 } } });
      const error = await fail(adapter.create({ bookingId: randomUUID(), offer: await offerOf('off_0000Refundable'), ...syntheticOrder }));
      assert.equal(classify(error).disposition, 'reconcile', code);
    }
  });

  test('a stays booking whose answer is lost is pending and is not re-booked', async () => {
    const bookingId = randomUUID();
    const offer = await adapter.getOffer(stayOfferId('srr_0000Gamma', 'rat_0000Lost'));
    const error = await fail(adapter.create({ bookingId, offer, ...syntheticOrder }));
    assert.equal(classify(error).disposition, 'reconcile');
    const posts = orderPosts();
    assert.equal((await adapter.create({ bookingId, offer, ...syntheticOrder })).bookingId, bookingId);
    assert.equal(orderPosts(), posts, 'no resubmission');
  });
});

describe('duffel refusal', () => {
  test('an expired or no-longer-available offer is a definitive SOLD_OUT: no order, no payment attempt', async () => {
    const offer = await offerOf('off_0000Rejected');
    const before = server.orders.length;
    const error = await fail(adapter.create({ bookingId: randomUUID(), offer, ...syntheticOrder }));
    assert.equal(classify(error).disposition, 'definitive');
    assert.equal(error.code, 'SOLD_OUT');
    assert.equal(server.orders.length, before);
  });

  test('typed refusals from the order endpoint are definitive and carry no booking', async () => {
    const cases = [['offer_expired', 'SOLD_OUT'], ['price_changed', 'PRICE_CHANGED'], ['insufficient_balance', 'SUPPLIER_REJECTED'],
      ['payment_declined', 'SUPPLIER_REJECTED'], ['high_fraud_risk', 'SUPPLIER_REJECTED']];
    for (const [code, expected] of cases) {
      const offer = await offerOf('off_0000Refundable');
      const before = server.orders.length;
      server.failNext('POST', '/air/orders', { status: 422, body: { errors: [{ type: 'invalid_state_error', code, title: 'x', message: 'x' }], meta: { status: 422 } } });
      const error = await fail(adapter.create({ bookingId: randomUUID(), offer, ...syntheticOrder }));
      assert.deepEqual([classify(error).disposition, error.code], ['definitive', expected], code);
      assert.equal(server.orders.length, before);
    }
  });

  test('a rejected stay rate books nothing', async () => {
    const offer = await adapter.getOffer(stayOfferId('srr_0000Gamma', 'rat_0000Rejected'));
    const before = server.bookings.length;
    const error = await fail(adapter.create({ bookingId: randomUUID(), offer, ...syntheticOrder }));
    assert.equal(classify(error).disposition, 'definitive');
    assert.equal(server.bookings.length, before);
  });
});

describe('duffel webhooks', () => {
  const bookingId = randomUUID();
  const raw = JSON.stringify({ id: 'wev_0000ContractEvt', type: 'order.created', live_mode: false, created_at: new Date().toISOString(),
    idempotency_key: 'ord_0000Contract', api_version: 'v2', data: { object: { id: 'ord_0000Contract', metadata: { [BOOKING_METADATA_KEY]: bookingId } } } });

  test('a correctly signed webhook is accepted and parsed to booking_updated for the DJL booking', () => {
    const headers = signDuffelWebhook(webhookSecret, raw);
    assert.equal(adapter.verifyWebhook(raw, headers), true);
    assert.deepEqual(adapter.parseWebhook(raw), { id: 'wev_0000ContractEvt', bookingId, kind: 'booking_updated', occurredAt: JSON.parse(raw).created_at });
  });

  test('missing, malformed, wrong-secret, tampered and stale signatures are rejected', () => {
    const good = signDuffelWebhook(webhookSecret, raw);
    assert.equal(adapter.verifyWebhook(raw, {}), false);
    assert.equal(adapter.verifyWebhook(raw, { 'X-Duffel-Signature': 'garbage' }), false);
    assert.equal(adapter.verifyWebhook(raw, signDuffelWebhook('another-secret', raw)), false);
    assert.equal(adapter.verifyWebhook(raw + ' ', good), false);
    assert.equal(adapter.verifyWebhook(raw, signDuffelWebhook(webhookSecret, raw, new Date(Date.now() - 3_600_000))), false, 'stale');
    assert.equal(adapter.verifyWebhook(raw, signDuffelWebhook(webhookSecret, raw, new Date(Date.now() + 3_600_000))), false, 'future');
    // Headers are case-insensitive; the signing time is the only freshness check the supplier documents none for.
    assert.equal(adapter.verifyWebhook(raw, { 'x-duffel-signature': good['X-Duffel-Signature'] }), true);
  });

  test('an adapter built without a webhook secret verifies nothing', () => {
    const open = make(server.fetch, { webhookSecret: undefined });
    assert.equal(open.verifyWebhook(raw, signDuffelWebhook(webhookSecret, raw)), false);
  });
});

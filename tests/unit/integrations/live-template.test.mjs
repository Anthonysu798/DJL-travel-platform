import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { test } from 'node:test';
import { createTemplatePaymentProvider, createTemplateTravelSupplier, providerUrl, requestJson, verifyHmacWebhook } from '../../../services/api/src/integrations/live-template.mjs';

const TOKEN = 'live-canary-token-123';
const respond = (status, body, headers = {}) => async () => new Response(typeof body === 'string' ? body : JSON.stringify(body), { status, headers });
const base = { baseUrl: 'https://sandbox.provider.example', provider: 'acme' };

test('requests are HTTPS-only and carry the DJL idempotency key', async () => {
  let seen;
  const fetch = async (url, init) => { seen = { url: String(url), init }; return new Response('{"ok":true}', { status: 200 }); };
  assert.deepEqual(await requestJson({ ...base, fetch, path: '/orders', method: 'POST', body: { a: 1 }, idempotencyKey: 'booking-1', operation: 'create' }), { ok: true });
  assert.equal(seen.url, 'https://sandbox.provider.example/orders');
  assert.equal(seen.init.headers['idempotency-key'], 'booking-1');
  assert.equal(seen.init.redirect, 'error');
  await assert.rejects(requestJson({ ...base, baseUrl: 'http://sandbox.provider.example', fetch, path: '/x', operation: 'search' }), { code: 'PROVIDER_MISCONFIGURED' });
});

test('upstream failures map to the taxonomy without echoing provider bodies', async () => {
  const leaky = { error: 'token ' + TOKEN + ' rejected for jane@example.com' };
  const cases = [
    [respond(502, leaky), 'create', 'OUTCOME_UNKNOWN'], [respond(502, leaky), 'search', 'PROVIDER_UNAVAILABLE'],
    [respond(429, leaky, { 'retry-after': '7' }), 'search', 'RATE_LIMITED'], [respond(401, leaky), 'create', 'PROVIDER_MISCONFIGURED'],
    [respond(409, leaky), 'create', 'SUPPLIER_REJECTED'], [respond(200, 'not json'), 'create', 'OUTCOME_UNKNOWN'],
    [respond(200, 'not json'), 'search', 'PROVIDER_UNAVAILABLE'],
    [async () => { throw Object.assign(new Error('connect ECONNREFUSED ' + TOKEN), { code: 'ECONNREFUSED' }); }, 'create', 'PROVIDER_UNAVAILABLE'],
  ];
  for (const [fetch, operation, code] of cases) {
    const error = await requestJson({ ...base, fetch, path: '/x', operation }).catch(failure => failure);
    assert.equal(error.code, code, code + ' for ' + operation);
    assert.ok(!(error.message + JSON.stringify(error)).includes(TOKEN));
  }
  const limited = await requestJson({ ...base, fetch: respond(429, {}, { 'retry-after': '7' }), path: '/x', operation: 'search' }).catch(error => error);
  assert.equal(limited.retryAfterSeconds, 7);
  assert.equal(await requestJson({ ...base, fetch: respond(404, {}), path: '/orders/x', operation: 'lookup' }), null);
});

test('timeouts and caller aborts end the call; a timed-out mutation must be reconciled', async () => {
  const hang = (_url, init) => new Promise((_, reject) => init.signal.addEventListener('abort', () => reject(init.signal.reason)));
  await assert.rejects(requestJson({ ...base, fetch: hang, path: '/orders', operation: 'create', timeoutMs: 20 }), { code: 'OUTCOME_UNKNOWN' });
  const controller = new AbortController();
  const pending = requestJson({ ...base, fetch: hang, path: '/offers', operation: 'search', signal: controller.signal });
  controller.abort();
  await assert.rejects(pending, { code: 'PROVIDER_UNAVAILABLE' });
});

test('HMAC webhook verification checks signature, body and replay window', () => {
  const secret = 'whsec-test';
  const now = new Date('2027-01-01T00:00:00Z');
  const timestamp = String(Math.floor(now.getTime() / 1000));
  const raw = '{"id":"evt_1"}';
  const signature = createHmac('sha256', secret).update(timestamp + '.' + raw).digest('hex');
  assert.equal(verifyHmacWebhook({ secret, raw, signature, timestamp, now }), true);
  assert.equal(verifyHmacWebhook({ secret, raw: raw + ' ', signature, timestamp, now }), false);
  assert.equal(verifyHmacWebhook({ secret, raw, signature, timestamp, now: new Date(now.getTime() + 600_000) }), false);
  assert.equal(verifyHmacWebhook({ secret, raw, signature: 'zz', timestamp, now }), false);
  assert.equal(verifyHmacWebhook({ secret: '', raw, signature, timestamp, now }), false);
});

test('the template adapters satisfy their ports and map documented features to capabilities', async () => {
  const options = { baseUrl: 'https://sandbox.provider.example', apiKey: TOKEN, webhookSecret: 'whsec' };
  const travel = createTemplateTravelSupplier({ providers: { travel: 'acme' } }, { ...options, fetch: respond(200, { offers: [] }) });
  assert.equal(travel.id, 'acme');
  assert.ok(travel.capabilities('hotel').includes('cancel_quote'));
  assert.throws(() => travel.capabilities('car'), { code: 'NOT_SUPPORTED' });
  assert.deepEqual(await travel.search('hotel', {}), []);
  await assert.rejects(travel.search('car', {}), { code: 'NOT_SUPPORTED' });
  const payments = createTemplatePaymentProvider({ providers: { payments: 'acme-pay' } }, options);
  assert.deepEqual(payments.capabilities(), ['authorize', 'capture', 'void', 'refund', 'partial_refund', 'step_up', 'webhooks']);
});

test('paths resolve under the base path and can never leave the provider origin', async () => {
  assert.equal(String(providerUrl('https://api.provider.example/v2', '/orders?reference=a%20b')), 'https://api.provider.example/v2/orders?reference=a%20b');
  assert.equal(String(providerUrl('https://api.provider.example/v2/', '/orders')), 'https://api.provider.example/v2/orders');
  assert.equal(String(providerUrl('https://api.provider.example', '/offers/a..b')), 'https://api.provider.example/offers/a..b');
  for (const baseUrl of ['http://api.provider.example', 'not a url', 'https://user:pass@api.provider.example']) {
    assert.throws(() => providerUrl(baseUrl, '/x'), { code: 'PROVIDER_MISCONFIGURED' }, baseUrl);
  }
  for (const path of ['//evil.example/x', 'https://evil.example/x', 'relative', '/offers/..', '/offers/%2E%2E/admin', '/a/./b', '/a b', '/a\\b', undefined]) {
    assert.throws(() => providerUrl('https://api.provider.example/v2', path), { code: 'INVALID_INPUT' }, String(path));
  }
  let seen;
  const fetch = async url => { seen = String(url); return new Response('{}', { status: 200 }); };
  await requestJson({ ...base, baseUrl: 'https://sandbox.provider.example/v1', fetch, path: '/orders/abc', operation: 'lookup' });
  assert.equal(seen, 'https://sandbox.provider.example/v1/orders/abc');
});

test('an oversized declared response is refused before the body is read', async () => {
  let read = false;
  const fetch = async () => ({ ok: true, status: 200, headers: new Headers({ 'content-length': String(2 * 1024 * 1024) }),
    text: async () => { read = true; return '{}'; } });
  await assert.rejects(requestJson({ ...base, fetch, path: '/orders', operation: 'create' }), { code: 'OUTCOME_UNKNOWN' });
  await assert.rejects(requestJson({ ...base, fetch, path: '/offers', operation: 'search' }), { code: 'PROVIDER_UNAVAILABLE' });
  assert.equal(read, false);
});

test('the template payment provider refuses verifyPaymentMethod until it is mapped, without calling the processor', async () => {
  let called = false;
  const fetch = async () => { called = true; return new Response('{}', { status: 200 }); };
  const payments = createTemplatePaymentProvider({ providers: { payments: 'acme-pay' } },
    { baseUrl: 'https://sandbox.provider.example', apiKey: TOKEN, webhookSecret: 'whsec', fetch });
  assert.equal(typeof payments.verifyPaymentMethod, 'function', 'checkout requires the method on the port');
  const error = await payments.verifyPaymentMethod({ paymentMethodRef: 'pm_test', bookingId: 'b', amountMinor: 100, currency: 'USD' })
    .catch(failure => failure);
  assert.deepEqual([error.code, error.status, error.disposition, error.providerCode, error.operation],
    ['PROVIDER_MISCONFIGURED', 503, 'definitive', 'NOT_CONFIGURED', 'verify']);
  assert.ok(!(error.message + JSON.stringify(error)).includes(TOKEN));
  assert.equal(called, false, 'the stub never reaches the processor');
  const controller = new AbortController();
  controller.abort();
  await assert.rejects(payments.verifyPaymentMethod({}, { signal: controller.signal }), { name: 'AbortError' });
});

test('template void keys each void by the payment it cancels, so a re-authorized hold is voided, not replayed', async () => {
  const bookingId = '00000000-0000-4000-8000-0000000000b2';
  // The processor's view of the booking's reference: the checkout payment, then (after a velocity-race release) a
  // second payment under the release key.
  let payment = { id: 'pay_checkout', reference: bookingId, amount: 100, currency: 'USD', status: 'authorized' };
  const voidKeys = [];
  const fetch = async (url, init) => {
    const path = new URL(String(url)).pathname;
    if ((init.method ?? 'GET') === 'GET') return new Response(JSON.stringify(payment), { status: 200 });
    if (path.endsWith('/cancel')) {
      voidKeys.push(init.headers['idempotency-key']);
      payment = { ...payment, status: 'voided' };
      return new Response(JSON.stringify(payment), { status: 200 });
    }
    payment = { id: 'pay_release', reference: bookingId, amount: 100, currency: 'USD', status: 'authorized' };
    return new Response(JSON.stringify(payment), { status: 200 });
  };
  const payments = createTemplatePaymentProvider({ providers: { payments: 'acme-pay' } },
    { baseUrl: 'https://sandbox.provider.example', apiKey: TOKEN, webhookSecret: 'whsec', fetch });
  assert.equal((await payments.void({ bookingId })).status, 'voided');
  // Already voided: nothing is sent again.
  assert.equal((await payments.void({ bookingId })).status, 'voided');
  await payments.authorize({ bookingId, amountMinor: 100, currency: 'USD', paymentMethodRef: 'pm_test', idempotencyKey: bookingId + ':release:3' });
  assert.equal((await payments.void({ bookingId })).providerRef, 'pay_release');
  assert.deepEqual(voidKeys, ['void-' + bookingId + ':pay_checkout', 'void-' + bookingId + ':pay_release'],
    'two distinct void keys: the second void is not a replay of the first');
  // A captured payment is never voided.
  payment = { ...payment, status: 'captured' };
  assert.equal(await payments.void({ bookingId }), null);
  assert.equal(voidKeys.length, 2);
});

test('template authorize sends the booking id as the idempotency key, or the release key the worker names', async () => {
  const seen = [];
  const fetch = async (url, init) => {
    seen.push(init.headers['idempotency-key']);
    return new Response(JSON.stringify({ id: 'pay_1', reference: 'b1', amount: 100, currency: 'USD', status: 'authorized' }), { status: 200 });
  };
  const payments = createTemplatePaymentProvider({ providers: { payments: 'acme-pay' } },
    { baseUrl: 'https://sandbox.provider.example', apiKey: TOKEN, webhookSecret: 'whsec', fetch });
  const request = { bookingId: '00000000-0000-4000-8000-0000000000b1', amountMinor: 100, currency: 'USD', paymentMethodRef: 'pm_test' };
  await payments.authorize(request);
  await payments.authorize({ ...request, idempotencyKey: request.bookingId + ':release:2' });
  assert.deepEqual(seen, [request.bookingId, request.bookingId + ':release:2']);
});

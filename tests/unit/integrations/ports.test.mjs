import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { test } from 'node:test';
import { PORTS, PortContractError, assertPort } from '../../../services/api/src/integrations/ports.mjs';
import { mockTravelSupplier } from '../../../services/api/src/integrations/registry.mjs';
import { mockPaymentProvider } from '../../../services/api/src/integrations/payments/mock-port.mjs';
import { mockWebhookSignature } from '../../../services/api/src/integrations/payments/mock-signature.mjs';
import { webhookSignature } from '../../../services/api/src/workers/inbox.mjs';

const fn = async () => {};
const travel = (overrides = {}) => ({
  id: 'example', kinds: ['hotel'], capabilities: () => ['search', 'book'],
  search: fn, getOffer: fn, reprice: fn, create: fn, lookup: fn, cancel: fn, ...overrides,
});

test('a complete adapter passes and is returned unchanged', () => {
  const adapter = travel();
  assert.equal(assertPort('TravelSupplier', adapter), adapter);
});

test('missing required methods are each reported', () => {
  for (const method of PORTS.TravelSupplier.required) {
    assert.throws(() => assertPort('TravelSupplier', travel({ [method]: undefined })),
      error => error instanceof PortContractError && error.problems.some(problem => problem.includes(method)));
  }
  assert.throws(() => assertPort('PaymentProvider', { id: 'pay', capabilities: () => [] }), /missing method authorize/);
});

test('non-canonical capabilities, unknown kinds and bad ids are rejected', () => {
  assert.throws(() => assertPort('TravelSupplier', travel({ capabilities: () => ['search', 'teleport'] })), /teleport/);
  assert.throws(() => assertPort('TravelSupplier', travel({ kinds: ['boat'] })), /unknown kinds/);
  assert.throws(() => assertPort('TravelSupplier', travel({ kinds: [] })), /kinds/);
  assert.throws(() => assertPort('TravelSupplier', travel({ id: 'Bad Id' })), /id/);
  assert.throws(() => assertPort('TravelSupplier', travel({ capabilities: () => { throw new Error('x'); } })), /threw/);
  assert.throws(() => assertPort('TravelSupplier', travel({ health: 'yes' })), /health must be a function/);
  assert.throws(() => assertPort('PaymentProvider', { ...travel(), capabilities: () => ['book'] }), PortContractError);
  assert.throws(() => assertPort('Nope', travel()), TypeError);
  assert.throws(() => assertPort('TravelSupplier', null), PortContractError);
});

test('declared capabilities require their supporting methods', () => {
  assert.throws(() => assertPort('TravelSupplier', travel({ capabilities: () => ['search', 'cancel_quote'] })), /quoteCancellation/);
  assert.throws(() => assertPort('TravelSupplier', travel({ capabilities: () => ['search', 'webhooks'] })), /verifyWebhook/);
});

test('the synthetic adapters satisfy their ports', () => {
  assert.doesNotThrow(() => assertPort('TravelSupplier', mockTravelSupplier({})));
  assert.doesNotThrow(() => assertPort('PaymentProvider', mockPaymentProvider({})));
});

test('the synthetic port signature matches the scheme the inbox accepts', () => {
  const secret = randomBytes(32);
  for (const source of ['travel', 'payment']) {
    assert.equal(mockWebhookSignature(secret, source, '{"a":1}'), webhookSignature(secret, source, '{"a":1}'));
  }
});

test('synthetic adapters without a database are unavailable, not silently empty', async () => {
  await assert.rejects(mockTravelSupplier({}).lookup({ bookingId: '00000000-0000-4000-8000-000000000000' }), { code: 'PROVIDER_UNAVAILABLE' });
  await assert.rejects(mockPaymentProvider({}).lookup({ bookingId: '00000000-0000-4000-8000-000000000000' }), { code: 'PROVIDER_UNAVAILABLE' });
  assert.deepEqual(await mockTravelSupplier({}).health(), { ok: false });
  assert.equal(mockTravelSupplier({}).verifyWebhook('{}', { 'x-mock-signature': 'a'.repeat(64) }), false);
});

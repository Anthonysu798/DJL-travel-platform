// GET /v1/payment-config: what the traveler clients need to take a payment. Mock mode keeps today's mock choices;
// Stripe mode serves the publishable key of the mode (pk_test_ in a sandbox, pk_live_ in live mode) and nothing else.
// Placeholder keys (pk_test_x) only exercise the guards.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { paymentClientConfig } from '../../../services/api/src/modules/bookings/payment-methods.mjs';
import { paymentConfigRoutes } from '../../../services/api/src/routes/payment-config.mjs';
import { routeTable } from '../../../services/api/src/routes/index.mjs';

const stripe = (environment, settings) => ({ environment, providers: { payments: 'stripe' }, providerSettings: { payments: settings } });
const keys = { DJL_STRIPE_SECRET_KEY: 'sk_test_x', DJL_STRIPE_WEBHOOK_SECRET: 'whsec_x' };

test('mock mode answers provider mock; Stripe answers its mode\'s publishable key and never a secret', () => {
  assert.deepEqual(paymentClientConfig({ environment: 'local' }), { provider: 'mock' });
  assert.deepEqual(paymentClientConfig({ environment: 'local', providers: { payments: 'mock' } }), { provider: 'mock' });
  assert.deepEqual(paymentClientConfig(stripe('local', { ...keys, DJL_STRIPE_PUBLISHABLE_KEY: 'pk_test_x' })), { provider: 'stripe', publishableKey: 'pk_test_x' });
  assert.deepEqual(paymentClientConfig(stripe('production', { ...keys, DJL_STRIPE_SECRET_KEY: 'sk_live_x', DJL_STRIPE_PUBLISHABLE_KEY: 'pk_live_x' })),
    { provider: 'stripe', publishableKey: 'pk_live_x' });
  // A key of the other mode, a secret key in its place, or none: no key is served and no payment can be taken.
  for (const [environment, key] of [['local', 'pk_live_x'], ['production', 'pk_test_x'], ['local', 'sk_test_x'], ['local', undefined], ['local', 'pk_test_ x']]) {
    const answer = paymentClientConfig(stripe(environment, { ...keys, DJL_STRIPE_PUBLISHABLE_KEY: key }));
    assert.deepEqual(answer, { provider: 'unavailable' }, environment + ' ' + key);
  }
  const served = JSON.stringify(paymentClientConfig(stripe('local', { ...keys, DJL_STRIPE_PUBLISHABLE_KEY: 'pk_test_x' })));
  for (const secret of Object.values(keys)) assert.ok(!served.includes(secret));
  // Any other payments provider is unavailable to these clients.
  assert.deepEqual(paymentClientConfig({ environment: 'local', providers: { payments: 'stub-pay' } }), { provider: 'unavailable' });
});

test('the route serves it on GET only, needs no session, and is in the route table and the published contract', async () => {
  const route = paymentConfigRoutes({ config: stripe('local', { ...keys, DJL_STRIPE_PUBLISHABLE_KEY: 'pk_test_x' }) });
  assert.deepEqual(await route({ method: 'GET', path: '/v1/payment-config' }), { status: 200, body: { provider: 'stripe', publishableKey: 'pk_test_x' } });
  assert.equal(await route({ method: 'POST', path: '/v1/payment-config' }), null);
  assert.equal(await route({ method: 'GET', path: '/v1/payment-config/x' }), null);
  assert.deepEqual(routeTable.find(entry => entry.path === '/v1/payment-config'),
    { method: 'GET', path: '/v1/payment-config', body: false, auth: 'none', contract: true });
  const openapi = JSON.parse(readFileSync(new URL('../../../packages/contracts/openapi.json', import.meta.url), 'utf8'));
  const operation = openapi.paths['/v1/payment-config']?.get;
  assert.equal(operation?.operationId, 'paymentConfig');
  assert.deepEqual(operation.security, []);
  assert.deepEqual(openapi.components.schemas.CheckoutPaymentProvider.enum, ['mock', 'stripe', 'unavailable']);
  assert.ok(openapi.components.schemas.Error.properties.error.properties.clientSecret, 'Error.error.clientSecret is published');
});

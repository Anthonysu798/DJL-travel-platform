import assert from 'node:assert/strict';
import { Readable } from 'node:stream';
import { test } from 'node:test';
import { createRequestHandler } from '../../../services/api/src/http/handler.mjs';
import { paymentConfigRoutes } from '../../../services/api/src/routes/payment-config.mjs';

const local = { environment: 'local', providers: { travel: 'mock', payments: 'mock' } };
const supplier = {
  environment: 'local', providers: { travel: 'duffel', payments: 'stripe' },
  providerSettings: { payments: { DJL_STRIPE_PUBLISHABLE_KEY: 'pk_test_x' } },
};
const get = async (config, travel = {}) => {
  const route = paymentConfigRoutes({ config, bookings: { providers: { travel } } });
  const result = await route({ method: 'GET', path: '/v1/capabilities' });
  assert.equal(result?.status, 200);
  assert.equal(await route({ method: 'POST', path: '/v1/capabilities' }), null);
  return result.body;
};

test('the mock profile is explicit, synthetic on both ports, with no supplier reservations', async () => {
  assert.deepEqual(await get(local), {
    profile: 'mock', flights: true, stays: true, cars: true, counterRentals: false,
  });
});

test('a supplier session can only advertise its actual adapter capabilities and test payment mode', async () => {
  const travel = { kinds: ['flight'], carRates() {}, rentals: {quote(){},reserve(){},lookup(){},cancel(){}} };
  assert.deepEqual(await get(supplier, travel), {
    profile: 'sandbox', flights: true, stays: false, cars: false, counterRentals: true,
  });
  assert.equal((await get(supplier, { kinds: ['flight', 'hotel'] })).stays, true);
  assert.equal((await get(supplier, { kinds: ['flight'] })).counterRentals, false);
  for (const method of Object.keys(travel.rentals)) {
    assert.equal((await get(supplier, {...travel,rentals:{...travel.rentals,[method]:null}})).counterRentals,false);
  }
  for (const config of [
    {}, { ...local, environment: 'production' }, { ...supplier, providerSettings: {} },
    { ...local, providers: { travel: 'duffel', payments: 'mock' } },
    { ...supplier, providers: { travel: 'mock', payments: 'stripe' } },
  ]) {
    assert.deepEqual(await get(config, travel), {
      profile: 'unavailable', flights: false, stays: false, cars: false, counterRentals: false,
    });
  }
});

test('a pinned internal client cannot cross profiles, including on a later write or gateway alias', async () => {
  for (const [config, profile, expected] of [
    [local, 'mock', 200], [local, 'sandbox', 409], [supplier, 'mock', 409],
    [supplier, 'sandbox', 200], [local, 'unavailable', 409], [{}, 'mock', 409],
    [local, 'mock, sandbox', 409], [{ ...local, environment: 'production' }, 'mock', 409],
  ]) {
    let calls = 0;
    const handler = createRequestHandler({
      config: { ...config, now: () => new Date() },
      route({ path }) {
        assert.equal(path, '/v1/bookings');
        calls++;
        return { status: 200, body: {} };
      },
    });
    let status;
    const request = Object.assign(Readable.from([Buffer.from('{}')]), {
      headers: { host: 'localhost', 'x-djl-require-profile': profile, 'content-type': 'application/json' },
      url: '/api/v1/travel/bookings', method: 'POST',
    });
    await handler(request, { writeHead(code) { status = code; }, end() {} });
    assert.equal(status, expected);
    assert.equal(calls, expected === 200 ? 1 : 0);
  }
});

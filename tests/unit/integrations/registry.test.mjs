import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { test } from 'node:test';
import { LIVE_ADAPTERS, paymentsProvider, travelProvider } from '../../../services/api/src/integrations/registry.mjs';
import { ProviderUnavailableError } from '../../../services/api/src/integrations/errors.mjs';
import { PortContractError } from '../../../services/api/src/integrations/ports.mjs';

const secret = randomBytes(32);
const local = { environment: 'local', providers: { travel: 'mock', payments: 'mock' }, webhookSecret: secret };

test('local mode resolves every provider to the synthetic adapters', () => {
  assert.equal(travelProvider(local).id, 'mock');
  assert.equal(paymentsProvider(local).id, 'mock');
  assert.deepEqual(travelProvider(local).kinds, ['hotel', 'flight', 'car']);
});

test('mocks are refused outside local mode, including configs that do not say local', () => {
  for (const config of [{ ...local, environment: 'production' }, { providers: { travel: 'mock' } }, undefined, {}]) {
    assert.throws(() => travelProvider(config), ProviderUnavailableError);
    assert.throws(() => paymentsProvider(config), ProviderUnavailableError);
  }
});

test('an unregistered live id is unavailable, and the message never echoes the id or secrets', () => {
  assert.deepEqual(Object.fromEntries(Object.entries(LIVE_ADAPTERS).map(([port, ids]) => [port, Object.keys(ids)])),
    { travel: ['duffel'], payments: ['stripe'] });
  const config = { environment: 'production', providers: { travel: 'unregistered-supplier', payments: 'Weird <id> ' + secret.toString('hex') }, webhookSecret: secret };
  assert.throws(() => travelProvider(config), error => error instanceof ProviderUnavailableError && error.provider === 'unregistered-supplier');
  assert.throws(() => paymentsProvider(config), error => error.provider === undefined && !error.message.includes(secret.toString('hex')));
  assert.throws(() => travelProvider({ environment: 'production', providers: { travel: 'constructor' } }), ProviderUnavailableError);
  assert.throws(() => travelProvider({ environment: 'production', providers: { travel: 'toString' } }), ProviderUnavailableError);
});

test('registered live adapters are built and checked against their port', () => {
  const fn = async () => {};
  const good = () => ({ id: 'acme', kinds: ['hotel', 'car'], capabilities: () => ['search', 'book'], search: fn, getOffer: fn, reprice: fn,
    create: fn, lookup: fn, cancel: fn });
  // A travel or payment provider needs a catalog entry with test and live key patterns, and a credential of the mode.
  const providerCatalog = { travel: { acme: { secrets: ['ACME_KEY'], testKeyPattern: 'acme_test_', liveKeyPattern: 'acme_live_' } } };
  const config = { environment: 'production', providers: { travel: 'acme' } };
  Object.defineProperty(config, 'providerSettings', { value: { travel: { ACME_KEY: 'acme_live_synthetic' } } });
  const adapter = travelProvider(config, { liveAdapters: { travel: { acme: good } }, providerCatalog });
  assert.equal(adapter.id, 'acme');
  assert.deepEqual(adapter.kinds, ['hotel', 'car']);
  assert.throws(() => travelProvider(config, { liveAdapters: { travel: { acme: () => ({ id: 'acme' }) } }, providerCatalog }), PortContractError);
  // An entry that declares no key patterns is refused in live mode, as is a missing credential.
  assert.throws(() => travelProvider({ environment: 'production', providers: { travel: 'acme' } }, { liveAdapters: { travel: { acme: good } }, providerCatalog }),
    ProviderUnavailableError);
  assert.throws(() => travelProvider(config, { liveAdapters: { travel: { acme: good } }, providerCatalog: { travel: { acme: { secrets: ['ACME_KEY'] } } } }),
    ProviderUnavailableError);
});

test('the synthetic supplier serves every registered kind and fails closed on any other', async () => {
  const supplier = travelProvider(local);
  assert.ok(supplier.capabilities('car'));
  assert.throws(() => supplier.capabilities('boat'), { code: 'NOT_SUPPORTED' });
  await assert.rejects(supplier.search('boat', {}), { code: 'NOT_SUPPORTED' });
});

// Contract v1.2.6: the synthetic supplier accepts and ignores traveler details it does not need, and returns synthetic
// supplier references: a 6-character record locator and one 999 e-ticket per passenger for flights, a confirmation and a
// voucher for hotels and cars. The same references come back on lookup.
test('the synthetic supplier ignores traveler details and returns synthetic references, the same on lookup', async () => {
  const { memoryPool } = await import('../../contract/ports/memory-pool.mjs');
  const { getOffer } = await import('../../../services/api/src/integrations/travel/catalog.mjs');
  const { randomUUID } = await import('node:crypto');
  const supplier = travelProvider(local, { db: memoryPool() });
  const now = new Date('2027-01-03T12:00:00Z');
  const details = { travelers: [{ givenName: 'Ada', familyName: 'Lovelace', bornOn: '1990-05-01', gender: 'f', title: 'ms' }],
    contact: { email: 'ada@example.invalid', phoneNumber: '+14165550100' } };
  const flight = getOffer('flight-direct', { quantity: 3 }, { now });
  assert.equal(flight.details.passengers, 3);
  const bookingId = randomUUID();
  const order = await supplier.create({ bookingId, offer: flight, ...details }, { now });
  assert.equal(order.status, 'accepted');
  assert.match(order.reference, /^[A-Z0-9]{6}$/);
  assert.deepEqual(order.documents.map(document => document.type), ['e_ticket', 'e_ticket', 'e_ticket']);
  for (const document of order.documents) assert.match(document.reference, /^999\d{10}$/);
  assert.equal(new Set(order.documents.map(document => document.reference)).size, 3);
  assert.deepEqual(await supplier.lookup({ bookingId }), order);
  for (const [offerId, confirmation, voucher] of [['hotel-refund', /^H\d{9}$/, /^HV\d{8}$/], ['car-refundable', /^R\d{9}$/, /^RV\d{8}$/]]) {
    const placed = await supplier.create({ bookingId: randomUUID(), offer: getOffer(offerId, {}, { now }) }, { now });
    assert.match(placed.reference, confirmation, offerId);
    assert.deepEqual(placed.documents.map(document => document.type), ['voucher']);
    assert.match(placed.documents[0].reference, voucher);
  }
});

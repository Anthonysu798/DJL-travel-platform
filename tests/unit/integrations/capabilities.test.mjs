import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  PRODUCT_KINDS, TRAVEL_CAPABILITIES, allowsAction, assertSupportedKind, capabilityMapper, normalizeCapabilities,
  requireCapability, unknownCapabilities, visibleActions,
} from '../../../services/api/src/integrations/capabilities.mjs';

test('canonical travel vocabulary matches the agreed set and car is a known kind', () => {
  assert.deepEqual([...TRAVEL_CAPABILITIES].sort(), ['book', 'cancel', 'cancel_quote', 'change', 'hold', 'pay_later', 'partial_refund',
    'receipt', 'reconcile_list', 'refund', 'reprice', 'search', 'webhooks'].sort());
  assert.ok(PRODUCT_KINDS.includes('car'));
});

test('unknown capabilities are reported and normalization refuses them', () => {
  assert.deepEqual(unknownCapabilities('travel', ['book', 'teleport', 7]), ['teleport', '<invalid>']);
  assert.deepEqual(unknownCapabilities('travel', 'book'), ['<not-an-array>']);
  assert.throws(() => normalizeCapabilities('travel', ['book', 'teleport']), /teleport/);
  assert.deepEqual(normalizeCapabilities('travel', ['refund', 'book', 'book']), ['book', 'refund']);
  assert.throws(() => normalizeCapabilities('nope', []), TypeError);
});

test('capability mapper translates documented features and ignores undocumented ones', () => {
  const map = capabilityMapper('payments', { three_ds: 'step_up', refunds: ['refund', 'partial_refund'] });
  assert.deepEqual(map(['refunds', 'three_ds', 'crypto_payouts']), ['refund', 'partial_refund', 'step_up']);
  assert.deepEqual(map(undefined), []);
  assert.throws(() => capabilityMapper('payments', { x: 'teleport' }), TypeError);
});

test('actions appear only when offer and provider both carry every required capability', () => {
  assert.equal(allowsAction('cancel', ['cancel']), true);
  assert.equal(allowsAction('cancellation_quote', ['cancel']), false);
  assert.equal(allowsAction('unknown_action', ['cancel']), false);
  assert.equal(allowsAction('cancel', undefined), false);
  assert.deepEqual(visibleActions({ offerCapabilities: ['book', 'receipt', 'cancel', 'refund'], providerCapabilities: ['book', 'receipt', 'cancel'] }),
    ['book', 'receipt', 'cancel']);
  assert.deepEqual(visibleActions({ offerCapabilities: ['change'], providerCapabilities: undefined }), []);
});

test('kinds fail closed: unknown or undeclared kinds are NOT_SUPPORTED', () => {
  assert.equal(assertSupportedKind('hotel', ['hotel', 'flight']), 'hotel');
  for (const kind of ['car', 'boat', '', undefined, 'HOTEL']) {
    assert.throws(() => assertSupportedKind(kind, ['hotel', 'flight']), { code: 'NOT_SUPPORTED' });
  }
  assert.throws(() => assertSupportedKind('hotel', undefined), { code: 'NOT_SUPPORTED' });
  assert.throws(() => requireCapability(['book'], 'cancel', 'cancel'), { code: 'NOT_SUPPORTED' });
  assert.doesNotThrow(() => requireCapability(['cancel'], 'cancel', 'cancel'));
});

test('PRODUCT_KINDS is derived from the travel kind registry, frozen, and gates assertSupportedKind', async () => {
  const { registeredKinds } = await import('../../../services/api/src/integrations/travel/kinds/index.mjs');
  const { MOCK_TRAVEL_KINDS } = await import('../../../services/api/src/integrations/registry.mjs');
  assert.deepEqual([...PRODUCT_KINDS], registeredKinds().map(module => module.kind));
  assert.deepEqual([...PRODUCT_KINDS], [...MOCK_TRAVEL_KINDS], 'the synthetic supplier serves every registered kind');
  assert.ok(Object.isFrozen(PRODUCT_KINDS));
  assert.throws(() => PRODUCT_KINDS.push('boat'), TypeError);
  for (const kind of PRODUCT_KINDS) assert.equal(assertSupportedKind(kind, PRODUCT_KINDS), kind);
  for (const kind of ['boat', 'train', '', undefined, 'Car']) {
    assert.throws(() => assertSupportedKind(kind, [...PRODUCT_KINDS, kind]), { code: 'NOT_SUPPORTED' }, String(kind));
  }
});

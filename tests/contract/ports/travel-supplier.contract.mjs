// Reusable TravelSupplier contract. Every travel adapter, mock or live, must pass it:
//   describeTravelSupplier(name, factory, fixtures)
// factory() -> { adapter, controls? } builds a fresh adapter (and isolated state) per test.
// fixtures:
//   kinds: { [kind]: { criteria } }        kinds the adapter must serve, with search criteria that return offers
//   unsupportedKinds: string[]             kinds that must fail closed with NOT_SUPPORTED
//   newBookingId: () => string             a fresh DJL booking id
//   ambiguous?: { offerRef, criteria }     an offer whose create loses the response after acceptance
//   rejected?: { offerRef, criteria }      an offer the supplier definitively refuses
//   signWebhook?: raw => headers           sign a webhook body the way the provider does
//   signWebhookAt?: (raw, at: Date) => headers   the same, with the signing time chosen (enables the stale-timestamp check)
//   tieredCancellation?: { offerRef, criteria, early: Date, late: Date, todo?: string }
//                                          an offer whose cancellation terms change between two clocks; the
//                                          adapter must price quoteCancellation at context.now
//   secrets: string[]                      values that must never appear in any error
//   order?: { travelers, contact }         traveler details merged into every create request (live suppliers that
//                                          require named, contactable travelers); synthetic values only
//   controls.setAvailable(bool)            optional outage switch (mock or sandbox)
import assert from 'node:assert/strict';
import { describe, test } from 'node:test';
import { TRAVEL_CAPABILITIES } from '../../../services/api/src/integrations/capabilities.mjs';
import { classifyProviderError } from '../../../services/api/src/integrations/errors.mjs';
import { assertPort } from '../../../services/api/src/integrations/ports.mjs';

const CURRENCY = /^[A-Z]{3}$/;

export function assertNormalizedOffer(offer, kind) {
  assert.equal(typeof offer.id, 'string', 'offer id');
  assert.ok(offer.id.length > 0 && offer.id.length <= 200, 'offer id length');
  assert.equal(offer.kind, kind, 'offer kind');
  assert.equal(typeof offer.title, 'string', 'offer title');
  assert.match(offer.currency, CURRENCY, 'ISO currency');
  for (const field of ['baseMinor', 'taxMinor', 'totalMinor']) {
    assert.ok(Number.isSafeInteger(offer[field]) && offer[field] >= 0, field + ' is a non-negative integer of minor units');
  }
  assert.equal(offer.baseMinor + offer.taxMinor, offer.totalMinor, 'base + tax = total');
  if (offer.propertyFeeMinor !== undefined) {
    assert.ok(Number.isSafeInteger(offer.propertyFeeMinor) && offer.propertyFeeMinor >= 0, 'pay-later fee is integer minor units');
  }
  assert.ok(Array.isArray(offer.capabilities), 'offer capabilities');
  for (const capability of offer.capabilities) assert.ok(TRAVEL_CAPABILITIES.includes(capability), 'canonical capability ' + capability);
  assert.equal(typeof offer.terms, 'string', 'offer terms');
}

async function rejection(promise, seen) {
  try {
    await promise;
  } catch (error) {
    seen.push(error);
    return error;
  }
  assert.fail('expected the provider call to reject');
}

const disposition = (error, operation) => classifyProviderError(error, { operation }).disposition;
const code = (error, operation) => classifyProviderError(error, { operation }).code;

export function describeTravelSupplier(name, factory, fixtures) {
  const seen = [];
  const kinds = Object.keys(fixtures.kinds);
  const orderDetails = fixtures.order ?? {};
  const firstOffer = async (adapter, kind = kinds[0]) => {
    const [offer] = await adapter.search(kind, fixtures.kinds[kind].criteria);
    assert.ok(offer, 'fixture criteria must return at least one ' + kind + ' offer');
    return offer;
  };

  describe('TravelSupplier contract: ' + name, () => {
    test('implements the port and declares canonical capabilities for each kind', () => {
      const { adapter } = factory();
      assertPort('TravelSupplier', adapter);
      for (const kind of kinds) {
        assert.ok(adapter.kinds.includes(kind), 'declares ' + kind);
        const capabilities = adapter.capabilities(kind);
        assert.ok(capabilities.includes('search') && capabilities.includes('book'), kind + ' supports search and book');
      }
    });

    test('unsupported kinds fail closed with NOT_SUPPORTED and never fall through', async () => {
      const { adapter } = factory();
      for (const kind of [...fixtures.unsupportedKinds, 'boat', '', undefined]) {
        assert.throws(() => adapter.capabilities(kind), { code: 'NOT_SUPPORTED' });
        const error = await rejection(adapter.search(kind, {}), seen);
        assert.equal(code(error, 'search'), 'NOT_SUPPORTED');
      }
    });

    for (const kind of kinds) {
      test(kind + ': search returns normalized offers in integer minor units', async () => {
        const { adapter } = factory();
        const offers = await adapter.search(kind, fixtures.kinds[kind].criteria);
        assert.ok(offers.length > 0);
        for (const offer of offers) assertNormalizedOffer(offer, kind);
      });

      test(kind + ': getOffer agrees with search and reprice is deterministic', async () => {
        const { adapter } = factory();
        for (const listed of await adapter.search(kind, fixtures.kinds[kind].criteria)) {
          const detail = await adapter.getOffer(listed.id, fixtures.kinds[kind].criteria);
          assertNormalizedOffer(detail, kind);
          assert.equal(detail.totalMinor, listed.totalMinor, 'detail total matches search total');
          const outcome = async () => {
            try { return { offer: await adapter.reprice(detail) }; } catch (error) { seen.push(error); return { code: code(error, 'reprice') }; }
          };
          const [first, second] = [await outcome(), await outcome()];
          assert.deepEqual(first, second, 'reprice is deterministic for ' + listed.id);
          if (first.offer) assertNormalizedOffer(first.offer, kind);
          else assert.equal(disposition({ code: first.code }, 'reprice'), 'definitive');
        }
      });

      test(kind + ': cancellation fee never exceeds the amount paid', async () => {
        const { adapter } = factory();
        if (!adapter.capabilities(kind).includes('cancel_quote')) return;
        for (const offer of (await adapter.search(kind, fixtures.kinds[kind].criteria)).filter(item => item.capabilities.includes('cancel'))) {
          const quote = await adapter.quoteCancellation(offer);
          assert.ok(Number.isSafeInteger(quote.feeMinor) && quote.feeMinor >= 0 && quote.feeMinor <= offer.totalMinor, 'fee within paid amount');
          assert.equal(quote.currency, offer.currency);
          assert.ok(quote.deadline instanceof Date && Number.isFinite(quote.deadline.getTime()));
        }
      });
    }

    if (fixtures.tieredCancellation) {
      const { offerRef, criteria, early, late, todo } = fixtures.tieredCancellation;
      test('quoteCancellation prices the terms in force at context.now', todo ? { todo } : {}, async () => {
        const { adapter } = factory();
        const offer = await adapter.getOffer(offerRef, criteria);
        const before = await adapter.quoteCancellation(offer, { now: early });
        const after = await adapter.quoteCancellation(offer, { now: late });
        assert.ok(after.feeMinor > before.feeMinor, 'a later clock reaches the costlier tier');
        assert.ok(after.deadline > late, 'the tier in force has not ended at the later clock');
      });
    }

    test('lookup of an unknown booking returns null', async () => {
      const { adapter } = factory();
      assert.equal(await adapter.lookup({ bookingId: fixtures.newBookingId() }), null);
    });

    test('create is idempotent by bookingId and lookup reports the accepted order', async () => {
      const { adapter } = factory();
      const offer = await firstOffer(adapter);
      const bookingId = fixtures.newBookingId();
      const first = await adapter.create({ bookingId, offer, ...orderDetails });
      const second = await adapter.create({ bookingId, offer, ...orderDetails });
      assert.equal(first.bookingId, bookingId);
      assert.equal(typeof first.providerRef, 'string');
      assert.equal(second.providerRef, first.providerRef, 'same supplier order on retry');
      assert.ok(['accepted', 'pending'].includes(first.status));
      // Supplier references (v1.2.6) are optional; when sent they are a short reference and typed documents.
      if (first.reference !== undefined) assert.match(first.reference, /^[!-~]([ -~]{0,62}[!-~])?$/);
      if (first.documents !== undefined) {
        assert.ok(Array.isArray(first.documents));
        for (const document of first.documents) {
          assert.deepEqual(Object.keys(document).sort(), ['reference', 'type']);
          assert.ok(['e_ticket', 'voucher'].includes(document.type));
          assert.match(document.reference, /^[!-~]{1,64}$/);
        }
      }
      const found = await adapter.lookup({ bookingId });
      assert.equal(found.providerRef, first.providerRef);
      assert.equal(found.status, 'accepted');
    });

    test('cancel is idempotent', async () => {
      const { adapter } = factory();
      const offer = await firstOffer(adapter);
      const bookingId = fixtures.newBookingId();
      const order = await adapter.create({ bookingId, offer, ...orderDetails });
      const first = await adapter.cancel({ bookingId, providerRef: order.providerRef });
      const second = await adapter.cancel({ bookingId, providerRef: order.providerRef });
      assert.equal(first.status, 'cancelled');
      assert.deepEqual(second, first);
      assert.equal((await adapter.lookup({ bookingId })).status, 'cancelled');
    });

    test('invalid booking references are rejected as INVALID_INPUT before any call', async () => {
      const { adapter } = factory();
      const offer = await firstOffer(adapter);
      for (const bookingId of ['', 'not-an-id', '../../orders', undefined]) {
        const error = await rejection(adapter.create({ bookingId, offer, ...orderDetails }), seen);
        assert.equal(code(error, 'create'), 'INVALID_INPUT');
      }
    });

    test('an aborted signal stops the call and maps to the taxonomy', async () => {
      const { adapter } = factory();
      const controller = new AbortController();
      controller.abort();
      const searchError = await rejection(adapter.search(kinds[0], fixtures.kinds[kinds[0]].criteria, { signal: controller.signal }), seen);
      assert.equal(disposition(searchError, 'search'), 'retryable');
      const offer = await firstOffer(adapter);
      const bookingId = fixtures.newBookingId();
      const createError = await rejection(adapter.create({ bookingId, offer, ...orderDetails }, { signal: controller.signal }), seen);
      assert.ok(['retryable', 'reconcile'].includes(disposition(createError, 'create')));
    });

    test('an outage is retryable and leaves no order behind', async t => {
      const { adapter, controls } = factory();
      if (!controls?.setAvailable) return t.skip('adapter exposes no outage control');
      const offer = await firstOffer(adapter);
      const bookingId = fixtures.newBookingId();
      controls.setAvailable(false);
      const error = await rejection(adapter.create({ bookingId, offer, ...orderDetails }), seen);
      assert.equal(disposition(error, 'create'), 'retryable');
      assert.equal(code(error, 'create'), 'PROVIDER_UNAVAILABLE');
      controls.setAvailable(true);
      assert.equal(await adapter.lookup({ bookingId }), null);
    });

    test('a lost response is OUTCOME_UNKNOWN and reconciles by lookup', async t => {
      if (!fixtures.ambiguous) return t.skip('no ambiguous fixture for this adapter');
      const { adapter } = factory();
      const offer = await adapter.getOffer(fixtures.ambiguous.offerRef, fixtures.ambiguous.criteria);
      const bookingId = fixtures.newBookingId();
      const error = await rejection(adapter.create({ bookingId, offer, ...orderDetails }), seen);
      assert.equal(disposition(error, 'create'), 'reconcile');
      assert.equal(code(error, 'create'), 'OUTCOME_UNKNOWN');
      const reconciled = await adapter.lookup({ bookingId });
      assert.equal(reconciled?.status, 'accepted', 'reconciliation finds the accepted order');
    });

    test('a supplier refusal is definitive', async t => {
      if (!fixtures.rejected) return t.skip('no rejection fixture for this adapter');
      const { adapter } = factory();
      const offer = await adapter.getOffer(fixtures.rejected.offerRef, fixtures.rejected.criteria);
      const error = await rejection(adapter.create({ bookingId: fixtures.newBookingId(), offer, ...orderDetails }), seen);
      assert.equal(disposition(error, 'create'), 'definitive');
    });

    test('webhook verification rejects tampering and missing signatures', t => {
      const { adapter } = factory();
      if (!fixtures.signWebhook) return t.skip('adapter receives no webhooks');
      const raw = JSON.stringify({ id: 'evt-contract-1', kind: 'booking_updated', bookingId: fixtures.newBookingId() });
      const headers = fixtures.signWebhook(raw);
      assert.equal(adapter.verifyWebhook(raw, headers), true);
      assert.equal(adapter.verifyWebhook(raw.replace('booking_updated', 'booking_cancelled'), headers), false);
      assert.equal(adapter.verifyWebhook(raw, {}), false);
      assert.equal(adapter.verifyWebhook(undefined, headers), false);
    });

    test('webhook verification rejects a stale or future-dated signature', t => {
      const { adapter } = factory();
      if (!fixtures.signWebhookAt) return t.skip('adapter signs no timestamp');
      const raw = JSON.stringify({ id: 'evt-contract-2', kind: 'booking_updated', bookingId: fixtures.newBookingId() });
      assert.equal(adapter.verifyWebhook(raw, fixtures.signWebhookAt(raw, new Date())), true, 'a fresh signature verifies');
      assert.equal(adapter.verifyWebhook(raw, fixtures.signWebhookAt(raw, new Date(Date.now() - 3_600_000))), false, 'an hour-old signature is a replay');
      assert.equal(adapter.verifyWebhook(raw, fixtures.signWebhookAt(raw, new Date(Date.now() + 3_600_000))), false, 'a far-future signature is refused');
    });

    test('no secret appears in any error raised during the suite', () => {
      assert.ok(seen.length > 0, 'the suite raised errors to inspect');
      for (const error of seen) {
        const text = String(error?.message) + ' ' + JSON.stringify(error) + ' ' + JSON.stringify(classifyProviderError(error, { operation: 'create' }));
        for (const secret of fixtures.secrets) assert.ok(!text.includes(secret), 'error text must not contain a secret');
      }
    });
  });
}

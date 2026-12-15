// Reusable PaymentProvider contract. Every payment adapter, mock or live sandbox, must pass it:
//   describePaymentProvider(name, factory, fixtures)
// factory() -> { adapter, controls? } builds a fresh adapter (and isolated state) per test.
// fixtures:
//   currency: string                    a currency the account settles
//   otherCurrency: string               a different valid currency
//   newId: () => string                 a fresh DJL booking or refund id
//   now: () => Date                     the clock used for authorization expiry
//   authorizationLifetimeMs: number     after this long an uncaptured authorization must not capture
//   declineMethodRef?: string           payment method reference the provider declines
//   actionRequiredMethodRef?: string    payment method reference that needs step-up (3DS)
//   usableMethodRef?: string            payment method reference the provider accepts (verifyPaymentMethod); every
//                                       authorize in this suite names it (or authorizeMethodRef) unless a test says otherwise
//   authorizeMethodRef?: string         payment method reference to authorize with when it differs from usableMethodRef
//   requiresMethodRef?: boolean         the adapter refuses an authorization without a payment method (INVALID_INPUT)
//   unknownMethodRef?: string           well-formed reference the provider does not know
//   verifyReadsMethodOnly?: boolean     verifyPaymentMethod only reads the method (the processor has no read-only issuer
//                                       check), so a decline or step-up surfaces at authorize, not in the check
//   signWebhook?: raw => headers
//   secrets: string[]
//   controls.setAvailable(bool)         optional outage switch
import assert from 'node:assert/strict';
import { describe, test } from 'node:test';
import { PAYMENT_CAPABILITIES } from '../../../services/api/src/integrations/capabilities.mjs';
import { classifyProviderError } from '../../../services/api/src/integrations/errors.mjs';
import { assertPort } from '../../../services/api/src/integrations/ports.mjs';

async function rejection(promise, seen) {
  try {
    await promise;
  } catch (error) {
    seen.push(error);
    return error;
  }
  assert.fail('expected the provider call to reject');
}

const classify = (error, operation) => classifyProviderError(error, { operation });

export function describePaymentProvider(name, factory, fixtures) {
  const seen = [];
  const amountMinor = 10_000;
  const { currency } = fixtures;
  // The domain always authorizes a verified payment method, so the suite does too.
  const methodRef = fixtures.authorizeMethodRef ?? fixtures.usableMethodRef;
  const method = methodRef === undefined ? {} : { paymentMethodRef: methodRef };
  const authorized = async (adapter, overrides = {}) => {
    const bookingId = fixtures.newId();
    const intent = await adapter.authorize({ bookingId, amountMinor, currency, ...method, ...overrides }, { now: fixtures.now() });
    return { bookingId, intent };
  };
  const captured = async adapter => {
    const result = await authorized(adapter);
    await adapter.capture({ bookingId: result.bookingId }, { now: fixtures.now() });
    return result;
  };
  const refund = (adapter, bookingId, fields = {}) => adapter.refund({
    refundId: fixtures.newId(), bookingId, amountMinor: 1_000, currency, beneficiary: 'original_tender', ...fields,
  });

  describe('PaymentProvider contract: ' + name, () => {
    test('implements the port and declares canonical capabilities', () => {
      const { adapter } = factory();
      assertPort('PaymentProvider', adapter);
      const capabilities = adapter.capabilities();
      for (const capability of capabilities) assert.ok(PAYMENT_CAPABILITIES.includes(capability), 'canonical ' + capability);
      for (const required of ['authorize', 'capture', 'refund']) assert.ok(capabilities.includes(required), 'supports ' + required);
    });

    test('authorize returns the bound amount and is idempotent by bookingId', async () => {
      const { adapter } = factory();
      const { bookingId, intent } = await authorized(adapter);
      assert.equal(intent.bookingId, bookingId);
      assert.equal(intent.status, 'authorized');
      assert.equal(intent.amountMinor, amountMinor);
      assert.equal(intent.currency, currency);
      assert.equal(typeof intent.providerRef, 'string');
      const again = await adapter.authorize({ bookingId, amountMinor, currency, ...method }, { now: fixtures.now() });
      assert.equal(again.providerRef, intent.providerRef);
    });

    test('a changed amount or currency for the same booking is rejected', async () => {
      const { adapter } = factory();
      const { bookingId } = await authorized(adapter);
      for (const change of [{ amountMinor: amountMinor + 1 }, { currency: fixtures.otherCurrency }]) {
        const error = await rejection(adapter.authorize({ bookingId, amountMinor, currency, ...method, ...change }, { now: fixtures.now() }), seen);
        assert.equal(classify(error, 'authorize').disposition, 'definitive');
      }
    });

    test('invalid money and references are INVALID_INPUT', async () => {
      const { adapter } = factory();
      for (const request of [
        { amountMinor: 0 }, { amountMinor: -100 }, { amountMinor: 10.5 }, { amountMinor: '100' }, { amountMinor: Number.MAX_SAFE_INTEGER },
        { currency: 'usd' }, { currency: 'US' }, { currency: undefined }, { bookingId: 'not-an-id' },
      ]) {
        const error = await rejection(adapter.authorize({ bookingId: fixtures.newId(), amountMinor, currency, ...method, ...request }, { now: fixtures.now() }), seen);
        assert.equal(classify(error, 'authorize').code, 'INVALID_INPUT');
      }
    });

    test('an authorization without a payment method is refused and holds nothing', async t => {
      const { adapter } = factory();
      if (!fixtures.requiresMethodRef) return t.skip('adapter does not declare that it requires a method');
      for (const paymentMethodRef of [undefined, null, '']) {
        const bookingId = fixtures.newId();
        const error = await rejection(adapter.authorize({ bookingId, amountMinor, currency, paymentMethodRef }, { now: fixtures.now() }), seen);
        assert.equal(classify(error, 'authorize').code, 'INVALID_INPUT', String(paymentMethodRef));
        assert.equal(await adapter.lookup({ bookingId }), null, 'nothing is authorized');
      }
    });

    test('a declined method is PAYMENT_DECLINED and step-up returns action_required', async t => {
      const { adapter } = factory();
      if (!fixtures.declineMethodRef) return t.skip('no decline fixture');
      const error = await rejection(authorized(adapter, { paymentMethodRef: fixtures.declineMethodRef }), seen);
      assert.equal(classify(error, 'authorize').code, 'PAYMENT_DECLINED');
      if (fixtures.actionRequiredMethodRef) {
        const { intent } = await authorized(adapter, { paymentMethodRef: fixtures.actionRequiredMethodRef });
        assert.equal(intent.status, 'action_required');
      }
    });

    test('verifyPaymentMethod (optional) classifies a method for an amount without authorizing it', async t => {
      const { adapter, controls } = factory();
      if (typeof adapter.verifyPaymentMethod !== 'function') return t.skip('adapter does not verify methods');
      if (!fixtures.usableMethodRef) return t.skip('no usable method fixture');
      const check = (paymentMethodRef, overrides = {}) => adapter.verifyPaymentMethod(
        { paymentMethodRef, bookingId: fixtures.newId(), amountMinor, currency, ...overrides }, { now: fixtures.now() });
      const bookingId = fixtures.newId();
      const usable = await adapter.verifyPaymentMethod({ paymentMethodRef: fixtures.usableMethodRef, bookingId, amountMinor, currency },
        { now: fixtures.now() });
      assert.equal(usable.status, 'usable');
      if (usable.methodRef !== undefined) assert.equal(typeof usable.methodRef, 'string');
      assert.equal(await adapter.lookup({ bookingId }), null, 'verification never authorizes or holds funds');
      if (!fixtures.verifyReadsMethodOnly) {
        if (fixtures.declineMethodRef) assert.equal((await check(fixtures.declineMethodRef)).status, 'declined');
        if (fixtures.actionRequiredMethodRef) assert.equal((await check(fixtures.actionRequiredMethodRef)).status, 'action_required');
      }
      const invalid = [{ amountMinor: 0 }, { amountMinor: 10.5 }, { currency: 'usd' }, { bookingId: 'not-an-id' }];
      for (const overrides of invalid) {
        const error = await rejection(check(fixtures.usableMethodRef, overrides), seen);
        assert.equal(classify(error, 'verify').code, 'INVALID_INPUT');
      }
      for (const reference of [undefined, ...(fixtures.unknownMethodRef ? [fixtures.unknownMethodRef] : [])]) {
        const error = await rejection(check(reference), seen);
        assert.equal(classify(error, 'verify').code, 'INVALID_INPUT');
      }
      if (controls?.setAvailable) {
        controls.setAvailable(false);
        const error = await rejection(check(fixtures.usableMethodRef), seen);
        assert.equal(classify(error, 'verify').disposition, 'retryable');
        controls.setAvailable(true);
      }
    });

    test('capture is idempotent and capture after expiry is rejected', async () => {
      const { adapter } = factory();
      const { bookingId } = await authorized(adapter);
      const first = await adapter.capture({ bookingId }, { now: fixtures.now() });
      const second = await adapter.capture({ bookingId }, { now: fixtures.now() });
      assert.equal(first.status, 'captured');
      assert.equal(second.providerRef, first.providerRef);
      const stale = await authorized(adapter);
      const later = new Date(fixtures.now().getTime() + fixtures.authorizationLifetimeMs + 60_000);
      const error = await rejection(adapter.capture({ bookingId: stale.bookingId }, { now: later }), seen);
      assert.equal(classify(error, 'capture').disposition, 'definitive');
    });

    test('void releases an uncaptured authorization and never undoes a capture', async () => {
      const { adapter } = factory();
      const { bookingId } = await authorized(adapter);
      assert.equal((await adapter.void({ bookingId })).status, 'voided');
      const error = await rejection(adapter.capture({ bookingId }, { now: fixtures.now() }), seen);
      assert.equal(classify(error, 'capture').disposition, 'definitive');
      const paid = await captured(adapter);
      const voided = await adapter.void({ bookingId: paid.bookingId });
      assert.ok(voided === null || voided.status === 'captured');
      assert.equal((await adapter.lookup({ bookingId: paid.bookingId })).status, 'captured');
    });

    test('refunds are idempotent by refundId and a changed binding is rejected', async () => {
      const { adapter } = factory();
      const { bookingId } = await captured(adapter);
      const refundId = fixtures.newId();
      const first = await refund(adapter, bookingId, { refundId });
      const again = await refund(adapter, bookingId, { refundId });
      assert.deepEqual(again, first);
      assert.equal(first.amountMinor, 1_000);
      const error = await rejection(refund(adapter, bookingId, { refundId, amountMinor: 1_500 }), seen);
      assert.equal(classify(error, 'refund').disposition, 'definitive');
    });

    test('aggregate refunds never exceed the captured amount', async () => {
      const { adapter } = factory();
      const { bookingId } = await captured(adapter);
      await refund(adapter, bookingId, { amountMinor: 4_000 });
      await refund(adapter, bookingId, { amountMinor: 4_000 });
      const error = await rejection(refund(adapter, bookingId, { amountMinor: 2_001 }), seen);
      assert.equal(classify(error, 'refund').disposition, 'definitive');
      await refund(adapter, bookingId, { amountMinor: 2_000 });
    });

    test('refund currency, beneficiary and state are enforced', async () => {
      const { adapter } = factory();
      const { bookingId } = await captured(adapter);
      const currencyError = await rejection(refund(adapter, bookingId, { currency: fixtures.otherCurrency }), seen);
      assert.equal(classify(currencyError, 'refund').disposition, 'definitive');
      const beneficiaryError = await rejection(refund(adapter, bookingId, { beneficiary: 'other_account' }), seen);
      assert.equal(classify(beneficiaryError, 'refund').code, 'INVALID_INPUT');
      const uncaptured = await authorized(adapter);
      const stateError = await rejection(refund(adapter, uncaptured.bookingId), seen);
      assert.equal(classify(stateError, 'refund').disposition, 'definitive');
    });

    test('lookups of unknown references return null', async () => {
      const { adapter } = factory();
      assert.equal(await adapter.lookup({ bookingId: fixtures.newId() }), null);
      if (adapter.lookupRefund) assert.equal(await adapter.lookupRefund({ refundId: fixtures.newId() }), null);
    });

    test('an outage is retryable', async t => {
      const { adapter, controls } = factory();
      if (!controls?.setAvailable) return t.skip('adapter exposes no outage control');
      controls.setAvailable(false);
      const error = await rejection(authorized(adapter), seen);
      assert.equal(classify(error, 'authorize').code, 'PROVIDER_UNAVAILABLE');
      controls.setAvailable(true);
    });

    test('an aborted signal stops the call', async () => {
      const { adapter } = factory();
      const controller = new AbortController();
      controller.abort();
      const error = await rejection(adapter.authorize({ bookingId: fixtures.newId(), amountMinor, currency, ...method }, { signal: controller.signal }), seen);
      assert.ok(['retryable', 'reconcile'].includes(classify(error, 'authorize').disposition));
    });

    test('webhook verification rejects tampering and missing signatures', t => {
      const { adapter } = factory();
      if (!fixtures.signWebhook) return t.skip('adapter receives no webhooks');
      const raw = JSON.stringify({ id: 'evt-contract-2', kind: 'payment_updated', bookingId: fixtures.newId() });
      const headers = fixtures.signWebhook(raw);
      assert.equal(adapter.verifyWebhook(raw, headers), true);
      assert.equal(adapter.verifyWebhook(raw + ' ', headers), false);
      assert.equal(adapter.verifyWebhook(raw, {}), false);
    });

    test('no secret appears in any error raised during the suite', () => {
      assert.ok(seen.length > 0);
      for (const error of seen) {
        const text = String(error?.message) + ' ' + JSON.stringify(error) + ' ' + JSON.stringify(classify(error, 'refund'));
        for (const secret of fixtures.secrets) assert.ok(!text.includes(secret), 'error text must not contain a secret');
      }
    });
  });
}

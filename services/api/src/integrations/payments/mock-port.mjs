// PaymentProvider port over the synthetic payment ledger in ./mock.mjs. The ledger module keeps
// its exports and behaviour for the domain services that use it today; this wrapper presents the
// provider-neutral port (camelCase shapes, taxonomy errors, provider-side decline and step-up).
import { ProviderRejectedError, ProviderUnavailableError, withProviderErrors } from '../errors.mjs';
import { assertProviderAvailable } from '../health.mjs';
import { assertPort } from '../ports.mjs';
import { mockPaymentToken, mockPayments } from './mock.mjs';
import { verifyMockWebhook } from './mock-signature.mjs';

export const MOCK_PAYMENT_CAPABILITIES = Object.freeze(['authorize', 'capture', 'void', 'refund', 'partial_refund', 'step_up', 'webhooks']);

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const CURRENCY = /^[A-Z]{3}$/;
// Same shape as the ledger column check (migration 034).
const IDEMPOTENCY_KEY = /^[A-Za-z0-9][A-Za-z0-9:._-]{0,199}$/;
const MAX_MINOR = 100_000_000;
const provider = 'mock';
// What a verified token fixture means for checkout (mock-tokens.mjs decodes the token).
const METHOD_STATUS = Object.freeze({ success: 'usable', decline: 'declined', step_up: 'action_required' });

function invalid(operation) {
  return new ProviderRejectedError('INVALID_INPUT', { provider, operation });
}

function requireId(value, operation) {
  if (typeof value !== 'string' || !UUID.test(value)) throw invalid(operation);
  return value;
}

function requireMoney(amountMinor, currency, operation) {
  if (!Number.isInteger(amountMinor) || amountMinor <= 0 || amountMinor > MAX_MINOR || typeof currency !== 'string' || !CURRENCY.test(currency)) {
    throw invalid(operation);
  }
}

const toIntent = row => row ? {
  bookingId: row.booking_id, providerRef: row.provider_ref, amountMinor: row.amount_minor, currency: row.currency,
  status: row.status, expiresAt: row.expires_at instanceof Date ? row.expires_at : new Date(row.expires_at),
} : null;

const toRefund = row => row ? {
  refundId: row.refund_id, bookingId: row.booking_id, amountMinor: row.amount_minor, currency: row.currency,
} : null;

/**
 * @param {{db?: import('pg').Pool, webhookSecret?: Buffer}} dependencies
 * @returns {import('../ports.mjs').PaymentProvider}
 */
export function mockPaymentProvider({ db, webhookSecret } = {}) {
  const ledger = operation => {
    if (!db) throw new ProviderUnavailableError({ provider, operation });
    return mockPayments(db);
  };
  const call = (operation, signal, run) => withProviderErrors({ provider, operation }, () => {
    signal?.throwIfAborted();
    return run();
  });

  return assertPort('PaymentProvider', {
    id: provider,
    capabilities: () => [...MOCK_PAYMENT_CAPABILITIES],

    // Read-only: decodes the synthetic token for this booking and amount and never writes the ledger. An outage
    // fails it like any other payment call; an unknown token is INVALID_PAYMENT_TOKEN (INVALID_INPUT).
    async verifyPaymentMethod({ paymentMethodRef, amountMinor, currency, bookingId } = {}, { signal } = {}) {
      requireId(bookingId, 'verify');
      requireMoney(amountMinor, currency, 'verify');
      if (typeof paymentMethodRef !== 'string') throw invalid('verify');
      return call('verify', signal, async () => {
        if (!db) throw new ProviderUnavailableError({ provider, operation: 'verify' });
        await assertProviderAvailable(db, 'payments');
        return { status: METHOD_STATUS[mockPaymentToken(paymentMethodRef)] };
      });
    },

    // An authorization always names the payment method to charge: checkout and the order worker send the method
    // verifyPaymentMethod found usable. Without one the call is refused (INVALID_INPUT), never silently authorized.
    // `idempotencyKey` defaults to the booking id (checkout). The order worker names a fresh key for a released risk hold
    // (bookingId:release:<version>); the ledger then authorizes again only over a voided authorization.
    async authorize({ bookingId, amountMinor, currency, paymentMethodRef, idempotencyKey = bookingId } = {}, { now = new Date(), signal } = {}) {
      requireId(bookingId, 'authorize');
      requireMoney(amountMinor, currency, 'authorize');
      if (typeof paymentMethodRef !== 'string' || !paymentMethodRef) throw invalid('authorize');
      if (typeof idempotencyKey !== 'string' || !IDEMPOTENCY_KEY.test(idempotencyKey)) throw invalid('authorize');
      return call('authorize', signal, async () => {
        const fixture = mockPaymentToken(paymentMethodRef);
        if (fixture === 'decline') throw new ProviderRejectedError('PAYMENT_DECLINED', { provider, operation: 'authorize' });
        if (fixture === 'step_up') return { bookingId, providerRef: null, amountMinor, currency, status: 'action_required' };
        const store = ledger('authorize');
        const bound = row => row && (row.amount_minor !== amountMinor || row.currency !== currency);
        if (bound(await store.lookup(bookingId))) throw new ProviderRejectedError('IDEMPOTENCY_CONFLICT', { provider, operation: 'authorize' });
        const row = await store.authorize({ id: bookingId, total_minor: amountMinor, currency }, now, idempotencyKey);
        if (bound(row)) throw new ProviderRejectedError('IDEMPOTENCY_CONFLICT', { provider, operation: 'authorize' });
        return toIntent(row);
      });
    },

    async capture({ bookingId } = {}, { now = new Date(), signal } = {}) {
      requireId(bookingId, 'capture');
      return call('capture', signal, async () => toIntent(await ledger('capture').capture(bookingId, now)));
    },

    async void({ bookingId } = {}, { signal } = {}) {
      requireId(bookingId, 'void');
      return call('void', signal, async () => toIntent(await ledger('void').void(bookingId)));
    },

    async refund({ refundId, bookingId, amountMinor, currency, beneficiary } = {}, { signal } = {}) {
      requireId(refundId, 'refund');
      requireId(bookingId, 'refund');
      requireMoney(amountMinor, currency, 'refund');
      if (beneficiary !== 'original_tender') throw invalid('refund');
      return call('refund', signal, async () => toRefund(await ledger('refund').refund({
        id: refundId, booking_id: bookingId, amount_minor: amountMinor, currency, beneficiary,
      })));
    },

    async lookup({ bookingId } = {}, { signal } = {}) {
      requireId(bookingId, 'lookup');
      return call('lookup', signal, async () => toIntent(await ledger('lookup').lookup(bookingId)));
    },

    async lookupRefund({ refundId } = {}, { signal } = {}) {
      requireId(refundId, 'lookup');
      return call('lookup', signal, async () => toRefund(await ledger('lookup').lookupRefund(refundId)));
    },

    verifyWebhook(raw, headers) {
      return verifyMockWebhook(webhookSecret, 'payment', raw, headers);
    },

    async health() {
      if (!db) return { ok: false };
      for (const name of ['payments', 'refunds']) {
        const { rows } = await db.query('SELECT available FROM mock_provider_health WHERE provider=$1', [name]);
        if (rows[0]?.available !== true) return { ok: false };
      }
      return { ok: true };
    },
  });
}

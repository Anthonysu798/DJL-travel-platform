// A stub sandbox/live travel supplier and payment provider, registered only in tests (never in LIVE_ADAPTERS or
// LIVE_PROVIDERS). They prove the non-mock paths: the config loaders' mode guard, the registry handing each factory
// its mode and settings, the domain and workers calling the port, provider lookups for reconciliation and webhook
// ingress through verifyWebhook and parseWebhook. In-memory, no network, synthetic values only.
import { createHmac, randomUUID, timingSafeEqual } from 'node:crypto';
import { ProviderRejectedError } from '../../../services/api/src/integrations/errors.mjs';

export const STUB_TEST_TOKEN = 'stub_test_' + 'a'.repeat(24);
export const STUB_LIVE_TOKEN = 'stub_live_' + 'b'.repeat(24);
export const STUB_TEST_PAY_KEY = 'sk_stub_test_' + 'c'.repeat(24);
export const STUB_LIVE_PAY_KEY = 'sk_stub_live_' + 'd'.repeat(24);
export const STUB_WEBHOOK_SECRET = 'whsec_stub_' + 'e'.repeat(24);

/** Catalog entries in the LIVE_PROVIDERS shape: one regex pair, one string-prefix pair. */
export const STUB_CATALOG = Object.freeze({
  travel: {
    'stub-travel': {
      variables: ['DJL_STUB_TRAVEL_BASE_URL'], secrets: ['DJL_STUB_TRAVEL_TOKEN', 'DJL_STUB_TRAVEL_WEBHOOK_SECRET'],
      keyVariable: 'DJL_STUB_TRAVEL_TOKEN', testKeyPattern: /^stub_test_[a-z0-9]+$/, liveKeyPattern: /^stub_live_[a-z0-9]+$/,
    },
  },
  payments: {
    'stub-pay': { secrets: ['DJL_STUB_PAY_KEY', 'DJL_STUB_PAY_WEBHOOK_SECRET'], testKeyPattern: 'sk_stub_test_', liveKeyPattern: 'sk_stub_live_' },
  },
  keys: { 'acme-kms': { variables: ['DJL_ACME_KMS_KEY_ID'] } },
  identity: { 'acme-idp': { variables: ['DJL_ACME_IDP_ISSUER'] } },
});

export const stubSignature = (secret, raw) => createHmac('sha256', secret).update(raw).digest('hex');

function verify(secret, raw, headers) {
  const signature = headers?.['x-stub-signature'];
  if (!secret || typeof signature !== 'string' || !/^[a-f0-9]{64}$/.test(signature)) return false;
  return timingSafeEqual(Buffer.from(signature, 'hex'), Buffer.from(stubSignature(secret, raw), 'hex'));
}

/**
 * Fresh stub factories and the record of what they saw. `liveAdapters` is the registry's factory map.
 * @param {{failLookups?: boolean}} [options]
 */
export function stubProviders({ failLookups = false } = {}) {
  const seen = { factories: [], calls: [], orders: new Map(), intents: new Map(), refunds: new Map() };
  const record = (port, operation, input) => seen.calls.push({ port, operation, input });
  const offer = (kind, ref) => ({ id: kind + '-stub-' + ref, kind, title: 'Stub ' + kind, currency: 'CAD', baseMinor: 10_000, taxMinor: 1_300,
    totalMinor: 11_300, capabilities: ['book', 'cancel'], terms: 'Synthetic stub terms.', details: {} });

  function travel(config, { mode, settings }) {
    seen.factories.push({ port: 'travel', mode, settings: { ...settings } });
    const kinds = ['hotel', 'flight'];
    const declared = kind => {
      if (!kinds.includes(kind)) throw new ProviderRejectedError('NOT_SUPPORTED', { provider: 'stub-travel', operation: 'kind' });
    };
    return {
      id: 'stub-travel', kinds,
      capabilities(kind) { declared(kind); return ['search', 'reprice', 'book', 'cancel', 'webhooks']; },
      async search(kind, criteria) { record('travel', 'search', { kind, criteria }); declared(kind); return [offer(kind, 'b'), offer(kind, 'a')]; },
      async getOffer(offerRef, criteria) {
        record('travel', 'getOffer', { offerRef, criteria });
        const [kind, ...rest] = offerRef.split('-');
        return offer(kind, rest.slice(1).join('-'));
      },
      async reprice(value) { record('travel', 'reprice', { id: value.id }); return value; },
      async create({ bookingId, offer: chosen }) {
        record('travel', 'create', { bookingId, offerId: chosen.id });
        const order = { bookingId, providerRef: 'ord_' + randomUUID().slice(0, 8), status: 'accepted' };
        seen.orders.set(bookingId, order);
        return order;
      },
      async lookup({ bookingId }) {
        record('travel', 'lookup', { bookingId });
        if (failLookups) throw new ProviderRejectedError('PROVIDER_MISCONFIGURED', { provider: 'stub-travel', operation: 'lookup' });
        return seen.orders.get(bookingId) ?? null;
      },
      async cancel({ bookingId }) {
        record('travel', 'cancel', { bookingId });
        const order = { ...seen.orders.get(bookingId), status: 'cancelled' };
        seen.orders.set(bookingId, order);
        return order;
      },
      verifyWebhook: (raw, headers) => verify(settings.DJL_STUB_TRAVEL_WEBHOOK_SECRET, raw, headers),
      parseWebhook(raw) {
        const event = JSON.parse(raw.toString());
        if (event.type !== 'order.updated') return null;
        return { id: event.id, bookingId: event.data.reference, kind: 'booking_updated', occurredAt: event.created_at };
      },
      async health() { record('travel', 'health', {}); return { ok: true }; },
    };
  }

  function payments(config, { mode, settings }) {
    seen.factories.push({ port: 'payments', mode, settings: { ...settings } });
    return {
      id: 'stub-pay',
      capabilities: () => ['authorize', 'capture', 'void', 'refund', 'webhooks'],
      async verifyPaymentMethod(request) { record('payments', 'verifyPaymentMethod', request); return { status: 'usable' }; },
      async authorize(request) {
        record('payments', 'authorize', request);
        const intent = { bookingId: request.bookingId, providerRef: 'pi_stub', amountMinor: request.amountMinor, currency: request.currency, status: 'authorized' };
        seen.intents.set(request.bookingId, intent);
        return intent;
      },
      async capture({ bookingId }) {
        record('payments', 'capture', { bookingId });
        const intent = { ...seen.intents.get(bookingId), status: 'captured' };
        seen.intents.set(bookingId, intent);
        return intent;
      },
      async void({ bookingId }) { record('payments', 'void', { bookingId }); return null; },
      async refund(request) {
        record('payments', 'refund', request);
        const refund = { refundId: request.refundId, bookingId: request.bookingId, amountMinor: request.amountMinor, currency: request.currency };
        seen.refunds.set(request.refundId, refund);
        return refund;
      },
      async lookup({ bookingId }) {
        record('payments', 'lookup', { bookingId });
        if (failLookups) throw new ProviderRejectedError('PROVIDER_MISCONFIGURED', { provider: 'stub-pay', operation: 'lookup' });
        return seen.intents.get(bookingId) ?? null;
      },
      async lookupRefund({ refundId, bookingId }) { record('payments', 'lookupRefund', { refundId, bookingId }); return seen.refunds.get(refundId) ?? null; },
      verifyWebhook: (raw, headers) => verify(settings.DJL_STUB_PAY_WEBHOOK_SECRET, raw, headers),
      parseWebhook(raw) {
        const event = JSON.parse(raw.toString());
        if (!['payment_intent.amount_capturable_updated', 'charge.refunded'].includes(event.type)) return null;
        return { id: event.id, bookingId: event.data.object.metadata.djl_booking_id,
          kind: event.type === 'charge.refunded' ? 'refund_updated' : 'payment_updated', occurredAt: new Date(event.created * 1000).toISOString() };
      },
      async health() { record('payments', 'health', {}); return { ok: false }; },
    };
  }

  return { seen, liveAdapters: { travel: { 'stub-travel': travel }, payments: { 'stub-pay': payments } } };
}

/** Synthetic environment variables for the stub providers in each mode. */
export const stubSandboxEnv = (overrides = {}) => ({
  DJL_TRAVEL_MODE: 'stub-travel', DJL_STUB_TRAVEL_BASE_URL: 'https://stub-travel.invalid', DJL_STUB_TRAVEL_TOKEN: STUB_TEST_TOKEN,
  DJL_STUB_TRAVEL_WEBHOOK_SECRET: STUB_WEBHOOK_SECRET,
  DJL_PAYMENT_MODE: 'stub-pay', DJL_STUB_PAY_KEY: STUB_TEST_PAY_KEY, DJL_STUB_PAY_WEBHOOK_SECRET: STUB_WEBHOOK_SECRET,
  ...overrides,
});

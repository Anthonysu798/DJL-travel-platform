// Live adapter template. Copy this file to integrations/travel/<provider>.mjs or
// integrations/payments/<provider>.mjs, replace every block marked MAP with the provider's
// documented API, register the factory in registry.mjs LIVE_ADAPTERS and its variables in
// config/providers.mjs LIVE_PROVIDERS, then run the contract harness:
//   DJL_CONTRACT_LIVE=<id> node --test tests/contract/ports
// See docs/integrations/live-adapter-guide.md for the rules each method must follow.
//
// Rules this skeleton already enforces:
//   - HTTPS only, a per-call timeout combined with the caller's AbortSignal.
//   - The DJL booking or refund id is the provider idempotency key.
//   - Failures map to the taxonomy in errors.mjs; a lost response on a mutating call is
//     OUTCOME_UNKNOWN (reconcile by lookup), never a definitive failure.
//   - Error messages never contain provider payloads, credentials or traveler data.
import { createHmac, timingSafeEqual } from 'node:crypto';
import { capabilityMapper } from './capabilities.mjs';
import { ProviderError, ProviderRejectedError, ProviderUncertainError, classifyProviderError, providerErrorForStatus } from './errors.mjs';
import { assertPort } from './ports.mjs';

const MAX_RESPONSE_BYTES = 1024 * 1024;

/** Example requirements; the real adapter lists its own in config/providers.mjs. */
export const TEMPLATE_REQUIREMENTS = Object.freeze({
  variables: Object.freeze(['DJL_EXAMPLE_BASE_URL']),
  secrets: Object.freeze(['DJL_EXAMPLE_API_KEY', 'DJL_EXAMPLE_WEBHOOK_SECRET']),
});

/**
 * One JSON request to the provider with timeout, idempotency key and taxonomy mapping.
 * maxResponseBytes defaults to 1 MiB; an adapter whose documented list or search responses are larger may raise it
 * for those calls only (the cap still applies before and after reading).
 * @param {{fetch?: typeof fetch, baseUrl: string, path: string, method?: string, body?: unknown,
 *   headers?: Record<string,string>, idempotencyKey?: string, signal?: AbortSignal, timeoutMs?: number,
 *   maxResponseBytes?: number, provider: string, operation: string}} request
 * @returns {Promise<unknown>} parsed JSON, or null for 404 on a lookup
 */
export async function requestJson({ fetch: fetchImpl = globalThis.fetch, baseUrl, path, method = 'GET', body, headers = {},
  idempotencyKey, signal, timeoutMs = 10_000, maxResponseBytes = MAX_RESPONSE_BYTES, provider, operation }) {
  const context = { provider, operation };
  const url = providerUrl(baseUrl, path, context);
  const timeout = AbortSignal.timeout(timeoutMs);
  const combined = signal ? AbortSignal.any([signal, timeout]) : timeout;
  let response;
  try {
    response = await fetchImpl(url, {
      method, signal: combined, redirect: 'error',
      headers: { accept: 'application/json', ...(body === undefined ? {} : { 'content-type': 'application/json' }),
        ...(idempotencyKey ? { 'idempotency-key': idempotencyKey } : {}), ...headers },
      ...(body === undefined ? {} : { body: JSON.stringify(body) }),
    });
  } catch (error) {
    throw classifyProviderError(error, context);
  }
  if (response.status === 404 && operation === 'lookup') return null;
  if (!response.ok) {
    const retryAfter = Number(response.headers?.get?.('retry-after'));
    throw providerErrorForStatus(response.status, { ...context, ...(Number.isInteger(retryAfter) ? { retryAfterSeconds: retryAfter } : {}) });
  }
  const declaredLength = Number(response.headers?.get?.('content-length'));
  if (Number.isFinite(declaredLength) && declaredLength > maxResponseBytes) throw unreadable(context);
  let text;
  try {
    text = await response.text();
  } catch (error) {
    throw classifyProviderError(error, context);
  }
  if (Buffer.byteLength(text) > maxResponseBytes) throw unreadable(context);
  try {
    return text ? JSON.parse(text) : null;
  } catch {
    throw unreadable(context);
  }
}

/**
 * Resolve `path` under the configured base URL, keeping the base path (https://host/v2 + /orders ->
 * https://host/v2/orders) and refusing anything that would leave the provider's https origin.
 */
export function providerUrl(baseUrl, path, context = {}) {
  let base;
  try {
    base = new URL(baseUrl);
  } catch {
    throw new ProviderRejectedError('PROVIDER_MISCONFIGURED', context);
  }
  if (base.protocol !== 'https:' || base.username || base.password) throw new ProviderRejectedError('PROVIDER_MISCONFIGURED', context);
  // Dot segments (literal or percent-encoded) would let an interpolated id climb out of the base path.
  if (typeof path !== 'string' || !path.startsWith('/') || path.startsWith('//') || /[\\\s]/.test(path) ||
      /(?:^|\/)(?:\.|%2e){1,2}(?:[/?#]|$)/i.test(path)) {
    throw new ProviderRejectedError('INVALID_INPUT', context);
  }
  const url = new URL(base.pathname.replace(/\/+$/, '') + path, base.origin);
  if (url.origin !== base.origin) throw new ProviderRejectedError('INVALID_INPUT', context);
  return url;
}

// A success status with an unreadable body: the effect may have landed on a mutating call.
function unreadable(context) {
  return classifyProviderError(new Error('unreadable provider response'), context);
}

/**
 * Verify an HMAC-SHA256 webhook signature over "<timestamp>.<raw body>" with a replay window.
 * MAP: adjust the signed payload and header names to the provider's documented scheme.
 */
export function verifyHmacWebhook({ secret, raw, signature, timestamp, now = new Date(), toleranceSeconds = 300 }) {
  if (!secret || (typeof raw !== 'string' && !Buffer.isBuffer(raw))) return false;
  if (typeof signature !== 'string' || !/^[a-f0-9]{64}$/i.test(signature)) return false;
  if (typeof timestamp !== 'string' || !/^\d{9,11}$/.test(timestamp)) return false;
  if (Math.abs(now.getTime() / 1000 - Number(timestamp)) > toleranceSeconds) return false;
  const expected = createHmac('sha256', secret).update(timestamp + '.').update(raw).digest();
  return timingSafeEqual(Buffer.from(signature, 'hex'), expected);
}

// MAP: the provider's documented feature names -> canonical capabilities.
const travelFeatures = capabilityMapper('travel', {
  offer_search: 'search', offer_reprice: 'reprice', order_create: ['book', 'receipt'], order_cancel: 'cancel',
  cancellation_quote: 'cancel_quote', refund: 'refund', events: 'webhooks',
});

/**
 * Template TravelSupplier. Every MAP block must be replaced with the provider's documented API.
 * @param {{providers?: {travel?: string}}} config
 * @param {{fetch?: typeof fetch, baseUrl: string, apiKey: string, webhookSecret: string, kinds?: string[], features?: string[]}} options
 */
export function createTemplateTravelSupplier(config, { fetch: fetchImpl, baseUrl, apiKey, webhookSecret, kinds = ['hotel'],
  features = ['offer_search', 'offer_reprice', 'order_create', 'order_cancel', 'cancellation_quote', 'events'] }) {
  const provider = config?.providers?.travel ?? 'template';
  const capabilities = travelFeatures(features);
  const call = (operation, init) => requestJson({ fetch: fetchImpl, baseUrl, provider, operation,
    headers: { authorization: 'Bearer ' + apiKey }, ...init });
  // MAP: provider offer -> NormalizedOffer (integer minor units, base + tax = total, ISO currency).
  const toOffer = raw => raw;
  // MAP: provider order -> SupplierOrder.
  const toOrder = raw => raw && { bookingId: raw.reference, providerRef: raw.id, status: raw.status };
  return assertPort('TravelSupplier', {
    id: provider,
    kinds,
    capabilities(kind) {
      if (!kinds.includes(kind)) throw new ProviderRejectedError('NOT_SUPPORTED', { provider, operation: 'kind' });
      return [...capabilities];
    },
    async search(kind, criteria, { signal } = {}) {
      this.capabilities(kind);
      const body = await call('search', { method: 'POST', path: '/offers/search', body: { kind, ...criteria }, signal });
      return (body?.offers ?? []).map(toOffer);
    },
    async getOffer(offerRef, _criteria, { signal } = {}) {
      return toOffer(await call('getOffer', { path: '/offers/' + encodeURIComponent(offerRef), signal }));
    },
    async reprice(offer, { signal } = {}) {
      const repriced = toOffer(await call('reprice', { method: 'POST', path: '/offers/' + encodeURIComponent(offer.id) + '/price', signal }));
      if (repriced.totalMinor !== offer.totalMinor) throw new ProviderRejectedError('PRICE_CHANGED', { provider, operation: 'reprice' });
      return repriced;
    },
    async quoteCancellation(offer, { signal } = {}) {
      const quote = await call('quoteCancellation', { method: 'POST', path: '/cancellation-quotes', body: { offerId: offer.id }, signal });
      return { feeMinor: quote.feeMinor, currency: quote.currency, deadline: new Date(quote.deadline) };
    },
    async create({ bookingId, offer, travelers, contact }, { signal } = {}) {
      const order = await call('create', { method: 'POST', path: '/orders', idempotencyKey: bookingId,
        body: { reference: bookingId, offerId: offer.id, travelers, contact }, signal });
      if (!order) throw new ProviderUncertainError({ provider, operation: 'create' });
      return toOrder(order);
    },
    async lookup({ bookingId }, { signal } = {}) {
      return toOrder(await call('lookup', { path: '/orders?reference=' + encodeURIComponent(bookingId), signal }));
    },
    async cancel({ bookingId, providerRef }, { signal } = {}) {
      return toOrder(await call('cancel', { method: 'POST', path: '/orders/' + encodeURIComponent(providerRef) + '/cancel',
        idempotencyKey: 'cancel-' + bookingId, signal }));
    },
    verifyWebhook(raw, headers) {
      return verifyHmacWebhook({ secret: webhookSecret, raw, signature: headers?.['x-provider-signature'], timestamp: headers?.['x-provider-timestamp'] });
    },
    async health({ signal } = {}) {
      try {
        await call('health', { path: '/health', signal, timeoutMs: 2_000 });
        return { ok: true };
      } catch (error) {
        if (error instanceof ProviderError) return { ok: false };
        throw error;
      }
    },
  });
}

// MAP: the processor's documented feature names -> canonical payment capabilities.
const paymentFeatures = capabilityMapper('payments', {
  authorize: 'authorize', capture: 'capture', cancel_authorization: 'void', refund: ['refund', 'partial_refund'],
  three_ds: 'step_up', events: 'webhooks',
});

/**
 * Template PaymentProvider. Card data never reaches this service: the client tokenizes with the
 * processor and sends only a payment method reference.
 * @param {{providers?: {payments?: string}}} config
 * @param {{fetch?: typeof fetch, baseUrl: string, apiKey: string, webhookSecret: string, features?: string[]}} options
 */
export function createTemplatePaymentProvider(config, { fetch: fetchImpl, baseUrl, apiKey, webhookSecret,
  features = ['authorize', 'capture', 'cancel_authorization', 'refund', 'three_ds', 'events'] }) {
  const provider = config?.providers?.payments ?? 'template';
  const capabilities = paymentFeatures(features);
  const call = (operation, init) => requestJson({ fetch: fetchImpl, baseUrl, provider, operation,
    headers: { authorization: 'Bearer ' + apiKey }, ...init });
  // MAP: processor payment -> PaymentIntent; processor refund -> PaymentRefund.
  const toIntent = raw => raw && { bookingId: raw.reference, providerRef: raw.id, amountMinor: raw.amount, currency: raw.currency,
    status: raw.status === 'requires_action' ? 'action_required' : raw.status, expiresAt: raw.expires_at ? new Date(raw.expires_at) : undefined };
  const toRefund = raw => raw && { refundId: raw.reference, bookingId: raw.payment_reference, amountMinor: raw.amount, currency: raw.currency };
  return assertPort('PaymentProvider', {
    id: provider,
    capabilities: () => [...capabilities],
    // The idempotency key is the booking id at checkout; a released risk hold sends the fresh key the worker derived.
    async authorize({ bookingId, amountMinor, currency, paymentMethodRef, idempotencyKey = bookingId }, { signal } = {}) {
      return toIntent(await call('authorize', { method: 'POST', path: '/payments', idempotencyKey,
        body: { reference: bookingId, amount: amountMinor, currency, payment_method: paymentMethodRef, capture: 'manual' }, signal }));
    },
    // MAP: checkout verifies every purchase's payment method before risk and before any authorization
    // (modules/bookings/service.mjs). Replace this stub with the processor's read-only check (for example a
    // setup or confirmation intent that holds no funds) and return {status: 'usable'|'action_required'|'declined',
    // methodRef?}; see PaymentMethodCheck in ports.mjs. Until it is mapped the template refuses: the error is
    // PROVIDER_MISCONFIGURED (providerCode NOT_CONFIGURED), so checkout fails closed instead of skipping the check.
    async verifyPaymentMethod(_request, { signal } = {}) {
      signal?.throwIfAborted();
      throw new ProviderRejectedError('PROVIDER_MISCONFIGURED', { provider, operation: 'verify', providerCode: 'NOT_CONFIGURED' });
    },
    async capture({ bookingId }, { signal } = {}) {
      return toIntent(await call('capture', { method: 'POST', path: '/payments/' + encodeURIComponent(bookingId) + '/capture',
        idempotencyKey: 'capture-' + bookingId, signal }));
    },
    // A booking can hold more than one authorization over its life: a released risk hold whose checkout authorization
    // was voided (a velocity race) is authorized again under the release key. The void key therefore names the payment
    // it cancels ('void-<bookingId>:<providerRef>'), so voiding the new authorization is never answered with the
    // processor's replay of the first void (which would leave the new hold on the card). An authorization that is
    // already voided is returned as it is; a captured one is never voided (null, as the port guide says).
    async void({ bookingId }, { signal } = {}) {
      const current = toIntent(await call('lookup', { path: '/payments/' + encodeURIComponent(bookingId), signal }));
      if (current?.status === 'captured') return null;
      if (current?.status === 'voided') return current;
      const paymentKey = typeof current?.providerRef === 'string' && current.providerRef ? ':' + current.providerRef : '';
      return toIntent(await call('void', { method: 'POST', path: '/payments/' + encodeURIComponent(bookingId) + '/cancel',
        idempotencyKey: 'void-' + bookingId + paymentKey, signal }));
    },
    async refund({ refundId, bookingId, amountMinor, currency }, { signal } = {}) {
      return toRefund(await call('refund', { method: 'POST', path: '/refunds', idempotencyKey: refundId,
        body: { reference: refundId, payment_reference: bookingId, amount: amountMinor, currency }, signal }));
    },
    async lookup({ bookingId }, { signal } = {}) {
      return toIntent(await call('lookup', { path: '/payments/' + encodeURIComponent(bookingId), signal }));
    },
    async lookupRefund({ refundId }, { signal } = {}) {
      return toRefund(await call('lookup', { path: '/refunds/' + encodeURIComponent(refundId), signal }));
    },
    verifyWebhook(raw, headers) {
      return verifyHmacWebhook({ secret: webhookSecret, raw, signature: headers?.['x-provider-signature'], timestamp: headers?.['x-provider-timestamp'] });
    },
  });
}

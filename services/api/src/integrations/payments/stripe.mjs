// Stripe PaymentProvider (live adapter, built from live-template.mjs). Plain HTTPS through requestJson: no SDK.
//
// What it does, in port terms:
//   authorize   POST /v1/payment_intents (confirm=true, capture_method=manual) with a PaymentMethod (pm_) or a
//               ConfirmationToken (ctoken_) the client created with Stripe.js or a Stripe mobile SDK. Card data
//               never reaches DJL: the adapter refuses anything that is not one of those two references.
//   capture     POST /v1/payment_intents/{id}/capture
//   void        POST /v1/payment_intents/{id}/cancel
//   refund      POST /v1/refunds (partial or full, Stripe enforces the remaining-amount cap)
//   lookup      by DJL booking id: PaymentIntent metadata djl_booking_id, found through this instance's memory of
//               the intents it created (strongly consistent), GET /v1/payment_intents/{id} when the caller passes
//               providerRef, and GET /v1/payment_intents/search (eventually consistent, under a minute).
//   verifyWebhook  Stripe-Signature (t, v1) HMAC-SHA256 over "<t>.<raw body>", constant-time, 300 s tolerance.
//
// Rules from docs/integrations/live-adapter-guide.md section 3, as mapped here:
//   - Idempotency-Key header: the booking id (authorize), the worker's release key '<bookingId>:release:<version>'
//     (authorize of a released risk hold), 'capture-<bookingId>', 'void-<bookingId>:<providerRef>' (the
//     PaymentIntent being cancelled, read by lookup first) and the refund id. The same values go into metadata
//     (djl_booking_id, djl_authorization_key, djl_refund_id) so a lookup by DJL reference finds the object.
//     https://docs.stripe.com/error-low-level#idempotency  (keys kept at least 24 hours; a key reused with other
//     parameters is an idempotency_error; after the window, reconcile by retrieving the object, never retry blind)
//   - A lost response on a mutating call is OUTCOME_UNKNOWN; reconcile with lookup / lookupRefund.
//   - Fixed taxonomy messages only. Stripe's message, decline text, ids in errors and payloads never leave this file.
//
// Doc references used below (fetched 2026-12-11):
//   API version          https://docs.stripe.com/api-versions (current: 2026-11-18.endive)
//   Errors               https://docs.stripe.com/api/errors, https://docs.stripe.com/error-codes
//   Rate limits          https://docs.stripe.com/rate-limits
//   Manual capture       https://docs.stripe.com/payments/place-a-hold-on-a-payment-method
//   PaymentIntent states https://docs.stripe.com/payments/paymentintents/lifecycle
//   Webhook signatures   https://docs.stripe.com/webhooks#verify-manually
//   API keys             https://docs.stripe.com/keys, https://docs.stripe.com/keys/restricted-api-keys
import { createHash, createHmac, timingSafeEqual } from 'node:crypto';
import { capabilityMapper } from '../capabilities.mjs';
import { ProviderRejectedError, ProviderUncertainError, ProviderUnavailableError, MUTATING_OPERATIONS } from '../errors.mjs';
import { requestJson } from '../live-template.mjs';
import { assertPort } from '../ports.mjs';

/** Pinned with the Stripe-Version header on every request. https://docs.stripe.com/api-versions */
export const STRIPE_API_VERSION = '2026-11-18.endive';
export const STRIPE_API_BASE = 'https://api.stripe.com';
/** Stripe's libraries default to 5 minutes; 0 would disable the check. https://docs.stripe.com/webhooks#verify-manually */
export const STRIPE_WEBHOOK_TOLERANCE_SECONDS = 300;

// Key modes: the secret key's prefix (sk_/rk_ then _test_ or _live_, https://docs.stripe.com/keys) is checked against
// the mode by the config loader and again by the registry, from LIVE_PROVIDERS.payments.stripe in config/providers.mjs.
// The adapter receives the mode and the checked settings; it does not repeat the prefix test.

const provider = 'stripe';
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const CURRENCY = /^[A-Z]{3}$/;
// Same shape as the payment ledger's idempotency key column (migration 034) and the mock adapter.
const IDEMPOTENCY_KEY = /^[A-Za-z0-9][A-Za-z0-9:._-]{0,199}$/;
// "The amount value supports up to eight digits" https://docs.stripe.com/api/payment_intents/create
const MAX_MINOR = 99_999_999;
// Stripe object ids are opaque and up to 255 characters. https://docs.stripe.com/api-versions
const PAYMENT_METHOD = /^pm_[A-Za-z0-9_]{1,252}$/;
const CONFIRMATION_TOKEN = /^ctoken_[A-Za-z0-9_]{1,248}$/;
const OBJECT_ID = /^[a-z]{2,8}_[A-Za-z0-9_]{1,250}$/;
// "The client secret of this PaymentIntent. Used for client-side retrieval using a publishable key."
// https://docs.stripe.com/api/payment_intents/object#payment_intent_object-client_secret ("pi_..._secret_...")
const CLIENT_SECRET = /^pi_[A-Za-z0-9]{1,200}_secret_[A-Za-z0-9]{1,200}$/;
const MAX_IDEMPOTENCY_KEY = 255;
const MAX_ERROR_BYTES = 64 * 1024;
const READ_TIMEOUT_MS = 10_000;
const WRITE_TIMEOUT_MS = 20_000;
const MEMO_LIMIT = 10_000;
const REFUND_PAGES = 10;

// Stripe features -> canonical payment capabilities. Declared only for what the documentation describes:
//   manual capture   https://docs.stripe.com/payments/place-a-hold-on-a-payment-method
//   cancel           https://docs.stripe.com/api/payment_intents/cancel
//   refunds          https://docs.stripe.com/api/refunds/create ("You can optionally refund only part of a charge")
//   3-D Secure       https://docs.stripe.com/payments/paymentintents/lifecycle (requires_action)
//   signed events    https://docs.stripe.com/webhooks#verify-manually
const stripeFeatures = capabilityMapper('payments', {
  manual_capture: ['authorize', 'capture'], payment_intent_cancel: 'void', refunds: ['refund', 'partial_refund'],
  three_d_secure: 'step_up', webhook_signatures: 'webhooks',
});
export const STRIPE_CAPABILITIES = stripeFeatures(['manual_capture', 'payment_intent_cancel', 'refunds', 'three_d_secure', 'webhook_signatures']);

// --------------------------------------------------------------------------------------------- error mapping

const STRIPE_CODE = /^[a-z][a-z0-9_]{1,63}$/;
const providerCodeOf = code => typeof code === 'string' && STRIPE_CODE.test(code) ? code.toUpperCase() : undefined;
// Codes that mean our credentials or account setup are wrong, whatever the HTTP status.
// https://docs.stripe.com/error-codes (api_key_expired, secret_key_required, testmode_charges_only, livemode_mismatch,
// platform_api_key_expired, account_invalid)
const MISCONFIGURED = new Set(['api_key_expired', 'secret_key_required', 'testmode_charges_only', 'livemode_mismatch',
  'platform_api_key_expired', 'account_invalid', 'payment_method_unactivated']);
// https://docs.stripe.com/error-codes: "The charge can't be captured because the authorization has expired."
const EXPIRED = new Set(['charge_expired_for_capture', 'capture_charge_authorization_expired']);
// https://docs.stripe.com/error-codes: refund refusals (already refunded, disputed) and over-refunds ("This method will
// raise an error ... when trying to refund more money than is left on a charge", https://docs.stripe.com/api/refunds/create).
const REFUND_REFUSED = new Set(['charge_already_refunded', 'charge_disputed', 'refund_disputed_payment', 'amount_too_large']);

/**
 * Map a Stripe error response to the taxonomy. Only status, type and code are read; message, decline text and any
 * object in the error are ignored. The Stripe code is kept as providerCode (upper case) for logs and metrics.
 * @param {number} status
 * @param {{type?: string, code?: string, decline_code?: string}} error  the `error` member of the response body
 * @param {{operation: string, retryAfterSeconds?: number}} context
 */
export function stripeFailure(status, error = {}, { operation, retryAfterSeconds } = {}) {
  const type = typeof error?.type === 'string' ? error.type : undefined;
  const code = typeof error?.code === 'string' ? error.code : undefined;
  const options = { provider, operation, providerCode: providerCodeOf(code) ?? providerCodeOf(type) };
  const mutating = MUTATING_OPERATIONS.has(operation);
  const unknown = () => mutating ? new ProviderUncertainError(options) : new ProviderUnavailableError(options);
  // 429 is a rate limit or an object lock timeout; Stripe processed neither. https://docs.stripe.com/rate-limits
  if (status === 429) return new ProviderUnavailableError({ ...options, code: 'RATE_LIMITED', retryAfterSeconds });
  // 5xx: "Something went wrong on Stripe's end"; 424: an external dependency failed. Either may have applied.
  // https://docs.stripe.com/api/errors (HTTP status code summary)
  if (status >= 500 || status === 424 || status === 408) return unknown();
  if (code && MISCONFIGURED.has(code)) return new ProviderRejectedError('PROVIDER_MISCONFIGURED', options);
  // 401 no valid key, 403 the key lacks the permission. https://docs.stripe.com/api/errors
  if (status === 401 || status === 403) return new ProviderRejectedError('PROVIDER_MISCONFIGURED', options);
  // "The idempotency key provided is currently being used in another request": the first request is still in
  // flight, so its outcome is unknown. https://docs.stripe.com/error-codes (idempotency_key_in_use)
  if (code === 'idempotency_key_in_use') return unknown();
  // "Idempotency errors occur when an Idempotency-Key is re-used on a request that does not match the first
  // request's API endpoint and parameters." https://docs.stripe.com/api/errors
  if (type === 'idempotency_error' || status === 409) return new ProviderRejectedError('IDEMPOTENCY_CONFLICT', options);
  if (code && EXPIRED.has(code)) return new ProviderRejectedError('AUTHORIZATION_EXPIRED', options);
  // "The payment requires authentication to proceed." https://docs.stripe.com/error-codes (authentication_required)
  if (code === 'authentication_required' || code === 'payment_intent_action_required') {
    return new ProviderRejectedError('PAYMENT_ACTION_REQUIRED', options);
  }
  if (operation === 'refund' && (status === 400 || status === 402) && (!code || REFUND_REFUSED.has(code) || type === 'invalid_request_error')) {
    return new ProviderRejectedError('REFUND_REJECTED', options);
  }
  // "Card errors ... result when the user enters a card that can't be charged" (402 Request Failed); a failed 3DS
  // attempt is payment_intent_authentication_failure. https://docs.stripe.com/api/errors, https://docs.stripe.com/error-codes
  if (type === 'card_error' || status === 402 || code === 'payment_intent_authentication_failure' ||
      code === 'payment_intent_payment_attempt_failed' || code === 'payment_method_provider_decline') {
    return new ProviderRejectedError('PAYMENT_DECLINED', options);
  }
  if (status === 404 && operation === 'verify') return new ProviderRejectedError('INVALID_INPUT', options);
  if (status === 404) return new ProviderRejectedError('NOT_FOUND', options);
  return new ProviderRejectedError('INVALID_INPUT', options);
}

// --------------------------------------------------------------------------------------------- transport

/** Stripe v1 takes form-encoded bodies with bracketed nesting (metadata[key]=v, expand[]=x). */
export function formEncode(value) {
  const params = new URLSearchParams();
  const add = (prefix, item) => {
    if (item === undefined || item === null) return;
    if (Array.isArray(item)) {
      for (const entry of item) add(prefix + '[]', entry);
    } else if (typeof item === 'object') {
      for (const [key, entry] of Object.entries(item)) add(prefix ? prefix + '[' + key + ']' : key, entry);
    } else {
      params.append(prefix, String(item));
    }
  };
  add('', value);
  return params.toString();
}

// Node's fetch reports connection failures as TypeError('fetch failed') with the socket error as `cause`; lift its
// code so classifyProviderError can tell "nothing was sent" (ECONNREFUSED, DNS, TLS) from a reset after sending.
function networkFailure(error) {
  if (error?.name === 'AbortError' || error?.name === 'TimeoutError' || typeof error?.code === 'string') return error;
  const code = error?.cause?.code;
  if (typeof code !== 'string' || !/^[A-Z_]{3,64}$/.test(code)) return error;
  const lifted = new Error('Stripe network failure');
  lifted.code = code;
  Object.defineProperty(lifted, 'cause', { value: error, enumerable: false });
  return lifted;
}

async function errorBody(response) {
  try {
    const declared = Number(response.headers?.get?.('content-length'));
    if (Number.isFinite(declared) && declared > MAX_ERROR_BYTES) return {};
    const text = await response.text();
    if (Buffer.byteLength(text) > MAX_ERROR_BYTES) return {};
    const parsed = JSON.parse(text);
    return parsed && typeof parsed.error === 'object' && parsed.error ? parsed.error : {};
  } catch {
    return {};
  }
}

// A fetch for requestJson: form-encodes the JSON body requestJson built, records whether Stripe replayed an
// idempotent response, and maps error responses through stripeFailure (requestJson passes ProviderErrors through).
// A 404 on a lookup is handed back so requestJson returns null.
function stripeFetch(fetchImpl, operation, meta) {
  return async (url, init) => {
    const headers = { ...init.headers };
    let body = init.body;
    if (typeof body === 'string') {
      body = formEncode(JSON.parse(body));
      headers['content-type'] = 'application/x-www-form-urlencoded';
    }
    let response;
    try {
      response = await fetchImpl(url, { ...init, headers, body });
    } catch (error) {
      throw networkFailure(error);
    }
    // "look for the header Idempotent-Replayed: true" https://docs.stripe.com/error-low-level#idempotency
    meta.replayed = response.headers?.get?.('idempotent-replayed') === 'true';
    if (response.ok || (response.status === 404 && operation === 'lookup')) return response;
    const retryAfter = Number(response.headers?.get?.('retry-after'));
    throw stripeFailure(response.status, await errorBody(response),
      { operation, ...(Number.isInteger(retryAfter) ? { retryAfterSeconds: retryAfter } : {}) });
  };
}

// --------------------------------------------------------------------------------------------- webhooks

function headerValue(headers, name) {
  if (!headers || typeof headers !== 'object') return undefined;
  if (typeof headers[name] === 'string') return headers[name];
  const key = Object.keys(headers).find(candidate => candidate.toLowerCase() === name);
  const value = key === undefined ? undefined : headers[key];
  return typeof value === 'string' ? value : undefined;
}

/**
 * Verify a Stripe-Signature header over the unmodified raw body. Only `t` and `v1` entries are used (v0 and the
 * secret/destination/payload debug entries are ignored, as the docs require); any one valid v1 signature passes
 * (rolled secrets send one per active secret); the timestamp must be within the tolerance. Constant-time compare.
 * https://docs.stripe.com/webhooks#verify-manually
 */
export function verifyStripeSignature({ secret, raw, header, now = new Date(), toleranceSeconds = STRIPE_WEBHOOK_TOLERANCE_SECONDS }) {
  if (typeof secret !== 'string' || !secret || (typeof raw !== 'string' && !Buffer.isBuffer(raw))) return false;
  if (typeof header !== 'string' || header.length > 8192 || !(toleranceSeconds > 0)) return false;
  const timestamps = [];
  const signatures = [];
  for (const entry of header.split(',')) {
    const split = entry.indexOf('=');
    if (split <= 0) continue;
    const name = entry.slice(0, split).trim();
    const value = entry.slice(split + 1).trim();
    if (name === 't') timestamps.push(value);
    else if (name === 'v1' && /^[a-f0-9]{64}$/.test(value)) signatures.push(Buffer.from(value, 'hex'));
  }
  if (timestamps.length !== 1 || !/^\d{1,12}$/.test(timestamps[0]) || !signatures.length) return false;
  const expected = createHmac('sha256', secret).update(timestamps[0] + '.').update(raw).digest();
  let matched = false;
  for (const signature of signatures) matched = timingSafeEqual(signature, expected) || matched;
  if (!matched) return false;
  return Math.abs(now.getTime() / 1000 - Number(timestamps[0])) <= toleranceSeconds;
}

// --------------------------------------------------------------------------------------------- mapping helpers

function invalid(operation, providerCode) {
  return new ProviderRejectedError('INVALID_INPUT', { provider, operation, ...(providerCode ? { providerCode } : {}) });
}

function requireId(value, operation) {
  if (typeof value !== 'string' || !UUID.test(value)) throw invalid(operation);
  return value.toLowerCase();
}

function requireMoney(amountMinor, currency, operation) {
  if (!Number.isInteger(amountMinor) || amountMinor <= 0 || amountMinor > MAX_MINOR || typeof currency !== 'string' || !CURRENCY.test(currency)) {
    throw invalid(operation);
  }
}

/** The client-side reference: a PaymentMethod id or a ConfirmationToken id, never card data. */
function methodReference(value, operation) {
  if (typeof value === 'string' && PAYMENT_METHOD.test(value)) return { kind: 'payment_method', id: value };
  if (typeof value === 'string' && CONFIRMATION_TOKEN.test(value)) return { kind: 'confirmation_token', id: value };
  throw invalid(operation);
}

const upper = value => typeof value === 'string' ? value.toUpperCase() : value;
const isIntent = body => body && typeof body === 'object' && body.object === 'payment_intent' && typeof body.id === 'string' &&
  OBJECT_ID.test(body.id) && Number.isInteger(body.amount) && typeof body.currency === 'string' && typeof body.status === 'string';
const isRefund = body => body && typeof body === 'object' && body.object === 'refund' && typeof body.id === 'string' &&
  Number.isInteger(body.amount) && typeof body.currency === 'string';
const belongsTo = (intent, bookingId) => intent?.metadata?.djl_booking_id === bookingId;

// PaymentIntent status -> port status. requires_payment_method / requires_confirmation never held funds (a decline
// returns the intent to requires_payment_method) and processing is not a card hold, so they are not port intents.
// https://docs.stripe.com/payments/paymentintents/lifecycle
const PORT_STATUS = Object.freeze({ requires_capture: 'authorized', requires_action: 'action_required', succeeded: 'captured', canceled: 'voided' });

/** When an uncaptured card authorization expires: charge.payment_method_details.card.capture_before (seconds). */
export function captureBefore(intent) {
  const charge = intent?.latest_charge && typeof intent.latest_charge === 'object' ? intent.latest_charge : null;
  const seconds = charge?.payment_method_details?.card?.capture_before;
  return Number.isSafeInteger(seconds) && seconds > 0 ? new Date(seconds * 1000) : undefined;
}

/** Stripe PaymentIntent -> port PaymentIntent, or null when it never held funds. */
export function toPortIntent(intent, bookingId) {
  const status = PORT_STATUS[intent?.status];
  if (!status) return null;
  const result = { bookingId, providerRef: intent.id, amountMinor: intent.amount, currency: upper(intent.currency), status };
  const expiresAt = status === 'authorized' ? captureBefore(intent) : undefined;
  if (expiresAt) result.expiresAt = expiresAt;
  return result;
}

// An idempotency key is at most 255 characters (https://docs.stripe.com/api/idempotent_requests). A void key names the
// intent it cancels; were an intent id ever long enough to overflow, its SHA-256 stands in for it.
export function voidIdempotencyKey(bookingId, providerRef) {
  const key = 'void-' + bookingId + ':' + providerRef;
  return key.length <= MAX_IDEMPOTENCY_KEY ? key : 'void-' + bookingId + ':' + createHash('sha256').update(providerRef).digest('hex');
}

// --------------------------------------------------------------------------------------------- webhook events

// Events DJL acts on (https://docs.stripe.com/api/events/types): PaymentIntent state changes are payment_updated, refund
// events (refund.created, refund.updated and refund.failed, sent for every refund since API version 2024-10-28,
// https://docs.stripe.com/changelog/acacia/2024-10-28/refund-webhook-update) are refund_updated. The worker reconciles by
// lookup; the event payload is never trusted for state.
export const STRIPE_WEBHOOK_EVENTS = Object.freeze({
  'payment_intent.amount_capturable_updated': 'payment_updated', 'payment_intent.succeeded': 'payment_updated',
  'payment_intent.canceled': 'payment_updated', 'payment_intent.payment_failed': 'payment_updated',
  'payment_intent.requires_action': 'payment_updated', 'payment_intent.processing': 'payment_updated',
  'refund.created': 'refund_updated', 'refund.updated': 'refund_updated', 'refund.failed': 'refund_updated',
});
const EVENT_ID = /^evt_[A-Za-z0-9_]{1,76}$/;

/**
 * A verified Stripe event -> the DJL inbox envelope {id, bookingId, kind, occurredAt}, or null for an event DJL does not
 * act on. Event fields (id evt_..., type, created in Unix seconds, livemode, data.object) from
 * https://docs.stripe.com/api/events/object. The booking id is the djl_booking_id metadata this adapter sets on every
 * PaymentIntent and Refund; an object without it was not created by DJL and is dropped, as is an event from the other
 * mode (livemode). Never throws.
 * @param {Buffer|string} raw
 * @param {{mode: 'sandbox'|'live'}} options
 */
export function parseStripeWebhook(raw, { mode }) {
  let event;
  try {
    event = JSON.parse(Buffer.isBuffer(raw) ? raw.toString('utf8') : String(raw));
  } catch {
    return null;
  }
  if (!event || typeof event !== 'object' || event.object !== 'event' || !Object.hasOwn(STRIPE_WEBHOOK_EVENTS, event.type)) return null;
  if (typeof event.id !== 'string' || !EVENT_ID.test(event.id)) return null;
  if (typeof event.livemode !== 'boolean' || event.livemode !== (mode === 'live')) return null;
  if (!Number.isSafeInteger(event.created) || event.created <= 0) return null;
  const bookingId = event.data?.object?.metadata?.djl_booking_id;
  if (typeof bookingId !== 'string' || !UUID.test(bookingId)) return null;
  return { id: event.id, bookingId: bookingId.toLowerCase(), kind: STRIPE_WEBHOOK_EVENTS[event.type],
    occurredAt: new Date(event.created * 1000).toISOString() };
}

// --------------------------------------------------------------------------------------------- adapter

/**
 * Stripe PaymentProvider. Registered as LIVE_ADAPTERS.payments.stripe; the registry calls it as
 * factory(config, {...dependencies, mode, settings}).
 * @param {object} _config unused
 * @param {{mode: 'sandbox'|'live', settings: Record<string,string>, fetch?: typeof fetch, baseUrl?: string, clock?: () => Date}} dependencies
 *   settings: the LIVE_PROVIDERS.payments.stripe secrets by name (DJL_STRIPE_SECRET_KEY, DJL_STRIPE_WEBHOOK_SECRET),
 *   read and mode-checked by the config loader and the registry. fetch, baseUrl and clock exist for tests.
 * @returns {import('../ports.mjs').PaymentProvider}
 */
export function createStripePaymentProvider(_config, dependencies = {}) {
  const { mode, settings = {} } = dependencies;
  const secretKey = settings.DJL_STRIPE_SECRET_KEY;
  const webhookSecret = settings.DJL_STRIPE_WEBHOOK_SECRET;
  if (mode !== 'sandbox' && mode !== 'live') {
    throw new ProviderRejectedError('PROVIDER_MISCONFIGURED', { provider, operation: 'configure', providerCode: 'MODE_REQUIRED' });
  }
  if (typeof secretKey !== 'string' || !/^\S+$/.test(secretKey)) {
    throw new ProviderRejectedError('PROVIDER_MISCONFIGURED', { provider, operation: 'configure', providerCode: 'SECRET_KEY' });
  }
  // Endpoint signing secrets start with whsec_. https://docs.stripe.com/webhooks/quickstart ("prints a whsec_ signing secret")
  if (typeof webhookSecret !== 'string' || !/^whsec_[A-Za-z0-9+/=_-]{1,250}$/.test(webhookSecret)) {
    throw new ProviderRejectedError('PROVIDER_MISCONFIGURED', { provider, operation: 'configure', providerCode: 'WEBHOOK_SECRET' });
  }
  const fetchImpl = dependencies.fetch ?? globalThis.fetch;
  const baseUrl = dependencies.baseUrl ?? STRIPE_API_BASE;
  const clock = dependencies.clock ?? (() => new Date());
  const authorization = 'Bearer ' + secretKey;
  // Intents this instance created or read, by booking: read-after-write lookups do not depend on search freshness.
  const memo = new Map();

  const remember = (bookingId, intentId) => {
    const ids = memo.get(bookingId) ?? new Set();
    ids.add(intentId);
    memo.delete(bookingId);
    memo.set(bookingId, ids);
    if (memo.size > MEMO_LIMIT) memo.delete(memo.keys().next().value);
  };

  async function call(operation, { method = 'GET', path, query, form, idempotencyKey, signal }) {
    const meta = { replayed: false };
    const body = await requestJson({
      fetch: stripeFetch(fetchImpl, operation, meta), baseUrl, path: path + (query ? '?' + formEncode(query) : ''), method,
      body: method === 'POST' ? (form ?? {}) : undefined, idempotencyKey, signal, provider, operation,
      timeoutMs: MUTATING_OPERATIONS.has(operation) ? WRITE_TIMEOUT_MS : READ_TIMEOUT_MS,
      headers: { authorization, 'stripe-version': STRIPE_API_VERSION },
    });
    return { body, replayed: meta.replayed };
  }

  // A success response we cannot read: on a mutation the effect may have landed (reconcile), on a read retry.
  const unreadable = operation => MUTATING_OPERATIONS.has(operation)
    ? new ProviderUncertainError({ provider, operation, providerCode: 'UNREADABLE_RESPONSE' })
    : new ProviderUnavailableError({ provider, operation, providerCode: 'UNREADABLE_RESPONSE' });

  async function retrieve(intentId, signal) {
    if (typeof intentId !== 'string' || !OBJECT_ID.test(intentId)) return null;
    const { body } = await call('lookup', { path: '/v1/payment_intents/' + encodeURIComponent(intentId), query: { expand: ['latest_charge'] }, signal });
    if (body === null) return null;
    if (!isIntent(body)) throw unreadable('lookup');
    return body;
  }

  // Every intent recorded for a booking, newest first. providerRef (when the caller has it) is authoritative.
  // https://docs.stripe.com/api/payment_intents/search: "Don't use search in read-after-write flows where strict
  // consistency is necessary. Under normal operating conditions, data is searchable in less than a minute."
  async function intentsFor(bookingId, providerRef, signal) {
    const found = new Map();
    const add = intent => { if (isIntent(intent) && belongsTo(intent, bookingId)) found.set(intent.id, intent); };
    if (providerRef !== undefined) {
      add(await retrieve(providerRef, signal));
    } else {
      for (const id of memo.get(bookingId) ?? []) add(await retrieve(id, signal));
      const { body } = await call('lookup', { path: '/v1/payment_intents/search', signal,
        query: { query: "metadata['djl_booking_id']:'" + bookingId + "'", limit: 20, expand: ['data.latest_charge'] } });
      if (body !== null && !Array.isArray(body?.data)) throw unreadable('lookup');
      for (const intent of body?.data ?? []) if (!found.has(intent?.id)) add(intent);
    }
    for (const id of found.keys()) remember(bookingId, id);
    return [...found.values()].sort((a, b) => (b.created ?? 0) - (a.created ?? 0) || (a.id < b.id ? 1 : -1));
  }

  // The booking's current payment: the newest intent that ever reached a port status. A newer one still
  // processing means the answer is not known yet (retry).
  async function currentIntent(bookingId, providerRef, signal, operation) {
    const intents = await intentsFor(bookingId, providerRef, signal);
    for (const intent of intents) {
      if (intent.status === 'processing') throw new ProviderUnavailableError({ provider, operation, providerCode: 'PAYMENT_PROCESSING' });
      if (PORT_STATUS[intent.status]) return intent;
    }
    return null;
  }

  function capturedOrFailure(intent, bookingId, operation) {
    if (intent.status === 'succeeded') return toPortIntent(intent, bookingId);
    // An uncaptured authorization that passes capture_before is cancelled by Stripe; a voided one is cancelled by us.
    // https://docs.stripe.com/payments/place-a-hold-on-a-payment-method
    if (intent.status === 'canceled') {
      throw new ProviderRejectedError('AUTHORIZATION_EXPIRED', { provider, operation,
        providerCode: intent.cancellation_reason === 'automatic' ? 'AUTHORIZATION_LAPSED' : 'AUTHORIZATION_VOIDED' });
    }
    if (intent.status === 'requires_action') throw new ProviderRejectedError('PAYMENT_ACTION_REQUIRED', { provider, operation });
    if (intent.status === 'processing') throw new ProviderUncertainError({ provider, operation, providerCode: 'PAYMENT_PROCESSING' });
    return undefined;
  }

  async function findRefund(intentId, refundId, signal) {
    let startingAfter;
    for (let page = 0; page < REFUND_PAGES; page += 1) {
      // A top-level list is immediately consistent (https://docs.stripe.com/api-v2-overview, "Consistency guarantees
      // for lists"); newest first. https://docs.stripe.com/api/refunds/list
      const { body } = await call('lookup', { path: '/v1/refunds', signal,
        query: { payment_intent: intentId, limit: 100, ...(startingAfter ? { starting_after: startingAfter } : {}) } });
      if (body === null) return null;
      if (!Array.isArray(body?.data)) throw unreadable('lookup');
      const match = body.data.find(refund => refund?.metadata?.djl_refund_id === refundId);
      if (match) {
        if (!isRefund(match)) throw unreadable('lookup');
        return match;
      }
      if (!body.has_more || !body.data.length) return null;
      startingAfter = body.data.at(-1).id;
    }
    throw new ProviderUnavailableError({ provider, operation: 'lookup', providerCode: 'REFUND_LIST_TOO_LONG' });
  }

  // Returning this port object allows the worker to mark a refund settled.
  // A pending refund is already submitted. Keep looking up that same refund
  // rather than returning null (which would authorize a new POST).
  // https://docs.stripe.com/api/refunds/object
  function portRefund(refund, { refundId, bookingId, amountMinor, currency }, operation, intent) {
    if (refund.metadata?.djl_refund_id !== refundId || refund.metadata?.djl_booking_id !== bookingId ||
        refund.payment_intent !== intent.id || upper(refund.currency) !== upper(intent.currency) ||
        (amountMinor !== undefined && (refund.amount !== amountMinor || upper(refund.currency) !== currency))) {
      throw new ProviderRejectedError('IDEMPOTENCY_CONFLICT', { provider, operation });
    }
    if (refund.status === 'failed' || refund.status === 'canceled') {
      throw new ProviderRejectedError('REFUND_REJECTED', { provider, operation, providerCode: 'REFUND_' + refund.status.toUpperCase() });
    }
    if (refund.status !== 'succeeded') {
      throw new ProviderUncertainError({ provider, operation, providerCode: 'REFUND_UNCONFIRMED' });
    }
    return { refundId, bookingId, amountMinor: refund.amount, currency: upper(refund.currency) };
  }

  return assertPort('PaymentProvider', {
    id: provider,
    capabilities: () => [...STRIPE_CAPABILITIES],

    // Read-only: retrieves the PaymentMethod or ConfirmationToken and never creates an intent or holds funds. Stripe
    // has no read-only decline or 3-D Secure check, so those surface at authorize (PAYMENT_DECLINED, action_required).
    // https://docs.stripe.com/api/payment_methods/retrieve, https://docs.stripe.com/api/confirmation_tokens/object
    async verifyPaymentMethod({ paymentMethodRef, amountMinor, currency, bookingId } = {}, { now = clock(), signal } = {}) {
      const booking = requireId(bookingId, 'verify');
      requireMoney(amountMinor, currency, 'verify');
      const method = methodReference(paymentMethodRef, 'verify');
      if (method.kind === 'payment_method') {
        const { body } = await call('verify', { path: '/v1/payment_methods/' + encodeURIComponent(method.id), signal });
        if (!body || body.object !== 'payment_method' || typeof body.type !== 'string') throw unreadable('verify');
        return { status: body.type === 'card' ? 'usable' : 'declined' };
      }
      const { body } = await call('verify', { path: '/v1/confirmation_tokens/' + encodeURIComponent(method.id), signal });
      if (!body || body.object !== 'confirmation_token') throw unreadable('verify');
      // "if unused, it expires after 12 hours"; payment_intent/setup_intent are set once it was used.
      // https://docs.stripe.com/payments/finalize-payments-on-the-server
      // A token this booking's own intent used is the resubmission after a 3-D Secure step-up the traveler completed
      // (stripe.handleNextAction): authorize then replays that intent under the same idempotency key. A token used
      // by anything else is refused.
      if (body.payment_intent || body.setup_intent) {
        const used = typeof body.payment_intent === 'string' && !body.setup_intent ? await retrieve(body.payment_intent, signal) : null;
        if (!used || !belongsTo(used, booking)) throw invalid('verify', 'TOKEN_USED');
        return { status: body.payment_method_preview?.type === 'card' ? 'usable' : 'declined' };
      }
      if (Number.isSafeInteger(body.expires_at) && body.expires_at * 1000 <= now.getTime()) throw invalid('verify', 'TOKEN_EXPIRED');
      return { status: body.payment_method_preview?.type === 'card' ? 'usable' : 'declined' };
    },

    // Creates and confirms a manual-capture PaymentIntent for the exact amount. Idempotency-Key = idempotencyKey
    // (the booking id, or the worker's release key). A replayed response is the stored first response, so the
    // intent is read again to return its current state (a 3-D Secure step the traveler finished since, a void).
    async authorize({ bookingId, amountMinor, currency, paymentMethodRef, idempotencyKey = bookingId } = {}, { signal } = {}) {
      const booking = requireId(bookingId, 'authorize');
      requireMoney(amountMinor, currency, 'authorize');
      const method = methodReference(paymentMethodRef, 'authorize');
      if (typeof idempotencyKey !== 'string' || !IDEMPOTENCY_KEY.test(idempotencyKey)) throw invalid('authorize');
      const form = {
        amount: amountMinor, currency: currency.toLowerCase(), capture_method: 'manual', confirm: true,
        allowed_payment_method_types: ['card'],
        metadata: { djl_booking_id: booking, djl_authorization_key: idempotencyKey },
        expand: ['latest_charge'],
        // pm_: Stripe.js or the mobile SDK handles a 3-D Secure next action with the client secret.
        // ctoken_: the token carries use_stripe_sdk and return_url itself.
        // https://docs.stripe.com/api/payment_intents/create (use_stripe_sdk, confirmation_token)
        ...(method.kind === 'payment_method' ? { payment_method: method.id, use_stripe_sdk: true } : { confirmation_token: method.id }),
      };
      const { body, replayed } = await call('authorize', { method: 'POST', path: '/v1/payment_intents', form, idempotencyKey, signal });
      if (!isIntent(body)) throw unreadable('authorize');
      remember(booking, body.id);
      const intent = replayed ? (await retrieve(body.id, signal)) ?? body : body;
      if (!belongsTo(intent, booking) || intent.amount !== amountMinor || upper(intent.currency) !== currency) {
        throw new ProviderRejectedError('IDEMPOTENCY_CONFLICT', { provider, operation: 'authorize' });
      }
      if (intent.status === 'processing') throw new ProviderUncertainError({ provider, operation: 'authorize', providerCode: 'PAYMENT_PROCESSING' });
      const result = toPortIntent(intent, booking);
      if (!result) throw new ProviderRejectedError('PAYMENT_DECLINED', { provider, operation: 'authorize', providerCode: 'REQUIRES_PAYMENT_METHOD' });
      // The payer's client completes the step with this secret (Stripe.js or the mobile SDK handleNextAction), then the
      // same booking is resubmitted. Only authorize hands it out, only for action_required; it is never stored or logged.
      if (result.status === 'action_required' && typeof intent.client_secret === 'string' && CLIENT_SECRET.test(intent.client_secret)) {
        result.clientSecret = intent.client_secret;
      }
      return result;
    },

    // Idempotency-Key capture-<bookingId>. A capture after capture_before is refused here, without a request.
    async capture({ bookingId, providerRef } = {}, { now = clock(), signal } = {}) {
      const booking = requireId(bookingId, 'capture');
      const intent = await currentIntent(booking, providerRef, signal, 'capture');
      // Not visible yet (search freshness) or never authorized: nothing was captured, so retrying is safe.
      if (!intent) throw new ProviderUnavailableError({ provider, operation: 'capture', providerCode: 'PAYMENT_NOT_VISIBLE' });
      const settled = capturedOrFailure(intent, booking, 'capture');
      if (settled) return settled;
      const expiresAt = captureBefore(intent);
      if (expiresAt && expiresAt.getTime() <= now.getTime()) {
        throw new ProviderRejectedError('AUTHORIZATION_EXPIRED', { provider, operation: 'capture', providerCode: 'CAPTURE_WINDOW_CLOSED' });
      }
      let body;
      try {
        ({ body } = await call('capture', { method: 'POST', path: '/v1/payment_intents/' + encodeURIComponent(intent.id) + '/capture',
          form: { expand: ['latest_charge'] }, idempotencyKey: 'capture-' + booking, signal }));
      } catch (error) {
        // "The PaymentIntent's state was incompatible": it changed under us; answer from its current state.
        if (error?.providerCode !== 'PAYMENT_INTENT_UNEXPECTED_STATE') throw error;
        const fresh = await retrieve(intent.id, signal);
        const result = fresh && capturedOrFailure(fresh, booking, 'capture');
        if (result) return result;
        throw error;
      }
      if (!isIntent(body)) throw unreadable('capture');
      const result = capturedOrFailure(body, booking, 'capture');
      if (!result) throw new ProviderUncertainError({ provider, operation: 'capture', providerCode: 'CAPTURE_NOT_CONFIRMED' });
      return result;
    },

    // Idempotency-Key void-<bookingId>:<providerRef> of the intent being cancelled (read by lookup first), so voiding
    // a release re-authorization is never answered with the replay of the first void. A captured payment is never
    // voided (null); an intent already cancelled is returned as it is. https://docs.stripe.com/api/payment_intents/cancel
    async void({ bookingId, providerRef } = {}, { signal } = {}) {
      const booking = requireId(bookingId, 'void');
      const intent = await currentIntent(booking, providerRef, signal, 'void');
      if (!intent || intent.status === 'succeeded') return null;
      if (intent.status === 'canceled') return toPortIntent(intent, booking);
      let body;
      try {
        ({ body } = await call('void', { method: 'POST', path: '/v1/payment_intents/' + encodeURIComponent(intent.id) + '/cancel',
          idempotencyKey: voidIdempotencyKey(booking, intent.id), signal }));
      } catch (error) {
        if (error?.providerCode !== 'PAYMENT_INTENT_UNEXPECTED_STATE') throw error;
        const fresh = await retrieve(intent.id, signal);
        if (fresh?.status === 'succeeded') return null;
        if (fresh?.status === 'canceled') return toPortIntent(fresh, booking);
        throw error;
      }
      if (!isIntent(body)) throw unreadable('void');
      if (body.status !== 'canceled') throw new ProviderUncertainError({ provider, operation: 'void', providerCode: 'VOID_NOT_CONFIRMED' });
      return toPortIntent(body, booking);
    },

    // Idempotency-Key = refundId, metadata djl_refund_id. Before posting, the intent's refunds are listed: a refund
    // already made under this id is returned (or IDEMPOTENCY_CONFLICT when its binding differs), so a re-post after a
    // lost response never refunds twice, even once Stripe has dropped the idempotency key. Refunds go only to the
    // original payment method. https://docs.stripe.com/api/refunds/create
    async refund({ refundId, bookingId, amountMinor, currency, beneficiary } = {}, { signal } = {}) {
      const refund = requireId(refundId, 'refund');
      const booking = requireId(bookingId, 'refund');
      requireMoney(amountMinor, currency, 'refund');
      if (beneficiary !== 'original_tender') throw invalid('refund');
      const binding = { refundId: refund, bookingId: booking, amountMinor, currency };
      const intents = await intentsFor(booking, undefined, signal);
      const intent = intents.find(candidate => candidate.status === 'succeeded');
      if (!intent) throw new ProviderRejectedError('REFUND_REJECTED', { provider, operation: 'refund', providerCode: 'NOT_CAPTURED' });
      if (upper(intent.currency) !== currency) throw new ProviderRejectedError('REFUND_REJECTED', { provider, operation: 'refund', providerCode: 'CURRENCY_MISMATCH' });
      const existing = await findRefund(intent.id, refund, signal);
      if (existing) return portRefund(existing, binding, 'refund', intent);
      const { body } = await call('refund', { method: 'POST', path: '/v1/refunds', idempotencyKey: refund, signal,
        form: { payment_intent: intent.id, amount: amountMinor, metadata: { djl_refund_id: refund, djl_booking_id: booking } } });
      if (!isRefund(body)) throw unreadable('refund');
      return portRefund(body, binding, 'refund', intent);
    },

    async lookup({ bookingId, providerRef } = {}, { signal } = {}) {
      const booking = requireId(bookingId, 'lookup');
      const intent = await currentIntent(booking, providerRef, signal, 'lookup');
      return intent ? toPortIntent(intent, booking) : null;
    },

    // Refunds are not searchable by metadata; they are listed per PaymentIntent, so the booking id is needed to find
    // one. Without it the answer is null, which the refund worker treats as "post it": refund() then finds the
    // earlier refund by listing, so nothing is refunded twice. The order worker passes the booking id.
    async lookupRefund({ refundId, bookingId } = {}, { signal } = {}) {
      const refund = requireId(refundId, 'lookup');
      if (bookingId === undefined) return null;
      const booking = requireId(bookingId, 'lookup');
      for (const intent of await intentsFor(booking, undefined, signal)) {
        if (intent.status !== 'succeeded') continue;
        const found = await findRefund(intent.id, refund, signal);
        if (found) return portRefund(found, { refundId: refund, bookingId: booking }, 'lookup', intent);
      }
      return null;
    },

    verifyWebhook(raw, headers) {
      return verifyStripeSignature({ secret: webhookSecret, raw, header: headerValue(headers, 'stripe-signature'), now: clock() });
    },

    /** Runs only after verifyWebhook returned true (routes/webhooks.mjs). */
    parseWebhook(raw) {
      return parseStripeWebhook(raw, { mode });
    },
  });
}

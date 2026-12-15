// Provider ports: the only shapes domain services may depend on. Mock and live adapters implement
// the same port, are checked with assertPort at registration, and must pass the reusable contract
// harness in tests/contract/ports. The key provider port is the exception: its one contract lives in
// integrations/keys/port.mjs (assertKeyProvider, KEY_PROVIDER_PORT), re-exported below and documented by the
// KeyService typedef. All money is integer minor units with an ISO 4217 currency.
// All shapes use camelCase. Idempotency keys are the DJL booking or refund id (a released risk hold authorizes under a
// key derived from the booking id and the release decision version).
import { PRODUCT_KINDS, unknownCapabilities } from './capabilities.mjs';

export { KEY_PROVIDER_PORT, assertKeyProvider } from './keys/port.mjs';

/**
 * @typedef {'hotel'|'flight'|'car'} ProductKind
 * @typedef {{signal?: AbortSignal, now?: Date}} CallContext
 *
 * @typedef {object} NormalizedOffer
 * @property {string} id               Provider-independent offer reference.
 * @property {ProductKind} kind
 * @property {string} title
 * @property {string} currency         ISO 4217, upper case.
 * @property {number} baseMinor        Integer minor units.
 * @property {number} taxMinor         Integer minor units.
 * @property {number} totalMinor       baseMinor + taxMinor; the amount charged now.
 * @property {number} [propertyFeeMinor] Paid later at the property; never part of totalMinor.
 * @property {string[]} capabilities   Canonical travel capabilities for this offer.
 * @property {string} terms            Traveler-facing terms.
 * @property {Record<string, unknown>} details Kind-specific, supplier-independent details.
 *
 * @typedef {object} SupplierOrder
 * @property {string} bookingId        DJL booking id (the idempotency key).
 * @property {string} providerRef      Supplier order reference.
 * @property {'accepted'|'pending'|'cancelled'|'rejected'} status
 * @property {string} [reference]      The supplier's confirmation the traveler quotes (airline record locator, hotel or
 *   rental confirmation), when the supplier sends one. Printable ASCII, at most 64 characters.
 * @property {Array<{type:'e_ticket'|'voucher', reference:string}>} [documents]  Issued documents (e-ticket numbers,
 *   vouchers), when the supplier sends them. The order worker saves both when the order is accepted (contract v1.2.6).
 *
 * @typedef {object} CreateOrderRequest
 * @property {string} bookingId
 * @property {NormalizedOffer} offer
 * @property {Array<{title?:string, givenName:string, familyName:string, gender?:string, bornOn?:string}>} [travelers]
 *   Sent when the offer declared details.travelerRequirements ({travelers, fields, contact, minimumAge?}); one entry per
 *   passenger (a stay: the lead guest) with the declared fields. Adapters that need nothing ignore it.
 * @property {{email?:string, phoneNumber?:string}} [contact]  The booking contact (phoneNumber in E.164).
 *
 * @typedef {object} TravelSupplier
 * @property {(criteria: object, context?: CallContext) => Promise<object[]>} [carRates] Read-only, no purchase capability.
 * @property {string} id
 * @property {ProductKind[]} kinds
 * @property {(kind: ProductKind) => string[]} capabilities
 * @property {(kind: ProductKind, criteria: object, context?: CallContext) => Promise<NormalizedOffer[]>} search
 * @property {(offerRef: string, criteria?: object, context?: CallContext) => Promise<NormalizedOffer>} getOffer
 * @property {(offer: NormalizedOffer, context?: CallContext) => Promise<NormalizedOffer>} reprice
 * @property {(request: CreateOrderRequest, context?: CallContext) => Promise<SupplierOrder>} create  Idempotent by bookingId.
 * @property {(ref: {bookingId: string, providerRef?: string}, context?: CallContext) => Promise<SupplierOrder|null>} lookup
 * @property {(ref: {bookingId: string, providerRef?: string}, context?: CallContext) => Promise<SupplierOrder>} cancel  Idempotent.
 * @property {(offer: NormalizedOffer, context?: CallContext) => Promise<{feeMinor:number, currency:string, deadline:Date}>} [quoteCancellation]
 * @property {(raw: Buffer|string, headers: Record<string, string|undefined>) => boolean} [verifyWebhook]
 * @property {(raw: Buffer|string, headers: Record<string, string|undefined>) => WebhookEvent|null} [parseWebhook]
 * @property {(context?: CallContext) => Promise<{ok:boolean}>} [health]
 *
 * @typedef {object} WebhookEvent       A verified provider callback translated to the DJL inbox envelope.
 * @property {string} id               The provider's event id (dedupe key; 3-80 characters of [A-Za-z0-9_-]).
 * @property {string} bookingId        The DJL booking id the event concerns (the reference DJL sent the provider).
 * @property {string} kind             travel: booking_updated; payments: payment_updated or refund_updated.
 * @property {string} occurredAt       ISO instant the provider created the event (stable across redeliveries).
 *   parseWebhook runs only after verifyWebhook returned true. It returns null for an event DJL does not act on (the
 *   callback is acknowledged and dropped) and never throws for a well-signed body.
 *
 * @typedef {object} PaymentIntent
 * @property {string} bookingId
 * @property {string} providerRef
 * @property {number} amountMinor
 * @property {string} currency
 * @property {'authorized'|'action_required'|'captured'|'voided'} status
 * @property {Date} [expiresAt]
 * @property {string} [clientSecret]  authorize only, with status action_required, when the payer's client completes the
 *   step itself (Stripe: the PaymentIntent client_secret for handleNextAction). The domain hands it to that client in the
 *   402 PAYMENT_STEP_UP_REQUIRED envelope and never stores or logs it.
 *
 * @typedef {object} PaymentRefund
 * @property {string} refundId
 * @property {string} bookingId
 * @property {number} amountMinor
 * @property {string} currency
 *
 * @typedef {object} PaymentMethodCheck
 * @property {'usable'|'action_required'|'declined'} status  usable: the method can be authorized for this amount;
 *   action_required: the traveler must complete a verification step (3DS) first; declined: the method is refused.
 * @property {string} [methodRef]      Provider reference to authorize later in place of the checked reference
 *   (a reusable method the provider issued). When absent, the checked reference is used.
 *
 * @typedef {object} PaymentProvider
 * @property {string} id
 * @property {() => string[]} capabilities
 * @property {(request: {bookingId:string, amountMinor:number, currency:string, paymentMethodRef?:string, idempotencyKey?:string}, context?: CallContext) => Promise<PaymentIntent>} authorize
 *   Idempotent by idempotencyKey (default: bookingId); a changed amount is rejected. The order worker sends a fresh key,
 *   derived from the booking id and the release decision version, only for a released risk hold whose checkout
 *   authorization was voided; the provider then authorizes the same bound amount again.
 * @property {(request: {paymentMethodRef:string, amountMinor:number, currency:string, bookingId:string}, context?: CallContext) => Promise<PaymentMethodCheck>} [verifyPaymentMethod]
 *   Checks, without authorizing or holding funds, that a payment method can pay this amount for this booking.
 *   Optional on the port so registration (assertPort) stays compatible, but checkout requires it: a purchase is
 *   refused (PROVIDER_UNAVAILABLE) by an adapter without it. A malformed or unknown reference is INVALID_INPUT.
 *   Read-only and safe to repeat; an authorization later is still made with authorize.
 * @property {(ref: {bookingId:string, providerRef?:string}, context?: CallContext) => Promise<PaymentIntent>} capture
 *   providerRef, when the caller has it, names the processor payment directly (no lookup by DJL reference).
 * @property {(ref: {bookingId:string, providerRef?:string}, context?: CallContext) => Promise<PaymentIntent|null>} void
 * @property {(request: {refundId:string, bookingId:string, amountMinor:number, currency:string, beneficiary:'original_tender'}, context?: CallContext) => Promise<PaymentRefund>} refund  Idempotent by refundId; a changed binding is rejected.
 * @property {(ref: {bookingId:string, providerRef?:string}, context?: CallContext) => Promise<PaymentIntent|null>} lookup
 * @property {(ref: {refundId:string, bookingId?:string}, context?: CallContext) => Promise<PaymentRefund|null>} [lookupRefund]
 *   bookingId lets a processor that lists refunds per payment find the refund; without it such an adapter returns null.
 * @property {(raw: Buffer|string, headers: Record<string, string|undefined>) => boolean} verifyWebhook
 * @property {(raw: Buffer|string, headers: Record<string, string|undefined>) => WebhookEvent|null} [parseWebhook]
 * @property {(context?: CallContext) => Promise<{ok:boolean}>} [health]
 *
 * @typedef {{nonce: string, tag: string, ciphertext: string}} KeyBox  A wrapped data key; base64 strings.
 *
 * The key provider port (integrations/keys/port.mjs). Checked with assertKeyProvider, not assertPort. Every method
 * is synchronous; an adapter for a remote KMS loads or caches what it needs in init() before serving. Failures are
 * errors with {status, code}: KEY_CONTEXT_INVALID, KEY_UNAVAILABLE, KEY_PROVIDER_UNCONFIGURED or MOCK_DISABLED.
 * @typedef {object} KeyService
 * @property {string} name             Short lower-case adapter name, for example 'env-local'.
 * @property {() => string} activeVersion  Key-encryption key version for new envelopes ('v1', 'v2', ...).
 * @property {(request: {version: string, dataKey: Buffer, context: string}) => KeyBox} wrap
 *   Wraps a fresh per-field data key; context is an opaque binding string checked again on unwrap.
 * @property {(request: {version: string, box: KeyBox, context: string}) => Buffer} unwrap
 *   Returns the data key; the caller zeroes the buffer after use.
 * @property {() => {ok: boolean, code?: string}} status  Readiness without exposing key material.
 * @property {() => Promise<void>} [init]
 */

/** Port definitions: required and optional methods, plus the capability vocabulary each declares. */
export const PORTS = Object.freeze({
  TravelSupplier: Object.freeze({
    vocabulary: 'travel',
    required: Object.freeze(['capabilities', 'search', 'getOffer', 'reprice', 'create', 'lookup', 'cancel']),
    optional: Object.freeze(['quoteCancellation', 'verifyWebhook', 'parseWebhook', 'health', 'carRates']),
  }),
  PaymentProvider: Object.freeze({
    vocabulary: 'payments',
    required: Object.freeze(['capabilities', 'authorize', 'capture', 'void', 'refund', 'lookup', 'verifyWebhook']),
    optional: Object.freeze(['lookupRefund', 'verifyPaymentMethod', 'parseWebhook', 'health']),
  }),
  // KeyService is not listed: its contract is KEY_PROVIDER_PORT (integrations/keys/port.mjs), checked by
  // assertKeyProvider. A second, divergent list here is what decision 35 removed.
});

export class PortContractError extends TypeError {
  constructor(port, problems) {
    super(port + ' adapter does not satisfy its port: ' + problems.join('; '));
    this.name = 'PortContractError';
    this.port = port;
    this.problems = problems;
  }
}

function declaredCapabilities(port, impl, problems) {
  if (port !== 'TravelSupplier') return [impl.capabilities()];
  if (!Array.isArray(impl.kinds) || !impl.kinds.length) {
    problems.push('kinds must be a non-empty array');
    return [];
  }
  const unknownKinds = impl.kinds.filter(kind => !PRODUCT_KINDS.includes(kind));
  if (unknownKinds.length) problems.push('unknown kinds: ' + unknownKinds.join(', '));
  return impl.kinds.filter(kind => PRODUCT_KINDS.includes(kind)).map(kind => impl.capabilities(kind));
}

/**
 * Verify an adapter implements a port: id, every required method, optional methods are functions
 * when present, and declared capabilities are canonical. Returns the adapter; throws PortContractError.
 * @template T
 * @param {keyof typeof PORTS} port
 * @param {T} impl
 * @returns {T}
 */
export function assertPort(port, impl) {
  const definition = PORTS[port];
  if (!definition) throw new TypeError('Unknown port.');
  if (!impl || typeof impl !== 'object') throw new PortContractError(port, ['adapter must be an object']);
  const problems = [];
  if (typeof impl.id !== 'string' || !/^[a-z][a-z0-9-]{1,39}$/.test(impl.id)) problems.push('id must be a lower-case identifier');
  for (const name of definition.required) if (typeof impl[name] !== 'function') problems.push('missing method ' + name);
  for (const name of definition.optional) {
    if (impl[name] !== undefined && typeof impl[name] !== 'function') problems.push(name + ' must be a function');
  }
  if (typeof impl.capabilities === 'function') {
    try {
      for (const list of declaredCapabilities(port, impl, problems)) {
        const unknown = unknownCapabilities(definition.vocabulary, list);
        if (unknown.length) problems.push('non-canonical capabilities: ' + [...new Set(unknown)].join(', '));
      }
    } catch {
      problems.push('capabilities() threw');
    }
  }
  if (port === 'TravelSupplier' && Array.isArray(impl.kinds) && typeof impl.capabilities === 'function' && !problems.length) {
    const cancelQuote = impl.kinds.some(kind => impl.capabilities(kind).includes('cancel_quote'));
    if (cancelQuote && typeof impl.quoteCancellation !== 'function') problems.push('cancel_quote declared without quoteCancellation');
    const webhooks = impl.kinds.some(kind => impl.capabilities(kind).includes('webhooks'));
    if (webhooks && typeof impl.verifyWebhook !== 'function') problems.push('webhooks declared without verifyWebhook');
  }
  if (problems.length) throw new PortContractError(port, problems);
  return impl;
}

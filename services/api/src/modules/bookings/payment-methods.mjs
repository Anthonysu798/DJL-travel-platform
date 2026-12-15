// Which payment method references checkout takes, per configured payments provider, and what the clients need to
// collect one. Card data never reaches DJL: a client SDK turns it into a provider reference, and only that reference
// is sent (POST /v1/bookings paymentToken).
//
//   mock    the synthetic tok_mock_* fixtures (web select, mobile test payment options). The shape check below is
//           today's; the mock adapter refuses anything that is not a fixture (INVALID_PAYMENT_TOKEN), so a Stripe
//           reference never pays in mock mode.
//   stripe  a ConfirmationToken (ctoken_, web Payment Element) or a PaymentMethod (pm_, mobile CardField) only. A mock
//           token, a legacy card token (tok_, card_) or anything else is refused before any provider call.
import { createHash, createHmac } from 'node:crypto';
import { LIVE_PROVIDERS, providerMode } from '../../config/providers.mjs';
import { matchesKeyPattern } from '../../config/provider-credentials.mjs';

const STRIPE_REFERENCE = /^(?:pm|ctoken)_[A-Za-z0-9_]{1,250}$/;

/**
 * @typedef {{provider: string, accepts: (reference: string) => boolean, resumesStepUp: boolean}} PaymentMethodPolicy
 *   accepts: whether checkout takes the (already shape-checked) reference in this mode.
 *   resumesStepUp: a 3-D Secure step-up is completed by the payer's client on the provider's own intent, then the same
 *   purchase is resubmitted under the same Idempotency-Key. The booking id is then derived from the traveler and the
 *   purchase key (stepUpBookingId), so the resubmission reaches the same intent instead of creating another.
 */

/**
 * @param {object} config result of loadConfig()
 * @returns {PaymentMethodPolicy}
 */
export function paymentMethodPolicy(config) {
  const id = config?.providers?.payments;
  if (id === 'stripe') return Object.freeze({ provider: 'stripe', accepts: reference => STRIPE_REFERENCE.test(reference), resumesStepUp: true });
  return Object.freeze({ provider: typeof id === 'string' && id ? id : 'mock', accepts: () => true, resumesStepUp: false });
}

/**
 * The booking id a resumable step-up purchase uses: a version 4 shaped UUID from an HMAC of the traveler and the
 * stored purchase key under the idempotency secret. The same traveler and key always get the same id (the resubmission
 * after a step-up finds its intent); another traveler or key never does, and nobody without the secret can predict it.
 * @param {Buffer|string} secret
 * @param {string} ownerId
 * @param {string} storedKey HMAC of the Idempotency-Key, as stored on the booking
 */
export function stepUpBookingId(secret, ownerId, storedKey) {
  const bytes = createHmac('sha256', secret).update('step-up-booking:' + JSON.stringify([ownerId, storedKey])).digest().subarray(0, 16);
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  const hex = bytes.toString('hex');
  return [hex.slice(0, 8), hex.slice(8, 12), hex.slice(12, 16), hex.slice(16, 20), hex.slice(20)].join('-');
}

/**
 * The idempotency key of a resumable authorization: the booking id and a digest of the payment method reference. The
 * same card under the same purchase key replays the same intent (the step-up resumes); another card after a decline
 * or an abandoned step-up gets its own key, so Stripe never refuses it as a reused key with other parameters. At most
 * 54 characters, inside the payment ledger's key shape.
 */
export function methodAuthorizationKey(bookingId, reference) {
  return bookingId + ':' + createHash('sha256').update('authorization-method:' + reference).digest('hex').slice(0, 16);
}

// The first attempt and an uncertain-outcome replay must select the same key,
// including after a process restart before processor search can see the hold.
export function checkoutAuthorizationKey(policy, bookingId, reference) {
  return policy.resumesStepUp ? methodAuthorizationKey(bookingId, reference) : undefined;
}

const CLIENT_SECRET = /^pi_[A-Za-z0-9]{1,200}_secret_[A-Za-z0-9]{1,200}$/;

/** A PaymentIntent client_secret the step-up error may carry to the payer's client (Error.error.clientSecret). */
export function isStepUpClientSecret(value) {
  return typeof value === 'string' && CLIENT_SECRET.test(value);
}

/**
 * GET /v1/payment-config: what the traveler clients need to take a payment in this deployment. Never a secret.
 *   {provider: 'mock'}                                  today's mock choices
 *   {provider: 'stripe', publishableKey: 'pk_test_...'}  Stripe card entry (pk_live_ in live mode)
 * A publishable key that does not belong to the mode is never served (the config loader already refuses it at boot);
 * the provider is then reported as 'unavailable' and the clients take no payment.
 * @param {object} config
 */
export function paymentClientConfig(config) {
  const id = config?.providers?.payments;
  if (id === undefined || id === 'mock') return { provider: 'mock' };
  if (id === 'stripe') {
    const mode = providerMode(config?.environment, 'payments', id);
    const rule = LIVE_PROVIDERS.payments.stripe.keyPatterns.DJL_STRIPE_PUBLISHABLE_KEY;
    const key = config?.providerSettings?.payments?.DJL_STRIPE_PUBLISHABLE_KEY;
    const pattern = mode === 'live' ? rule.live : mode === 'sandbox' ? rule.test : undefined;
    if (pattern && matchesKeyPattern(pattern, key) && /^pk_(?:test|live)_[A-Za-z0-9_]{1,250}$/.test(key)) {
      return { provider: 'stripe', publishableKey: key };
    }
  }
  return { provider: 'unavailable' };
}

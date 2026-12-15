// The one place domain code obtains travel suppliers and payment providers. Adapters come from the
// provider registry (integrations/registry.mjs), which fails closed: a configuration without an
// explicit local environment never gets the synthetic adapters. Resolution is lazy, so a service can be
// built before its first provider call and a refused configuration surfaces as a provider error on use.
//
// Provider failures arrive in the shared taxonomy (integrations/errors.mjs). domainError() turns them
// into the platform's documented error codes, so persisted event codes, outbox safe codes and API errors
// stay the same whichever adapter is configured.
import { ServiceError } from '../errors.mjs';
import { ProviderError } from '../integrations/errors.mjs';
import { paymentsProvider, travelProvider } from '../integrations/registry.mjs';

/**
 * @param {object} config result of loadConfig()/mockConfig()
 * @param {import('pg').Pool} database
 * @param {{travel?: import('../integrations/ports.mjs').TravelSupplier, payments?: import('../integrations/ports.mjs').PaymentProvider,
 *   liveAdapters?: object}} [overrides]
 *   adapters to use instead of the registry (tests and composition roots); liveAdapters: registry factories to
 *   resolve sandbox and live ids with (tests register a stub provider this way)
 * @returns {{readonly travel: import('../integrations/ports.mjs').TravelSupplier, readonly payments: import('../integrations/ports.mjs').PaymentProvider}}
 */
export function domainProviders(config, database, overrides = {}) {
  let travel = overrides.travel;
  let payments = overrides.payments;
  const dependencies = { db: database, ...(overrides.liveAdapters ? { liveAdapters: overrides.liveAdapters } : {}) };
  return Object.freeze({
    get travel() {
      travel ??= travelProvider(config, dependencies);
      return travel;
    },
    get payments() {
      payments ??= paymentsProvider(config, dependencies);
      return payments;
    },
  });
}

/**
 * True when the travel port runs a sandbox or live supplier rather than the synthetic one. Catalog browsing, offer
 * ids and the synthetic transport fixtures depend on it; booking, servicing and the workers never do (they always go
 * through the port).
 * @param {object} config
 */
export function externalTravel(config) {
  const id = config?.providers?.travel;
  return typeof id === 'string' && id !== '' && id !== 'mock';
}

// Taxonomy codes that have a long-standing platform code. Anything else keeps its taxonomy code, whose
// status and message are already safe to show (ProviderError extends ServiceError).
const TRAVEL_CODES = Object.freeze({
  OUTCOME_UNKNOWN: ['SUPPLIER_OUTCOME_UNKNOWN', 503, 'The supplier result is pending confirmation.'],
  SUPPLIER_REJECTED: ['SUPPLIER_UNAVAILABLE', 409, 'The supplier cannot fulfill this booking.'],
});
const PAYMENT_CODES = Object.freeze({
  PAYMENT_DECLINED: ['PAYMENT_DECLINED', 402, 'Payment was declined. You can try again.'],
  PAYMENT_ACTION_REQUIRED: ['PAYMENT_STEP_UP_REQUIRED', 402, 'Complete the mock payment verification and retry.'],
  REFUND_REJECTED: ['INVALID_REFUND', 409, 'The refund cannot be issued as requested.'],
});

/**
 * Resolve a provider failure to the platform error the domain records and returns.
 * - A platform error the adapter raised itself (a ServiceError cause with the code the taxonomy kept as
 *   providerCode, as the synthetic adapters do) is returned unchanged: same code, status, message, details.
 * - Otherwise the taxonomy code maps to its platform code for that port (OUTCOME_UNKNOWN on a travel call
 *   is SUPPLIER_OUTCOME_UNKNOWN, a supplier refusal is SUPPLIER_UNAVAILABLE, a decline is PAYMENT_DECLINED).
 * - Any other error is returned as is.
 * The result keeps the taxonomy disposition so callers can tell reconcile from definitive outcomes.
 * @param {unknown} error
 * @param {'travel'|'payments'} port
 * @returns {unknown}
 */
export function domainError(error, port) {
  if (!(error instanceof ProviderError)) return error;
  const cause = error.cause;
  if (cause instanceof ServiceError && !(cause instanceof ProviderError) && cause.code === error.providerCode) {
    return withDisposition(new ServiceError(cause.code, cause.status, cause.message, cause.details), error.disposition);
  }
  const mapped = (port === 'travel' ? TRAVEL_CODES : PAYMENT_CODES)[error.code];
  if (!mapped) return error;
  return withDisposition(new ServiceError(...mapped), error.disposition);
}

function withDisposition(error, disposition) {
  Object.defineProperty(error, 'disposition', { value: disposition, enumerable: false });
  return error;
}

/**
 * Run one provider call and rethrow any failure as its platform error.
 * @template T
 * @param {'travel'|'payments'} port
 * @param {() => Promise<T>} run
 * @returns {Promise<T>}
 */
export async function providerCall(port, run) {
  try {
    return await run();
  } catch (error) {
    throw domainError(error, port);
  }
}

/**
 * The one refund lookup both the order worker (bookingProviderCalls) and the reconciliation drift pass
 * (workers/operations.mjs lookupDrift) make: by DJL refund id and its booking id. The booking id lets a processor that
 * lists refunds per payment (Stripe) find the refund; an adapter without lookupRefund reads as no posted refund.
 * @param {import('../integrations/ports.mjs').PaymentProvider} payments
 * @param {string} refundId
 * @param {string} [bookingId]
 * @returns {Promise<import('../integrations/ports.mjs').PaymentRefund|null>}
 */
export async function lookupPostedRefund(payments, refundId, bookingId) {
  if (typeof payments.lookupRefund !== 'function') return null;
  return payments.lookupRefund({ refundId, ...(bookingId === undefined ? {} : { bookingId }) });
}

/**
 * The provider calls the order worker makes for a stored booking or refund row, in the port shapes and keyed by
 * the DJL booking or refund id (the idempotency keys). Every failure is resolved to its platform error, so the
 * codes the worker records do not depend on the adapter.
 * @param {ReturnType<typeof domainProviders>} providers
 */
export function bookingProviderCalls(providers) {
  const supplier = run => providerCall('travel', () => run(providers.travel));
  const payment = run => providerCall('payments', () => run(providers.payments));
  const binding = (bookingId, providerRef) => providerRef ? { bookingId, providerRef } : { bookingId };
  return {
    lookupOrder: bookingId => supplier(travel => travel.lookup({ bookingId })),
    // `details` ({travelers, contact}) are the supplier's traveler details stored for the booking (contract v1.2.6);
    // absent for suppliers that need none, and the synthetic supplier ignores them.
    createOrder: (booking, now, details) => supplier(travel => travel.create({ bookingId: booking.id, offer: booking.offer,
      ...(details ? { travelers: details.travelers, contact: details.contact } : {}) }, { now })),
    cancelOrder: bookingId => supplier(travel => travel.cancel({ bookingId })),
    lookupIntent: (bookingId, ref) => payment(payments => payments.lookup(binding(bookingId, ref))),
    // Always bound to the payment method the provider verified for this booking (checkout, or the stored method a
    // released hold kept); the payment port refuses an authorization without one.
    // A released risk hold supplies a release key. A checkout retry repeats the original card key or booking id.
    authorize: (booking, paymentMethodRef, now, idempotencyKey) => payment(payments => payments.authorize(
      { bookingId: booking.id, amountMinor: booking.total_minor, currency: booking.currency, paymentMethodRef,
        ...(idempotencyKey === undefined ? {} : { idempotencyKey }) }, { now })),
    capture: (bookingId, now, ref) => payment(payments => payments.capture(binding(bookingId, ref), { now })),
    void: (bookingId, ref) => payment(payments => payments.void(binding(bookingId, ref))),
    // lookupRefund is optional on the port; without it the refund is posted again, which is idempotent by refundId.
    lookupRefund: (refundId, bookingId) => payment(payments => lookupPostedRefund(payments, refundId, bookingId)),
    refund: refund => payment(payments => payments.refund({
      refundId: refund.id, bookingId: refund.booking_id, amountMinor: refund.amount_minor, currency: refund.currency,
      beneficiary: refund.beneficiary,
    })),
  };
}

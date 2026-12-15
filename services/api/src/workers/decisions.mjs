import { kindModule } from '../integrations/travel/kinds/index.mjs';

// Pure decisions for the order and inbox workers. No I/O: the workers gather state, ask here what to do,
// then perform the side effects inside their existing transactions. Supplier orders, payment intents and
// refunds arrive in the provider port shapes (camelCase, integrations/ports.mjs); provider failures arrive as
// platform errors (modules/providers.mjs domainError) that keep the taxonomy disposition.

export const maxAttempts = 5;
export const retryDelays = Object.freeze([1500, 3000, 6000, 12000]);

/** Only a pending, risk-allowed booking is fulfilled; any other state completes the job untouched. */
export function fulfillable(booking) {
  return booking.status === 'pending' && booking.risk_state === 'allow';
}

/**
 * After reading the supplier order and the quote expiry. An expired quote with no supplier order is
 * never issued; an existing order is reconciled even after expiry.
 * @returns {{action: 'compensate', code: string, safeCode: string} | {action: 'proceed'}}
 */
export function decideQuoteExpiry({ existingOrder, quoteExpired }) {
  if (!existingOrder && quoteExpired) return { action: 'compensate', code: 'QUOTE_EXPIRED_BEFORE_ISSUE', safeCode: 'QUOTE_EXPIRED' };
  return { action: 'proceed' };
}

/**
 * After a payment authorization exists (a PaymentIntent). A voided or lapsed authorization cannot be captured,
 * so any accepted supplier order is cancelled first and the booking is compensated. An authorization that
 * still needs the traveler's verification cannot be completed by the worker either.
 * An authorization that is not bound to the booking's exact amount and currency (a lookup can return one the worker
 * did not make, such as a checkout authorization whose outcome was unknown) is never issued or captured: 'retry'
 * makes the worker fail the job with PAYMENT_BINDING_CHANGED, so it is retried and then left for operator review.
 * Nothing is voided, cancelled or captured on that path.
 * A voided authorization of a released risk hold that still has its stored verified method (and no supplier order) is
 * 'reauthorize': the worker authorizes the bound amount again under releaseAuthorizationKey(booking.id, releaseVersion).
 * @param {{intent: object, existingOrder?: object|null, now: Date, booking: {id?: string, total_minor: number, currency: string},
 *   releaseVersion?: number|null, storedMethod?: boolean}} input
 * @returns {{action: 'proceed'} | {action: 'reauthorize', idempotencyKey: string}
 *   | {action: 'compensate', code: 'AUTHORIZATION_EXPIRED'|'PAYMENT_STEP_UP_REQUIRED',
 *   safeCode: 'AUTHORIZATION_EXPIRED'|'PAYMENT_STEP_UP_REQUIRED', cancelSupplier: boolean}
 *   | {action: 'retry', code: 'PAYMENT_BINDING_CHANGED', status: 409}}
 */
export function decideAuthorization({ intent, existingOrder, now, booking, releaseVersion, storedMethod = false }) {
  const cancelSupplier = existingOrder?.status === 'accepted';
  // A released risk hold whose checkout authorization was voided when risk tightened at checkout (a velocity race) is
  // authorized again with its stored verified method, under a fresh key for this release decision. Only once: the
  // worker forgets the method after that authorization, so a voided result then compensates like any other.
  if (intent.status === 'voided' && !existingOrder && storedMethod && booking?.id && Number.isSafeInteger(releaseVersion) && releaseVersion > 0) {
    return { action: 'reauthorize', idempotencyKey: releaseAuthorizationKey(booking.id, releaseVersion) };
  }
  if (intent.status === 'action_required') {
    return { action: 'compensate', code: 'PAYMENT_STEP_UP_REQUIRED', safeCode: 'PAYMENT_STEP_UP_REQUIRED', cancelSupplier };
  }
  const lapsed = intent.status === 'voided' || (intent.status === 'authorized' && intent.expiresAt instanceof Date && intent.expiresAt <= now);
  if (lapsed) return { action: 'compensate', code: 'AUTHORIZATION_EXPIRED', safeCode: 'AUTHORIZATION_EXPIRED', cancelSupplier };
  if (!authorizationBound(intent, booking)) return { action: 'retry', code: 'PAYMENT_BINDING_CHANGED', status: 409 };
  return { action: 'proceed' };
}

/**
 * The provider idempotency key under which the order worker authorizes a released risk hold: derived from the booking id
 * and the release decision version (the booking version the release wrote), so it never replays a checkout
 * authorization voided at checkout, and a retry of the same release reuses it. Checkout and an unknown checkout outcome
 * keep the booking id itself, so a checkout authorization that did land is found instead of duplicated.
 */
export function releaseAuthorizationKey(bookingId, releaseVersion) {
  if (typeof bookingId !== 'string' || !bookingId || !Number.isSafeInteger(releaseVersion) || releaseVersion < 1) {
    throw new TypeError('A release authorization key needs the booking id and the release decision version.');
  }
  return bookingId + ':release:' + releaseVersion;
}

/** An authorization matches the booking's exact amount and currency. Without a booking nothing is bound (fails closed). */
export function authorizationBound(intent, booking) {
  return !!booking && Number.isSafeInteger(booking.total_minor) && typeof booking.currency === 'string' &&
    intent?.amountMinor === booking.total_minor && intent?.currency === booking.currency;
}

/**
 * A provider refusal while authorizing a booking the traveler is no longer present for (a released risk hold).
 * A definitive decline compensates at once; anything else is retried like other provider failures.
 * @returns {'compensate'|'rethrow'}
 */
export function classifyAuthorizationFailure(error) {
  return error?.code === 'PAYMENT_DECLINED' ? 'compensate' : 'rethrow';
}

/**
 * Classifies a supplier create failure.
 * 'mark_unknown': record the uncertain outcome and retry (reconciliation decides later).
 * 'compensate': the supplier refused; release or refund the payment.
 * 'rethrow': anything else propagates unchanged.
 */
export function classifySupplierFailure(error) {
  if (error?.code === 'SUPPLIER_OUTCOME_UNKNOWN') return 'mark_unknown';
  if (error?.code === 'SUPPLIER_UNAVAILABLE') return 'compensate';
  // Inventory changed before order placement. Never use the code alone
  // as proof that an uncertain request failed.
  if (error?.disposition === 'definitive' && ['PRICE_CHANGED', 'SOLD_OUT'].includes(error.code)) {
    return 'compensate';
  }
  return 'rethrow';
}

/**
 * What a supplier order (SupplierOrder) means for issuing the booking: an accepted order is issued, a pending
 * one is an unknown outcome to reconcile, and anything else (cancelled, rejected, missing) cannot be issued.
 * @returns {'accepted'|'pending'|'refused'}
 */
export function supplierOrderOutcome(order) {
  if (order?.status === 'accepted') return 'accepted';
  return order?.status === 'pending' ? 'pending' : 'refused';
}

/** The state a captured payment moves the booking to, by kind (unknown kinds fail closed). */
export function fulfilledTransition(booking, reconciled) {
  return {
    states: { status: kindModule(booking.kind).fulfilledStatus, supplier: 'accepted', payment: 'captured' },
    event: reconciled ? 'SUPPLIER_RECONCILED' : 'BOOKING_FULFILLED',
  };
}

/**
 * How to unwind a booking that cannot be issued: refund a captured payment, void an open authorization,
 * and move the booking to recovery.
 */
export function compensationPlan({ booking, intent, code }) {
  const captured = intent?.status === 'captured';
  const unpaid = code === 'PAYMENT_DECLINED' ? 'declined' : 'not_started';
  return {
    refund: captured,
    voidAuthorization: !captured && !!intent,
    states: {
      status: 'recovery_required', payment: captured ? 'captured' : intent ? 'voided' : unpaid,
      supplier: ['SUPPLIER_UNAVAILABLE', 'PRICE_CHANGED', 'SOLD_OUT'].includes(code)
        ? 'unavailable' : booking.supplier_state,
    },
  };
}

/** Remaining amount a compensation refund may reserve. */
export function compensationAmount(totalMinor, reservedMinor) {
  return Math.max(0, totalMinor - reservedMinor);
}

/**
 * Supplier cancellation for a traveler-accepted cancellation.
 * @returns {{transition: boolean, cancelSupplier: boolean, enqueueRefund: boolean}}
 */
export function decideCancel({ booking, existingOrder, refundId }) {
  const pending = booking.status === 'cancellation_pending';
  return {
    transition: pending,
    cancelSupplier: pending && existingOrder?.status !== 'cancelled',
    enqueueRefund: pending && !!refundId,
  };
}

/** Delay before a refund follows a supplier cancellation. */
export const refundAfterCancelMs = 1400;

/**
 * Refund job step after reading the refund row and any provider record.
 * @returns {{action: 'complete'} | {action: 'verify_approval'} | {action: 'post'}}
 */
export function decideRefund({ refund, posted }) {
  if (!refund || refund.status === 'settled') return { action: 'complete' };
  if (!posted && refund.source === 'staff') return { action: 'verify_approval' };
  return { action: 'post' };
}

/** A provider refund (PaymentRefund) must match the booking, amount and currency it was approved for. */
export function refundBindingMatches({ posted, booking, refund }) {
  return posted?.refundId === refund.id && posted.bookingId === booking.id && posted.amountMinor === refund.amount_minor &&
    posted.currency === refund.currency;
}

export function paymentStateAfterRefund(settledMinor, totalMinor) {
  return settledMinor === totalMinor ? 'refunded' : 'captured';
}

/**
 * Retry policy for a failed job. The fifth failure moves the job to review for an operator.
 * @param {number} previousAttempts attempts recorded before this failure
 */
export function retryDecision(previousAttempts) {
  const attempts = previousAttempts + 1;
  const review = attempts >= maxAttempts;
  return { attempts, review, status: review ? 'review' : 'pending', delayMs: review ? 0 : retryDelays[attempts - 1] };
}

/** A provider callback only asks the matching pending job to reconcile sooner. */
export function reconcileTarget(event) {
  return { bookingId: event.booking_id, jobKind: event.kind === 'refund_updated' ? 'refund' : 'fulfill' };
}

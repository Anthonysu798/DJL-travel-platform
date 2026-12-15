// The driver-free helper (same behaviour as db.mjs transaction()), so the worker can be unit tested with a pool double.
import { transaction } from '../modules/transaction.mjs';
import { ServiceError } from '../errors.mjs';
import { offerExpiryMs } from '../integrations/travel/shared/time.mjs';
import {
  PAYMENT_METHOD_FIELD, enqueue, forgetPaymentMethod, forgetTravelerDetails, getBooking, refundedTotal, transition, verifiedPaymentMethod,
} from '../modules/bookings/store.mjs';
import { recordSupplierReferences, supplierReferencesOf } from '../modules/bookings/supplier-references.mjs';
import { checkoutAuthorizationKey, paymentMethodPolicy } from '../modules/bookings/payment-methods.mjs';
import { storedTravelerDetails } from '../modules/bookings/traveler-details.mjs';
import { bookingProviderCalls, domainProviders } from '../modules/providers.mjs';
import { reserveRefund } from '../modules/servicing/service.mjs';
import {
  authorizationBound, classifyAuthorizationFailure, classifySupplierFailure, compensationAmount, compensationPlan, decideAuthorization, decideCancel,
  decideQuoteExpiry, decideRefund, fulfillable, fulfilledTransition, paymentStateAfterRefund, refundAfterCancelMs, refundBindingMatches,
  releaseAuthorizationKey, retryDecision, supplierOrderOutcome,
} from './decisions.mjs';

export { maxAttempts, retryDelays } from './decisions.mjs';

async function complete(connection, job, now, safeCode = null) {
  await connection.query(
    "UPDATE travel_outbox SET status='done',safe_code=$2,run_after=$3 WHERE id=$1", [job.id, safeCode, now]);
}

async function operationalEvent(connection, job, code, now) {
  await connection.query(
    'INSERT INTO travel_operational_events(operation_id,booking_id,event_code,created_at) VALUES($1,$2,$3,$4)',
    [job.id, job.booking_id, code, now]);
}

// A successful transport call is not evidence of a completed mutation.
// Validate provider records before changing any local state. Failure leaves
// the outbox job pending for lookup, then audited operator review.
function checkIntent(intent, booking, reference = booking.stripe_intent_ref) {
  if (!intent || !['authorized','captured','voided','action_required'].includes(intent.status)) {
    throw new ServiceError('PAYMENT_OUTCOME_UNKNOWN', 503);
  }
  if (intent.bookingId !== booking.id || !authorizationBound(intent, booking) ||
      (reference && intent.providerRef !== reference) ||
      (intent.status !== 'action_required' && !validReference(intent.providerRef))) {
    throw new ServiceError('PAYMENT_BINDING_CHANGED', 409);
  }
}

const validReference = value => typeof value === 'string' && value.trim().length > 0;

function checkOrder(order, booking) {
  if (!order || order.bookingId !== booking.id || !supplierReferencesOf(order).orderRef ||
      (booking.supplier_order_ref && booking.supplier_order_ref !== order.providerRef) ||
      !['accepted', 'pending', 'cancelled', 'rejected'].includes(order.status)) {
    throw new ServiceError('SUPPLIER_OUTCOME_UNKNOWN', 503);
  }
}

async function cancelOrder(ports, booking, existing) {
  if (existing?.status !== 'accepted') throw new ServiceError('SUPPLIER_OUTCOME_UNKNOWN', 503);
  const result = await ports.cancelOrder(booking.id);
  checkOrder(result, booking);
  if (result.status !== 'cancelled' || result.providerRef !== existing.providerRef) {
    throw new ServiceError('SUPPLIER_OUTCOME_UNKNOWN', 503);
  }
}

async function compensate(connection, booking, intent, ports, code, now) {
  // A booking that will not be issued never needs its stored payment method or the supplier's traveler details again.
  await forgetPaymentMethod(connection, booking.id);
  await forgetTravelerDetails(connection, booking.id);
  const plan = compensationPlan({ booking, intent, code });
  if (plan.refund) {
    const amountMinor = compensationAmount(booking.total_minor, await refundedTotal(connection, booking.id, true));
    if (amountMinor > 0) {
      const refund = await reserveRefund(connection, { booking, amountMinor, source: 'compensation', now });
      await enqueue(connection, booking.id, 'refund', now, refund.id);
    }
  } else if (plan.voidAuthorization && intent.status !== 'voided') {
    const result = await ports.void(booking.id, booking.stripe_intent_ref);
    checkIntent(result, booking, intent.providerRef);
    if (result.status !== 'voided') throw new ServiceError('PAYMENT_OUTCOME_UNKNOWN', 503);
  }
  await transition(connection, booking, plan.states, code, now);
}

// A payment that cannot be captured: cancel any accepted supplier order first, then compensate.
async function unwindUnpaid(connection, booking, job, ports, { intent, cancelSupplier, existing, code, safeCode }, now) {
  if (cancelSupplier) {
    await cancelOrder(ports, booking, existing);
    const event = code === 'AUTHORIZATION_EXPIRED' ? 'EXPIRED_PAYMENT_CANCELLED' : 'UNPAID_SUPPLIER_CANCELLED';
    booking = await transition(connection, booking, { supplier: 'cancelled' }, event, now);
  }
  await compensate(connection, booking, intent, ports, code, now);
  await complete(connection, job, now, safeCode);
}

// The release decision version of a released risk hold, or null for any other booking. The release (held -> pending,
// RISK_RELEASED) is the last change before fulfilment, and nothing changes the booking before the worker's authorization
// succeeds, so the booking's version here is the version the release decision wrote.
async function releaseVersionOf(connection, booking) {
  const { rowCount } = await connection.query(
    "SELECT 1 FROM travel_booking_history WHERE booking_id=$1 AND event_code='RISK_RELEASED' LIMIT 1", [booking.id]);
  return rowCount ? booking.version : null;
}

async function fulfill(connection, booking, job, ports, security, now, policy) {
  if (!fulfillable(booking)) {
    await complete(connection, job, now);
    return;
  }

  // Reconcile existing upstream state before attempting another external mutation. A risk-allowed purchase was
  // authorized at checkout (or its authorization outcome is unknown and is looked up here by booking id); a
  // released risk hold is authorized here, only with the payment method the provider verified at checkout.
  let intent = await ports.lookupIntent(booking.id, booking.stripe_intent_ref);
  // An authorized intent is never replaced on a transient miss. Reconcile the same reference.
  if (!intent && booking.stripe_intent_ref) throw new ServiceError('PAYMENT_OUTCOME_UNKNOWN', 503);
  if (intent) checkIntent(intent, booking);
  const existing = await ports.lookupOrder(booking.id);
  if (existing) checkOrder(existing, booking);
  if (existing?.status === 'pending' || (booking.supplier_state === 'accepted' && existing?.status === 'rejected')) {
    throw new ServiceError('SUPPLIER_OUTCOME_UNKNOWN', 503);
  }
  // If creation may already have landed, a transient lookup miss cannot
  // justify a second order, even if the original quote has since expired.
  if (!existing && (['unknown','accepted'].includes(booking.supplier_state) || intent?.status === 'captured')) {
    throw new ServiceError('SUPPLIER_OUTCOME_UNKNOWN', 503);
  }
  // Resolve the kind's outcome before any external mutation: an unregistered kind fails closed here
  // (UNSUPPORTED_KIND, retried then reviewed) instead of after a supplier order and payment capture.
  const fulfilled = fulfilledTransition(booking, !!existing);
  const { rows: [quote] } = await connection.query('SELECT expires_at FROM travel_quotes WHERE id=$1', [booking.quote_id]);
  const expiry = decideQuoteExpiry({ existingOrder: existing,
    quoteExpired: quote.expires_at <= now || offerExpiryMs(booking.offer.details?.expiresAt) <= +now });
  if (expiry.action === 'compensate') {
    await compensate(connection, booking, intent, ports, expiry.code, now);
    await complete(connection, job, now, expiry.safeCode);
    return;
  }
  // A released risk hold is authorized under a key for its release decision; an unknown checkout outcome under the
  // same checkout key, so a checkout authorization that did land is found, not duplicated.
  const releaseVersion = await releaseVersionOf(connection, booking);
  const authorizeStored = async idempotencyKey => {
    const paymentMethod = await verifiedPaymentMethod(security, booking);
    if (!paymentMethod) {
      // No method was verified usable for this booking (or it was already used): never authorize it.
      await unwindUnpaid(connection, booking, job, ports, { intent: null, existing, cancelSupplier: existing?.status === 'accepted',
        code: 'PAYMENT_METHOD_UNVERIFIED', safeCode: 'PAYMENT_METHOD_UNVERIFIED' }, now);
      return null;
    }
    let authorized;
    try {
      const key = idempotencyKey ?? checkoutAuthorizationKey(policy, booking.id, paymentMethod);
      authorized = await ports.authorize(booking, paymentMethod, now, key);
    } catch (error) {
      if (classifyAuthorizationFailure(error) !== 'compensate') throw error;
      await unwindUnpaid(connection, booking, job, ports,
        { intent: null, existing, cancelSupplier: existing?.status === 'accepted', code: error.code, safeCode: error.code }, now);
      return null;
    }
    checkIntent(authorized, booking);
    await forgetPaymentMethod(connection, booking.id);
    return authorized;
  };
  if (!intent) {
    intent = await authorizeStored(releaseVersion === null ? undefined : releaseAuthorizationKey(booking.id, releaseVersion));
    if (!intent) return;
  }
  // The intent may come from a lookup (a checkout authorization whose outcome was unknown is reconciled here) or from
  // the worker's own authorization; decideAuthorization also refuses one not bound to this booking's amount and currency.
  let authorization = decideAuthorization({ intent, existingOrder: existing, now, booking, releaseVersion,
    storedMethod: !!booking.traveler_fields?.[PAYMENT_METHOD_FIELD] });
  if (authorization.action === 'reauthorize') {
    // A velocity race: risk allowed the purchase, checkout authorized it, then the re-check under the owner lock held it
    // and the checkout authorization was voided. On release the stored verified method is authorized again for the same
    // bound amount under a fresh key; the outcome is then decided without the release (a voided result compensates).
    intent = await authorizeStored(authorization.idempotencyKey);
    if (!intent) return;
    authorization = decideAuthorization({ intent, existingOrder: existing, now, booking });
  }
  if (authorization.action === 'compensate') {
    await unwindUnpaid(connection, booking, job, ports, { intent, existing, ...authorization }, now);
    return;
  }
  // Retried, then left for review; nothing is voided, cancelled or captured.
  if (authorization.action === 'retry') throw new ServiceError(authorization.code, authorization.status);

  let order;
  try {
    // The traveler details the supplier needs (contract v1.2.6), decrypted only for this call and never logged.
    order = existing ?? await ports.createOrder(booking, now, await storedTravelerDetails(security, booking));
    checkOrder(order, booking);
    const outcome = supplierOrderOutcome(order);
    if (outcome === 'pending') throw new ServiceError('SUPPLIER_OUTCOME_UNKNOWN', 503);
    if (outcome !== 'accepted') throw new ServiceError('SUPPLIER_UNAVAILABLE', 409);
  } catch (error) {
    const failure = classifySupplierFailure(error);
    if (failure === 'mark_unknown') {
      await transition(connection, booking, { supplier: 'unknown', payment: intent.status }, error.code, now);
      throw error;
    }
    if (failure === 'rethrow') throw error;
    await compensate(connection, booking, intent, ports, error.code, now);
    await operationalEvent(connection, job, error.code, now);
    await complete(connection, job, now, error.code);
    return;
  }

  // A previous capture may have settled before the response was lost.
  // Lookup is authoritative and avoids submitting another capture.
  if (intent.status !== 'captured') {
    try {
      const captured = await ports.capture(booking.id, now, booking.stripe_intent_ref);
      checkIntent(captured, booking, intent.providerRef);
      if (captured.status !== 'captured') throw new ServiceError('PAYMENT_OUTCOME_UNKNOWN', 503);
    } catch (error) {
      // The supplier has accepted. Preserve that fact, withhold the ticket
      // and reconcile the payment before trying any further mutation.
      if (booking.supplier_state !== 'accepted') {
        await transition(connection, booking, {supplier:'accepted', payment:'authorized'}, 'CAPTURE_PENDING', now);
      }
      // Bind later lookups and compensation to this exact order. Never
      // publish the confirmation code or documents until capture succeeds.
      if (!booking.supplier_order_ref) {
        await recordSupplierReferences(connection, booking.id, {providerRef:order.providerRef}, now);
      }
      throw error instanceof ServiceError ? error : new ServiceError('PAYMENT_OUTCOME_UNKNOWN', 503);
    }
  }
  await transition(connection, booking, fulfilled.states, fulfilled.event, now);
  await recordSupplierReferences(connection, booking.id, order, now);
  await forgetPaymentMethod(connection, booking.id);
  await forgetTravelerDetails(connection, booking.id);
  await complete(connection, job, now);
}

async function cancel(connection, booking, job, ports, now) {
  if (booking.status === 'cancellation_pending') {
    const existing = await ports.lookupOrder(booking.id);
    checkOrder(existing, booking);
    const plan = decideCancel({ booking, existingOrder: existing, refundId: job.refund_id });
    if (plan.cancelSupplier) await cancelOrder(ports, booking, existing);
    await transition(connection, booking, { status: 'cancelled', supplier: 'cancelled' }, 'SUPPLIER_CANCELLED', now);
    if (plan.enqueueRefund) {
      await enqueue(connection, booking.id, 'refund', new Date(now.getTime() + refundAfterCancelMs), job.refund_id);
    }
  }
  await complete(connection, job, now);
}

async function refundPayment(connection, booking, job, ports, security, now) {
  const { rows: [refund] } = await connection.query('SELECT * FROM travel_refunds WHERE id=$1 FOR UPDATE', [job.refund_id]);
  if (decideRefund({ refund, posted: undefined }).action === 'complete') {
    await complete(connection, job, now);
    return;
  }

  const existing = await ports.lookupRefund(refund.id, refund.booking_id);
  if (decideRefund({ refund, posted: existing }).action === 'verify_approval') {
    const current = await security.validateRefundAuthority?.(connection, {
      requestId: refund.external_request_id, requestVersion: refund.approval_request_version, bookingId: booking.id, version: refund.approval_booking_version,
      amountMinor: refund.amount_minor, currency: refund.currency, beneficiary: refund.beneficiary, now,
    });
    if (!current) {
      await connection.query("UPDATE travel_refunds SET status='rejected' WHERE id=$1", [refund.id]);
      await transition(connection, booking, {}, 'REFUND_APPROVAL_REVOKED', now);
      await operationalEvent(connection, job, 'REFUND_APPROVAL_REVOKED', now);
      await complete(connection, job, now, 'REFUND_APPROVAL_REVOKED');
      return;
    }
  }
  const posted = existing ?? await ports.refund(refund);
  if (!refundBindingMatches({ posted, booking, refund })) throw new ServiceError('REFUND_BINDING_CHANGED', 409);
  await connection.query("UPDATE travel_refunds SET status='settled' WHERE id=$1", [refund.id]);
  const settled = await refundedTotal(connection, booking.id);
  await transition(connection, booking, { payment: paymentStateAfterRefund(settled, booking.total_minor) }, 'REFUND_SETTLED', now);
  await complete(connection, job, now);
}

const handlers = {
  fulfill: (connection, booking, job, deps, now) => fulfill(connection, booking, job, deps.ports(), deps.security, now, deps.policy),
  cancel: (connection, booking, job, deps, now) => cancel(connection, booking, job, deps.ports(), now),
  refund: (connection, booking, job, deps, now) => refundPayment(connection, booking, job, deps.ports(), deps.security, now),
};

/**
 * The worker's provider calls: the shared booking calls (authorize is bound to the payment method the provider verified
 * at checkout). Kept as a named export for callers that composed it before the shared call took the method.
 * @param {ReturnType<typeof domainProviders>} providers
 */
export function orderProviderCalls(providers) {
  return bookingProviderCalls(providers);
}

/**
 * The order outbox worker: fulfilment, supplier cancellation and refunds.
 * Suppliers and payments come from the provider registry for `config`, resolved on the first job that needs them;
 * `travel`/`payments` replace the registry adapters. Every caller passes its loaded config: there is no fallback to
 * this process's environment, so a worker can never pick adapters for a configuration its caller did not choose.
 * @param {import('pg').Pool} database
 * @param {object} security
 * @param {{logger?: {warn: Function}, config: object, travel?: object, payments?: object}} options
 */
export function orderWorker(database, security, { logger = console, config, travel, payments } = {}) {
  if (!config || typeof config !== 'object') throw new TypeError('orderWorker needs the caller\'s loaded config.');
  let ports;
  const deps = {
    security,
    policy: paymentMethodPolicy(config),
    ports: () => (ports ??= orderProviderCalls(domainProviders(config, database, { travel, payments }))),
  };

  async function runOnce(now = new Date()) {
    const result = await transaction(database, async connection => {
      const { rows: [job] } = await connection.query(
        `SELECT * FROM travel_outbox WHERE status='pending' AND run_after<=$1
         ORDER BY run_after,id LIMIT 1 FOR UPDATE SKIP LOCKED`, [now]);
      if (!job) return { processed: false };
      const booking = await getBooking(connection, job.booking_id, null, true);
      try {
        if (Object.hasOwn(handlers, job.kind)) await handlers[job.kind](connection, booking, job, deps, now);
        return { processed: true };
      } catch (error) {
        // Unknown database failures roll back the transaction and are retried by the scheduler.
        if (!(error instanceof ServiceError)) throw error;
        const retry = retryDecision(job.attempts);
        const runAfter = new Date(now.getTime() + retry.delayMs);
        await connection.query(
          'UPDATE travel_outbox SET attempts=$2,status=$3,run_after=$4,safe_code=$5 WHERE id=$1',
          [job.id, retry.attempts, retry.status, runAfter, error.code]);
        if (!retry.review) return { processed: true };
        if (job.kind === 'refund') {
          await connection.query(
            "UPDATE travel_refunds SET status='review' WHERE id=$1 AND status='pending'", [job.refund_id]);
        }
        // A fulfilment left for an operator is no longer authorized automatically, so the payment method kept for it
        // (a released hold, or a checkout authorization whose outcome was unknown) is dropped now, not only on
        // compensation. A redrive then reconciles any authorization by lookup; without one it never authorizes again
        // (PAYMENT_METHOD_UNVERIFIED).
        if (job.kind === 'fulfill') await forgetPaymentMethod(connection, job.booking_id);
        await operationalEvent(connection, job, 'WORKER_RETRY_EXHAUSTED', now);
        await security.writeAudit(connection, {
          actorId: 'local_worker', role: 'service', action: 'operation_review', objectId: job.id,
          reasonCode: error.code, outcome: 'review', now,
        });
        return { processed: true, alert: { code: 'WORKER_RETRY_EXHAUSTED', operationId: job.id, kind: job.kind, attempts: retry.attempts } };
      }
    });
    if (result.alert) logger.warn(JSON.stringify(result.alert));
    return result.processed;
  }

  async function redrive(operationId, now = new Date()) {
    return transaction(database, async connection => {
      const { rows: [job] } = await connection.query(
        "SELECT * FROM travel_outbox WHERE id=$1 AND status='review' FOR UPDATE", [operationId]);
      if (!job) throw new ServiceError('NOT_FOUND', 404);
      if (job.kind === 'refund') {
        await connection.query("UPDATE travel_refunds SET status='pending' WHERE id=$1 AND status='review'", [job.refund_id]);
      }
      await connection.query(
        "UPDATE travel_outbox SET status='pending', attempts=0, run_after=$2, safe_code=NULL WHERE id=$1", [job.id, now]);
      await operationalEvent(connection, job, 'OPERATION_REDRIVEN', now);
      await security.writeAudit(connection, {
        actorId: 'local_operator', role: 'service', action: 'operation_redrive', objectId: job.id,
        reasonCode: 'synthetic_recovery', outcome: 'allow', now,
      });
      return { operationId: job.id, status: 'pending' };
    });
  }

  return { runOnce, redrive };
}

import { randomUUID } from 'node:crypto';
import { transaction } from '../transaction.mjs';
import { ServiceError, unavailable } from '../../errors.mjs';
import { providerCall } from '../providers.mjs';
import { enqueue, getBooking, refundedTotal, requireId, transition } from '../bookings/store.mjs';
import { cancellationStatus, cancellationTier, lateFeeOf, validCancellationTerms } from '../../integrations/travel/shared/cancellation.mjs';

const serviceable = booking => ['confirmed', 'ticketed'].includes(booking.status) &&
  ['captured', 'refunded'].includes(booking.payment_state);

function ensureServicing(booking) {
  if (!serviceable(booking)) {
    throw new ServiceError('TRIP_NOT_SERVICEABLE', 409, 'This trip cannot be serviced in its current state.');
  }
}

// One tier rule for trips, offers and quotes (integrations/travel/shared/cancellation.mjs).
export { cancellationTier, cancellationTiers } from '../../integrations/travel/shared/cancellation.mjs';

// Codes that mean "this booking cannot be cancelled now", as opposed to "the terms are unknown right now".
const notCancellableCodes = new Set(['NOT_CANCELLABLE', 'CANCELLATION_DEADLINE', 'NOT_SUPPORTED']);

export async function reserveRefund(connection, { booking, amountMinor, source, cancellationQuoteId, requestId, requestVersion, now }) {
  const reserved = await refundedTotal(connection, booking.id, true);
  if (!Number.isInteger(amountMinor) || amountMinor <= 0 || amountMinor + reserved > booking.total_minor) {
    throw new ServiceError('REFUND_LIMIT', 409, 'The amount exceeds the remaining refundable balance.');
  }
  const { rows: [refund] } = await connection.query(
    `INSERT INTO travel_refunds
     (id,booking_id,cancellation_quote_id,source,status,amount_minor,currency,beneficiary,external_request_id,created_at,approval_booking_version,approval_request_version)
     VALUES($1,$2,$3,$4,'pending',$5,$6,'original_tender',$7,$8,$9,$10) RETURNING *`,
    [randomUUID(), booking.id, cancellationQuoteId ?? null, source, amountMinor, booking.currency,
      requestId ?? null, now, source === 'staff' ? booking.version : null, requestVersion ?? null]);
  return refund;
}

/**
 * @param {import('pg').Pool} database
 * @param {object} security
 * @param {ReturnType<typeof import('../bookings/service.mjs').bookingsService>} bookings
 * @param {{travel?: import('../../integrations/ports.mjs').TravelSupplier, now?: () => Date}} [adapters] defaults to the supplier the
 *   bookings service resolved through the provider registry
 */
export function servicingService(database, security, bookings, adapters = {}) {
  const supplier = () => adapters.travel ?? bookings.providers.travel;
  // The request may have waited on a booking lock or the supplier. Never
  // accept a now-expired tier or move the decision time backwards.
  const currentTime = started => {
    const at = adapters.now?.() ?? started;
    return at > started ? at : started;
  };
  // Cancellation terms come from the supplier for the booked offer, in force at `now` (cars have a late tier).
  // `signal` bounds the supplier call (the trip view gives it a short deadline).
  async function cancellationTerms(booking, now, signal) {
    const { offer, currency } = booking;
    const travel = supplier();
    if (typeof travel.quoteCancellation !== 'function') {
      throw new ServiceError('NOT_SUPPORTED', 409, 'This action is not supported for this product.');
    }
    const terms = await providerCall('travel', () => travel.quoteCancellation(offer, signal ? { now, signal } : { now }));
    if (offer.currency !== currency || !validCancellationTerms(terms, currency)) {
      throw new ServiceError('PROVIDER_UNAVAILABLE', 503, 'The provider is temporarily unavailable.');
    }
    return terms;
  }

  return {
    async quote(ownerId, bookingId, started) {
      return transaction(database, async connection => {
        const booking = await getBooking(connection, bookingId, ownerId, true);
        ensureServicing(booking);
        const requested = currentTime(started);
        const terms = await cancellationTerms(booking, requested);
        const remaining = booking.total_minor - await refundedTotal(connection, booking.id, true);
        const now = currentTime(requested);
        if (terms.deadline <= now) throw new ServiceError('CANCELLATION_DEADLINE', 409, 'The cancellation deadline has passed.');
        const feeMinor = Math.min(remaining, terms.feeMinor);
        const refundMinor = remaining - feeMinor;
        const expiresAt = new Date(Math.min(terms.deadline.getTime(), now.getTime() + 5 * 60_000));
        const id = randomUUID();
        await connection.query(
          `INSERT INTO travel_cancellation_quotes(id,booking_id,booking_version,fee_minor,refund_minor,currency,deadline,expires_at)
           VALUES($1,$2,$3,$4,$5,$6,$7,$8)`,
          [id, booking.id, booking.version, feeMinor, refundMinor, booking.currency, terms.deadline, expiresAt]);
        const lateFeeMinor = lateFeeOf(booking.offer);
        return { id, tripId: booking.id, currency: booking.currency, feeMinor, refundMinor,
          expiresAt: expiresAt.toISOString(), tier: cancellationTier(booking.offer, terms, now),
          deadlineAt: terms.deadline.toISOString(), ...(lateFeeMinor === undefined ? {} : { lateFeeMinor }) };
      });
    },
    /**
     * The trip's cancellation tier at `now` for the trip view: {tier, feeMinor?, deadlineAt?, lateFeeMinor?}.
     * Read-only (no quote is stored). Returns undefined when the supplier terms cannot be read right now, so a
     * trip view never fails because of the supplier. `signal` (optional) aborts the supplier call.
     */
    async cancellationStatus(ownerId, bookingId, now, { signal } = {}) {
      const booking = await getBooking(database, bookingId, ownerId);
      if (!serviceable(booking) || !booking.offer?.capabilities?.includes('cancel')) return cancellationStatus(booking.offer, null, now);
      let terms;
      try {
        terms = await cancellationTerms(booking, currentTime(now), signal);
      } catch (error) {
        return notCancellableCodes.has(error?.code) ? cancellationStatus(booking.offer, null, now) : undefined;
      }
      if (cancellationTier(booking.offer, terms, now) === 'none') return cancellationStatus(booking.offer, null, now);
      // Same rule as quote(): the fee never exceeds what is still refundable (refunds already issued or pending).
      const remainingMinor = booking.total_minor - await refundedTotal(database, booking.id, true);
      return cancellationStatus(booking.offer, terms, currentTime(now), { remainingMinor });
    },
    async cancel(ownerId, bookingId, quoteId, started) {
      requireId(quoteId);
      await transaction(database, async connection => {
        const booking = await getBooking(connection, bookingId, ownerId, true);
        const { rows: [quote] } = await connection.query(
          'SELECT * FROM travel_cancellation_quotes WHERE booking_id=$1 AND id=$2 FOR UPDATE', [bookingId, quoteId]);
        if (!quote) throw unavailable();
        if (quote.accepted_at) return;
        ensureServicing(booking);
        if (quote.booking_version !== booking.version || quote.currency !== booking.currency) {
          throw new ServiceError('STALE_REQUEST', 409, 'Review fresh cancellation terms.');
        }
        const now = currentTime(started);
        if (quote.expires_at <= now || quote.deadline <= now) {
          throw new ServiceError('QUOTE_EXPIRED', 409, 'Get a new cancellation quote.');
        }
        const refund = quote.refund_minor > 0 ? await reserveRefund(connection, {
          booking, amountMinor: quote.refund_minor, source: 'traveler', cancellationQuoteId: quote.id, now,
        }) : null;
        await connection.query('UPDATE travel_cancellation_quotes SET accepted_at=$2 WHERE id=$1', [quote.id, now]);
        await transition(connection, booking, { status: 'cancellation_pending' }, 'CANCELLATION_ACCEPTED', now);
        await security.writeAudit(connection, {
          actorId: ownerId, role: 'traveler', action: 'cancellation_accepted', objectId: booking.id,
          reasonCode: 'quote_confirmed', outcome: 'allow', now,
        });
        await enqueue(connection, booking.id, 'cancel', now, refund?.id ?? null);
      });
      return bookings.trip(ownerId, bookingId);
    },
    async enqueueApprovedRefund(connection, input) {
      const { bookingId, version, amountMinor, currency, beneficiary, requestId, requestVersion, now } = input;
      const booking = await getBooking(connection, bookingId, null, true);
      if (typeof requestId !== 'string' || !/^[\w-]{1,100}$/.test(requestId) || beneficiary !== 'original_tender') {
        throw new ServiceError('INVALID_REFUND', 409, 'Approval must bind to the original payment method.');
      }
      const { rows: [prior] } = await connection.query(
        'SELECT * FROM travel_refunds WHERE external_request_id=$1', [requestId]);
      if (prior) {
        if (prior.booking_id === bookingId && prior.approval_booking_version === version && prior.approval_request_version === requestVersion &&
            prior.amount_minor === amountMinor && prior.currency === currency && prior.beneficiary === beneficiary) return prior;
        throw new ServiceError('REFUND_BINDING_CHANGED', 409);
      }
      ensureServicing(booking);
      if (booking.version !== version || booking.currency !== currency) {
        throw new ServiceError('STALE_REQUEST', 409, 'Approval requires the current booking version and currency.');
      }
      if (!await security.validateRefundAuthority?.(connection, input)) {
        throw new ServiceError('REFUND_APPROVAL_REQUIRED', 403, 'Current independent refund approval is required.');
      }
      const refund = await reserveRefund(connection, { booking, amountMinor, source: 'staff', requestId, requestVersion, now });
      await transition(connection, booking, {}, 'STAFF_REFUND_QUEUED', now);
      await enqueue(connection, booking.id, 'refund', now, refund.id);
      return refund;
    },
  };
}

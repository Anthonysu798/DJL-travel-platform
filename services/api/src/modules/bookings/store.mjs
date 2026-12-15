import { randomUUID } from 'node:crypto';
import { ServiceError, unavailable } from '../../errors.mjs';

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function requireId(value) {
  if (typeof value !== 'string' || !uuid.test(value)) throw unavailable();
  return value;
}

export async function getBooking(connection, id, ownerId, lock = false) {
  requireId(id);
  const result = ownerId == null
    ? await connection.query(`SELECT * FROM travel_bookings WHERE id=$1 ${lock ? 'FOR UPDATE' : ''}`, [id])
    : await connection.query(`SELECT * FROM travel_bookings WHERE id=$1 AND owner_id=$2 ${lock ? 'FOR UPDATE' : ''}`, [id, ownerId]);
  if (!result.rowCount) throw unavailable();
  return result.rows[0];
}

export async function recordHistory(connection, booking, eventCode, now) {
  await connection.query(
    'INSERT INTO travel_booking_history(booking_id,status,event_code,created_at) VALUES($1,$2,$3,$4)',
    [booking.id, booking.status, eventCode, now]);
}

export async function transition(connection, booking, states, eventCode, now) {
  const { rows: [updated] } = await connection.query(
    `UPDATE travel_bookings SET status=$2,supplier_state=$3,payment_state=$4,risk_state=$5,version=version+1
     WHERE id=$1 AND version=$6 RETURNING *`,
    [booking.id, states.status ?? booking.status, states.supplier ?? booking.supplier_state,
      states.payment ?? booking.payment_state, states.risk ?? booking.risk_state, booking.version]);
  if (!updated) throw new ServiceError('STALE_REQUEST', 409, 'Refresh this booking and try again.');
  await recordHistory(connection, updated, eventCode, now);
  return updated;
}

export async function enqueue(connection, bookingId, kind, dueAt, refundId = null) {
  await connection.query(
    `INSERT INTO travel_outbox(id,booking_id,refund_id,kind,run_after)
     VALUES($1,$2,$3,$4,$5)
     ON CONFLICT(booking_id,kind,refund_id) DO NOTHING`,
    [randomUUID(), bookingId, refundId, kind, dueAt]);
}

export async function refundedTotal(connection, id, includePending = false) {
  const { rows: [totals] } = await connection.query(
    `SELECT COALESCE(SUM(amount_minor),0)::integer AS amount FROM travel_refunds
     WHERE booking_id=$1 AND status=ANY($2::text[])`,
    [id, includePending ? ['pending', 'settled', 'review'] : ['settled']]);
  return totals.amount;
}

// A checked payment method kept (encrypted, bound to the booking id and this field) only while the order worker may
// still authorize it: a risk-held booking, or a checkout authorization whose outcome is unknown. Its presence is the
// record that the payment provider found the method usable for this booking; the worker never authorizes without it.
export const PAYMENT_METHOD_FIELD = 'paymentMethodRef';

/** The verified payment method stored for `booking`, or null when none was verified (or it was already used). */
export async function verifiedPaymentMethod(security, booking) {
  const envelope = booking.traveler_fields?.[PAYMENT_METHOD_FIELD];
  if (!envelope) return null;
  return security.decryptField({ recordId: booking.id, field: PAYMENT_METHOD_FIELD, envelope });
}

/**
 * Drops the stored payment method once it is authorized or can no longer be. Leaves every other traveler field. When the
 * method was the only field, traveler_fields becomes '{}' (never NULL): removing a payment method reference is credential
 * cleanup, not subject erasure, so it must not write an erasure-journal entry (the journal trigger fires on a change to
 * NULL; see db/migrations/024-retention.sql).
 */
export async function forgetPaymentMethod(connection, bookingId) {
  await forgetTravelerField(connection, bookingId, PAYMENT_METHOD_FIELD);
}

// The supplier's traveler details (modules/bookings/traveler-details.mjs SUPPLIER_TRAVELERS_FIELD). Least retention: dropped
// once the supplier has the booking, or once it can no longer be fulfilled (compensation, a declined hold, a release after
// the quote expired). Like the payment method, this is purpose-limited cleanup, not subject erasure: '{}' never NULL.
export const SUPPLIER_TRAVELERS_FIELD = 'supplierTravelers';

export async function forgetTravelerDetails(connection, bookingId) {
  await forgetTravelerField(connection, bookingId, SUPPLIER_TRAVELERS_FIELD);
}

// `field` is one of the constants above, never caller input.
async function forgetTravelerField(connection, bookingId, field) {
  await connection.query(
    `UPDATE travel_bookings SET traveler_fields=traveler_fields - '${field}'
     WHERE id=$1 AND traveler_fields ? '${field}'`, [bookingId]);
}

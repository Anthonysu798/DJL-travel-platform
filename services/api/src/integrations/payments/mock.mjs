import { randomUUID } from 'node:crypto';
// The driver-free transaction helper (same behaviour as db.mjs transaction()), so code that resolves this
// adapter through the registry can be unit tested without loading the pg driver.
import { transaction } from '../../modules/transaction.mjs';
import { ServiceError } from '../../errors.mjs';
import { assertProviderAvailable } from '../health.mjs';

// Token fixtures live in their own module; only the payment adapter (payments/mock-port.mjs) reads them.
export { mockPaymentToken } from './mock-tokens.mjs';

export function mockPayments(pool) {
  return {
    async lookup(id) {
      await assertProviderAvailable(pool, 'payments');
      const result = await pool.query('SELECT * FROM mock_payment_intents WHERE booking_id=$1', [id]);
      return result.rows[0];
    },
    // One authorization per booking, idempotent by its key (the booking id unless the caller names another). A request
    // under a key the row has not seen replaces the row only while it is voided: a released risk hold whose checkout
    // authorization was voided is authorized again; an open or captured authorization is never replaced.
    async authorize(booking, now, idempotencyKey = booking.id) {
      await assertProviderAvailable(pool, 'payments');
      const expiresAt = new Date(now.getTime() + 20 * 60_000);
      const result = await pool.query(
        `INSERT INTO mock_payment_intents(booking_id,provider_ref,amount_minor,currency,status,expires_at,idempotency_key)
         VALUES($1,$2,$3,$4,'authorized',$5,$6) ON CONFLICT(booking_id) DO UPDATE
         SET provider_ref=EXCLUDED.provider_ref,amount_minor=EXCLUDED.amount_minor,currency=EXCLUDED.currency,
           status='authorized',expires_at=EXCLUDED.expires_at,idempotency_key=EXCLUDED.idempotency_key
         WHERE mock_payment_intents.status='voided'
           AND COALESCE(mock_payment_intents.idempotency_key,mock_payment_intents.booking_id::text)<>EXCLUDED.idempotency_key
         RETURNING *`,
        [booking.id, randomUUID(), booking.total_minor, booking.currency, expiresAt, idempotencyKey]);
      return result.rows[0] ?? await this.lookup(booking.id);
    },
    async capture(id, now) {
      await assertProviderAvailable(pool, 'payments');
      const result = await pool.query(
        `UPDATE mock_payment_intents SET status='captured'
         WHERE booking_id=$1 AND (status='captured' OR (status='authorized' AND expires_at > $2))
         RETURNING *`, [id, now]);
      if (!result.rowCount) throw new ServiceError('AUTHORIZATION_EXPIRED', 409);
      return result.rows[0];
    },
    async void(id) {
      await assertProviderAvailable(pool, 'payments');
      const result = await pool.query(
        "UPDATE mock_payment_intents SET status='voided' WHERE booking_id=$1 AND status<>'captured' RETURNING *", [id]);
      return result.rows[0];
    },
    async lookupRefund(id) {
      await assertProviderAvailable(pool, 'refunds');
      const result = await pool.query('SELECT * FROM mock_payment_refunds WHERE refund_id=$1', [id]);
      return result.rows[0];
    },
    async refund(refund) {
      return transaction(pool, async connection => {
        await assertProviderAvailable(connection, 'refunds');
        // The refund_processor_unavailable fixture (hotel-refund-outage, car-refund-outage) starts with its refund
        // processor down for every refund of that booking, whoever asked for it: a traveler cancellation, a
        // finance-approved staff refund or a compensation. The refund stays pending and is retried (then reviewed)
        // until the per-booking override clears it (scenario.mjs restore-refunds writes refund_outage=false);
        // scenario.mjs refund-outage (true) arms the same outage for the booking explicitly.
        const fault=await connection.query(
          `SELECT COALESCE((SELECT refund_outage FROM mock_booking_faults WHERE booking_id=$1),
             (SELECT scenario='refund_processor_unavailable' FROM mock_supplier_orders WHERE booking_id=$1), false) AS refund_outage`,
          [refund.booking_id]);
        if (fault.rows[0]?.refund_outage) throw new ServiceError('PROVIDER_UNAVAILABLE',503);
        const { rows: [intent] } = await connection.query(
          'SELECT * FROM mock_payment_intents WHERE booking_id=$1 FOR UPDATE', [refund.booking_id]);
        if (!intent || intent.status !== 'captured' || intent.currency !== refund.currency || refund.beneficiary !== 'original_tender') {
          throw new ServiceError('INVALID_REFUND', 409);
        }
        const existing = await connection.query('SELECT * FROM mock_payment_refunds WHERE refund_id=$1', [refund.id]);
        if (existing.rowCount) {
          const [record] = existing.rows;
          if (record.booking_id === refund.booking_id && record.amount_minor === refund.amount_minor && record.currency === refund.currency) {
            return record;
          }
          throw new ServiceError('REFUND_BINDING_CHANGED', 409);
        }
        const totals = await connection.query(
          'SELECT COALESCE(SUM(amount_minor),0)::integer AS sum FROM mock_payment_refunds WHERE booking_id=$1',
          [refund.booking_id]);
        if (refund.amount_minor <= 0 || refund.amount_minor + totals.rows[0].sum > intent.amount_minor) {
          throw new ServiceError('REFUND_LIMIT', 409);
        }
        const result = await connection.query(
          'INSERT INTO mock_payment_refunds(refund_id,booking_id,amount_minor,currency) VALUES($1,$2,$3,$4) RETURNING *',
          [refund.id, refund.booking_id, refund.amount_minor, refund.currency]);
        return result.rows[0];
      });
    },
  };
}

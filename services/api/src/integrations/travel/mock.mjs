import { createHash, randomUUID } from 'node:crypto';
import { ServiceError } from '../../errors.mjs';
import { assertProviderAvailable } from '../health.mjs';

// Stable facade over the kind registry. Catalog logic lives in catalog.mjs, shared/ and kinds/.
export { cancellationTerms, getOffer, reprice, searchOffers } from './catalog.mjs';
export { cabinCode } from './kinds/flight.mjs';
export { carSortKeys, driverAgeBands, vehicleClasses } from './kinds/car.mjs';
export { hotelCategories } from './kinds/hotel.mjs';

const partySize = offer => {
  const count = Number(offer?.details?.passengers ?? 1);
  return Number.isInteger(count) && count >= 1 && count <= 9 ? count : 1;
};

/**
 * Synthetic supplier references for a mock order row (contract v1.2.6), derived from its provider_ref so create and
 * lookup agree: a flight gets a 6-character record locator and one 999 e-ticket per passenger, a hotel an H confirmation
 * and an HV voucher, a car an R confirmation and an RV voucher. Never real numbers.
 */
export function syntheticReferences(row) {
  const digest = createHash('sha256').update('djl-mock-supplier-ref:' + row.provider_ref).digest();
  const digits = (offset, length) => Array.from({ length }, (_, index) => String(digest[(offset + index) % digest.length] % 10)).join('');
  const kind = String(row.offer_id).split('-')[0];
  if (kind === 'flight') {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    const reference = Array.from({ length: 6 }, (_, index) => alphabet[digest[index] % alphabet.length]).join('');
    const passengers = Number.isInteger(row.party_size) && row.party_size >= 1 ? row.party_size : 1;
    const base = digits(6, 8);
    return { reference, documents: Array.from({ length: passengers }, (_, index) => ({ type: 'e_ticket', reference: '999' + base + String(index).padStart(2, '0') })) };
  }
  const prefix = kind === 'car' ? 'R' : 'H';
  return { reference: prefix + digits(0, 9), documents: [{ type: 'voucher', reference: prefix + 'V' + digits(9, 8) }] };
}

export function mockTravel(pool) {
  return {
    async lookup(id) {
      await assertProviderAvailable(pool, 'travel');
      const result = await pool.query('SELECT * FROM mock_supplier_orders WHERE booking_id=$1', [id]);
      return result.rows[0];
    },
    async create(booking, now) {
      await assertProviderAvailable(pool, 'travel');
      if (booking.scenario === 'provider_unavailable') {
        throw new ServiceError('SUPPLIER_UNAVAILABLE', 409, 'The supplier cannot fulfill this booking.');
      }
      // party_size (migration 035) sizes the synthetic e-tickets: one per flight passenger.
      const order = await pool.query(
        `INSERT INTO mock_supplier_orders(booking_id,offer_id,scenario,provider_ref,status,created_at,party_size)
         VALUES($1,$2,$3,$4,'accepted',$5,$6)
         ON CONFLICT(booking_id) DO NOTHING RETURNING *`,
        [booking.id, booking.offer.id, booking.scenario, randomUUID(), now, partySize(booking.offer)]);
      if (order.rowCount && booking.scenario === 'accept_then_timeout') {
        throw new ServiceError('SUPPLIER_OUTCOME_UNKNOWN', 503);
      }
      return order.rows[0] ?? await this.lookup(booking.id);
    },
    async cancel(id) {
      await assertProviderAvailable(pool, 'travel');
      const result = await pool.query(
        "UPDATE mock_supplier_orders SET status='cancelled' WHERE booking_id=$1 RETURNING *", [id]);
      if (!result.rowCount) throw new ServiceError('SUPPLIER_OUTCOME_UNKNOWN', 503);
      return result.rows[0];
    },
  };
}

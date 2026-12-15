// The supplier's own references for a booking (contract v1.2.6, migration 035): its order id (kept on the server for
// support and lookups), the confirmation code the traveler quotes to the supplier (an airline record locator, a hotel
// or rental confirmation) and its issued documents (airline e-tickets, vouchers). Saved by the order worker when the
// supplier confirms; shown only on the owner's trip and receipt. They identify a booking at the supplier, so they never
// go into logs, URLs, analytics, audit rows or staff projections.

/** Printable ASCII, no leading or trailing space, at most 64 characters (the migration's check). */
const confirmationPattern = /^[!-~]([ -~]{0,62}[!-~])?$/;
const documentPattern = /^[!-~]{1,64}$/;
const orderRefPattern = /^[!-~]{1,100}$/;
export const supplierDocumentTypes = Object.freeze(['e_ticket', 'voucher']);
export const maxSupplierDocuments = 18;

const confirmation = value => typeof value === 'string' && confirmationPattern.test(value) ? value : null;

/** The references a SupplierOrder carries, cleaned to what the database and the contract accept; nothing invented. */
export function supplierReferencesOf(order) {
  const seen = new Set();
  const documents = [];
  for (const document of Array.isArray(order?.documents) ? order.documents : []) {
    if (!supplierDocumentTypes.includes(document?.type) || typeof document.reference !== 'string' || !documentPattern.test(document.reference)) continue;
    const key = document.type + ':' + document.reference;
    if (seen.has(key) || documents.length >= maxSupplierDocuments) continue;
    seen.add(key);
    documents.push({ type: document.type, reference: document.reference });
  }
  return {
    orderRef: typeof order?.providerRef === 'string' && orderRefPattern.test(order.providerRef) ? order.providerRef : null,
    confirmation: confirmation(order?.reference),
    documents,
  };
}

/** Saves the references of the supplier order that confirmed `bookingId` (the worker's fulfilment transaction). */
export async function recordSupplierReferences(connection, bookingId, order, now) {
  const references = supplierReferencesOf(order);
  await connection.query(
    `UPDATE travel_bookings SET supplier_order_ref=$2,supplier_confirmation=$3,supplier_documents=$4,supplier_references_at=$5
     WHERE id=$1`,
    // jsonb from a JSON string: node-postgres would send a JavaScript array as a PostgreSQL array.
    [bookingId, references.orderRef, references.confirmation, JSON.stringify(references.documents), now]);
}

/**
 * Trip.supplierReferences for a stored booking row, or undefined until the supplier confirmed it and when the supplier
 * sent neither a confirmation code nor a document. The supplier's order id is never part of it.
 */
export function publicSupplierReferences(booking) {
  if (!booking?.supplier_references_at) return undefined;
  const code = confirmation(booking.supplier_confirmation);
  const documents = supplierReferencesOf({ documents: booking.supplier_documents }).documents;
  if (!code && !documents.length) return undefined;
  return { ...(code ? { confirmationCode: code } : {}), documents };
}

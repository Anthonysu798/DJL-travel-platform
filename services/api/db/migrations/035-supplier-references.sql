-- Supplier references per booking (contract v1.2.6). Additive only, and safe while API code from before this migration
-- still runs: that code never reads or writes these columns, and its mock order insert omits party_size (NULL is one
-- passenger). src/migrate.mjs runs every pending file inside one transaction.
--
-- supplier_order_ref       the supplier's own order id (Duffel ord_/bok_, a mock uuid): server only, for support and lookups
-- supplier_confirmation    what the traveler quotes to the supplier: an airline record locator (booking_reference), a
--                          hotel confirmation (Duffel Stays reference) or a rental confirmation
-- supplier_documents       issued documents: [{"type": "e_ticket"|"voucher", "reference": "<number>"}], at most 18
-- supplier_references_at   when the order worker saved them (the supplier confirmed the booking)
-- They identify a booking at the supplier: never logged, never in URLs or analytics, not in staff projections.
ALTER TABLE travel_bookings
  ADD COLUMN supplier_order_ref text CHECK (supplier_order_ref ~ '^[!-~]{1,100}$'),
  ADD COLUMN supplier_confirmation text CHECK (supplier_confirmation ~ '^[!-~]([ -~]{0,62}[!-~])?$'),
  ADD COLUMN supplier_documents jsonb NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN supplier_references_at timestamptz;

CREATE FUNCTION travel_supplier_documents_valid(documents jsonb) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
  SELECT jsonb_typeof(documents) = 'array' AND jsonb_array_length(documents) <= 18 AND NOT EXISTS (
    SELECT 1 FROM jsonb_array_elements(documents) AS item(value)
    WHERE jsonb_typeof(item.value) <> 'object'
       OR (SELECT count(*) FROM jsonb_object_keys(item.value)) <> 2
       OR NOT (item.value ? 'type' AND item.value ? 'reference')
       OR item.value->>'type' NOT IN ('e_ticket', 'voucher')
       OR jsonb_typeof(item.value->'reference') <> 'string'
       OR item.value->>'reference' !~ '^[!-~]{1,64}$')
$$;
ALTER TABLE travel_bookings ADD CONSTRAINT travel_bookings_supplier_documents_check
  CHECK (travel_supplier_documents_valid(supplier_documents));
-- References exist only once the worker recorded them.
ALTER TABLE travel_bookings ADD CONSTRAINT travel_bookings_supplier_references_recorded
  CHECK (supplier_references_at IS NOT NULL OR (supplier_order_ref IS NULL AND supplier_confirmation IS NULL AND supplier_documents = '[]'::jsonb));

-- The synthetic supplier ledger sizes its synthetic e-tickets by passenger count.
ALTER TABLE mock_supplier_orders ADD COLUMN party_size integer CHECK (party_size IS NULL OR party_size BETWEEN 1 AND 9);

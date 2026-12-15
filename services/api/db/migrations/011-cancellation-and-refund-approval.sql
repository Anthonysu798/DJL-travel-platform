ALTER TABLE travel_cancellation_quotes ADD COLUMN IF NOT EXISTS accepted_at timestamptz;
ALTER TABLE travel_refunds ADD COLUMN IF NOT EXISTS approval_booking_version integer;

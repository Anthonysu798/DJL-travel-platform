-- Car rentals (docs/integrations/car-rentals-spec.md). Additive only, and safe to apply while API code from
-- before this migration is still running: that code inserts hotel and flight quotes without a kind column,
-- and never books a car. src/migrate.mjs runs every pending file inside one transaction.

-- 1. A booking may be a hotel, a flight or a car.
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid = 'travel_bookings'::regclass AND conname = 'travel_bookings_kind_check') THEN
    RAISE EXCEPTION 'travel_bookings_kind_check is missing; inspect the schema before applying 033';
  END IF;
END $$;
ALTER TABLE travel_bookings DROP CONSTRAINT travel_bookings_kind_check;
ALTER TABLE travel_bookings ADD CONSTRAINT travel_bookings_kind_check CHECK (kind IN ('hotel', 'flight', 'car'));

-- 2. Quotes record their kind. Inserts that omit it (older API code) take it from the quoted offer.
ALTER TABLE travel_quotes ADD COLUMN kind text;
UPDATE travel_quotes SET kind = offer->>'kind' WHERE kind IS NULL;
CREATE FUNCTION travel_quote_kind() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  NEW.kind := COALESCE(NEW.kind, NEW.offer->>'kind');
  RETURN NEW;
END; $$;
CREATE TRIGGER travel_quote_kind BEFORE INSERT OR UPDATE OF kind, offer ON travel_quotes
  FOR EACH ROW EXECUTE FUNCTION travel_quote_kind();
ALTER TABLE travel_quotes ALTER COLUMN kind SET NOT NULL;
ALTER TABLE travel_quotes ADD CONSTRAINT travel_quotes_kind_check CHECK (kind IN ('hotel', 'flight', 'car'));
ALTER TABLE travel_quotes ADD CONSTRAINT travel_quotes_kind_matches_offer CHECK (kind = offer->>'kind');

-- 3. One rental record per car booking. The driver is identified only by an age band, never a date of birth;
-- the lead driver's name stays encrypted in travel_bookings.traveler_fields.
CREATE TABLE travel_car_rentals(
  booking_id uuid PRIMARY KEY REFERENCES travel_bookings(id),
  pickup_location text NOT NULL CHECK (pickup_location ~ '^[A-Z]{3}$'),
  dropoff_location text NOT NULL CHECK (dropoff_location ~ '^[A-Z]{3}$'),
  pickup_local timestamp NOT NULL,
  pickup_time_zone text NOT NULL CHECK (pickup_time_zone ~ '^[A-Za-z_]+(/[A-Za-z_+-]+)+$'),
  dropoff_local timestamp NOT NULL,
  dropoff_time_zone text NOT NULL CHECK (dropoff_time_zone ~ '^[A-Za-z_]+(/[A-Za-z_+-]+)+$'),
  rental_days integer NOT NULL CHECK (rental_days BETWEEN 1 AND 30),
  vehicle_class text NOT NULL CHECK (vehicle_class IN ('economy', 'compact', 'midsize', 'fullsize', 'suv', 'premium', 'minivan')),
  transmission text NOT NULL CHECK (transmission IN ('automatic', 'manual')),
  supplier text NOT NULL CHECK (length(supplier) BETWEEN 1 AND 80),
  mileage_policy text NOT NULL CHECK (mileage_policy IN ('unlimited', 'limited')),
  included_km integer CHECK (included_km IS NULL OR included_km > 0),
  extra_km_minor integer NOT NULL CHECK (extra_km_minor >= 0),
  driver_age_band text NOT NULL CHECK (driver_age_band IN ('21_24', '25_69', '70_plus')),
  base_minor integer NOT NULL CHECK (base_minor > 0),
  young_driver_fee_minor integer NOT NULL CHECK (young_driver_fee_minor >= 0),
  one_way_fee_minor integer NOT NULL CHECK (one_way_fee_minor >= 0),
  tax_minor integer NOT NULL CHECK (tax_minor >= 0),
  deposit_minor integer NOT NULL CHECK (deposit_minor >= 0),
  deposit_currency text NOT NULL CHECK (deposit_currency ~ '^[A-Z]{3}$'),
  created_at timestamptz NOT NULL,
  CONSTRAINT travel_car_rentals_mileage CHECK ((mileage_policy = 'unlimited') = (included_km IS NULL)),
  CONSTRAINT travel_car_rentals_pickup_before_dropoff
    CHECK (timezone(pickup_time_zone, pickup_local) < timezone(dropoff_time_zone, dropoff_local))
);

-- 4. Checked at COMMIT: every car booking has exactly its rental row, and a rental row belongs to a car booking.
CREATE FUNCTION travel_car_rental_required() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  targets uuid[];
  target uuid;
  booking_kind text;
  has_rental boolean;
BEGIN
  IF TG_TABLE_NAME = 'travel_bookings' THEN
    targets := ARRAY[NEW.id];
  ELSIF TG_OP = 'INSERT' THEN
    targets := ARRAY[NEW.booking_id];
  ELSIF TG_OP = 'DELETE' THEN
    targets := ARRAY[OLD.booking_id];
  ELSE
    targets := ARRAY[OLD.booking_id, NEW.booking_id];
  END IF;
  FOREACH target IN ARRAY targets LOOP
    SELECT kind INTO booking_kind FROM travel_bookings WHERE id = target;
    has_rental := EXISTS (SELECT 1 FROM travel_car_rentals WHERE booking_id = target);
    IF booking_kind = 'car' AND NOT has_rental THEN
      RAISE EXCEPTION 'car booking % has no travel_car_rentals row', target USING ERRCODE = 'check_violation';
    ELSIF booking_kind IS DISTINCT FROM 'car' AND has_rental THEN
      RAISE EXCEPTION 'travel_car_rentals row % does not belong to a car booking', target USING ERRCODE = 'check_violation';
    END IF;
  END LOOP;
  RETURN NULL;
END; $$;
CREATE CONSTRAINT TRIGGER travel_car_booking_has_rental AFTER INSERT ON travel_bookings
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW WHEN (NEW.kind = 'car') EXECUTE FUNCTION travel_car_rental_required();
CREATE CONSTRAINT TRIGGER travel_car_booking_kind_changed AFTER UPDATE OF kind ON travel_bookings
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW WHEN (OLD.kind IS DISTINCT FROM NEW.kind) EXECUTE FUNCTION travel_car_rental_required();
CREATE CONSTRAINT TRIGGER travel_car_rental_belongs_to_car AFTER INSERT OR UPDATE OR DELETE ON travel_car_rentals
  DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION travel_car_rental_required();

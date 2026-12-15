-- Each notification is written in the same transaction as its source transition.
-- Retried deliveries and no-op status updates cannot resurrect a read message.
CREATE TABLE traveler_notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id text NOT NULL,
  event_key text NOT NULL,
  kind text NOT NULL CHECK (kind IN ('booking','refund','rental','fare')),
  target_id uuid NOT NULL,
  state text NOT NULL,
  amount_minor bigint CHECK (amount_minor > 0),
  currency text CHECK (currency ~ '^[A-Z]{3}$'),
  created_at timestamptz NOT NULL DEFAULT now(),
  read_at timestamptz,
  UNIQUE(owner_id, event_key),
  CHECK ((amount_minor IS NULL) = (currency IS NULL))
);
CREATE INDEX traveler_notifications_feed ON traveler_notifications(owner_id, created_at DESC, id DESC);

CREATE FUNCTION travel_notify_transition() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  recipient text;
  action_target uuid;
  event_kind text := TG_ARGV[0];
BEGIN
  IF TG_OP = 'UPDATE' AND OLD.status = NEW.status THEN RETURN NEW; END IF;
  IF event_kind = 'refund' THEN
    IF NEW.status NOT IN ('pending','settled','rejected') THEN RETURN NEW; END IF;
    action_target := NEW.booking_id;
    SELECT owner_id INTO STRICT recipient FROM travel_bookings WHERE id = NEW.booking_id;
  ELSE
    -- Never expose risk decisions, settlement workflow or draft quotes.
    IF NEW.status NOT IN ('confirmed','ticketed','cancelled','failed','declined') THEN RETURN NEW; END IF;
    recipient := NEW.owner_id;
    action_target := NEW.id;
  END IF;
  INSERT INTO traveler_notifications(owner_id,event_key,kind,target_id,state)
    VALUES (recipient, event_kind || ':' || NEW.id || ':' || NEW.status, event_kind, action_target, NEW.status)
    ON CONFLICT(owner_id,event_key) DO NOTHING;
  RETURN NEW;
END; $$;
CREATE TRIGGER travel_notify_booking AFTER INSERT OR UPDATE OF status ON travel_bookings
  FOR EACH ROW EXECUTE FUNCTION travel_notify_transition('booking');
CREATE TRIGGER travel_notify_refund AFTER INSERT OR UPDATE OF status ON travel_refunds
  FOR EACH ROW EXECUTE FUNCTION travel_notify_transition('refund');
CREATE TRIGGER travel_notify_rental AFTER INSERT OR UPDATE OF status ON rental_reservations
  FOR EACH ROW EXECUTE FUNCTION travel_notify_transition('rental');

ALTER TABLE traveler_notifications ADD COLUMN removed_at timestamptz;
CREATE TABLE platform_guests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  digest bytea NOT NULL UNIQUE CHECK (octet_length(digest) = 32),
  expires_at timestamptz NOT NULL,
  merged_into text REFERENCES sec_people(alias) ON DELETE CASCADE
);
CREATE INDEX platform_guests_expiry ON platform_guests(expires_at);

-- Two exclusive owners. No guest key is ever accepted as an account ID.
CREATE TABLE platform_favorites (
  owner_id text REFERENCES sec_people(alias) ON DELETE CASCADE,
  guest_id uuid REFERENCES platform_guests(id) ON DELETE CASCADE,
  destination_id text NOT NULL REFERENCES destinations(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL,
  CHECK (num_nonnulls(owner_id,guest_id) = 1),
  UNIQUE NULLS NOT DISTINCT(owner_id,guest_id,destination_id)
);
CREATE INDEX platform_guest_favorites ON platform_favorites(guest_id) WHERE guest_id IS NOT NULL;

-- Absence of a preference row is denial. Revoking consent cascades to the
-- searches, even if the account is being updated from another client.
CREATE TABLE platform_history_consent (
  owner_id text PRIMARY KEY REFERENCES sec_people(alias) ON DELETE CASCADE,
  consented_at timestamptz NOT NULL
);
CREATE TABLE platform_history (
  id uuid PRIMARY KEY,
  owner_id text NOT NULL REFERENCES platform_history_consent(owner_id) ON DELETE CASCADE,
  fields jsonb NOT NULL,
  expires_at timestamptz NOT NULL,
  position bigint GENERATED ALWAYS AS IDENTITY
);
CREATE INDEX platform_history_owner ON platform_history(owner_id,position DESC);
CREATE INDEX platform_history_expiry ON platform_history(expires_at);
CREATE TABLE platform_fare_watches (
  id uuid PRIMARY KEY,
  owner_id text NOT NULL REFERENCES sec_people(alias) ON DELETE CASCADE,
  fields jsonb NOT NULL,
  expires_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL,
  next_check timestamptz NOT NULL,
  lease uuid,
  observed_minor bigint CHECK (observed_minor > 0),
  currency text CHECK (currency ~ '^[A-Z]{3}$'),
  notified_at timestamptz,
  CHECK ((observed_minor IS NULL) = (currency IS NULL))
);
CREATE INDEX platform_fare_owner ON platform_fare_watches(owner_id);
CREATE INDEX platform_fare_due ON platform_fare_watches(next_check,id);
CREATE INDEX platform_fare_expiry ON platform_fare_watches(expires_at);

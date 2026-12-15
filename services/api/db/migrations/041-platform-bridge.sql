-- Separate platform subject and Travel owner. Only provision verified links.
CREATE TABLE platform_customer_links (
  customer_id uuid PRIMARY KEY,
  owner_id text UNIQUE NOT NULL REFERENCES sec_people(alias) ON DELETE CASCADE,
  linked_at timestamptz NOT NULL DEFAULT now()
);
-- Favorite activity exists exactly as long as its favorite. Deleting a guest
-- or unsaving cannot leave an orphan, and merge creates a fresh account item.
ALTER TABLE platform_favorites ADD COLUMN event_id uuid NOT NULL DEFAULT gen_random_uuid() UNIQUE,
  ADD COLUMN read_at timestamptz, ADD COLUMN removed_at timestamptz;
CREATE VIEW platform_inbox AS
 SELECT id,owner_id,NULL::uuid guest_id,kind,target_id::text,state,created_at,read_at,removed_at,amount_minor,currency FROM traveler_notifications
 UNION ALL SELECT event_id,owner_id,guest_id,'saved',destination_id,'saved',created_at,read_at,removed_at,NULL,NULL FROM platform_favorites;
-- Pending, deduplicated handoff to the future host. Local inbox is already transactional.
CREATE TABLE platform_notification_outbox (
 event_id uuid PRIMARY KEY REFERENCES traveler_notifications(id) ON DELETE CASCADE,
 attempts int NOT NULL DEFAULT 0, next_attempt timestamptz NOT NULL DEFAULT now(), delivered_at timestamptz
);
CREATE FUNCTION queue_travel_notification() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 INSERT INTO platform_notification_outbox(event_id) VALUES(NEW.id) ON CONFLICT DO NOTHING;
 RETURN NEW;
END; $$;
CREATE TRIGGER queue_travel_notification AFTER INSERT ON traveler_notifications FOR EACH ROW EXECUTE FUNCTION queue_travel_notification();
CREATE INDEX platform_outbox_pending ON platform_notification_outbox(next_attempt) WHERE delivered_at IS NULL;

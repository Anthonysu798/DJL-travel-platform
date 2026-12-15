-- Synthetic lifecycle policy. Keep accounting rows after removing private fields.
ALTER TABLE sec_accounts ADD COLUMN generation uuid NOT NULL DEFAULT gen_random_uuid();
ALTER TABLE sec_accounts ADD COLUMN renewed_at timestamptz NOT NULL DEFAULT now();
ALTER TABLE sec_notes ADD COLUMN created_at timestamptz NOT NULL DEFAULT now();
CREATE TABLE sec_legal_holds (owner_alias text PRIMARY KEY REFERENCES sec_people(alias), until_at timestamptz NOT NULL);
CREATE TABLE sec_erasure_journal (
 seq bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, kind text NOT NULL CHECK(kind IN ('account','booking','note')),
 object_id text NOT NULL, generation text NOT NULL, recorded_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(kind,object_id,generation)
);
CREATE TRIGGER immutable_erasure_journal BEFORE UPDATE OR DELETE OR TRUNCATE ON sec_erasure_journal FOR EACH STATEMENT EXECUTE FUNCTION sec_immutable();
CREATE FUNCTION sec_renew_account() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF OLD.fields IS DISTINCT FROM NEW.fields THEN
   INSERT INTO sec_erasure_journal(kind,object_id,generation) VALUES ('account',OLD.alias,OLD.generation::text) ON CONFLICT DO NOTHING;
   NEW.generation=gen_random_uuid(); NEW.renewed_at=now();
 END IF;
 RETURN NEW;
END; $$;
CREATE TRIGGER renew_account BEFORE UPDATE OF fields ON sec_accounts FOR EACH ROW EXECUTE FUNCTION sec_renew_account();
CREATE FUNCTION sec_journal_erasure() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_TABLE_NAME='sec_accounts' THEN
   INSERT INTO sec_erasure_journal(kind,object_id,generation) VALUES ('account',OLD.alias,OLD.generation::text) ON CONFLICT DO NOTHING;
 ELSIF TG_TABLE_NAME='sec_notes' THEN
   INSERT INTO sec_erasure_journal(kind,object_id,generation) VALUES ('note',OLD.id::text,coalesce(OLD.encryption_context::text,OLD.case_id)) ON CONFLICT DO NOTHING;
 ELSIF OLD.traveler_fields IS NOT NULL AND NEW.traveler_fields IS NULL THEN
   INSERT INTO sec_erasure_journal(kind,object_id,generation) VALUES ('booking',OLD.id::text,OLD.id::text) ON CONFLICT DO NOTHING;
 END IF;
 RETURN NULL;
END; $$;
CREATE TRIGGER journal_account_erasure AFTER DELETE ON sec_accounts FOR EACH ROW EXECUTE FUNCTION sec_journal_erasure();
CREATE TRIGGER journal_note_erasure AFTER DELETE ON sec_notes FOR EACH ROW EXECUTE FUNCTION sec_journal_erasure();
CREATE TRIGGER journal_booking_erasure AFTER UPDATE OF traveler_fields ON travel_bookings FOR EACH ROW EXECUTE FUNCTION sec_journal_erasure();

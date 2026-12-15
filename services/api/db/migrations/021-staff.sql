CREATE TABLE sec_cases (
 id text PRIMARY KEY, booking_id uuid UNIQUE REFERENCES travel_bookings(id), owner_alias text NOT NULL REFERENCES sec_people(alias),
 org text NOT NULL,team text NOT NULL,assignee text NOT NULL REFERENCES sec_people(alias),
 analyst text NOT NULL REFERENCES sec_people(alias),version integer NOT NULL DEFAULT 1,active boolean NOT NULL DEFAULT TRUE
);
CREATE FUNCTION sec_create_case() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE member sec_people%ROWTYPE;
BEGIN
 SELECT * INTO STRICT member FROM sec_people WHERE alias=NEW.owner_id;
 INSERT INTO sec_cases VALUES(NEW.id::text,NEW.id,NEW.owner_id,member.org,member.team,
   CASE WHEN member.org='north' THEN 'support' ELSE 'support_other' END,
   CASE WHEN member.org='north' THEN 'risk_analyst' ELSE 'risk_other' END,1,TRUE);
 RETURN NEW;
END; $$;
INSERT INTO sec_people(alias,person_id,audience,role,org,team) VALUES ('risk_other','risk_other','staff','risk_analyst','south','inland');
CREATE TRIGGER scoped_booking_case AFTER INSERT ON travel_bookings FOR EACH ROW EXECUTE FUNCTION sec_create_case();
CREATE TABLE sec_notes(id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,case_id text NOT NULL REFERENCES sec_cases(id),author text NOT NULL REFERENCES sec_people(alias),envelope jsonb NOT NULL);
CREATE TABLE sec_refund_requests (
 id uuid PRIMARY KEY,case_id text NOT NULL REFERENCES sec_cases(id),booking_id uuid NOT NULL REFERENCES travel_bookings(id),
 booking_version integer NOT NULL,amount_minor integer NOT NULL CHECK(amount_minor>0),currency text NOT NULL,
 beneficiary text NOT NULL CHECK(beneficiary='original_tender'),reason_code text NOT NULL,
 maker text NOT NULL REFERENCES sec_people(alias),maker_version integer NOT NULL,checker text REFERENCES sec_people(alias),checker_version integer,
 status text NOT NULL CHECK(status IN ('pending','approved','rejected')),version integer NOT NULL DEFAULT 1, CHECK(maker<>checker)
);
CREATE TABLE sec_grant_requests (
 id uuid PRIMARY KEY,target text NOT NULL REFERENCES sec_people(alias),target_version integer NOT NULL,role text NOT NULL,
 org text NOT NULL,team text NOT NULL,maker text NOT NULL REFERENCES sec_people(alias),maker_version integer NOT NULL,checker text REFERENCES sec_people(alias),
 expires_at timestamptz NOT NULL,status text NOT NULL CHECK(status IN ('pending','approved','rejected')),version integer NOT NULL DEFAULT 1
);

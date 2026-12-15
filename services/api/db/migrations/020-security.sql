CREATE TABLE sec_people (
  alias text PRIMARY KEY, person_id text NOT NULL, audience text NOT NULL CHECK (audience IN ('staff','traveler')),
  role text NOT NULL, org text NOT NULL, team text NOT NULL,
  active boolean NOT NULL DEFAULT TRUE, grant_until timestamptz,
  version integer NOT NULL DEFAULT 1 CHECK (version > 0)
);
INSERT INTO sec_people(alias,person_id,audience,role,org,team)
VALUES ('traveler_A','traveler_A','traveler','traveler','north','coast'),
 ('traveler_B','traveler_B','traveler','traveler','south','inland'),
 ('support','support','staff','support','north','coast'),
 ('support_peer','support_peer','staff','support','north','coast'),
 ('support_other','support_other','staff','support','south','inland'),
 ('manager','manager','staff','manager','north','coast'),
 ('risk_analyst','risk_analyst','staff','risk_analyst','north','coast'),
 ('risk_peer','risk_peer','staff','risk_analyst','north','coast'),
 ('finance','finance','staff','finance','north','coast'),
 ('admin_A','admin_A','staff','admin','north','coast'),
 ('admin_B','admin_B','staff','admin','north','coast'),
 ('auditor','auditor','staff','auditor','north','coast'),
 ('invitee','invitee','staff','unassigned','north','coast');
CREATE TABLE sec_sessions(
 digest bytea PRIMARY KEY, alias text NOT NULL REFERENCES sec_people(alias),
 audience text NOT NULL, person_version integer NOT NULL,
 created_at timestamptz NOT NULL,last_seen timestamptz NOT NULL,step_at timestamptz
);
CREATE INDEX sec_sessions_alias ON sec_sessions(alias);
CREATE TABLE sec_accounts(alias text PRIMARY KEY REFERENCES sec_people(alias),fields jsonb NOT NULL);
CREATE TABLE sec_audit (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,org text NOT NULL,team text NOT NULL,
 actor text NOT NULL,role text NOT NULL,action text NOT NULL,object_id text NOT NULL,reason_code text NOT NULL,
 outcome text NOT NULL,recorded_at timestamptz NOT NULL
);
CREATE FUNCTION sec_immutable() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'append_only'; END; $$;
CREATE TRIGGER immutable_audit BEFORE UPDATE OR DELETE OR TRUNCATE ON sec_audit FOR EACH STATEMENT EXECUTE FUNCTION sec_immutable();

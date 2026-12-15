ALTER TABLE sec_audit ADD COLUMN details jsonb NOT NULL DEFAULT '{}'::jsonb;
CREATE INDEX sec_audit_scope_id ON sec_audit(org,team,id);
CREATE TABLE sec_lookup_attempts (
  alias text NOT NULL REFERENCES sec_people(alias),
  window_start timestamptz NOT NULL,
  attempts integer NOT NULL DEFAULT 1 CHECK (attempts > 0),
  PRIMARY KEY(alias,window_start)
);
ALTER TABLE sec_notes ADD COLUMN encryption_context uuid UNIQUE;
CREATE TABLE sec_risk_assignments (
  case_id text NOT NULL REFERENCES sec_cases(id),
  analyst text NOT NULL REFERENCES sec_people(alias),
  PRIMARY KEY(case_id,analyst)
);
INSERT INTO sec_risk_assignments(case_id,analyst)
SELECT id,'risk_peer' FROM sec_cases WHERE org='north' AND team='coast';
CREATE FUNCTION sec_assign_mock_risk_peer() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.org='north' AND NEW.team='coast' THEN
    INSERT INTO sec_risk_assignments(case_id,analyst) VALUES (NEW.id,'risk_peer');
  END IF;
  RETURN NEW;
END; $$;
CREATE TRIGGER sec_assign_mock_risk_peer AFTER INSERT ON sec_cases FOR EACH ROW EXECUTE FUNCTION sec_assign_mock_risk_peer();

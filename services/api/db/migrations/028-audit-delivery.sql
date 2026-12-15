CREATE TABLE sec_audit_outbox(event_id bigint PRIMARY KEY REFERENCES sec_audit(id));
CREATE FUNCTION sec_queue_audit() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN INSERT INTO sec_audit_outbox VALUES (NEW.id); RETURN NULL; END; $$;
CREATE TRIGGER queue_audit_delivery AFTER INSERT ON sec_audit FOR EACH ROW EXECUTE FUNCTION sec_queue_audit();
INSERT INTO sec_audit_outbox SELECT id FROM sec_audit;
CREATE TABLE mock_audit_sink_state(singleton boolean PRIMARY KEY CHECK(singleton),available boolean NOT NULL);
INSERT INTO mock_audit_sink_state VALUES(TRUE, TRUE);
CREATE TABLE mock_audit_archive(event_id bigint PRIMARY KEY,event jsonb NOT NULL);
CREATE TRIGGER immutable_mock_archive BEFORE UPDATE OR DELETE OR TRUNCATE ON mock_audit_archive FOR EACH STATEMENT EXECUTE FUNCTION sec_immutable();

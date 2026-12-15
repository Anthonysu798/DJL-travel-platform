-- Renew consent on user edits. Key rotation changes only the encryption envelope.
DROP TRIGGER renew_account ON sec_accounts;
CREATE OR REPLACE FUNCTION sec_renew_account() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF OLD.generation IS DISTINCT FROM NEW.generation THEN
   INSERT INTO sec_erasure_journal(kind,object_id,generation)
   VALUES ('account',OLD.alias,OLD.generation::text) ON CONFLICT DO NOTHING;
 END IF;
 RETURN NEW;
END; $$;
CREATE TRIGGER renew_account BEFORE UPDATE OF generation ON sec_accounts FOR EACH ROW EXECUTE FUNCTION sec_renew_account();

-- Self-service traveler accounts in the synthetic identity provider.
-- The email is stored only as a keyed lookup token. The password is stored only as a scrypt verifier.
CREATE TABLE sec_traveler_credentials (
  alias text PRIMARY KEY REFERENCES sec_people(alias),
  email_lookup bytea NOT NULL UNIQUE CHECK (octet_length(email_lookup) = 32),
  password_verifier text NOT NULL CHECK (password_verifier ~ '^scrypt\$[0-9]+\$[0-9]+\$[0-9]+\$[A-Za-z0-9+/=]+\$[A-Za-z0-9+/=]+$'),
  failed_attempts integer NOT NULL DEFAULT 0 CHECK (failed_attempts >= 0),
  locked_until timestamptz,
  created_at timestamptz NOT NULL
);
CREATE FUNCTION sec_traveler_credential_audience() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM sec_people WHERE alias=NEW.alias AND audience='traveler' AND role='traveler') THEN
    RAISE EXCEPTION 'traveler_only';
  END IF;
  RETURN NEW;
END; $$;
CREATE TRIGGER traveler_credential_audience BEFORE INSERT OR UPDATE OF alias ON sec_traveler_credentials
  FOR EACH ROW EXECUTE FUNCTION sec_traveler_credential_audience();
ALTER TABLE sec_sessions DROP CONSTRAINT sec_sessions_authentication_method_check;
ALTER TABLE sec_sessions ADD CONSTRAINT sec_sessions_authentication_method_check
  CHECK (authentication_method IN ('legacy','synthetic_traveler','traveler_password','staff_passkey'));

CREATE TABLE sec_passkeys (
  alias text PRIMARY KEY REFERENCES sec_people(alias),
  credential_id bytea UNIQUE NOT NULL,
  public_key bytea NOT NULL,
  algorithm smallint NOT NULL CHECK (algorithm IN (-7, -257)),
  sign_count bigint NOT NULL CHECK (sign_count BETWEEN 0 AND 4294967295)
);
CREATE TABLE sec_passkey_challenges (
  id uuid PRIMARY KEY,
  alias text NOT NULL REFERENCES sec_people(alias),
  person_version integer NOT NULL,
  purpose text NOT NULL CHECK (purpose IN ('sign_in','step_up','enroll')),
  challenge text NOT NULL,
  session_digest bytea,
  expires_at timestamptz NOT NULL,
  CHECK ((purpose = 'step_up') = (session_digest IS NOT NULL))
);
CREATE INDEX sec_passkey_challenges_expiry ON sec_passkey_challenges(expires_at);

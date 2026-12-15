ALTER TABLE sec_passkeys ADD COLUMN credential_format text NOT NULL DEFAULT 'legacy_spki'
  CHECK (credential_format IN ('legacy_spki','verified_cose'));

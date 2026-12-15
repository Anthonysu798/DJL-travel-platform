ALTER TABLE sec_traveler_credentials
  ADD COLUMN factor_nonce bytea,
  ADD COLUMN factor_step bigint,
  ADD COLUMN factor_pending_until timestamptz,
  ADD COLUMN factor_owner bytea;

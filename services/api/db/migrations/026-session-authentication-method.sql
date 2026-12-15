ALTER TABLE sec_sessions ADD COLUMN authentication_method text NOT NULL DEFAULT 'legacy'
  CHECK (authentication_method IN ('legacy','synthetic_traveler','staff_passkey'));

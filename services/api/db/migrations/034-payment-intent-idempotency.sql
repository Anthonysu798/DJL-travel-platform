-- The synthetic payment ledger records the provider idempotency key each authorization was made under. Additive only,
-- and safe while API code from before this migration still runs: that code inserts without the column (NULL means the
-- booking id, the checkout key). A released risk hold whose checkout authorization was voided when risk tightened at
-- checkout (a velocity race) is authorized again under a fresh key derived from the booking id and the release
-- decision version; the ledger replaces only a voided row, and only for a key it has not seen on that row.
ALTER TABLE mock_payment_intents ADD COLUMN idempotency_key text
  CHECK (idempotency_key IS NULL OR idempotency_key ~ '^[A-Za-z0-9][A-Za-z0-9:._-]{0,199}$');

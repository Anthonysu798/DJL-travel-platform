-- Pay-at-counter reservations do not have a payment intent, a capture or a refund.
-- The rate handle is anonymous until a traveler requests a final quote.
CREATE TABLE rental_rates (
  id uuid PRIMARY KEY, provider_rate text NOT NULL UNIQUE,
  search jsonb NOT NULL, expires_at timestamptz NOT NULL
);
CREATE INDEX rental_rate_expiry ON rental_rates(expires_at);
CREATE TABLE rental_reservations (
  id uuid PRIMARY KEY, owner_id text NOT NULL, rate_id uuid NOT NULL,
  provider_quote text NOT NULL UNIQUE, quote jsonb NOT NULL,
  expires_at timestamptz NOT NULL, created_at timestamptz NOT NULL DEFAULT now(),
  status text NOT NULL DEFAULT 'quoted' CHECK(status IN ('quoted','pending','confirmed','failed','cancelling','cancelled')),
  request_hash text, driver_name jsonb, provider_booking text UNIQUE, confirmation text, confirmed_at timestamptz,
  UNIQUE(owner_id,rate_id)
);
CREATE INDEX rental_reservation_owner ON rental_reservations(owner_id,created_at DESC);

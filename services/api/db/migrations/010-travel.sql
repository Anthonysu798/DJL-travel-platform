CREATE TABLE travel_quotes(
  id uuid PRIMARY KEY,
  owner_id text NOT NULL,
  offer_id text NOT NULL,
  offer jsonb NOT NULL,
  scenario text NOT NULL,
  version integer NOT NULL DEFAULT 1 CHECK (version > 0),
  expires_at timestamptz NOT NULL
);

CREATE TABLE travel_bookings(
  id uuid PRIMARY KEY,
  owner_id text NOT NULL,
  quote_id uuid UNIQUE NOT NULL REFERENCES travel_quotes(id),
  idempotency_key text NOT NULL,
  request_fingerprint text NOT NULL,
  kind text NOT NULL CHECK (kind IN ('hotel', 'flight')),
  offer jsonb NOT NULL,
  scenario text NOT NULL,
  total_minor integer NOT NULL CHECK (total_minor > 0),
  currency text NOT NULL CHECK (currency ~ '^[A-Z]{3}$'),
  payment_fixture text NOT NULL CHECK (payment_fixture IN ('success', 'step_up')),
  traveler_fields jsonb,
  passenger_count integer NOT NULL CHECK (passenger_count BETWEEN 1 AND 9),
  status text NOT NULL CHECK (status IN
    ('pending', 'held', 'declined', 'confirmed', 'ticketed', 'recovery_required', 'cancellation_pending', 'cancelled')),
  supplier_state text NOT NULL DEFAULT 'not_started'
    CHECK (supplier_state IN ('not_started','unknown','accepted','unavailable','cancelled')),
  payment_state text NOT NULL DEFAULT 'not_started'
    CHECK (payment_state IN ('not_started','authorized','captured','voided','refunded','declined')),
  risk_state text NOT NULL CHECK (risk_state IN ('allow','hold','decline')),
  version integer NOT NULL DEFAULT 1 CHECK (version > 0),
  created_at timestamptz NOT NULL,
  UNIQUE(owner_id, idempotency_key)
);
CREATE INDEX travel_bookings_owner_idx ON travel_bookings(owner_id, created_at DESC, id DESC);

CREATE TABLE travel_booking_history(
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  booking_id uuid NOT NULL REFERENCES travel_bookings(id),
  status text NOT NULL,
  event_code text NOT NULL,
  created_at timestamptz NOT NULL
);
CREATE INDEX travel_booking_history_booking_idx ON travel_booking_history(booking_id, id);

CREATE TABLE travel_cancellation_quotes(
  id uuid PRIMARY KEY,
  booking_id uuid NOT NULL REFERENCES travel_bookings(id),
  booking_version integer NOT NULL CHECK (booking_version > 0),
  fee_minor integer NOT NULL CHECK (fee_minor >= 0),
  refund_minor integer NOT NULL CHECK (refund_minor >= 0),
  currency text NOT NULL,
  deadline timestamptz NOT NULL,
  expires_at timestamptz NOT NULL
);

CREATE TABLE travel_refunds(
  id uuid PRIMARY KEY,
  booking_id uuid NOT NULL REFERENCES travel_bookings(id),
  cancellation_quote_id uuid UNIQUE REFERENCES travel_cancellation_quotes(id),
  source text NOT NULL CHECK (source IN ('traveler','staff','compensation')),
  status text NOT NULL CHECK (status IN ('pending','settled','review','rejected')),
  amount_minor integer NOT NULL CHECK (amount_minor > 0),
  currency text NOT NULL,
  beneficiary text NOT NULL CHECK (beneficiary = 'original_tender'),
  external_request_id text UNIQUE,
  created_at timestamptz NOT NULL
);
CREATE INDEX travel_refunds_booking_idx ON travel_refunds(booking_id);

CREATE TABLE travel_outbox(
  id uuid PRIMARY KEY,
  booking_id uuid NOT NULL REFERENCES travel_bookings(id),
  refund_id uuid REFERENCES travel_refunds(id),
  kind text NOT NULL CHECK (kind IN ('fulfill','cancel','refund')),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','done','review')),
  attempts integer NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  run_after timestamptz NOT NULL,
  safe_code text,
  UNIQUE NULLS NOT DISTINCT (booking_id, kind, refund_id)
);
CREATE INDEX travel_outbox_due_idx ON travel_outbox(status, run_after);

CREATE TABLE travel_inbox(
  id text PRIMARY KEY,
  source text NOT NULL CHECK (source IN ('travel','payment')),
  booking_id uuid NOT NULL,
  kind text NOT NULL CHECK (kind IN ('booking_updated','payment_updated','refund_updated')),
  occurred_at timestamptz NOT NULL,
  received_at timestamptz NOT NULL,
  processed_at timestamptz
);

CREATE TABLE travel_operational_events(
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  operation_id uuid NOT NULL,
  booking_id uuid NOT NULL,
  event_code text NOT NULL,
  created_at timestamptz NOT NULL
);

-- These separate tables represent upstream state for the local simulator.
-- The worker interacts with them using an independent database transaction,
-- modeling upstream effects that can survive loss of the application's response.
CREATE TABLE mock_supplier_orders(
  booking_id uuid PRIMARY KEY,
  offer_id text NOT NULL,
  scenario text NOT NULL,
  provider_ref uuid NOT NULL UNIQUE,
  status text NOT NULL CHECK (status IN ('accepted','cancelled')),
  created_at timestamptz NOT NULL
);

CREATE TABLE mock_payment_intents(
  booking_id uuid PRIMARY KEY,
  provider_ref uuid NOT NULL UNIQUE,
  amount_minor integer NOT NULL CHECK (amount_minor > 0),
  currency text NOT NULL,
  status text NOT NULL CHECK (status IN ('authorized','captured','voided')),
  expires_at timestamptz NOT NULL
);

CREATE TABLE mock_payment_refunds(
  refund_id uuid PRIMARY KEY,
  booking_id uuid NOT NULL REFERENCES mock_payment_intents(booking_id),
  amount_minor integer NOT NULL CHECK (amount_minor > 0),
  currency text NOT NULL
);

CREATE TABLE mock_provider_health(
  provider text PRIMARY KEY CHECK (provider IN ('travel', 'payments', 'refunds')),
  available boolean NOT NULL
);

INSERT INTO mock_provider_health (provider, available)
VALUES ('travel', true), ('payments', true), ('refunds', true);

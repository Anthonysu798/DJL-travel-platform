-- Server-only Stripe intent reference. Never store a client secret or a card token here.
-- The worker must read this intent directly, even in another process, before issuing tickets.
ALTER TABLE travel_bookings ADD COLUMN stripe_intent_ref text
  CHECK (stripe_intent_ref ~ '^pi_[A-Za-z0-9_]{1,250}$' AND stripe_intent_ref NOT LIKE '%\_secret\_%');
CREATE UNIQUE INDEX travel_bookings_stripe_intent ON travel_bookings(stripe_intent_ref)
  WHERE stripe_intent_ref IS NOT NULL;

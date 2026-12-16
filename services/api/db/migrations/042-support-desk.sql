-- Traveler support desk: cases a traveler opens, optionally about one of their own bookings, and the conversation on
-- each. The owner is the session subject; a case never points at another traveler's booking (the service checks the
-- booking owner in the same transaction). Deleting a traveler removes their cases; deleting a booking keeps the case.
CREATE TABLE support_cases (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reference text NOT NULL UNIQUE CHECK (reference ~ '^DJL-[0-9A-F]{6}$'),
  owner_id text NOT NULL REFERENCES sec_people(alias) ON DELETE CASCADE,
  booking_id uuid REFERENCES travel_bookings(id) ON DELETE SET NULL,
  topic text NOT NULL CHECK (topic IN ('receipt','cancellation','pending','refund','checkIn','carReturn','other')),
  subject text NOT NULL CHECK (char_length(subject) BETWEEN 3 AND 120),
  priority text NOT NULL DEFAULT 'normal' CHECK (priority IN ('normal','urgent')),
  status text NOT NULL DEFAULT 'open' CHECK (status IN ('open','awaiting_traveler','resolved','closed')),
  version int NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX support_cases_owner ON support_cases(owner_id, updated_at DESC, id DESC);

CREATE TABLE support_messages (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  case_id uuid NOT NULL REFERENCES support_cases(id) ON DELETE CASCADE,
  author text NOT NULL CHECK (author IN ('traveler','agent','system')),
  body text NOT NULL CHECK (char_length(body) BETWEEN 1 AND 2000),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX support_messages_case ON support_messages(case_id, id);

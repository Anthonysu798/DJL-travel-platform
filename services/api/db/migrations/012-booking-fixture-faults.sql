CREATE TABLE mock_booking_faults (
 booking_id uuid PRIMARY KEY REFERENCES travel_bookings(id),
 refund_outage boolean NOT NULL
);

// Synthetic trips for the My Trips, receipt and cancellation tests and
// goldens (P5). No real people, references or payment data. The test clock
// is Thu, Jan 7, 2027 at 09:00 (test/support/fakes.dart).
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/core/traveler_session.dart';

import '../../support/fake_transport.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';

/// A stay at a synthetic Toronto hotel, Fri, Jan 8 to Sun, Jan 10, 2027,
/// with a fee tier until the day before check-in.
Trip stayTrip({
  String id = 'SYN-7Q4K-28MX',
  String title = 'The Harbourfront',
  String status = 'confirmed',
  String paymentStatus = 'captured',
  String startDate = '2027-01-08',
  String endDate = '2027-01-10',
  String room = 'Lake View King',
  int totalMinor = 48600,
  int refundedMinor = 0,
  int version = 1,
  Map<String, dynamic>? cancellation = const {
    'tier': 'fee',
    'feeMinor': 2500,
    'deadlineAt': '2027-01-07T20:00:00.000Z',
  },
  String? refundStatus,
  List<String> capabilities = const ['book', 'cancel'],
  Map<String, dynamic> extra = const {},
}) => Trip(
  id: id,
  kind: 'hotel',
  title: title,
  status: status,
  supplierStatus: status == 'confirmed' ? 'accepted' : 'pending',
  paymentStatus: paymentStatus,
  riskStatus: status == 'held' ? 'hold' : 'allow',
  currency: 'USD',
  totalMinor: totalMinor,
  refundedMinor: refundedMinor,
  version: version,
  terms: 'Cancel before the deadline for a refund less a USD 25.00 fee.',
  details: {
    'capabilities': capabilities,
    'startDate': startDate,
    'endDate': endDate,
    'checkIn': startDate,
    'checkOut': endDate,
    'nights': 2,
    'guests': 1,
    'room': room,
    'destination': 'Toronto',
    'timeZone': 'America/Toronto',
    'localCheckInTime': '15:00',
    'localCheckOutTime': '11:00',
    'passengerName': 'Sample Traveler',
    'cancellationDeadline': '2027-01-07T15:00:00',
    'cancellationTimeZone': 'America/Toronto',
    'cancellationDeadlineAt': '2027-01-07T20:00:00.000Z',
    'cancellation': ?cancellation,
    'refundStatus': ?refundStatus,
    ...extra,
  },
);

/// A one-way synthetic flight, Toronto to Belize City on Sun, Feb 7, 2027.
Trip fareTrip({
  String id = 'SYN-3F8D-61QA',
  String status = 'ticketed',
  int stops = 0,
}) => Trip(
  id: id,
  kind: 'flight',
  title: 'Synthetic Air 101',
  status: status,
  supplierStatus: 'accepted',
  paymentStatus: 'captured',
  riskStatus: 'allow',
  currency: 'USD',
  totalMinor: 44500,
  refundedMinor: 0,
  version: 1,
  terms: 'Synthetic fare rules.',
  details: {
    'capabilities': const ['book'],
    'startDate': '2027-02-07',
    'origin': 'YYZ',
    'destination': 'BZE',
    'passengers': 1,
    'cabin': 'Economy',
    'baggage': 'Cabin bag',
    'segments': [
      {
        'origin': 'YYZ',
        'destination': 'BZE',
        'departureLocal': '2027-02-07T08:10:00-05:00',
        'arrivalLocal': '2027-02-07T12:05:00-06:00',
        'stops': stops,
        if (stops == 1) 'layover': 'MIA',
        'durationMinutes': 295,
      },
    ],
  },
);

/// A synthetic economy rental at Toronto Pearson, Sat, Feb 6 to Tue, Feb 9,
/// 2027.
Trip rentalTrip({
  String id = 'SYN-9C2R-40LK',
  String status = 'confirmed',
  String? refundStatus,
  int refundedMinor = 0,
  String paymentStatus = 'captured',
}) => Trip(
  id: id,
  kind: 'car',
  title: 'Kia Rio or similar',
  status: status,
  supplierStatus: 'accepted',
  paymentStatus: paymentStatus,
  riskStatus: 'allow',
  currency: 'USD',
  totalMinor: 13221,
  refundedMinor: refundedMinor,
  version: 1,
  terms: 'Free cancellation until 24 hours before pick-up.',
  details: {
    ...carDetails(),
    'capabilities': const ['book', 'receipt', 'cancel', 'refund'],
    'passengerName': 'Synthetic Driver',
    'refundStatus': ?refundStatus,
  },
);

/// A stay the server sent without dates: My Trips lists it under "Other
/// bookings", with no date gutter.
Trip undatedStayTrip() => stayTrip(
  id: 'SYN-3H7J-41RA',
  title: 'Lakeshore Inn',
  startDate: '',
  endDate: '',
  room: 'Garden Double',
  cancellation: null,
);

/// A trip of a kind this build cannot show.
Trip transferTrip() => Trip(
  id: 'SYN-5T1X-77PB',
  kind: 'transfer',
  title: 'Synthetic Airport Transfer',
  status: 'confirmed',
  supplierStatus: 'accepted',
  paymentStatus: 'captured',
  riskStatus: 'allow',
  currency: 'USD',
  totalMinor: 9900,
  refundedMinor: 0,
  version: 1,
  terms: 'Synthetic transfer terms.',
  details: const {
    'capabilities': ['book', 'cancel'],
    'startDate': '2027-03-02',
  },
);

/// The ledger the goldens show: the next stay, a flight, a pending stay, a
/// past stay and a cancelled rental whose refund is pending.
List<Trip> ledgerTrips() => [
  rentalTrip(status: 'cancelled', refundStatus: 'pending'),
  stayTrip(
    id: 'SYN-8M2N-15YC',
    title: 'Yorkville Court',
    status: 'pending',
    paymentStatus: 'authorized',
    startDate: '2027-03-12',
    endDate: '2027-03-14',
    room: 'Studio King',
    totalMinor: 42700,
    cancellation: null,
  ),
  fareTrip(),
  stayTrip(),
  stayTrip(
    id: 'SYN-2P6Q-90DE',
    title: 'Coal Harbour Suites',
    startDate: '2026-11-20',
    endDate: '2026-11-22',
    room: 'Harbour Queen',
    totalMinor: 39800,
    cancellation: null,
  ),
];

/// A cancellation quote for [stayTrip]: a USD 25.00 fee, the rest back to
/// the original payment, valid until 09:47 Toronto time.
CancellationQuote stayQuote({
  String tier = 'fee',
  int feeMinor = 2500,
  String expiresAt = '2027-01-07T14:47:00.000Z',
}) => CancellationQuote(
  id: 'synthetic-cancel-quote',
  tripId: 'SYN-7Q4K-28MX',
  feeMinor: feeMinor,
  refundMinor: 48600 - feeMinor,
  currency: 'USD',
  expiresAt: expiresAt,
  tier: tier,
  deadlineAt: '2027-01-07T20:00:00.000Z',
);

/// A signed-in session holding a purchase whose outcome is unknown (the
/// connection dropped while it was sent), so My Trips offers "Retry same
/// purchase" with the same key. [transport] answers the retry.
Future<TravelerSession> sessionWithPendingPurchase({
  FakeTransport? transport,
}) async {
  final fake = transport ?? FakeTransport();
  final session = await testSession(transport: fake, signedInAs: 'traveler_A');
  final answer = fake.requests.length;
  fake.on(
    'POST',
    '/v1/bookings',
    (_) => throw const TravelFailure('offline', uncertain: true),
  );
  try {
    await session.submit(
      SubmittedPurchase.start(
        const Purchase(
          quoteId: 'synthetic-quote',
          paymentToken: 'tok_mock_success',
          acceptedTotalMinor: 31600,
        ),
      ),
    );
  } on TravelFailure {
    // The outcome is unknown: the session keeps the key.
  }
  assert(fake.requests.length == answer + 1, 'one purchase was sent');
  return session;
}

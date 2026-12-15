import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/trips/data/trips_repository.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (booking, payment, label) in [
    ('confirmed', 'captured', 'Paid'),
    ('held', 'not_started', 'Pending'),
    ('declined', 'not_started', 'No payment collected'),
  ]) {
    testWidgets('$booking receipt shows $label', (tester) async {
      final trip = Trip(
        id: 'synthetic-trip',
        kind: 'hotel',
        title: 'Synthetic hotel',
        status: booking,
        supplierStatus: booking == 'confirmed' ? 'accepted' : 'not_started',
        paymentStatus: payment,
        riskStatus: 'allow',
        currency: 'USD',
        totalMinor: 10000,
        refundedMinor: 0,
        version: 1,
        terms: 'Synthetic terms',
        details: const {},
      );
      final session = TravelerSession(TravelApi());
      await tester.pumpWidget(
        MaterialApp(
          home: ReceiptPage(
            session: session,
            repository: ApiTripsRepository(session.api),
            initial: trip,
          ),
        ),
      );
      expect(find.text(label), findsOneWidget);
    });
  }
}

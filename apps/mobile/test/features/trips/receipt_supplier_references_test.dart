// Contract v1.2.6: the receipt shows the supplier's own references
// (Trip.supplierReferences) under the booking reference, each with a copy
// action. Synthetic references only.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/features/trips/presentation/view_models/trip_labels.dart';
import 'package:djl_travel/features/trips/presentation/widgets/receipt_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import 'trip_fixtures.dart';

Trip _withReferences(Trip trip, SupplierReferences? references) =>
    Trip.fromJson({
      ...trip.toJson(),
      if (references != null) 'supplierReferences': references.toJson(),
    });

const _flightReferences = SupplierReferences(
  confirmationCode: 'Q7XK2M',
  documents: [
    SupplierDocument(type: 'e_ticket', reference: '9990000000017'),
    SupplierDocument(type: 'e_ticket', reference: '9990000000024'),
  ],
);

const _stayReferences = SupplierReferences(
  confirmationCode: 'H123456789',
  documents: [SupplierDocument(type: 'voucher', reference: 'HV12345678')],
);

Future<void> _open(WidgetTester tester, Trip trip) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(420, 2400);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final session = await testSession(signedInAs: 'traveler_A');
  await tester.pumpWidget(
    TestApp(
      services: testServices(
        session,
        trips: FakeTripsRepository(onGet: (_) async => trip),
      ),
      home: const Scaffold(body: Center(child: Text('Under the receipt'))),
    ),
  );
  AppNavigator.push(
    tester.element(find.text('Under the receipt')),
    ReceiptRoute(trip),
  );
  await tester.pumpAndSettle();
}

List<String> _clipboard(WidgetTester tester) {
  final copied = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return copied;
}

void main() {
  testWidgets('without supplier references the receipt shows only the '
      'booking reference', (tester) async {
    await _open(tester, stayTrip());
    expect(find.byType(ReferenceBlock), findsOneWidget);
    expect(find.text('Hotel confirmation code'), findsNothing);
  });

  testWidgets('a flight shows its airline booking reference and each '
      'e-ticket after the booking reference', (tester) async {
    await _open(tester, _withReferences(fareTrip(), _flightReferences));
    expect(find.byType(ReferenceBlock), findsNWidgets(4));
    expect(find.text('Airline booking reference'), findsOneWidget);
    expect(find.text('Q7XK2M'), findsOneWidget);
    expect(find.text('E-ticket 1'), findsOneWidget);
    expect(find.text('9990000000017'), findsOneWidget);
    expect(find.text('E-ticket 2'), findsOneWidget);
    expect(find.text('9990000000024'), findsOneWidget);
    // Below the trip's own booking reference.
    final booking = tester.getTopLeft(find.text('Booking reference')).dy;
    final airline = tester.getTopLeft(find.text('Airline booking reference'));
    expect(airline.dy, greaterThan(booking));
  });

  testWidgets('a stay names its hotel confirmation code and voucher', (
    tester,
  ) async {
    await _open(tester, _withReferences(stayTrip(), _stayReferences));
    expect(find.text('Hotel confirmation code'), findsOneWidget);
    expect(find.text('H123456789'), findsOneWidget);
    expect(find.text('Voucher'), findsOneWidget);
    expect(find.text('HV12345678'), findsOneWidget);
  });

  testWidgets('copying a supplier reference copies it and announces it', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final copied = _clipboard(tester);
    await _open(tester, _withReferences(stayTrip(), _stayReferences));
    final copy = find.bySemanticsLabel('Copy hotel confirmation code');
    expect(copy, findsOneWidget);
    expect(find.bySemanticsLabel('Copy voucher'), findsOneWidget);
    tester.takeAnnouncements();
    await tester.tap(copy);
    await tester.pump();
    expect(copied, ['H123456789']);
    expect(
      tester.takeAnnouncements().map((a) => a.message),
      contains('Hotel confirmation code copied'),
    );
    expect(find.text('Copied'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Copied'), findsNothing);
    semantics.dispose();
  });

  test('labels follow the kind and the document type', () {
    expect(supplierConfirmationLabel('flight'), 'Airline booking reference');
    expect(supplierConfirmationLabel('hotel'), 'Hotel confirmation code');
    expect(supplierConfirmationLabel('car'), 'Rental confirmation');
    expect(supplierConfirmationLabel('transfer'), 'Supplier reference');
    expect(
      supplierDocumentLabels(const [
        SupplierDocument(type: 'e_ticket', reference: '1'),
        SupplierDocument(type: 'voucher', reference: '2'),
        SupplierDocument(type: 'boarding_pass', reference: '3'),
      ]),
      ['E-ticket', 'Voucher', 'Document'],
    );
    expect(
      supplierDocumentLabels(const [
        SupplierDocument(type: 'voucher', reference: '1'),
        SupplierDocument(type: 'voucher', reference: '2'),
      ]),
      ['Voucher 1', 'Voucher 2'],
    );
  });

  test('tripAs keeps the supplier references', () {
    final trip = _withReferences(stayTrip(), _stayReferences);
    expect(
      tripAs(trip, status: 'cancelled').supplierReferences?.confirmationCode,
      'H123456789',
    );
  });
}

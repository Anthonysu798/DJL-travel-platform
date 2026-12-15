import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a hotel result with a photo keeps the actionable button role', (
    tester,
  ) async {
    const offer = Offer(
      id: 'hotel-nonrefundable',
      kind: 'hotel',
      title: 'Harbour House',
      subtitle: 'Belize City',
      currency: 'USD',
      totalMinor: 27000,
      baseMinor: 24000,
      taxMinor: 3000,
      propertyFeeMinor: 1200,
      unitMinor: 13500,
      terms: 'Synthetic offer.',
      capabilities: ['book'],
      details: {'nights': 2, 'stayTotalMinor': 28200},
    );
    final handle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: HotelResult(offer: offer, onTap: () {}),
            ),
          ),
        ),
      );
      final card = tester
          .getSemantics(find.text(offer.title))
          .getSemanticsData();
      expect(card.flagsCollection.isButton, isTrue);
      expect(card.flagsCollection.isImage, isFalse);
      expect(card.hasAction(SemanticsAction.tap), isTrue);
    } finally {
      handle.dispose();
    }
  });
}

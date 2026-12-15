// Checkout's quote face and cancellation summary (docs/design/mobile.md
// 6.10): the words come from the offer and the quote's tier exactly as the
// shared presenters word them, drawn with the design system's quote face,
// dated route and toned tier block (F1d).
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/offer_kind.dart';
import 'package:djl_travel/features/checkout/presentation/widgets/checkout_document.dart';
import 'package:djl_travel/shared/offer_kinds/offer_kind_view.dart';
import 'package:djl_travel/shared/widgets/travel_widgets.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures.dart';
import 'checkout_fixtures.dart';

/// The words [OfferKindView.cancellationBeforePurchase] renders, in order.
List<String> _kindWords(List<Widget> lines) => [
  for (final line in lines)
    switch (line) {
      BookingLine(:final value) => value,
      CancellationEndedNote(:final sentence) => sentence,
      Text(:final data?) => data,
      _ => throw StateError('Unexpected line $line'),
    },
];

List<String> _summaryWords(CancellationSummary? summary) => [
  ?summary?.sentence,
  ?summary?.note,
];

void main() {
  group('the quote\'s tier summary words every tier as the offer views do', () {
    final now = DateTime.utc(2027, 1, 7, 9);
    final after = DateTime.utc(2027, 3, 1);
    const statuses = [
      CancellationStatus(
        tier: 'free',
        feeMinor: 0,
        deadlineAt: '2027-02-05T15:00:00.000Z',
      ),
      CancellationStatus(
        tier: 'fee',
        feeMinor: 2500,
        deadlineAt: '2027-02-05T21:00:00.000Z',
      ),
      CancellationStatus(
        tier: 'late',
        feeMinor: 1500,
        deadlineAt: '2027-02-06T15:00:00.000Z',
        lateFeeMinor: 1500,
      ),
      CancellationStatus(tier: 'none'),
      CancellationStatus(tier: 'free', feeMinor: 0),
      CancellationStatus(tier: 'mystery', deadlineAt: '2027-02-05T15:00:00Z'),
    ];
    for (final kind in OfferKind.values) {
      final view = offerKindView(kind.wire)!;
      final details = switch (kind) {
        OfferKind.car => carDetails(),
        OfferKind.flight => flightOffer.details,
        OfferKind.hotel => compStay().details,
      };
      for (final status in statuses) {
        for (final (label, at) in [('before', now), ('after', after)]) {
          for (final refundable in [true, false]) {
            test('${kind.wire} ${status.tier} $label the deadline, '
                '${refundable ? 'refundable' : 'nonrefundable'}', () {
              expect(
                _summaryWords(
                  view.cancellationSummary(
                    details,
                    status,
                    'USD',
                    at,
                    refundable: refundable,
                  ),
                ),
                _kindWords(
                  view.cancellationBeforePurchase(
                    details,
                    status,
                    'USD',
                    at,
                    refundable: refundable,
                  ),
                ),
              );
            });
          }
        }
      }
    }

    test('no tier: no summary', () {
      expect(
        offerKindView('hotel')!.cancellationSummary(const {}, null, 'USD', now),
        isNull,
      );
    });

    test('tones follow the web: free mint, fee, late and ended amber, none '
        'neutral', () {
      final view = offerKindView('hotel')!;
      TierTone? tone(CancellationStatus status, DateTime at) =>
          view.cancellationSummary(compStay().details, status, 'USD', at)?.tone;
      expect(tone(statuses[0], now), TierTone.free);
      expect(tone(statuses[1], now), TierTone.fee);
      expect(tone(statuses[2], now), TierTone.late);
      expect(tone(statuses[3], now), TierTone.none);
      expect(tone(statuses[0], after), TierTone.ended);
    });

    test('summaries compare by value', () {
      const a = CancellationSummary('Free', TierTone.free);
      expect(a, const CancellationSummary('Free', TierTone.free));
      expect(
        a.hashCode,
        const CancellationSummary('Free', TierTone.free).hashCode,
      );
      expect(
        a,
        isNot(const CancellationSummary('Free', TierTone.free, note: 'x')),
      );
      expect(a.toString(), contains('Free'));
    });
  });

  group('OfferFace', () {
    test('a stay: room and party, its photo, times in its place', () {
      final face = OfferFace.of(compStay(), OfferKind.hotel);
      expect(face.title, 'The Harbourfront');
      expect(face.subtitle, 'Lake View King · 1 guest');
      expect(face.caption, 'Jan 8 – 10 · 2 nights');
      expect(face.zoneNote, 'Times shown in Toronto time');
      expect(face.photo, isA<AssetImage>());
      final route = face.routes.single;
      expect(route.timed, isTrue);
      expect(route.from.label, 'Check-in');
      expect(route.from.value, '15:00');
      expect(route.from.detail, 'Fri, Jan 8, 2027');
      expect(route.to.value, '11:00');
      expect(route.span, '2 nights');
    });

    test('a stay without times shows its days; nights from the dates', () {
      final face = OfferFace.of(hotelOffer, OfferKind.hotel);
      expect(face.subtitle, 'Synthetic garden room · 2 guests');
      expect(face.photo, isNull);
      expect(face.zoneNote, isNull);
      final route = face.routes.single;
      expect(route.timed, isFalse);
      expect(route.from.value, 'Sat, Feb 6');
      expect(route.from.detail, isNull);

      final bare = Offer.fromJson({
        ...hotelOffer.toJson(),
        'details': {'startDate': '2027-01-30', 'endDate': '2027-02-01'},
      });
      final counted = OfferFace.of(bare, OfferKind.hotel);
      expect(counted.subtitle, hotelOffer.subtitle);
      expect(counted.caption, 'Jan 30 – Feb 1 · 2 nights');
      expect(counted.routes.single.span, '2 nights');

      final sameDay = Offer.fromJson({
        ...hotelOffer.toJson(),
        'details': {
          'checkIn': '2027-01-30',
          'checkOut': '2027-02-01',
          'nights': 0,
        },
      });
      // A count the catalog cannot give falls back to the range.
      expect(
        OfferFace.of(sameDay, OfferKind.hotel).routes.single.span,
        'Sat, Jan 30 – Mon, Feb 1',
      );

      final undated = Offer.fromJson({
        ...hotelOffer.toJson(),
        'details': const <String, dynamic>{},
      });
      final empty = OfferFace.of(undated, OfferKind.hotel);
      expect(empty.caption, hotelOffer.subtitle);
      expect(empty.routes, isEmpty);
    });

    test('a fare: each leg between its airports, with the duration', () {
      final face = OfferFace.of(compFare, OfferKind.flight);
      expect(face.subtitle, compFare.subtitle);
      expect(face.caption, 'Sat, Jan 9 · 1 passenger');
      final leg = face.routes.single;
      expect(leg.from.label, 'YYZ');
      expect(leg.from.value, '08:10');
      expect(leg.to.label, 'BZE');
      expect(leg.to.value, '12:05');
      expect(leg.span, '4 h 55 min');

      final twoLegs = Offer.fromJson({
        ...compFare.toJson(),
        'details': {
          ...compFare.details,
          'endDate': '2027-01-16',
          'passengers': 2,
          'segments': [
            {
              'origin': 'YYZ',
              'destination': 'BZE',
              'departureLocal': '2027-01-09T08:10:00-05:00',
              'arrivalLocal': '2027-01-09T12:05:00-06:00',
              'stops': 1,
            },
            {
              'origin': 'BZE',
              'destination': 'YYZ',
              'departureLocal': '2027-01-16T13:00:00-06:00',
              'arrivalLocal': '2027-01-16T19:00:00-05:00',
            },
            {'origin': 'YYZ'},
          ],
        },
      });
      final round = OfferFace.of(twoLegs, OfferKind.flight);
      expect(round.caption, 'Jan 9 – 16 · 2 passengers');
      expect(round.routes.map((leg) => leg.span), ['1 stop', 'Nonstop']);
    });

    test('a rental: its dates and days; its own lines show the route', () {
      final face = OfferFace.of(carOffer, OfferKind.car);
      expect(face.caption, 'Feb 6 – 9 · 3 days');
      expect(face.routes, isEmpty);
    });

    test('a kind this build cannot show: the title and subtitle only', () {
      final face = OfferFace.of(unknownKindOffer, null);
      expect(face.title, unknownKindOffer.title);
      expect(face.caption, unknownKindOffer.subtitle);
      expect(face.routes, isEmpty);
    });

    test('counts read naturally', () {
      expect(countOf(1, 'guest'), '1 guest');
      expect(countOf(3, 'night'), '3 nights');
    });
  });

  group('the face on screen', () {
    Widget host(Widget child, {double scale = 1}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(402, 874),
          textScaler: TextScaler.linear(scale),
        ),
        child: Scaffold(
          body: SingleChildScrollView(
            child: Padding(padding: const EdgeInsets.all(16), child: child),
          ),
        ),
      ),
    );

    testWidgets('routes stack when their anchors do not fit on one line', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 874);
      addTearDown(tester.view.reset);
      final face = OfferFace.of(compStay(), OfferKind.hotel);
      // The test font draws every glyph a full em wide: the anchors cannot
      // share a line, so the route stacks instead of overflowing.
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) =>
                quoteFace(face, route: faceRoutes(context, face)),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(DatedRoute), findsOneWidget);
      // DatedRoute stacks by itself (F1d), at the column's full width:
      // check-out sits under check-in, both from the leading edge.
      expect(
        tester.getTopLeft(find.text('Check-out')).dy,
        greaterThan(tester.getBottomLeft(find.text('Fri, Jan 8, 2027')).dy),
      );
      expect(
        tester.getTopLeft(find.text('Check-out')).dx,
        tester.getTopLeft(find.text('Check-in')).dx,
      );
    });

    testWidgets('routes stay side by side when both ends fit', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 874);
      addTearDown(tester.view.reset);
      final face = OfferFace.of(compStay(), OfferKind.hotel);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Builder(
                builder: (context) =>
                    quoteFace(face, route: faceRoutes(context, face)),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      // One line: the two ends share their top, check-out at the far edge.
      expect(
        tester.getTopLeft(find.text('Check-out')).dy,
        tester.getTopLeft(find.text('Check-in')).dy,
      );
      expect(
        tester.getTopLeft(find.text('Check-out')).dx,
        greaterThan(tester.getTopRight(find.text('Fri, Jan 8, 2027')).dx),
      );
    });

    testWidgets('legs are ruled apart; no routes draw nothing', (tester) async {
      final face = OfferFace(
        title: 'Two legs',
        subtitle: '',
        caption: '',
        routes: [
          for (final span in ['1 h', '2 h'])
            FaceRoute(
              from: const RouteAnchor(label: 'A', value: '1'),
              to: const RouteAnchor(label: 'B', value: '2'),
              span: span,
              timed: false,
            ),
        ],
      );
      late Widget? none;
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) {
              none = faceRoutes(
                context,
                const OfferFace(title: 'x', subtitle: 'y', caption: 'z'),
              );
              return quoteFace(face, route: faceRoutes(context, face));
            },
          ),
        ),
      );
      expect(none, isNull);
      expect(find.byType(DatedRoute), findsNWidgets(2));
      expect(find.byType(Hairline), findsOneWidget);
      // No subtitle line for an empty subtitle.
      expect(find.text(''), findsNothing);
    });

    testWidgets('the photo leaves from 175% text', (tester) async {
      final face = OfferFace.of(compStay(), OfferKind.hotel);
      await tester.pumpWidget(host(quoteFace(face)));
      expect(find.byType(PhotoFrame), findsOneWidget);
      await tester.pumpWidget(host(quoteFace(face), scale: 2));
      expect(find.byType(PhotoFrame), findsNothing);
    });

    testWidgets('under Increase Contrast the tier panel gains its border', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(highContrast: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(highContrast: true),
              child: tierBlock(
                const CancellationSummary('Free', TierTone.free),
              ),
            ),
          ),
        ),
      );
      final box = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(TierBlock),
              matching: find.byType(Container),
            )
            .first,
      );
      expect((box.decoration! as BoxDecoration).border, isNotNull);
    });

    testWidgets('the tier panel: labelled, its sentence and a late note', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        host(
          Column(
            children: [
              tierBlock(
                const CancellationSummary(
                  'USD 15.00 fee until pick-up',
                  TierTone.late,
                  note: freeCancellationHasEnded,
                ),
              ),
              tierBlock(
                const CancellationSummary(noRefundAfterBooking, TierTone.none),
              ),
              tierBlock(
                const CancellationSummary('Free until Fri', TierTone.free),
              ),
            ],
          ),
        ),
      );
      expect(find.text('Cancellation'), findsNWidgets(3));
      expect(find.text(freeCancellationHasEnded), findsOneWidget);
      // Each panel is read as one node, label first.
      expect(
        tester.getSemantics(find.text('USD 15.00 fee until pick-up')),
        matchesSemantics(
          label:
              'Cancellation\nUSD 15.00 fee until pick-up\nFree cancellation has ended.',
        ),
      );
      semantics.dispose();
    });
  });
}

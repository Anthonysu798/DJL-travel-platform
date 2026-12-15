// Hotel detail (docs/design/mobile.md 6.7): the photo, the category pill,
// the stay route panel, "Your room", and the Ink price stub with "2 nights ·
// Feb 6 – 8" whose facts open the price details sheet. The stub repeats the
// page's total, so a total is counted once in the page body and once in the
// stub (PM decision 61, item 12).
//
// Laid out through the F1d detail hooks (HotelDetailView): the photo as the
// hero, flown in from its result card; the category above the name; the
// amenity glyphs; the Cancellation section with its timeline before Price
// details; the toned tier block in the price details sheet.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/features/hotels/presentation/widgets/hotel_kind_view.dart';
import 'package:djl_travel/shared/offer_kinds/offer_kind_view.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:djl_travel/shared/widgets/travel_widgets.dart' show BookingLine;
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/finders.dart';
import '../../support/fixtures.dart';
import '../../support/icons.dart';

/// The Toronto deadline of the tiers below, and the test clock's distance
/// from it (the clock reads Thu, Jan 7, 2027 at 09:00 by default).
const _deadline = '2027-02-05T20:00:00.000Z';

Map<String, dynamic> _tier(String tier) => {
  'tier': tier,
  'feeMinor': tier == 'free' ? 0 : 2500,
  'deadlineAt': tier == 'none' ? null : _deadline,
};

/// The Toronto wall time of [_deadline], as the details carry it.
const _dated = {
  'cancellationDeadline': '2027-02-05T15:00:00',
  'cancellationTimeZone': 'America/Toronto',
  'cancellationDeadlineAt': _deadline,
};

Offer _stay({
  Map<String, dynamic> details = const {},
  List<String> capabilities = const ['book', 'cancel'],
  int fee = 0,
}) => Offer.fromJson({
  ...hotelOffer.toJson(),
  'title': 'The Harbourfront',
  'subtitle': 'Toronto, Ontario, Canada',
  'capabilities': capabilities,
  'propertyFeeMinor': fee,
  'details': {
    ...hotelOffer.details,
    'room': 'Lake View King',
    'guests': 1,
    'timeZone': 'America/Toronto',
    'localCheckInTime': '15:00',
    'localCheckOutTime': '11:00',
    'photoPath': '/images/stays/harbourfront.webp',
    'category': 'waterfront',
    'amenities': ['Wi-Fi', 'Air conditioning', 'Pool'],
    ...details,
  },
});

Future<void> _pump(
  WidgetTester tester,
  Offer offer, {
  DateTime? today,
  Widget? home,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(402, 2600);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    TestApp(
      services: testServices(await testSession(), today: today),
      home: home ?? hotelOfferDetails(offer),
    ),
  );
  await tester.pumpAndSettle();
}

/// The timeline step whose "when" line is [when].
Finder _step(String when) =>
    find.ancestor(of: find.text(when), matching: find.byType(MergeSemantics));

void main() {
  testWidgets('the stay: photo, category, route panel and the room', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, _stay());
    expect(find.text('Hotel details'), findsOneWidget);
    expect(find.byType(PhotoFrame), findsOneWidget);
    expect(find.text('Waterfront'), findsOneWidget);
    expect(find.text('Lake View King'), findsOneWidget);
    expect(find.text('1 guest'), findsOneWidget);
    expect(spoken('Sat, Feb 6, 2027 · 15:00'), findsOneWidget);
    expect(spoken('Mon, Feb 8, 2027 · 11:00'), findsOneWidget);
    expect(find.text('2 nights'), findsOneWidget);
    expect(find.text('Times shown in'), findsOneWidget);
    expect(find.text('Toronto time'), findsOneWidget);
    // The route reads as one sentence.
    expect(
      find.bySemanticsLabel(
        'Check-in Sat, Feb 6, 2027 15:00, Check-out Mon, Feb 8, 2027 11:00, '
        '2 nights',
      ),
      findsOneWidget,
    );
    expect(find.text('Your room'), findsOneWidget);
    for (final amenity in ['Wi-Fi', 'Air conditioning', 'Pool']) {
      expect(find.text(amenity), findsOneWidget);
    }
    // The rating is never drawn.
    expect(find.textContaining('4.'), findsNothing);
    semantics.dispose();
  });

  testWidgets('the price stub leads with the total over the nights and '
      'dates; the total is once in the page and once in the stub', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, _stay());
    final stub = tester.widget<PriceStub>(priceStub());
    expect(stub.caption, '2 nights · Feb 6 – 8');
    expect(stub.lead, 'USD 316.00');
    expect(inPage(find.text('USD 316.00')), findsOneWidget);
    expect(
      find.descendant(of: priceStub(), matching: find.text('USD 316.00')),
      findsOneWidget,
    );
    expect(find.text('Review final quote'), findsOneWidget);

    // The facts open the price details sheet.
    await tester.tap(keptText('2 nights · Feb 6 – 8'));
    await tester.pumpAndSettle();
    expect(find.byType(PriceDetailsSheet), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('without category, amenities, times or zone the details show '
      'the dates alone and no pill', (tester) async {
    await _pump(
      tester,
      Offer.fromJson({
        ...hotelOffer.toJson(),
        'details': {...hotelOffer.details, 'category': 'castle'},
      }),
    );
    expect(spoken('Sat, Feb 6, 2027'), findsOneWidget);
    expect(spoken('Mon, Feb 8, 2027'), findsOneWidget);
    expect(find.text('Times shown in'), findsNothing);
    expect(find.text('Your room'), findsNothing);
    expect(find.text('Castle'), findsNothing);
    expect(find.text('Property photo unavailable'), findsOneWidget);
  });

  testWidgets('an offer that cannot be booked shows no stub', (tester) async {
    await _pump(tester, _stay(capabilities: const []));
    expect(priceStub(), findsNothing);
    expect(find.text('Review final quote'), findsNothing);
  });

  test('the stub caption needs the stay dates', () {
    expect(hotelPriceStubCaption(_stay()), '2 nights · Feb 6 – 8');
    expect(
      hotelPriceStubCaption(
        _stay(details: {'checkIn': '2027-01-31', 'checkOut': '2027-02-01'}),
      ),
      '1 night · Jan 31 – Feb 1',
    );
    expect(
      hotelPriceStubCaption(
        Offer.fromJson({
          ...hotelOffer.toJson(),
          'details': <String, dynamic>{},
        }),
      ),
      isNull,
    );
    expect(hotelCategoryLabels['ski'], 'Ski');
  });

  group('F1d hooks', () {
    testWidgets('the photo opens the page full bleed under its result '
        'card\'s tag; then the category, the name, the place and the panel', (
      tester,
    ) async {
      final offer = _stay();
      await _pump(tester, offer);
      final hero = find.byType(PhotoHero);
      expect(hero, findsOneWidget);
      expect(tester.widget<PhotoHero>(hero).tag, stayPhotoHeroTag(offer.id));
      expect(
        find.descendant(of: hero, matching: find.byType(PhotoFrame)),
        findsOneWidget,
      );
      final photo = tester.getRect(hero);
      expect(photo.top, 0);
      expect(photo.width, 402);
      expect(photo.height, OfferDetails.heroHeight);
      final category = tester.getRect(find.text('Waterfront'));
      final name = tester.getRect(find.text('The Harbourfront'));
      final place = tester.getRect(find.text('Toronto, Ontario, Canada'));
      final panel = tester.getRect(find.byType(HotelStayPanel));
      expect(category.top, greaterThan(photo.top));
      expect(name.top, greaterThan(category.bottom));
      expect(place.top, greaterThan(name.bottom));
      expect(panel.top, greaterThan(place.bottom));
      // The category is the lead, not a section under the photo.
      expect(
        tester.getTopLeft(find.byType(HotelStayPanel)).dy,
        greaterThan(tester.getBottomLeft(find.text('Waterfront')).dy),
      );
    });

    testWidgets('a stay without a photo keeps the labelled placeholder as '
        'its hero', (tester) async {
      await _pump(
        tester,
        Offer.fromJson({
          ...hotelOffer.toJson(),
          'details': {...hotelOffer.details},
        }),
      );
      expect(
        find.descendant(
          of: find.byType(PhotoHero),
          matching: find.text('Property photo unavailable'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Your room: Wi-Fi, Air conditioning and Pool carry their '
        'glyphs', (tester) async {
      await _pump(tester, _stay());
      for (final (amenity, icon) in [
        ('Wi-Fi', TravelIcons.wifi),
        ('Air conditioning', TravelIcons.airVent),
        ('Pool', TravelIcons.pool),
      ]) {
        final capsule = find.ancestor(
          of: find.text(amenity),
          matching: find.byType(Container),
        );
        expect(
          find.descendant(of: capsule.first, matching: findTravelIcon(icon)),
          findsOneWidget,
          reason: amenity,
        );
      }
    });

    testWidgets('denied: an amenity outside the map is its text alone', (
      tester,
    ) async {
      await _pump(
        tester,
        _stay(
          details: {
            'amenities': ['Sauna'],
          },
        ),
      );
      final capsule = find
          .ancestor(of: find.text('Sauna'), matching: find.byType(Container))
          .first;
      expect(
        find.descendant(of: capsule, matching: find.byType(TravelIcon)),
        findsNothing,
      );
      expect(hotelAmenityIcons.containsKey('Sauna'), isFalse);
    });

    testWidgets('Cancellation sits before Price details: the terms, then '
        'When you book, Cancelling now and Check-in, in one live region', (
      tester,
    ) async {
      await _pump(
        tester,
        _stay(details: {..._dated, 'cancellation': _tier('fee')}),
      );
      final heading = find.text('Cancellation');
      expect(heading, findsOneWidget);
      expect(
        tester.getTopLeft(heading).dy,
        lessThan(tester.getTopLeft(find.text('Price details')).dy),
      );
      final timeline = find.byType(CancellationTimeline);
      expect(timeline, findsOneWidget);
      // The section is the live region; the timeline is not a second one.
      expect(tester.widget<CancellationTimeline>(timeline).live, isFalse);
      final steps = tester.widget<CancellationTimeline>(timeline).steps;
      expect(
        [for (final step in steps) step.when],
        ['When you book', 'Cancelling now', 'Check-in'],
      );
      expect(steps[0].what, 'USD 316.00 paid online');
      expect(
        steps[1].what,
        'USD 25.00 fee until Fri, Feb 5, 2027 · 15:00 (Toronto time)',
      );
      expect(steps[1].tier, TierTone.fee);
      expect(steps[1].current, isTrue);
      expect(steps[2].what, 'Sat, Feb 6, 2027 · 15:00 (Toronto time)');
      final region = find.ancestor(
        of: timeline,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.liveRegion == true,
        ),
      );
      expect(region, findsOneWidget);
      expect(
        find.descendant(of: region, matching: find.text(hotelOffer.terms)),
        findsOneWidget,
      );
      // Nothing repeats under the price.
      expect(
        find.byWidgetPredicate(
          (widget) => widget is BookingLine && widget.label == 'Cancellation',
        ),
        findsNothing,
      );
    });

    testWidgets('free: the free line is current, in the free tone', (
      tester,
    ) async {
      await _pump(
        tester,
        _stay(details: {..._dated, 'cancellation': _tier('free')}),
      );
      final steps = tester
          .widget<CancellationTimeline>(find.byType(CancellationTimeline))
          .steps;
      expect(
        steps[1].what,
        'Free until Fri, Feb 5, 2027 · 15:00 (Toronto time)',
      );
      expect(steps[1].tier, TierTone.free);
    });

    testWidgets('late: "Free cancellation has ended." opens the section in '
        'place of the terms; the fee line is current', (tester) async {
      await _pump(
        tester,
        _stay(details: {..._dated, 'cancellation': _tier('late')}),
      );
      expect(find.text('Free cancellation has ended.'), findsOneWidget);
      expect(find.text(hotelOffer.terms), findsNothing);
      expect(
        tester.getTopLeft(find.text('Free cancellation has ended.')).dy,
        lessThan(tester.getTopLeft(find.byType(CancellationTimeline)).dy),
      );
      final steps = tester
          .widget<CancellationTimeline>(find.byType(CancellationTimeline))
          .steps;
      expect(steps[1].tier, TierTone.late);
      expect(steps[1].what, startsWith('USD 25.00 fee until'));
    });

    testWidgets('none: one neutral block with the cancel glyph, no timeline '
        'and no deadline step', (tester) async {
      await _pump(
        tester,
        _stay(
          capabilities: const ['book'],
          details: {'cancellation': _tier('none')},
        ),
      );
      final block = find.byType(TierBlock);
      expect(block, findsOneWidget);
      expect(tester.widget<TierBlock>(block).tier, TierTone.none);
      expect(tester.widget<TierBlock>(block).text, 'No refund after booking.');
      expect(find.text('Cancellation'), findsOneWidget);
      expect(find.byType(CancellationTimeline), findsNothing);
      expect(find.text('When you book'), findsNothing);
      expect(find.text(hotelOffer.terms), findsNothing);
    });

    testWidgets('a deadline passing while the page is open swaps the line '
        'for the exact ended sentence in the same timeline', (tester) async {
      final before = DateTime.parse(
        _deadline,
      ).subtract(const Duration(minutes: 10)).toLocal();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 2600);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession(), today: before),
          home: hotelOfferDetails(
            _stay(details: {..._dated, 'cancellation': _tier('free')}),
          ),
        ),
      );
      await tester.pump();
      final timeline = tester.element(find.byType(CancellationTimeline));
      expect(find.textContaining('Free until'), findsOneWidget);
      await tester.pump(const Duration(minutes: 10));
      expect(find.textContaining('Free until'), findsNothing);
      const ended =
          'Free cancellation ended at Fri, Feb 5, 2027 · 15:00 (Toronto '
          'time). Get a fresh quote to see the current terms.';
      expect(
        find.descendant(of: _step('Cancelling now'), matching: keptText(ended)),
        findsOneWidget,
      );
      // The same timeline, the same steps in the same order: only the line
      // in force changed (the generic terms above it are hidden from that
      // instant, PM decision 8).
      expect(tester.element(find.byType(CancellationTimeline)), same(timeline));
      expect(find.text(hotelOffer.terms), findsNothing);
      final steps = tester
          .widget<CancellationTimeline>(find.byType(CancellationTimeline))
          .steps;
      expect(
        [for (final step in steps) step.when],
        ['When you book', 'Cancelling now', 'Check-in'],
      );
      expect(steps[1].tier, TierTone.ended);
      expect(steps[1].current, isTrue);
    });

    testWidgets('denied: without a server tier there is no Cancellation '
        'section; the terms stay under the price', (tester) async {
      await _pump(tester, _stay());
      expect(find.byType(CancellationTimeline), findsNothing);
      expect(find.text('Cancellation'), findsNothing);
      expect(
        tester.getTopLeft(find.text(hotelOffer.terms)).dy,
        greaterThan(tester.getTopLeft(find.text('Price details')).dy),
      );
    });

    testWidgets('denied: an unknown tier is not guessed', (tester) async {
      await _pump(
        tester,
        _stay(
          details: {
            'cancellation': {'tier': 'partial', 'feeMinor': 100},
          },
        ),
      );
      expect(find.byType(CancellationTimeline), findsNothing);
      expect(find.text('Cancellation'), findsNothing);
    });

    testWidgets('the price details sheet shows the tier on its toned block', (
      tester,
    ) async {
      await _pump(
        tester,
        _stay(details: {..._dated, 'cancellation': _tier('fee')}),
      );
      await tester.tap(keptText('2 nights · Feb 6 – 8'));
      await tester.pumpAndSettle();
      final block = find.descendant(
        of: find.byType(PriceDetailsSheet),
        matching: find.byType(TierBlock),
      );
      expect(block, findsOneWidget);
      expect(tester.widget<TierBlock>(block).tier, TierTone.fee);
      expect(tester.widget<TierBlock>(block).label, 'Cancellation');
    });

    test('denied: the registry keeps the plain hotel page; only the app\'s '
        'entry point lays it out through the hooks', () {
      expect(offerKindView('hotel'), isA<HotelKindView>());
      expect(offerKindView('hotel'), isNot(isA<HotelDetailView>()));
      final details = hotelOfferDetails(_stay()) as OfferDetails;
      expect(details.kindView, isA<HotelDetailView>());
      expect(details.priceStub, isTrue);
    });

    testWidgets('denied: the plain page keeps its photo and category in the '
        'page and has no hero', (tester) async {
      await _pump(
        tester,
        _stay(details: {..._dated, 'cancellation': _tier('fee')}),
        home: OfferDetails(
          offer: _stay(details: {..._dated, 'cancellation': _tier('fee')}),
        ),
      );
      expect(find.byType(PhotoHero), findsNothing);
      expect(find.byType(PhotoFrame), findsOneWidget);
      expect(find.byType(CancellationTimeline), findsNothing);
      // The amenity glyphs are the kind's, on either page.
      expect(findTravelIcon(TravelIcons.wifi), findsOneWidget);
    });

    testWidgets('the photo flies from its result card to the detail', (
      tester,
    ) async {
      await _pump(tester, _stay(), home: _CardThenDetail(offer: _stay()));
      final card = tester.getRect(find.byType(PhotoFrame));
      await tester.tap(find.byType(HotelResult));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      // In flight: the one photo on stage is the flight's, between the
      // card and the hero, neither in the card nor in the page.
      final onStage = find.byType(PhotoFrame);
      expect(onStage, findsOneWidget);
      expect(
        find.descendant(of: find.byType(OfferDetails), matching: onStage),
        findsNothing,
      );
      expect(
        find.descendant(of: find.byType(HotelResult), matching: onStage),
        findsNothing,
      );
      expect(tester.getRect(onStage), isNot(card));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(OfferDetails),
          matching: find.byType(PhotoFrame),
        ),
        findsOneWidget,
      );
    });

    testWidgets('denied: a card without the tag shares no photo, so the '
        'detail draws its own', (tester) async {
      await _pump(
        tester,
        _stay(),
        home: _CardThenDetail(offer: _stay(), tagged: false),
      );
      await tester.tap(find.byType(HotelResult));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(
        find.descendant(
          of: find.byType(OfferDetails),
          matching: find.byType(PhotoFrame),
        ),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
    });
  });
}

/// A result card that pushes the stay's detail, as the results do.
class _CardThenDetail extends StatelessWidget {
  const _CardThenDetail({required this.offer, this.tagged = true});

  final Offer offer;
  final bool tagged;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SingleChildScrollView(
      child: HotelResult(
        offer: offer,
        heroTag: tagged ? stayPhotoHeroTag(offer.id) : null,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => hotelOfferDetails(offer)),
        ),
      ),
    ),
  );
}

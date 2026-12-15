// Fare detail (docs/design/mobile.md 6.8): the shell's navigation bar, the
// route panel, a stop timeline per leg with the layover and the next-day
// marker, "Your fare", the Cancellation section (terms and timeline in one
// live region) before "Price details", and the price stub that repeats the
// trip total (PM decisions 61 and 66) with its caption read in full; an
// offer that cannot be booked keeps its notice, offers "Back to results"
// (PM decision 85) and shows no stub; large text stacks the route head and
// wraps the timeline.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_router.dart' show FlightResultsRoute;
import 'package:djl_travel/features/flights/presentation/pages/fare_details_page.dart';
import 'package:djl_travel/features/flights/presentation/widgets/fare_view.dart';
import 'package:djl_travel/features/flights/presentation/widgets/flight_kind_view.dart';
import 'package:djl_travel/shared/offer_kinds/offer_kind_view.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:djl_travel/shared/widgets/travel_widgets.dart'
    show BookingLine, formatLocalTime;
import 'package:djl_travel/ui/money.dart';
import 'package:djl_travel/ui/price_stub.dart';
import 'package:djl_travel/ui/shell/shell.dart' show DjlNavBar;
import 'package:djl_travel/ui/timeline.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/finders.dart' as finders;
import '../../support/fixtures.dart';
import 'flight_fixtures.dart';

void main() {
  Future<void> pumpFare(
    WidgetTester tester,
    Offer offer, {
    double textScale = 1,
    double height = 2400,
    double width = 420,
    DateTime? today,
    TargetPlatform? platform,
    Widget Function(Offer offer)? page,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, height);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      TestApp(
        platform: platform,
        services: testServices(
          await testSession(signedInAs: 'traveler_A'),
          today: today,
        ),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: (page ?? (offer) => FareDetailsPage(offer: offer))(offer),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the price stub leads with the trip total over "One way · 1 '
      'passenger"', (tester) async {
    await pumpFare(tester, directFare);
    expect(find.text('Fare details'), findsOneWidget);
    final stub = tester.widget<PriceStub>(finders.priceStub());
    expect(stub.lead, 'USD 481.50');
    expect(stub.caption, 'One way · 1 passenger');
    expect(stub.action, 'Review final quote');
    // One way and one passenger: the unit price is the total, so the page
    // body shows that figure twice (per passenger and segment, and the
    // total); the stub shows it once.
    expect(finders.inPage(find.text('USD 481.50')), findsNWidgets(2));
    expect(
      find.descendant(
        of: finders.priceStub(),
        matching: find.text('USD 481.50'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(OfferDetails.pageBodyKey), findsOneWidget);
  });

  testWidgets('a round trip reads "Round trip · 1 passenger" and opens the '
      'price details from the stub\'s facts', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpFare(tester, roundTripFare);
    final stub = tester.widget<PriceStub>(finders.priceStub());
    expect(stub.caption, 'Round trip · 1 passenger');
    // The trip total once in the page body, once in the stub.
    expect(finders.inPage(find.text('USD 877.00')), findsOneWidget);
    expect(
      find.descendant(
        of: finders.priceStub(),
        matching: find.text('USD 877.00'),
      ),
      findsOneWidget,
    );
    final actions = tester
        .getSemantics(
          find.descendant(
            of: finders.priceStub(),
            matching: find.text('USD 877.00'),
          ),
        )
        .getSemanticsData()
        .customSemanticsActionIds;
    expect(actions, isNotEmpty);
    await tester.tap(
      find.descendant(
        of: finders.priceStub(),
        matching: find.text('USD 877.00'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PriceDetailsSheet), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the route panel names the fare and the party over the route '
      'head, read as one sentence', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpFare(tester, directFare);
    expect(find.byType(FareRoutePanel), findsOneWidget);
    expect(find.text('Economy'), findsWidgets);
    expect(find.bySemanticsLabel('Route from YYZ to BZE'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('each leg is a stop timeline: times, airports, zones as '
      'places, the layover and the next-day marker', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpFare(tester, roundTripFare);
    expect(find.text('Outbound · YYZ to BZE'), findsOneWidget);
    expect(find.text('Return · BZE to YYZ'), findsOneWidget);
    expect(finders.spoken('Depart Sun, Feb 7, 2027 · 22:30'), findsOneWidget);
    expect(
      finders.spoken('Arrive Mon, Feb 8, 2027 · 06:15 · Next day'),
      findsOneWidget,
    );
    // Drawn with its units kept together (PM decision 132 (7)).
    expect(finders.keptText('Layover in MIA · 1 h 35 min'), findsOneWidget);
    expect(
      find.bySemanticsLabel('1 stop · MIA. Layover in MIA · 1 h 35 min'),
      findsOneWidget,
    );
    expect(find.text('Next day'), findsOneWidget);
    expect(find.text('8 h 45 min'), findsOneWidget);
    // The return is nonstop: said once, under its duration.
    expect(find.text('Nonstop'), findsOneWidget);
    expect(find.text('5 h 5 min'), findsOneWidget);
    expect(find.text('YYZ · Toronto Pearson'), findsNWidgets(2));
    expect(find.text('Toronto time'), findsNWidgets(2));
    expect(find.text('Belize time'), findsNWidgets(2));
    semantics.dispose();
  });

  testWidgets('"Your fare" lists the cabin, the baggage and the passengers', (
    tester,
  ) async {
    await pumpFare(tester, roundTripFare);
    expect(find.text('Your fare'), findsOneWidget);
    for (final row in [
      ('Cabin', 'Economy'),
      ('Baggage', 'Cabin bag and one checked bag'),
      ('Passengers', '1'),
    ]) {
      expect(
        find.ancestor(
          of: find.text(row.$1),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is LedgerRow &&
                widget.label == row.$1 &&
                widget.value == row.$2,
          ),
        ),
        findsOneWidget,
      );
    }
  });

  testWidgets('a fare without segments still shows its route and fare', (
    tester,
  ) async {
    final bare = Offer.fromJson({
      ...flightOffer.toJson(),
      'details': {...flightOffer.details, 'segments': null},
    });
    await pumpFare(tester, bare);
    final route = tester.widget<RouteBoard>(find.byType(RouteBoard));
    expect((route.origin, route.destination), ('YYZ', 'BZE'));
    expect(route.originName, isNull);
    expect(find.byType(FareTimeline), findsNothing);
    expect(find.text('Your fare'), findsOneWidget);
  });

  testWidgets('denied: a fare that cannot be booked keeps its notice and '
      'shows no stub', (tester) async {
    await pumpFare(
      tester,
      fare(
        id: 'gone',
        carrier: 'Island Connector',
        cabin: 'Economy',
        baseMinor: 38800,
        taxMinor: 5900,
        capabilities: const [],
      ),
    );
    expect(finders.priceStub(), findsNothing);
    expect(find.text('Review final quote'), findsNothing);
    expect(
      find.text('This offer is unavailable. Choose another option.'),
      findsOneWidget,
    );
  });

  for (final scale in const [1.5, 2.0]) {
    testWidgets('at ${(scale * 100).round()}% text the route head stacks, '
        'the timeline wraps and the stub joins the page', (tester) async {
      await pumpFare(tester, roundTripFare, textScale: scale, height: 6000);
      expect(tester.takeException(), isNull);
      final from = tester.getTopLeft(find.text('YYZ').first);
      final to = tester.getTopLeft(find.text('BZE').first);
      expect(to.dy, greaterThan(from.dy));
      expect(to.dx, lessThan(from.dx + 20));
      expect(find.text('Review final quote'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  group('the Cancellation section (mobile.md 6.8)', () {
    const view = FlightKindView();

    CancellationTimeline timeline(WidgetTester tester) =>
        tester.widget<CancellationTimeline>(find.byType(CancellationTimeline));

    List<String> whens(WidgetTester tester) => [
      for (final step in timeline(tester).steps) step.when,
    ];

    testWidgets('it comes before Price details: the terms and the timeline '
        'in one live region, and no tier line under the price', (tester) async {
      await pumpFare(tester, directFare);
      final heading = find.text('Cancellation');
      expect(heading, findsOneWidget);
      expect(
        tester.getTopLeft(heading).dy,
        lessThan(tester.getTopLeft(find.text('Price details')).dy),
      );
      // The section is the live region; the timeline is not its own.
      expect(timeline(tester).live, isFalse);
      final region = find.ancestor(
        of: find.byType(CancellationTimeline),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.liveRegion == true &&
              widget.properties.label == null,
        ),
      );
      expect(region, findsOneWidget);
      expect(
        find.descendant(of: region, matching: find.text(directFare.terms)),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (widget) => widget is BookingLine && widget.label == 'Cancellation',
        ),
        findsNothing,
      );
    });

    testWidgets('the steps: the total paid online, the tier in force on the '
        'current dot, and the departure in its airport\'s time', (
      tester,
    ) async {
      await pumpFare(tester, directFare);
      final summary = view.cancellationSummary(
        directFare.details,
        cancellationStatusOf(directFare.details),
        directFare.currency,
        DateTime(2027, 1, 7, 9),
        refundable: true,
      )!;
      final steps = timeline(tester).steps;
      expect(whens(tester), ['When you book', 'Cancelling now', 'Departure']);
      expect(steps[0].what, 'USD 481.50 paid online');
      expect(steps[0].current, isFalse);
      expect(steps[1].what, summary.sentence);
      expect(steps[1].what, startsWith('Free until '));
      expect(steps[1].tier, TierTone.free);
      expect(steps[1].current, isTrue);
      expect(steps[2].what, 'Sun, Feb 7, 2027 · 09:30 (Toronto time)');
      expect(steps[2].current, isFalse);
      // The amount is a sentence of its own, so the total still reads once
      // in the page body's price rows.
      expect(finders.inPage(find.text('USD 481.50')), findsNWidgets(2));
    });

    testWidgets('a late tier: "Free cancellation has ended." over the '
        'timeline, the generic terms hidden', (tester) async {
      await pumpFare(
        tester,
        fare(
          id: 'late',
          carrier: 'Coastal Airways',
          cabin: 'Economy',
          baseMinor: 42000,
          taxMinor: 6150,
          cancellation: const {
            'tier': 'late',
            'feeMinor': 12000,
            'deadlineAt': '2027-02-07T14:30:00.000Z',
          },
        ),
      );
      final note = find.text('Free cancellation has ended.');
      expect(note, findsOneWidget);
      expect(
        tester.getTopLeft(note).dy,
        lessThan(tester.getTopLeft(find.byType(CancellationTimeline)).dy),
      );
      expect(find.text(directFare.terms), findsNothing);
      final now = timeline(tester).steps[1];
      expect(now.what, startsWith('USD 120.00 fee until '));
      expect(now.tier, TierTone.late);
      expect(now.current, isTrue);
    });

    testWidgets('denied: tier none makes no dated promise and has no '
        'departure step', (tester) async {
      await pumpFare(
        tester,
        fare(
          id: 'none',
          carrier: 'Coastal Airways',
          cabin: 'Economy Light',
          baseMinor: 42000,
          taxMinor: 6150,
          refundable: false,
          capabilities: const ['book'],
          cancellation: const {'tier': 'none'},
        ),
      );
      expect(whens(tester), ['When you book', 'Cancelling now']);
      final now = timeline(tester).steps[1];
      expect(now.what, noRefundAfterBooking);
      expect(now.tier, TierTone.none);
      expect(find.textContaining('until'), findsNothing);
    });

    testWidgets('a deadline already passed on the screen\'s clock reads the '
        'exact ended sentence, with no tier marked in force', (tester) async {
      final today = DateTime(2027, 2, 7, 12);
      await pumpFare(tester, directFare, today: today);
      final summary = view.cancellationSummary(
        directFare.details,
        cancellationStatusOf(directFare.details),
        directFare.currency,
        today,
        refundable: true,
      )!;
      expect(summary.tone, TierTone.ended);
      final now = timeline(tester).steps[1];
      expect(now.when, 'Cancelling now');
      expect(now.what, summary.sentence);
      expect(now.what, startsWith('Free cancellation ended at '));
      expect(now.tier, TierTone.ended);
      expect(now.current, isFalse);
      expect(find.textContaining('Free until'), findsNothing);
    });

    testWidgets('denied: without a tier there is no section, and the terms '
        'stand alone under the price', (tester) async {
      await pumpFare(tester, flightOffer);
      expect(find.byType(CancellationTimeline), findsNothing);
      expect(find.text('Cancellation'), findsNothing);
      expect(
        tester.getTopLeft(find.text(flightOffer.terms)).dy,
        greaterThan(tester.getTopLeft(find.text('Price details')).dy),
      );
    });

    testWidgets('denied: a tier this build cannot read is not guessed', (
      tester,
    ) async {
      await pumpFare(
        tester,
        fare(
          id: 'partial',
          carrier: 'Coastal Airways',
          cabin: 'Economy',
          baseMinor: 42000,
          taxMinor: 6150,
          cancellation: const {'tier': 'partial', 'feeMinor': 100},
        ),
      );
      expect(find.byType(CancellationTimeline), findsNothing);
      expect(find.text('Cancellation'), findsNothing);
    });

    test('the departure step reads the wall time with its place; an '
        'instant has no place and nothing makes no step', () {
      expect(
        FlightKindView.departureWhen({
          'departureLocal': '2027-02-07T09:30:00',
          'departureTimeZone': 'America/Toronto',
        }),
        'Sun, Feb 7, 2027 · 09:30 (Toronto time)',
      );
      expect(
        FlightKindView.departureWhen({'departureLocal': '2027-02-07T09:30:00'}),
        'Sun, Feb 7, 2027 · 09:30 (local time)',
      );
      final instant = FlightKindView.departureWhen({
        'departureLocal': '2027-02-07T14:30:00Z',
        'departureTimeZone': 'America/Toronto',
      });
      expect(instant, formatLocalTime('2027-02-07T14:30:00Z'));
      expect(instant, isNot(contains('Toronto time')));
      expect(FlightKindView.departureWhen(null), isNull);
      expect(FlightKindView.departureWhen({'departureLocal': 'soon'}), isNull);
    });

    testWidgets('the price details sheet carries the tier on its toned '
        'block, labelled Cancellation', (tester) async {
      await pumpFare(tester, directFare);
      await tester.tap(
        find.descendant(
          of: finders.priceStub(),
          matching: find.text('USD 481.50'),
        ),
      );
      await tester.pumpAndSettle();
      final block = find.descendant(
        of: find.byType(PriceDetailsSheet),
        matching: find.byType(TierBlock),
      );
      expect(block, findsOneWidget);
      expect(tester.widget<TierBlock>(block).label, 'Cancellation');
      expect(tester.widget<TierBlock>(block).tier, TierTone.free);
    });
  });

  group('the shell\'s navigation bar (PM decision 89)', () {
    for (final platform in const [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets('${platform.name}: "Fare details" is the route\'s landmark '
          'on the DjlNavBar, with its Back, and no Material app bar', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await pumpFare(
          tester,
          directFare,
          platform: platform,
          page: (offer) => Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => FareDetailsPage(offer: offer),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(find.byType(DjlNavBar), findsOneWidget);
        expect(find.byType(AppBar), findsNothing);
        expect(
          tester.getSemantics(find.text('Fare details')),
          containsSemantics(isHeader: true, namesRoute: true),
        );
        await tester.tap(finders.backControl());
        await tester.pumpAndSettle();
        expect(find.byType(FareDetailsPage), findsNothing);
        semantics.dispose();
      });
    }
  });

  group('unavailable (PM decision 85)', () {
    final gone = fare(
      id: 'gone',
      carrier: 'Island Connector',
      cabin: 'Economy',
      baseMinor: 38800,
      taxMinor: 5900,
      capabilities: const [],
    );

    testWidgets('it keeps its sentence and "Back to results" returns to the '
        'results route', (tester) async {
      await pumpFare(tester, gone, page: (_) => const Text('Explore'));
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: FlightResultsRoute.pathName),
            builder: (_) => const Scaffold(body: Text('Flight results')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => FareDetailsPage(offer: gone)),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('This offer is unavailable. Choose another option.'),
        findsOneWidget,
      );
      final back = find.text(OfferDetails.backToResultsLabel);
      await tester.ensureVisible(back);
      await tester.pumpAndSettle();
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.byType(FareDetailsPage), findsNothing);
      expect(find.text('Flight results'), findsOneWidget);
    });

    testWidgets('denied: a fare that can be booked offers no "Back to '
        'results"', (tester) async {
      await pumpFare(tester, directFare);
      expect(find.text(OfferDetails.backToResultsLabel), findsNothing);
      expect(
        find.text('This offer is unavailable. Choose another option.'),
        findsNothing,
      );
    });
  });

  group('the stub caption is never cut', () {
    for (final width in const [402.0, 320.0]) {
      testWidgets('at ${width.toInt()} pt "Round trip · 1 passenger" reads in '
          'full', (tester) async {
        await pumpFare(tester, roundTripFare, width: width, height: 900);
        expect(tester.takeException(), isNull);
        final caption = find.descendant(
          of: finders.priceStub(),
          matching: finders.keptText('Round trip · 1 passenger'),
        );
        expect(caption, findsOneWidget);
        final paragraph = tester.renderObject<RenderParagraph>(caption);
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(
          tester.widget<Text>(caption).overflow,
          isNot(TextOverflow.ellipsis),
        );
      });
    }
  });
}

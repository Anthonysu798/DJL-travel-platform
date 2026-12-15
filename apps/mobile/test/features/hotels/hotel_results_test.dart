// Hotel results (docs/design/mobile.md 6.6): the title and the count with
// its basis, the stay cards with the detail's tier sentence (PM decision 61,
// item 5) and one full label each, the first search's skeletons, the empty
// state with "Show all stays", the end of the list, and the first list's
// entrance.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/features/hotels/presentation/widgets/hotel_kind_view.dart';
import 'package:djl_travel/shared/widgets/filter_refresh.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/drivers/hotel_search_driver.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart';
import '../../support/fixtures.dart';

Offer _stay(
  String id, {
  Map<String, dynamic>? cancellation,
  int fee = 0,
  List<String> capabilities = const ['book', 'cancel'],
}) => Offer.fromJson({
  ...hotelOffer.toJson(),
  'id': id,
  'title': 'Synthetic Stay $id',
  'propertyFeeMinor': fee,
  'capabilities': capabilities,
  'details': {
    ...hotelOffer.details,
    'timeZone': 'America/Belize',
    'cancellationDeadline': '2027-02-05T09:00:00',
    'cancellationTimeZone': 'America/Belize',
    'cancellationDeadlineAt': '2027-02-05T15:00:00.000Z',
    'cancellation': ?cancellation,
  },
});

Map<String, dynamic> _tier(String tier, {int fee = 2500}) => {
  'tier': tier,
  'feeMinor': tier == 'free' ? 0 : fee,
  'deadlineAt': '2027-02-05T15:00:00.000Z',
};

Future<FakeHotelsRepository> _search(
  WidgetTester tester,
  FakeHotelsRepository hotels, {
  bool reduceMotion = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(402, 3000);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final services = testServices(await testSession(), hotels: hotels);
  await tester.pumpWidget(
    TestApp(
      services: services,
      disableAnimations: reduceMotion,
      home: Scaffold(
        body: HotelsPage(repository: hotels, clock: services.clock),
      ),
    ),
  );
  await hotelSearch.enterDestination(tester, 'Belize');
  await tester.tap(find.text('Search hotels'));
  return hotels;
}

void main() {
  testWidgets(
    'iOS: Home opens full-height stays, the last action clears the home indicator and Back restores the tabs',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(402, 874);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        tester.view.padding = const FakeViewPadding(bottom: 34);
        addTearDown(tester.view.resetPadding);
        final hotels = FakeHotelsRepository(
          (_) async => [_stay('a'), _stay('b'), _stay('c')],
        );
        await tester.pumpWidget(
          TravelApp(
            services: testServices(await testSession(), hotels: hotels),
          ),
        );
        await tester.pumpAndSettle();
        await hotelSearch.enterDestination(tester, 'Belize');
        await hotelSearch.search(tester);
        expect(find.byType(HotelResultsPage), findsOneWidget);
        final list = find
            .descendant(
              of: find.byType(HotelResultsPage),
              matching: find.byType(Scrollable),
            )
            .first;
        expect(find.byType(DjlTabBar), findsNothing);
        final bottom =
            tester.view.physicalSize.height - tester.view.padding.bottom;
        expect(tester.getRect(list).bottom, greaterThanOrEqualTo(bottom));
        await tester.drag(list, const Offset(0, -6000));
        await tester.pumpAndSettle();
        final end = find.descendant(
          of: find.byType(HotelResultsPage),
          matching: action('Change search'),
        );
        expect(tester.getRect(end).bottom, lessThanOrEqualTo(bottom));
        expect(end.hitTestable(), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byType(DjlTabBar), findsOneWidget);
        expect(find.text('Belize'), findsWidgets);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets('the title, the count with its basis, and one card per stay '
      'named with every field', (tester) async {
    final semantics = tester.ensureSemantics();
    await _search(
      tester,
      FakeHotelsRepository(
        (_) async => [_stay('fee', cancellation: _tier('fee'), fee: 1500)],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(HotelResultsPage), findsOneWidget);
    expect(find.text('Stays in Belize'), findsOneWidget);
    expect(find.text('1 stay'), findsOneWidget);
    expect(find.text('Totals for 2 nights, taxes included'), findsOneWidget);
    final card = find.byType(StayStubCard);
    expect(card, findsOneWidget);
    final stub = tester.widget<StayStubCard>(card);
    expect(stub.roomLine, 'Synthetic garden room · Sat, Feb 6 – Mon, Feb 8');
    expect(
      stub.tierLine,
      'USD 25.00 fee until Fri, Feb 5, 2027 · 09:00 (Belize time)',
    );
    expect(stub.tier, TierTone.fee);
    expect(stub.stubLabel, 'Stay total · 2 nights');
    expect(stub.unitLine, 'USD 158.00 a night');
    expect(stub.dueAtProperty, 'USD 15.00 due at property');
    expect(stub.total, 'USD 331.00');
    expect(
      tester.getSemantics(resultCard('Synthetic Stay fee')).label,
      'View room: Synthetic Stay fee, Belize City, Synthetic garden room, '
      'Sat, Feb 6 to Mon, Feb 8, USD 25.00 fee until Fri, Feb 5, 2027 · 09:00 '
      '(Belize time), USD 158.00 a night, USD 15.00 due at property, stay '
      'total USD 331.00',
    );
    // The list ends with a hairline and "Change search", which opens the
    // same ticket as a sheet.
    await tester.ensureVisible(action('Change search'));
    await tester.tap(action('Change search'));
    await tester.pumpAndSettle();
    expect(find.text('Find a stay'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('NOT_SUPPORTED answers with a calm state: plain sentence, the '
      'way back to the search, no chips and no Retry', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(402, 874);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final hotels = FakeHotelsRepository(
      (_) async => throw const TravelFailure('not_supported', status: 400),
    );
    await tester.pumpWidget(
      TravelApp(services: testServices(await testSession(), hotels: hotels)),
    );
    await tester.pumpAndSettle();
    await hotelSearch.enterDestination(tester, 'Belize');
    await hotelSearch.search(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('hotels-not-enabled')), findsOneWidget);
    expect(
      find.text("Hotel inventory isn't enabled on this test account yet."),
      findsOneWidget,
    );
    expect(find.text('Refundable only'), findsNothing);
    expect(action('Retry'), findsNothing);
    await tester.tap(action('Change search'));
    await tester.pumpAndSettle();
    expect(find.text('Find a stay'), findsOneWidget);
  });

  testWidgets('the first list rises in, staggered; reduced motion fades it '
      'without moving it', (tester) async {
    await _search(
      tester,
      FakeHotelsRepository((_) async => [_stay('a'), _stay('b')]),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    Opacity opacity(String title) => tester.widget<Opacity>(
      find
          .ancestor(of: resultCard(title), matching: find.byType(Opacity))
          .first,
    );
    expect(opacity('Synthetic Stay a').opacity, lessThan(1));
    expect(
      opacity('Synthetic Stay b').opacity,
      lessThanOrEqualTo(opacity('Synthetic Stay a').opacity),
    );
    await tester.pumpAndSettle();
    expect(opacity('Synthetic Stay a').opacity, 1);
  });

  testWidgets('under reduced motion the first list does not move', (
    tester,
  ) async {
    await _search(
      tester,
      FakeHotelsRepository((_) async => [_stay('a')]),
      reduceMotion: true,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    // Faded, never moved.
    expect(
      find.ancestor(
        of: resultCard('Synthetic Stay a'),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Transform && widget.transform.getTranslation().y != 0,
        ),
      ),
      findsNothing,
    );
    expect(
      tester
          .widget<Opacity>(
            find
                .ancestor(
                  of: resultCard('Synthetic Stay a'),
                  matching: find.byType(Opacity),
                )
                .first,
          )
          .opacity,
      lessThan(1),
    );
    await tester.pumpAndSettle();
  });

  testWidgets('a new search from the sheet shows card skeletons with one '
      '"Searching hotels" status, under the same chips', (tester) async {
    final semantics = tester.ensureSemantics();
    final hotels = await _search(tester, FakeHotelsRepository());
    await tester.pumpAndSettle();
    final answer = Completer<List<Offer>>();
    hotels.handler = (_) => answer.future;
    await hotelSearch.openTicket(tester);
    await tester.tap(find.text('Search hotels'));
    await tester.pump();
    await hotelSearch.closeTicket(tester, settle: false);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.bySemanticsLabel('Searching hotels'), findsOneWidget);
    expect(find.byType(Skeleton), findsNWidgets(3));
    expect(chip('Refundable only'), findsOneWidget);
    expect(find.text('1 stay'), findsNothing);
    answer.complete([_stay('a')]);
    await tester.pumpAndSettle();
    expect(find.byType(Skeleton), findsNothing);
    expect(find.text('1 stay'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('empty with the filter on: the exact sentence, "Show all "'
      'stays" turns the filter off and "Change search" opens the ticket', (
    tester,
  ) async {
    final hotels = await _search(
      tester,
      FakeHotelsRepository(
        (search) async => search.refundable ? const [] : [_stay('a')],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(chip('Refundable only'));
    await tester.pumpAndSettle();
    expect(
      find.text('No stays match. Change the destination or remove the filter.'),
      findsOneWidget,
    );
    expect(action('Show all stays'), findsOneWidget);
    await tester.tap(action('Show all stays'));
    await tester.pumpAndSettle();
    expect(hotels.searches.last.refundable, isFalse);
    expect(
      tester.widget<FilterChip>(chip('Refundable only')).selected,
      isFalse,
    );
    expect(find.text('1 stay'), findsOneWidget);

    hotels.handler = (_) async => const [];
    await hotelSearch.search(tester);
    expect(find.text('0 stays'), findsOneWidget);
    expect(action('Show all stays'), findsNothing);
    await tester.tap(action('Change search'));
    await tester.pumpAndSettle();
    expect(find.text('Find a stay'), findsOneWidget);
  });

  testWidgets('a lost connection on a new search from the sheet is a '
      'Warning notice on the results once the sheet closes', (tester) async {
    final hotels = await _search(tester, FakeHotelsRepository());
    await tester.pumpAndSettle();
    hotels.handler = (_) async =>
        throw const TravelFailure('offline', uncertain: true);
    await hotelSearch.search(tester);
    await hotelSearch.closeTicket(tester);
    final notice = tester.widget<InlineNotice>(find.byType(InlineNotice));
    expect(notice.tone, DjlTone.warning);
    expect(find.byType(HotelResultsPage), findsOneWidget);
  });

  group('a filter re-search (F1d)', () {
    Future<Completer<List<Offer>>> refine(
      WidgetTester tester,
      FakeHotelsRepository hotels,
    ) async {
      await tester.pumpAndSettle();
      final answer = Completer<List<Offer>>();
      hotels.handler = (_) => answer.future;
      await tester.tap(chip('Refundable only'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      return answer;
    }

    Visibility basis(WidgetTester tester) => tester.widget<Visibility>(
      find.ancestor(
        of: find.text('Totals for 2 nights, taxes included'),
        matching: find.byType(Visibility),
      ),
    );

    testWidgets('the 2 pt line runs in the slot under the chips and '
        '"Updating results" shows beside the count, its one node; nothing '
        'moves', (tester) async {
      final semantics = tester.ensureSemantics();
      final hotels = await _search(
        tester,
        FakeHotelsRepository((_) async => [_stay('a'), _stay('b')]),
      );
      await tester.pumpAndSettle();
      final slot = tester.getRect(find.byType(UpdatingLine));
      final count = tester.getRect(find.text('2 stays'));
      final card = tester.getRect(resultCard('Synthetic Stay a'));
      expect(slot.height, UpdatingLine.height);
      expect(
        slot.top,
        greaterThan(tester.getRect(chip('Lowest total')).bottom),
      );
      expect(slot.bottom, lessThan(count.top));

      final answer = await refine(tester, hotels);
      final line = find.byType(LinearProgressIndicator);
      expect(line, findsOneWidget);
      expect(
        find.descendant(of: find.byType(UpdatingLine), matching: line),
        findsOneWidget,
      );
      expect(tester.getRect(find.byType(UpdatingLine)), slot);
      expect(tester.getRect(find.text('2 stays')), count);
      expect(tester.getRect(resultCard('Synthetic Stay a')), card);
      // The visible caption is the page's one "Updating results", a polite
      // live region; the basis gives up its place to it but stays read.
      expect(find.bySemanticsLabel(updatingResultsLabel), findsOneWidget);
      expect(
        tester.getSemantics(find.text(updatingResultsLabel)),
        containsSemantics(isLiveRegion: true),
      );
      expect(basis(tester).visible, isFalse);
      expect(basis(tester).maintainSemantics, isTrue);
      // The list only dims: it carries no line or label of its own.
      expect(
        tester.widget<UpdatingResults>(find.byType(UpdatingResults)).indicator,
        isFalse,
      );

      answer.complete([_stay('a')]);
      await tester.pumpAndSettle();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.bySemanticsLabel(updatingResultsLabel), findsNothing);
      expect(basis(tester).visible, isTrue);
      expect(tester.getRect(find.byType(UpdatingLine)), slot);
      semantics.dispose();
    });

    testWidgets('denied: at rest the slot is empty and nothing says '
        '"Updating results"', (tester) async {
      final semantics = tester.ensureSemantics();
      await _search(tester, FakeHotelsRepository((_) async => [_stay('a')]));
      await tester.pumpAndSettle();
      expect(find.byType(UpdatingLine), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.bySemanticsLabel(updatingResultsLabel), findsNothing);
      expect(basis(tester).visible, isTrue);
      semantics.dispose();
    });

    testWidgets('denied: a client sort is not a re-search: no line, no '
        'caption', (tester) async {
      final semantics = tester.ensureSemantics();
      await _search(
        tester,
        FakeHotelsRepository((_) async => [_stay('a'), _stay('b')]),
      );
      await tester.pumpAndSettle();
      await tester.tap(chip('Lowest total'));
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.bySemanticsLabel(updatingResultsLabel), findsNothing);
      semantics.dispose();
    });
  });

  testWidgets('each card shares its photo with the stay\'s detail', (
    tester,
  ) async {
    await _search(
      tester,
      FakeHotelsRepository((_) async => [_stay('a'), _stay('b')]),
    );
    await tester.pumpAndSettle();
    final cards = tester.widgetList<StayStubCard>(find.byType(StayStubCard));
    expect(
      [for (final card in cards) card.heroTag],
      [stayPhotoHeroTag('a'), stayPhotoHeroTag('b')],
    );
    expect(find.byType(PhotoHero), findsNWidgets(2));
  });

  testWidgets('denied: a card shown alone has no shared photo', (tester) async {
    await tester.pumpWidget(
      TestApp(
        services: testServices(await testSession()),
        home: Scaffold(
          body: SingleChildScrollView(
            child: HotelResult(offer: _stay('a'), onTap: () {}),
          ),
        ),
      ),
    );
    expect(
      tester.widget<StayStubCard>(find.byType(StayStubCard)).heroTag,
      isNull,
    );
    expect(find.byType(PhotoHero), findsNothing);
  });

  group('the card tier sentence', () {
    final now = DateTime.utc(2027, 1, 7, 14);
    final after = DateTime.utc(2027, 2, 6);

    test('free, fee and late read the detail\'s line in their tone', () {
      expect(hotelTierLine(_stay('x', cancellation: _tier('free')), now), (
        text: 'Free until Fri, Feb 5, 2027 · 09:00 (Belize time)',
        tone: TierTone.free,
      ));
      expect(
        hotelTierLine(_stay('x', cancellation: _tier('late')), now)?.tone,
        TierTone.late,
      );
      expect(
        hotelTierLine(_stay('x', cancellation: _tier('late')), now)?.text,
        'USD 25.00 fee until Fri, Feb 5, 2027 · 09:00 (Belize time)',
      );
    });

    test('an ended tier names no date (PM decision 19)', () {
      expect(hotelTierLine(_stay('x', cancellation: _tier('free')), after), (
        text: 'Free cancellation has ended.',
        tone: TierTone.ended,
      ));
      expect(
        hotelTierLine(_stay('x', cancellation: _tier('fee')), after)?.text,
        'The cancellation deadline has passed.',
      );
    });

    test('tier none never promises a refund (PM decision 26)', () {
      final none = {'tier': 'none', 'feeMinor': 0};
      expect(
        hotelTierLine(
          _stay('x', cancellation: none, capabilities: const ['book']),
          after,
        ),
        (text: 'No refund after booking.', tone: TierTone.none),
      );
      expect(
        hotelTierLine(_stay('x', cancellation: none), now)?.text,
        'The cancellation deadline has passed. This booking cannot be '
        'refunded.',
      );
    });

    test('no tier, or one this build does not know, shows no line', () {
      expect(hotelTierLine(_stay('x'), now), isNull);
      expect(
        hotelTierLine(
          _stay('x', cancellation: {'tier': 'later', 'feeMinor': 0}),
          now,
        ),
        isNull,
      );
      expect(
        hotelTierLine(
          _stay(
            'x',
            cancellation: {'tier': 'free', 'feeMinor': 0, 'deadlineAt': null},
          ),
          now,
        )?.text,
        'Free',
      );
    });
  });
}

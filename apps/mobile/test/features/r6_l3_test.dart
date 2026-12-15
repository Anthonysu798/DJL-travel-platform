// Round 6, lane L3: search, results and Explore (PM decisions 121 and 125).
//
// * Decision 121: Search on Home's ticket works like a board row. Once
//   the ticket's checks pass, the results route pushes at once with its
//   real header and chips over card-shaped skeletons, and the cards rise
//   and stagger when the answer lands. Every outcome of a first search
//   (failure, Retry-After, offline, empty) shows on the results; Back to
//   Explore keeps a running Retry-After on the action. The ticket's label
//   never resets on screen before the results cover Home. Hotels,
//   flights and cars share the treatment and the "Searching …" wording. A
//   search is kept as a recent search only once it has answered and the
//   results have finished pushing; a failed one never is.
// * Decision 125 (3): recents restore the whole search, a car search's
//   times and one-way drop-off included.
// * Decision 125 (6): the car first-search skeleton is built like the hotel
//   and flight ones, and the "Free cancellation only" re-search runs its
//   line in the reserved slot above the count and reads "Updating results",
//   as hotels do. The class row stays above the chips.
// * Decision 125 (7): every airport the boards and the API's flight catalog
//   offer has its name; an unknown code is shown and spoken once.
// * Decision 125 (8): the hotel ticket's check-out stays on one line at
//   100%; the stacked cars ticket says the counter-hours sentence once,
//   beneath both ends.
//
// Each rule on iOS and Android, with animations on and with MediaQuery
// disableAnimations where motion is involved.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/clock.dart';
import 'package:djl_travel/core/recent_searches.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/travel_format.dart';
import 'package:djl_travel/features/cars/domain/rental_counters.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_results_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/features/flights/data/flights_repository.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_results_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/home/data/home_browse.dart';
import 'package:djl_travel/features/home/presentation/pages/travel_home.dart';
import 'package:djl_travel/features/home/presentation/widgets/home_stay_form.dart';
import 'package:djl_travel/features/home/presentation/widgets/home_card.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/shared/widgets/filter_refresh.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../goldens/r4_results_goldens_test.dart' show sampleFares;
import '../support/fakes.dart';
import '../support/finders.dart';
import 'cars/car_catalog.dart';
import 'home/fake_home_browse.dart';

const _platforms = [TargetPlatform.iOS, TargetPlatform.android];

/// The golden devices' screens (test/goldens/harness.dart).
const _iosScreen = Size(402, 874);
const _androidScreen = Size(411, 914);

Size _screen(TargetPlatform platform) =>
    platform == TargetPlatform.iOS ? _iosScreen : _androidScreen;

const _generic = 'This action could not be completed. Try again.';
const _offline = 'Connection interrupted. Check your connection and try again.';

/// The three verticals, each with its tab label, ticket words and results.
enum _Vertical {
  hotel('Hotels', 'Search hotels', 'Searching hotels'),
  flight('Flights', 'Search flights', 'Searching flights'),
  car('Cars', 'Search cars', 'Searching cars');

  const _Vertical(this.tab, this.action, this.searching);

  final String tab;
  final String action;
  final String searching;

  Type get results => switch (this) {
    hotel => HotelResultsPage,
    flight => FlightResultsPage,
    car => CarResultsPage,
  };

  /// The results title for the default search (Toronto for hotels).
  String get title => switch (this) {
    hotel => 'Stays in Toronto',
    flight => 'Flights from YYZ to BZE',
    car => 'Rental cars at Toronto Pearson Airport',
  };

  /// The empty answer's sentence.
  String get empty => switch (this) {
    hotel => 'No stays match. Change the destination or remove the filter.',
    flight =>
      'No flights match. Remove a filter or choose different dates and '
          'airports.',
    car => 'No cars match. Remove a filter or change the pick-up details.',
  };

  /// The result cards' type.
  Type get card => switch (this) {
    hotel => HotelResult,
    flight => FlightResult,
    car => CarResult,
  };
}

/// One repository answer for every vertical: [answer] gives each search's
/// offers (or throws).
class _Repos {
  _Repos(Future<List<Offer>> Function(_Vertical vertical) answer)
    : hotels = FakeHotelsRepository((_) => answer(_Vertical.hotel)),
      flights = FakeFlightsRepository((_) => answer(_Vertical.flight)),
      cars = FakeCarsRepository((_) => answer(_Vertical.car));

  final FakeHotelsRepository hotels;
  final FakeFlightsRepository flights;
  final FakeCarsRepository cars;

  int searches(_Vertical vertical) => switch (vertical) {
    _Vertical.hotel => hotels.searches.length,
    _Vertical.flight => flights.searches.length,
    _Vertical.car => cars.searches.length,
  };
}

/// A few offers of [vertical], so a stagger shows.
List<Offer> _offers(_Vertical vertical) => switch (vertical) {
  _Vertical.hotel => sampleCatalog().take(3).toList(),
  _Vertical.flight => sampleFares.take(3).toList(),
  _Vertical.car => [freeEconomy, prepaidManual],
};

Future<AppServices> _services({
  _Repos? repos,
  RecentSearches? recents,
  HomeBrowse? browse,
}) async {
  final base = testServices(
    await testSession(),
    hotels: repos?.hotels,
    flights: repos?.flights,
    cars: repos?.cars,
  );
  return AppServices(
    session: base.session,
    hotels: base.hotels,
    flights: base.flights,
    cars: base.cars,
    checkout: base.checkout,
    trips: base.trips,
    account: base.account,
    clock: base.clock,
    homeBrowse: browse,
    recentSearches: recents,
  );
}

/// Explore in the app's own theme (its platform page transitions) on
/// [platform], with [reduced] as MediaQuery.disableAnimations.
Widget _app(
  AppServices services, {
  required TargetPlatform platform,
  bool reduced = false,
  double textScale = 1,
}) => AppScope(
  services: services,
  child: MaterialApp(
    theme: travelAppTheme(platform: platform),
    onGenerateRoute: AppRouter.onGenerateRoute,
    onUnknownRoute: AppRouter.onUnknownRoute,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: reduced,
        supportsAnnounce: true,
        textScaler: TextScaler.linear(textScale),
      ),
      child: child!,
    ),
    home: HomeShell(services: services),
  ),
);

void _view(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

/// Test the full editor independently of the compact Home rows.
Future<void> _pumpExpanded(
  WidgetTester tester,
  TargetPlatform platform,
  Size size, {
  bool hotel = false,
  double textScale = 1,
}) async {
  _view(tester, size);
  final services = await _services();
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    TestApp(
      services: services,
      platform: platform,
      home: Scaffold(
        body: hotel
            ? HotelsPage(repository: services.hotels, clock: services.clock)
            : CarsPage(repository: services.cars, clock: services.clock),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpHome(
  WidgetTester tester,
  AppServices services, {
  required TargetPlatform platform,
  bool reduced = false,
  double textScale = 1,
  Size size = const Size(430, 2400),
}) async {
  _view(tester, size);
  await tester.pumpWidget(
    _app(services, platform: platform, reduced: reduced, textScale: textScale),
  );
  await tester.pumpAndSettle();
}

/// Selects [vertical] on Home and fills what its ticket needs (a hotel
/// destination; the flight and car tickets come filled).
Future<void> _choose(WidgetTester tester, _Vertical vertical) async {
  if (vertical != _Vertical.hotel) {
    final segment = find.byWidget(_verticalSegment(tester, vertical.tab));
    await tester.ensureVisible(segment);
    await tester.pumpAndSettle();
    await tester.tap(segment);
    await tester.pumpAndSettle();
    return;
  }
  _hotelSearch(tester).setDestination('Toronto');
  await tester.pumpAndSettle();
}

Widget _verticalSegment(WidgetTester tester, String label) =>
    tester.widget(vertical(label));

HotelSearchController _hotelSearch(WidgetTester tester) =>
    tester.widget<HomeStayForm>(find.byType(HomeStayForm)).searches.hotels;

FlightSearchController _flightSearch(WidgetTester tester) => tester
    .widget<FlightSearchForm>(
      find.byType(FlightSearchForm, skipOffstage: false),
    )
    .search;

CarSearchController _carSearch(WidgetTester tester) => tester
    .widget<CarSearchForm>(find.byType(CarSearchForm, skipOffstage: false))
    .search;

/// Taps the ticket's action (scrolled into view first) and pumps one frame.
Future<void> _tapSearch(WidgetTester tester, _Vertical vertical) async {
  final action = find.text(vertical.action);
  await tester.ensureVisible(action);
  await tester.pumpAndSettle();
  await tester.tap(action);
  await tester.pump();
}

/// Frames until the results route has finished pushing (a busy ring never
/// settles, so frames are pumped for a fixed time).
Future<void> _arrive(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The skeletons on screen, outside Explore's own board skeletons.
Finder _skeletons() => find.byType(Skeleton);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  // -----------------------------------------------------------------------
  // Decision 121: Search opens the results at once.
  // -----------------------------------------------------------------------
  group('decision 121: Search on the ticket opens the results at once', () {
    for (final platform in _platforms) {
      for (final reduced in [false, true]) {
        for (final vertical in _Vertical.values) {
          final name =
              '${platform.name}${reduced ? ', reduced motion' : ''}, '
              '${vertical.tab}';

          testWidgets('allowed ($name): the results route is on top before '
              'the answer, with its title and chips over the skeletons; the '
              'answer replaces them and the cards rise in', (tester) async {
            final answer = Completer<List<Offer>>();
            final repos = _Repos((_) => answer.future);
            await _pumpHome(
              tester,
              await _services(repos: repos),
              platform: platform,
              reduced: reduced,
            );
            await _choose(tester, vertical);
            await _tapSearch(tester, vertical);
            await _arrive(tester);
            expect(answer.isCompleted, isFalse);
            expect(repos.searches(vertical), 1);
            // On top, before any answer, with the real header.
            expect(find.byType(vertical.results), findsOneWidget);
            expect(find.byType(TravelHome), findsNothing);
            expect(find.text(vertical.title), findsOneWidget);
            expect(find.byType(ChipRow), findsWidgets);
            expect(_skeletons(), findsWidgets);
            expect(find.byType(vertical.card), findsNothing);
            // The skeletons sit under the chips.
            expect(
              tester.getTopLeft(_skeletons().first).dy,
              greaterThan(tester.getBottomLeft(find.byType(ChipRow).last).dy),
            );

            answer.complete(_offers(vertical));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 40));
            // PM decision 132 (15): the skeletons hand over to the cards,
            // fading out where they were while the cards rise in; none is
            // left outside that hand-off.
            // Image decoding can still show the independent photo
            // placeholder inside an otherwise fully populated offer.
            final loadingRows = _skeletons().evaluate().where(
              (e) => e.findAncestorWidgetOfExactType<PhotoFrame>() == null,
            );
            expect(loadingRows, isNotEmpty);
            expect(
              loadingRows.every(
                (e) => e.findAncestorWidgetOfExactType<HandOffFade>() != null,
              ),
              isTrue,
            );
            final cards = find.byType(vertical.card);
            expect(cards, findsNWidgets(_offers(vertical).length));
            double opacity(int index) => tester
                .widget<Opacity>(
                  find
                      .ancestor(
                        of: cards.at(index),
                        matching: find.byType(Opacity),
                      )
                      .first,
                )
                .opacity;
            double rise(int index) => find
                .ancestor(of: cards.at(index), matching: find.byType(Transform))
                .evaluate()
                .map(
                  (e) => (e.widget as Transform).transform.getTranslation().y,
                )
                .firstWhere((y) => y != 0, orElse: () => 0);
            // The first load fades in; with motion each card rises and the
            // next follows 50 ms later.
            expect(opacity(0), lessThan(1));
            if (reduced) {
              expect(rise(0), 0);
            } else {
              expect(rise(0), greaterThan(0));
              expect(opacity(1), lessThan(opacity(0)));
            }
            await tester.pumpAndSettle();
            expect(opacity(0), 1);
          });

          testWidgets(
            'allowed ($name): the action keeps "${vertical.searching}" '
            'until the results cover Home, even when the answer comes '
            'first',
            (tester) async {
              final repos = _Repos((v) async => _offers(v));
              await _pumpHome(
                tester,
                await _services(repos: repos),
                platform: platform,
                reduced: reduced,
              );
              await _choose(tester, vertical);
              await _tapSearch(tester, vertical);
              var exploreSeen = false;
              for (var frame = 0; frame < 90; frame++) {
                // While Home is on screen its action never reads "Search …".
                expect(
                  find.text(vertical.action),
                  findsNothing,
                  reason: 'frame $frame',
                );
                if (find.text(vertical.searching).evaluate().isNotEmpty) {
                  exploreSeen = true;
                }
                await tester.pump(const Duration(milliseconds: 16));
              }
              // Explore was on screen with the busy label during the push.
              expect(exploreSeen, isTrue);
              // Once covered, it is the ticket at rest again.
              expect(find.byType(vertical.results), findsOneWidget);
              expect(
                find.text(vertical.action, skipOffstage: false),
                findsOneWidget,
              );
              expect(
                find.text(vertical.searching, skipOffstage: false),
                findsNothing,
              );
            },
          );
        }
      }
    }

    for (final platform in _platforms) {
      for (final vertical in _Vertical.values) {
        final name = '${platform.name}, ${vertical.tab}';

        testWidgets('allowed ($name): a failure shows on the results with '
            'Retry, the title and chips kept; Retry searches again', (
          tester,
        ) async {
          var fail = true;
          final repos = _Repos((v) async {
            if (fail) {
              throw TravelFailure.fromResponse(500, {
                'error': {'code': 'INTERNAL', 'message': 'x'},
              });
            }
            return _offers(v);
          });
          await _pumpHome(
            tester,
            await _services(repos: repos),
            platform: platform,
          );
          await _choose(tester, vertical);
          await _tapSearch(tester, vertical);
          await tester.pumpAndSettle();
          expect(find.byType(vertical.results), findsOneWidget);
          expect(find.text(_generic), findsOneWidget);
          expect(find.text(vertical.title), findsOneWidget);
          expect(find.byType(ChipRow), findsWidgets);
          final retry = action('Retry');
          expect(tester.widget<TextButton>(retry).onPressed, isNotNull);
          fail = false;
          await tester.tap(retry);
          await tester.pumpAndSettle();
          expect(find.text(_generic), findsNothing);
          expect(find.byType(vertical.card), findsWidgets);
          expect(repos.searches(vertical), 2);
          // Back on Home, the ticket shows no failure of its own.
          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(find.text(_generic), findsNothing);
        });

        testWidgets('allowed ($name): offline shows on the results in the '
            'Warning notice with Retry', (tester) async {
          final repos = _Repos(
            (_) async => throw const TravelFailure('offline'),
          );
          await _pumpHome(
            tester,
            await _services(repos: repos),
            platform: platform,
          );
          await _choose(tester, vertical);
          await _tapSearch(tester, vertical);
          await tester.pumpAndSettle();
          expect(find.byType(vertical.results), findsOneWidget);
          final notice = find.ancestor(
            of: find.text(_offline),
            matching: find.byType(InlineNotice),
          );
          expect(notice, findsOneWidget);
          expect(tester.widget<InlineNotice>(notice).tone, DjlTone.warning);
          expect(
            tester.widget<TextButton>(action('Retry')).onPressed,
            isNotNull,
          );
        });

        testWidgets('allowed ($name): an empty answer shows its sentence on '
            'the results, which were open before it came', (tester) async {
          final answer = Completer<List<Offer>>();
          final repos = _Repos((_) => answer.future);
          await _pumpHome(
            tester,
            await _services(repos: repos),
            platform: platform,
          );
          await _choose(tester, vertical);
          await _tapSearch(tester, vertical);
          await _arrive(tester);
          expect(find.byType(vertical.results), findsOneWidget);
          answer.complete(const []);
          await tester.pumpAndSettle();
          expect(find.text(vertical.empty), findsOneWidget);
          expect(_skeletons(), findsNothing);
        });

        testWidgets('allowed ($name): a Retry-After answer shows its '
            'countdown on the results; Back to Home keeps it running on '
            'the action', (tester) async {
          final repos = _Repos(
            (_) async => throw TravelFailure.fromResponse(429, {
              'error': {'code': 'RATE_LIMITED'},
            }, retryAfter: '30'),
          );
          await _pumpHome(
            tester,
            await _services(repos: repos),
            platform: platform,
          );
          await _choose(tester, vertical);
          await _tapSearch(tester, vertical);
          await _arrive(tester);
          expect(find.byType(vertical.results), findsOneWidget);
          expect(find.text('Too many attempts.'), findsOneWidget);
          expect(
            find.textContaining(RegExp(r'^Try again in (29|30) seconds\.$')),
            findsOneWidget,
          );
          // Retry is listed, held for the wait.
          expect(tester.widget<TextButton>(action('Retry')).onPressed, isNull);
          await tester.pump(const Duration(seconds: 5));
          await tester.pageBack();
          await _arrive(tester);
          expect(find.byType(vertical.results), findsNothing);
          // The action waits with the running countdown under it.
          final search = find.text(vertical.action);
          expect(search, findsOneWidget);
          expect(
            tester.widget<CompactSearch>(find.byType(CompactSearch)).onSubmit,
            isNull,
          );
          expect(find.textContaining('Try again in 2'), findsOneWidget);
          await tester.pump(const Duration(seconds: 3));
          expect(find.textContaining('Try again in 2'), findsOneWidget);
          await tester.pump(const Duration(seconds: 30));
          expect(find.textContaining('Try again in'), findsNothing);
          expect(
            tester.widget<CompactSearch>(find.byType(CompactSearch)).onSubmit,
            isNotNull,
          );
        });

        testWidgets('denied ($name): a ticket that fails its checks shows '
            'its errors and pushes nothing', (tester) async {
          final repos = _Repos((v) async => _offers(v));
          await _pumpHome(
            tester,
            await _services(repos: repos),
            platform: platform,
          );
          final String sentence;
          switch (vertical) {
            case _Vertical.hotel:
              _hotelSearch(tester).setDestination('');
              sentence = 'Enter a destination.';
            case _Vertical.flight:
              await _choose(tester, vertical);
              _flightSearch(tester).chooseAirport(outbound: false, code: 'YYZ');
              sentence = 'Choose a different arrival airport.';
            case _Vertical.car:
              await _choose(tester, vertical);
              _carSearch(
                tester,
              ).chooseDate(pickup: true, selection: DateTime(2027, 1, 1));
              sentence = 'Choose a pick-up time in the future.';
          }
          await tester.pumpAndSettle();
          await _tapSearch(tester, vertical);
          await tester.pumpAndSettle();
          expect(find.byType(vertical.results), findsNothing);
          expect(repos.searches(vertical), 0);
          expect(find.textContaining(sentence), findsWidgets);
          expect(find.text(vertical.action), findsOneWidget);
        });

        testWidgets('allowed ($name): focus lands on the results title, the '
            'heading that names the route', (tester) async {
          final semantics = tester.ensureSemantics();
          final answer = Completer<List<Offer>>();
          final repos = _Repos((_) => answer.future);
          await _pumpHome(
            tester,
            await _services(repos: repos),
            platform: platform,
          );
          await _choose(tester, vertical);
          await _tapSearch(tester, vertical);
          await _arrive(tester);
          final title = find.text(vertical.title);
          expect(
            tester.getSemantics(title),
            containsSemantics(isHeader: true, namesRoute: true),
          );
          // The ticket under it is out of reach: no node of it is read, and
          // keyboard focus is not left on it.
          expect(
            find.bySemanticsLabel(RegExp('^Find a |^Rent a car')),
            findsNothing,
          );
          final focused = FocusManager.instance.primaryFocus?.context;
          if (focused != null) {
            expect(
              find.ancestor(
                of: find.byElementPredicate((e) => identical(e, focused)),
                matching: find.byType(TravelHome, skipOffstage: false),
              ),
              findsNothing,
            );
          }
          answer.complete(_offers(vertical));
          await tester.pumpAndSettle();
          semantics.dispose();
        });
      }
    }

    for (final platform in _platforms) {
      testWidgets('allowed (${platform.name}, Cars): a refusal that names a '
          'field of the ticket shows on the results with "Change search" and '
          'no Retry; the ticket rings the field without taking focus from '
          'the results', (tester) async {
        const sentence = 'Choose a rental of 1 to 30 days.';
        final repos = _Repos(
          (_) async => throw TravelFailure.fromResponse(400, {
            'error': {
              'code': 'INVALID_DATES',
              'message': sentence,
              'field': 'dropoffDate',
            },
          }),
        );
        await _pumpHome(
          tester,
          await _services(repos: repos),
          platform: platform,
        );
        await _choose(tester, _Vertical.car);
        await _tapSearch(tester, _Vertical.car);
        await tester.pumpAndSettle();
        expect(find.byType(CarResultsPage), findsOneWidget);
        expect(find.text(_Vertical.car.title), findsOneWidget);
        final notice = find.ancestor(
          of: find.text(sentence),
          matching: find.byType(InlineNotice),
        );
        expect(notice, findsOneWidget);
        expect(tester.widget<InlineNotice>(notice).tone, DjlTone.error);
        expect(action('Retry'), findsNothing);
        expect(action('Change search'), findsOneWidget);
        // Focus is not pulled under the results.
        final focused = FocusManager.instance.primaryFocus?.context;
        if (focused != null) {
          expect(
            find.ancestor(
              of: find.byElementPredicate((e) => identical(e, focused)),
              matching: find.byType(TravelHome, skipOffstage: false),
            ),
            findsNothing,
          );
        }
        // "Change search" opens the ticket with the field ringed.
        await tester.tap(action('Change search'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TicketCell>(cell('Drop-off date').last).error,
          sentence,
        );
      });
    }

    testWidgets('allowed: the flight ticket reads "Searching flights" on its '
        'action like the others, with no line under it', (tester) async {
      final answer = Completer<List<Offer>>();
      final services = await _services(repos: _Repos((_) => answer.future));
      _view(tester, const Size(430, 2400));
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: FlightsPage(repository: services.flights),
        ),
      );
      await tester.pumpAndSettle();
      final before = tester.getSize(find.byType(SearchTicket));
      await tester.tap(find.text('Search flights'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Searching flights'), findsOneWidget);
      expect(
        find.ancestor(
          of: find.text('Searching flights'),
          matching: find.byType(FilledButton),
        ),
        findsOneWidget,
      );
      expect(find.text('Search flights'), findsNothing);
      // The ticket keeps its height: no status line joins it.
      expect(tester.getSize(find.byType(SearchTicket)), before);
      answer.complete(const []);
      await tester.pumpAndSettle();
    });

    for (final platform in _platforms) {
      testWidgets('allowed (${platform.name}, 100%): on the golden phone the '
          'flight action keeps its glyph and width, holds "Searching '
          'flights" on one line, and "1 passenger" stays on one line', (
        tester,
      ) async {
        await tester.runAsync(loadBrandFonts);
        final answer = Completer<List<Offer>>();
        await _pumpHome(
          tester,
          await _services(repos: _Repos((_) => answer.future)),
          platform: platform,
          size: Size(_screen(platform).width, 2400),
        );
        await _choose(tester, _Vertical.flight);
        bool oneLine(Finder text) {
          final paragraph = tester.renderObject<RenderParagraph>(text);
          return paragraph.size.width >=
              paragraph.getMaxIntrinsicWidth(double.infinity) - .5;
        }

        Finder pill(String label) => find
            .ancestor(of: find.text(label), matching: find.byType(Pressable))
            .first;
        expect(oneLine(find.textContaining('1 passenger').first), isTrue);
        expect(
          find.descendant(
            of: pill('Search flights'),
            matching: find.byType(TravelIcon),
          ),
          findsOneWidget,
        );
        final idle = tester.getSize(pill('Search flights'));
        final ticket = tester.getSize(find.byType(CompactSearch));
        await _tapSearch(tester, _Vertical.flight);
        final busy = pill('Searching flights');
        expect(busy, findsOneWidget);
        expect(tester.getSize(busy), idle);
        expect(oneLine(find.text('Searching flights')), isTrue);
        expect(
          find.descendant(
            of: busy,
            matching: find.byType(CircularProgressIndicator),
          ),
          findsOneWidget,
        );
        expect(tester.getSize(find.byType(CompactSearch)), ticket);
        answer.complete(const []);
        await tester.pumpAndSettle();
      });
    }

    for (final platform in _platforms) {
      testWidgets('allowed (${platform.name}): an answered search is kept '
          'once the results have pushed; a failed one never is', (
        tester,
      ) async {
        var fail = true;
        final repos = _Repos((v) async {
          if (fail) {
            throw TravelFailure.fromResponse(500, {
              'error': {'code': 'INTERNAL', 'message': 'x'},
            });
          }
          return const [];
        });
        final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
        await _pumpHome(
          tester,
          await _services(repos: repos, recents: recents),
          platform: platform,
        );
        await _choose(tester, _Vertical.hotel);
        await _tapSearch(tester, _Vertical.hotel);
        await tester.pumpAndSettle();
        expect(find.byType(HotelResultsPage), findsOneWidget);
        expect(find.text(_generic), findsOneWidget);
        expect(recents.entries, isEmpty);
        // Retry answers with none: an answer, so it is kept.
        fail = false;
        await tester.tap(action('Retry'));
        await tester.pumpAndSettle();
        expect(find.text(_Vertical.hotel.empty), findsOneWidget);
        expect([for (final e in recents.entries) e.place], ['Toronto']);
      });
    }
  });

  // -----------------------------------------------------------------------
  // Decision 125 (3): recents restore the whole search.
  // -----------------------------------------------------------------------
  group('decision 125 (3): a recent car search restores its times', () {
    test('allowed: times are kept and read back; an entry kept before times '
        'were still reads, with none', () {
      // Built from what the store keeps, the way the app reads it back.
      final entry = RecentSearch.fromJson({
        'vertical': 'car',
        'place': 'YYZ',
        'start': '2027-01-09',
        'end': '2027-01-12',
        'startTime': '07:30',
        'endTime': '07:00',
      })!;
      final kept = entry.toJson();
      expect(kept['startTime'], '07:30');
      expect(kept['endTime'], '07:00');
      final read = RecentSearch.fromJson(kept)!;
      expect(read.toJson(), kept);
      expect(read.sameSearch(entry), isTrue);
      // The same dates at other times are another search.
      final later = RecentSearch.fromJson({...kept, 'startTime': '12:00'})!;
      expect(later.sameSearch(entry), isFalse);
      final old = RecentSearch.fromJson({
        'vertical': 'car',
        'place': 'YYZ',
        'start': '2027-01-09',
        'end': '2027-01-12',
      })!;
      expect(old.toJson().containsKey('startTime'), isFalse);
      expect(old.toJson().containsKey('endTime'), isFalse);
      // Denied: a damaged time drops the entry.
      expect(RecentSearch.fromJson({...kept, 'endTime': '7pm'}), isNull);
    });

    for (final platform in _platforms) {
      testWidgets('allowed (${platform.name}): the row restores the counter, '
          'both dates and both times, and Search sends them', (tester) async {
        final repos = _Repos((v) async => _offers(v));
        final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
        await _pumpHome(
          tester,
          await _services(repos: repos, recents: recents),
          platform: platform,
        );
        await _choose(tester, _Vertical.car);
        final search = _carSearch(tester);
        search
          ..chooseDate(pickup: true, selection: DateTime(2027, 1, 9))
          ..chooseDate(pickup: false, selection: DateTime(2027, 1, 12))
          ..setTime(pickup: true, value: '07:30')
          ..setTime(pickup: false, value: '07:00');
        await tester.pumpAndSettle();
        await _tapSearch(tester, _Vertical.car);
        await tester.pumpAndSettle();
        expect(recents.entries.single.toJson()['startTime'], '07:30');
        expect(recents.entries.single.toJson()['endTime'], '07:00');
        await tester.pageBack();
        await tester.pumpAndSettle();
        // The ticket changes after the search.
        search
          ..setTime(pickup: true, value: '12:00')
          ..setTime(pickup: false, value: '13:00')
          ..chooseDate(pickup: false, selection: DateTime(2027, 1, 20));
        await tester.pumpAndSettle();
        final row = find.byWidgetPredicate(
          (w) =>
              w is HomeCard &&
              (w.semanticLabel?.contains('Car rental') ?? false),
        );
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(search.pickupTime, '07:30');
        expect(search.dropoffTime, '07:00');
        expect(search.pickupDate, DateTime(2027, 1, 9));
        expect(search.dropoffDate, DateTime(2027, 1, 12));
        expect(keptText('Pick-up · 07:30'), findsOneWidget);
        expect(keptText('Return · 07:00'), findsOneWidget);
        await _tapSearch(tester, _Vertical.car);
        await tester.pumpAndSettle();
        final sent = repos.cars.searches.last;
        expect(sent.pickupTime, '07:30');
        expect(sent.dropoffTime, '07:00');
        expect(calendarDate(sent.dropoffDate), '2027-01-12');
      });

      testWidgets('allowed (${platform.name}): a one-way rental keeps both '
          'counters and restores the one-way drop-off; an entry kept before '
          'times were gets the ticket\'s 10:00 at both ends', (tester) async {
        final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
        // The session resets the store, so the entry is kept after it.
        final services = await _services(recents: recents);
        await recents.add(
          RecentSearch.fromJson({
            'vertical': 'car',
            'place': 'YYZ-YVR',
            'start': '2027-02-06',
            'end': '2027-02-09',
            'startTime': '09:00',
            'endTime': '18:30',
          })!,
        );
        await _pumpHome(tester, services, platform: platform);
        await _choose(tester, _Vertical.car);
        final search = _carSearch(tester);
        final row = find.byWidgetPredicate(
          (w) =>
              w is HomeCard &&
              (w.semanticLabel?.contains('Car rental') ?? false),
        );
        expect(
          find.descendant(of: row, matching: routeText('YYZ → YVR')),
          findsOneWidget,
        );
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(search.differentDropoff, isTrue);
        expect(search.dropoff.code, 'YVR');
        expect(search.pickupTime, '09:00');
        expect(search.dropoffTime, '18:30');

        // An older entry with no times: the dates, and 10:00 at both ends,
        // whatever the ticket held.
        search
          ..setTime(pickup: true, value: '15:00')
          ..setTime(pickup: false, value: '16:00');
        await recents.clear();
        await recents.add(
          RecentSearch.fromJson({
            'vertical': 'car',
            'place': 'YUL',
            'start': '2027-02-10',
            'end': '2027-02-12',
          })!,
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(search.pickup.code, 'YUL');
        expect(search.differentDropoff, isFalse);
        expect(search.pickupDate, DateTime(2027, 2, 10));
        expect(search.dropoffDate, DateTime(2027, 2, 12));
        // The ticket's own default time.
        expect(search.pickupTime, '10:00');
        expect(search.dropoffTime, '10:00');
      });
    }
  });

  // -----------------------------------------------------------------------
  // Decision 125 (6): the car skeleton and re-search match the hotels'.
  // -----------------------------------------------------------------------
  group('decision 125 (6): car results match the hotel structure', () {
    /// Whether [skeleton] sits inside a Paper card (the card keeps its own
    /// ground) and holds no Paper card itself (only blocks sweep).
    bool onItsCard(WidgetTester tester, Finder skeleton) {
      bool paper(Widget widget) {
        final decoration = switch (widget) {
          Container(:final decoration) => decoration,
          DecoratedBox(:final decoration) => decoration,
          _ => null,
        };
        return decoration is BoxDecoration &&
            decoration.color == DjlColor.paper;
      }

      final above = find.ancestor(
        of: skeleton,
        matching: find.byWidgetPredicate(paper),
      );
      final within = find.descendant(
        of: skeleton,
        matching: find.byWidgetPredicate(paper),
      );
      return above.evaluate().isNotEmpty && within.evaluate().isEmpty;
    }

    for (final platform in _platforms) {
      for (final reduced in [false, true]) {
        final name = '${platform.name}${reduced ? ', reduced motion' : ''}';

        testWidgets('allowed ($name): the car skeletons are built like the '
            'hotel ones: three cards with blocks on their own Paper, one '
            'status, the class row and chips above, faded in after 300 ms', (
          tester,
        ) async {
          Completer<List<Offer>>? hold;
          final repos = _Repos((v) => hold?.future ?? Future.value(_offers(v)));
          final services = await _services(repos: repos);

          /// The results of a first search, then a new search from the
          /// ticket sheet over them, held: the skeletons a new search shows
          /// on both paths (decision 121 opens Explore's on the same page).
          Future<void> newSearch(_Vertical vertical) async {
            hold = null;
            await tester.pumpWidget(const SizedBox());
            await _pumpHome(
              tester,
              services,
              platform: platform,
              reduced: reduced,
            );
            await _choose(tester, vertical);
            await _tapSearch(tester, vertical);
            await tester.pumpAndSettle();
            expect(find.byType(vertical.results), findsOneWidget);
            hold = Completer();
            await tester.tap(find.byType(SearchStub));
            await tester.pumpAndSettle();
            final again = find.text(vertical.action).last;
            await tester.ensureVisible(again);
            await tester.pumpAndSettle();
            await tester.tap(again);
            await tester.pump();
          }

          final shapes = <_Vertical, List<double>>{};
          for (final vertical in [_Vertical.hotel, _Vertical.car]) {
            await newSearch(vertical);
            await tester.pump(const Duration(milliseconds: 700));
            final skeletons = _skeletons();
            expect(skeletons, findsNWidgets(3), reason: vertical.tab);
            for (var i = 0; i < 3; i++) {
              expect(
                onItsCard(tester, skeletons.at(i)),
                isTrue,
                reason: '${vertical.tab} skeleton $i',
              );
              expect(
                find.descendant(
                  of: skeletons.at(i),
                  matching: find.byType(SkeletonBlock),
                ),
                findsAtLeastNWidgets(4),
              );
            }
            // One status for the three.
            final labels = [
              for (final element in skeletons.evaluate())
                (element.widget as Skeleton).label,
            ];
            expect(labels, [vertical.searching, null, null]);
            shapes[vertical] = [
              for (var i = 0; i < 3; i++) tester.getSize(skeletons.at(i)).width,
            ];
            if (vertical == _Vertical.car) {
              // The class row stays above the chips, over the skeletons.
              final rail = find.byKey(const ValueKey('car-class-rail'));
              expect(rail, findsOneWidget);
              expect(find.text('Any class'), findsOneWidget);
              expect(
                tester.getBottomLeft(rail).dy,
                lessThanOrEqualTo(
                  tester
                      .getTopLeft(find.byKey(const ValueKey('car-filters')))
                      .dy,
                ),
              );
              expect(chip('Free cancellation only'), findsOneWidget);
              expect(
                tester.getTopLeft(skeletons.first).dy,
                greaterThan(
                  tester
                      .getBottomLeft(find.byKey(const ValueKey('car-filters')))
                      .dy,
                ),
              );
            }
            hold!.complete(_offers(vertical));
            await tester.pumpAndSettle();
          }
          expect(shapes[_Vertical.car], shapes[_Vertical.hotel]);

          // The fade: nothing for the first 300 ms, then the cards (static
          // under reduced motion), as for hotels. PM decision 132 (15): the
          // hotel and car skeletons are in the pushed page's first frame.
          for (final vertical in [_Vertical.hotel, _Vertical.car]) {
            await newSearch(vertical);
            double fade() {
              final opacities = find.ancestor(
                of: _skeletons().first,
                matching: find.byType(Opacity),
              );
              return opacities.evaluate().isEmpty
                  ? 1
                  : tester.widget<Opacity>(opacities.first).opacity;
            }

            await tester.pump(const Duration(milliseconds: 250));
            expect(fade(), 1, reason: vertical.tab);
            await tester.pump(const Duration(milliseconds: 400));
            expect(fade(), 1, reason: vertical.tab);
            hold!.complete(const []);
            await tester.pumpAndSettle();
          }
        });

        testWidgets('allowed ($name): "Free cancellation only" runs its line '
            'in the reserved slot under the chips, above the count, and reads '
            '"Updating results" beside it, as "Refundable only" does; nothing '
            'moves', (tester) async {
          Completer<List<Offer>>? hold;
          final repos = _Repos((v) => hold?.future ?? Future.value(_offers(v)));
          final services = await _services(repos: repos);
          for (final (vertical, label, count) in [
            (_Vertical.hotel, 'Refundable only', '3 stays'),
            (_Vertical.car, 'Free cancellation only', '2 cars'),
          ]) {
            hold = null;
            await tester.pumpWidget(const SizedBox());
            await _pumpHome(
              tester,
              services,
              platform: platform,
              reduced: reduced,
            );
            await _choose(tester, vertical);
            await _tapSearch(tester, vertical);
            await tester.pumpAndSettle();
            final countTop = tester.getTopLeft(find.text(count)).dy;
            final chipTop = tester.getTopLeft(chip(label)).dy;
            final line = find.byType(UpdatingLine);
            expect(line, findsOneWidget, reason: vertical.tab);
            final slot = tester.getRect(line);
            hold = Completer();
            await tester.tap(chip(label));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 50));
            // The one line, in the reserved slot: under the chips, above
            // the count, the same size as at rest.
            expect(line, findsOneWidget, reason: vertical.tab);
            expect(tester.widget<UpdatingLine>(line).updating, isTrue);
            expect(tester.getRect(line), slot);
            expect(slot.top, greaterThan(tester.getBottomLeft(chip(label)).dy));
            expect(slot.bottom, lessThan(countTop));
            expect(
              find.descendant(
                of: line,
                matching: find.byType(LinearProgressIndicator),
              ),
              findsOneWidget,
            );
            // No second line over the list.
            expect(find.byType(LinearProgressIndicator), findsOneWidget);
            // "Updating results" beside the count, in the basis's own slot
            // (the count line's caption); nothing moved.
            final caption = find.text(updatingResultsLabel);
            expect(caption, findsOneWidget, reason: vertical.tab);
            final slotOfCaption = find.ancestor(
              of: caption,
              matching: find.byType(Stack),
            );
            expect(
              find.descendant(
                of: slotOfCaption.first,
                matching: find.byType(Visibility),
              ),
              findsOneWidget,
              reason: vertical.tab,
            );
            expect(
              find.ancestor(of: caption, matching: find.byType(Wrap)),
              findsWidgets,
            );
            expect(
              find.descendant(
                of: find
                    .ancestor(of: caption, matching: find.byType(Wrap))
                    .first,
                matching: find.text(count),
              ),
              findsOneWidget,
            );
            expect(tester.getTopLeft(find.text(count)).dy, countTop);
            expect(tester.getTopLeft(chip(label)).dy, chipTop);
            hold.complete(_offers(vertical));
            await tester.pumpAndSettle();
            expect(tester.widget<UpdatingLine>(line).updating, isFalse);
          }
        });
      }
    }
  });

  // -----------------------------------------------------------------------
  // Decision 125 (7): airport names.
  // -----------------------------------------------------------------------
  group('decision 125 (7): every airport offered has its name', () {
    test('allowed: the boards\' routes and the API flight catalog\'s '
        'airports are all named', () {
      // services/api/src/integrations/travel/shared/airports.mjs
      const catalog = [
        'YYZ', 'BZE', 'LGA', 'JFK', 'MIA', 'YUL', //
        'YVR', 'YYC', 'LHR', 'CDG', 'HND',
      ];
      final named = {
        for (final airport in syntheticAirports)
          if (airport.name.isNotEmpty && airport.name != airport.code)
            airport.code: airport.name,
      };
      for (final (origin, destination) in HomeSamples.routes) {
        expect(named, contains(origin));
        expect(named, contains(destination));
      }
      for (final code in catalog) {
        expect(named, contains(code), reason: code);
      }
      expect(named['LHR'], 'London Heathrow');
      expect(named['YVR'], 'Vancouver');
      // Each code once.
      expect(
        syntheticAirports.map((a) => a.code).toSet(),
        hasLength(syntheticAirports.length),
      );
    });

    for (final platform in _platforms) {
      testWidgets('allowed (${platform.name}): after a "Fly from Canada" '
          'fare opens results, the ticket names the airport and reads it '
          'once', (tester) async {
        final semantics = tester.ensureSemantics();
        final browse = FakeHomeBrowse(fares: () async => sampleFares);
        await _pumpHome(
          tester,
          await _services(browse: browse),
          platform: platform,
          size: const Size(430, 4000),
        );
        await tester.tap(vertical('Flights'));
        await tester.pumpAndSettle();
        final fare = find.byWidgetPredicate(
          (w) =>
              w is HomeCard &&
              (w.semanticLabel?.contains('YYZ – LHR') ?? false),
        );
        if (fare.evaluate().isEmpty) {
          await tester.drag(
            find
                .byWidgetPredicate(
                  (w) => w is ListView && w.scrollDirection == Axis.horizontal,
                )
                .first,
            const Offset(-500, 0),
          );
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(fare);
        await tester.pumpAndSettle();
        await tester.tap(fare);
        await tester.pumpAndSettle();
        expect(find.byType(FlightResultsPage), findsOneWidget);
        expect(find.text('Flights from YYZ to LHR'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.textContaining('LHR · London'), findsOneWidget);
        expect(
          find.bySemanticsLabel('To, LHR, London Heathrow'),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('To · LHR, LHR'), findsNothing);
        semantics.dispose();
      });

      testWidgets('denied (${platform.name}): a code with no known name is '
          'shown and spoken once', (tester) async {
        final semantics = tester.ensureSemantics();
        await _pumpHome(tester, await _services(), platform: platform);
        await tester.tap(vertical('Flights'));
        await tester.pumpAndSettle();
        _flightSearch(tester).chooseAirport(outbound: false, code: 'ZZZ');
        await tester.pumpAndSettle();
        expect(find.text('ZZZ'), findsOneWidget);
        expect(find.bySemanticsLabel('To, ZZZ'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('ZZZ, ZZZ')), findsNothing);
        semantics.dispose();
      });
    }
  });

  // -----------------------------------------------------------------------
  // Decision 125 (8): the hotel check-out and the stacked cars ticket.
  // -----------------------------------------------------------------------
  group('decision 125 (8): ticket polish', () {
    /// Whether [text]'s paragraph is drawn on one line.
    bool oneLine(WidgetTester tester, Finder text) {
      final paragraph = tester.renderObject<RenderParagraph>(text);
      return paragraph.size.width >=
          paragraph.getMaxIntrinsicWidth(double.infinity) - .5;
    }

    for (final platform in _platforms) {
      testWidgets('allowed (${platform.name}, 100%): the hotel ticket keeps '
          'check-out on one line, like check-in', (tester) async {
        await tester.runAsync(loadBrandFonts);
        await _pumpExpanded(tester, platform, _screen(platform), hotel: true);
        for (final (checkIn, checkOut) in [
          (DateTime(2027, 1, 9), DateTime(2027, 1, 11)),
          (DateTime(2027, 2, 6), DateTime(2027, 2, 8)),
          (DateTime(2027, 4, 28), DateTime(2027, 4, 30)),
          (DateTime(2027, 9, 22), DateTime(2027, 9, 29)),
        ]) {
          tester
              .widget<HotelSearchForm>(find.byType(HotelSearchForm))
              .search
              .chooseRange(checkIn: checkIn, checkOut: checkOut);
          await tester.pumpAndSettle();
          for (final (label, day) in [
            ('Check-in', checkIn),
            ('Check-out', checkOut),
          ]) {
            final value = find.descendant(
              of: cell(label),
              matching: find.text(shortDay(day)),
            );
            expect(value, findsOneWidget);
            final paragraph = tester.renderObject<RenderParagraph>(value);
            expect(
              oneLine(tester, value),
              isTrue,
              reason:
                  '${shortDay(day)}: ${paragraph.size.width} of '
                  '${paragraph.getMaxIntrinsicWidth(double.infinity)}',
            );
          }
          // Side by side, the nights between them.
          final inRect = tester.getRect(cell('Check-in'));
          final outRect = tester.getRect(cell('Check-out'));
          final nights = find.textContaining(' night');
          expect(outRect.top, inRect.top);
          expect(tester.getCenter(nights).dx, greaterThan(inRect.right));
          expect(tester.getCenter(nights).dx, lessThan(outRect.left));
          // The two dates are set at one size, never below the body size.
          double size(DateTime day) => tester
              .renderObject<RenderParagraph>(
                find.descendant(
                  of: find.byType(TicketCell),
                  matching: find.text(shortDay(day)),
                ),
              )
              .textScaler
              .scale(20);
          expect(size(checkIn), size(checkOut));
          expect(size(checkIn), greaterThanOrEqualTo(16));
          // The case seen on the device keeps the full size.
          if (checkOut == DateTime(2027, 1, 11)) expect(size(checkOut), 20);
        }
        expect(tester.takeException(), isNull);
      });

      for (final scale in [1.3, 1.5, 1.94, 2.0, 3.1]) {
        testWidgets('allowed (${platform.name}, ${(scale * 100).round()}%): '
            'the stacked cars ticket says the counter-hours sentence once, '
            'beneath both ends', (tester) async {
          await tester.runAsync(loadBrandFonts);
          await _pumpExpanded(
            tester,
            platform,
            Size(_screen(platform).width, 6000),
            textScale: scale,
          );
          final hours = keptText(counterHoursSentence(rentalLocations.first));
          expect(hours, findsOneWidget);
          final pickupTime = tester.getRect(cell('Pick-up time'));
          final dropoffDate = tester.getRect(cell('Drop-off date'));
          final dropoffTime = tester.getRect(cell('Drop-off time'));
          // Stacked.
          expect(dropoffDate.top, greaterThan(pickupTime.bottom));
          // Beneath both ends, never between them.
          expect(tester.getTopLeft(hours).dy, greaterThan(dropoffTime.bottom));
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('allowed (${platform.name}, 100%): side by side the '
          'sentence stays under the line', (tester) async {
        await tester.runAsync(loadBrandFonts);
        await _pumpExpanded(tester, platform, _screen(platform));
        final hours = keptText(counterHoursSentence(rentalLocations.first));
        expect(hours, findsOneWidget);
        expect(
          tester.getRect(cell('Drop-off date')).top,
          tester.getRect(cell('Pick-up date')).top,
        );
        expect(
          tester.getTopLeft(hours).dy,
          greaterThan(tester.getRect(cell('Drop-off time')).bottom),
        );
      });
    }
  });
}

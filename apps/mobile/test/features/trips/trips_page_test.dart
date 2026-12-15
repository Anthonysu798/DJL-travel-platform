// My Trips (docs/design/mobile.md 6.12): the ledger's groups and paging,
// refresh on both platforms, the first load, empty, signed-out, error,
// Retry-After and pending-purchase states.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/trips_page.dart';
import 'package:djl_travel/features/trips/presentation/widgets/next_trip_hero.dart';
import 'package:djl_travel/features/trips/presentation/widgets/trip_scene.dart'
    show TripMiniature;
import 'package:djl_travel/features/trips/presentation/widgets/trips_signed_out.dart';
import 'package:djl_travel/features/trips/presentation/widgets/trips_states.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/drivers/sign_in_driver.dart';
import '../../support/fake_transport.dart';
import '../../support/fakes.dart';
import '../../support/fixtures.dart';
import '../../support/icons.dart';
import 'trip_fixtures.dart';

void _tall(WidgetTester tester, {double width = 420}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 2400);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Future<FakeTripsRepository> _pump(
  WidgetTester tester, {
  FakeTripsRepository? trips,
  TravelerSession? session,
  TargetPlatform? platform,
  VoidCallback? onExplore,
  bool disableAnimations = false,
  bool settle = true,
}) async {
  final repository =
      trips ??
      FakeTripsRepository(
        onList: (_) async => TripPage(items: ledgerTrips(), nextCursor: null),
      );
  final traveler = session ?? await testSession(signedInAs: 'traveler_A');
  await tester.pumpWidget(
    TestApp(
      services: testServices(traveler, trips: repository),
      platform: platform,
      disableAnimations: disableAnimations,
      home: Scaffold(
        body: TripsPage(
          session: traveler,
          repository: repository,
          displayed: true,
          showDemoProfiles: true,
          onExplore: onExplore,
        ),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return repository;
}

double _top(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text).last).dy;

void main() {
  testWidgets(
    'a stay without a matching photograph never looks like a flight',
    (tester) async {
      final stay = stayTrip(extra: const {'destination': 'Belize City'});
      expect(NextTripHero.photoOf(stay), isNull);
      final services = testServices(await testSession());
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: Scaffold(
            body: NextTripHero(trip: stay, countdown: 'Tomorrow'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widgetList<Image>(find.byType(Image)).map((i) => i.image),
        isNot(
          contains(const AssetImage('assets/images/home/wing-clouds.webp')),
        ),
      );
      expect(tester.widget<TripMiniature>(find.byType(TripMiniature)).index, 1);
      expect(find.text('Belize City'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  group('the ledger', () {
    testWidgets(
      'groups trips by travel period and status; the next trip alone carries '
      'the Lemon disc',
      (tester) async {
        _tall(tester);
        final semantics = tester.ensureSemantics();
        await _pump(tester);
        for (final header in ['Upcoming', 'Past', 'Cancelled']) {
          expect(find.text(header), findsNWidgets(2)); // Filter and heading.
        }
        expect(find.text('Other bookings'), findsNWidgets(2));
        expect(find.text('Yorkville Court'), findsOneWidget);
        expect(_top(tester, 'Upcoming'), lessThan(_top(tester, 'Past')));
        expect(_top(tester, 'Past'), lessThan(_top(tester, 'Cancelled')));
        // The next trip is the hero, with its days to go; no stub carries the
        // Lemon disc any more.
        expect(find.byType(NextTripHero), findsOneWidget);
        expect(find.text('Tomorrow'), findsOneWidget);
        expect(
          tester
              .widgetList<DateGutter>(find.byType(DateGutter))
              .where((gutter) => gutter.next),
          isEmpty,
        );
        // The cancelled rental reads struck, with its refund beside its status.
        final struck = tester
            .widgetList<DateGutter>(find.byType(DateGutter))
            .where((gutter) => gutter.struck);
        expect(struck.single.day, '6');
        expect(find.text('Refund pending'), findsOneWidget);
        expect(find.text('Booking cancelled'), findsOneWidget);
        expect(find.text('Updated 09:00'), findsOneWidget);
        // Each card is one button named as a sentence.
        expect(
          find.bySemanticsLabel(
            'View trip: The Harbourfront, Booking confirmed, Jan 8 to Jan 10',
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            'View trip: Kia Rio or similar, Booking cancelled, Refund pending, '
            'YYZ to YYZ',
          ),
          findsOneWidget,
        );
        expect(find.text('Load more trips'), findsNothing);
        semantics.dispose();
      },
    );

    testWidgets('a trip from a later page joins its group, each listed '
        'once', (tester) async {
      _tall(tester);
      final trips = await _pump(
        tester,
        trips: FakeTripsRepository(
          onList: (cursor) async => cursor == null
              ? TripPage(items: [stayTrip(), fareTrip()], nextCursor: 'p2')
              : TripPage(
                  items: [
                    stayTrip(),
                    stayTrip(
                      id: 'SYN-LATE',
                      title: 'Late Booking Lodge',
                      startDate: '2027-01-09',
                      endDate: '2027-01-11',
                    ),
                  ],
                  nextCursor: null,
                ),
        ),
      );
      expect(find.text('Late Booking Lodge'), findsNothing);
      await tester.tap(find.text('Load more trips'));
      await tester.pumpAndSettle();
      expect(trips.cursors, [null, 'p2']);
      expect(find.text('The Harbourfront'), findsOneWidget);
      expect(find.text('Upcoming'), findsNWidgets(2));
      expect(
        _top(tester, 'The Harbourfront'),
        lessThan(_top(tester, 'Late Booking Lodge')),
      );
      expect(
        _top(tester, 'Late Booking Lodge'),
        lessThan(_top(tester, 'Synthetic Air 101')),
      );
      expect(find.text('Load more trips'), findsNothing);
    });

    testWidgets('Load more is single flight and shows its progress', (
      tester,
    ) async {
      _tall(tester);
      final semantics = tester.ensureSemantics();
      final more = Completer<TripPage>();
      final trips = await _pump(
        tester,
        trips: FakeTripsRepository(
          onList: (cursor) => cursor == null
              ? Future.value(TripPage(items: [stayTrip()], nextCursor: 'p2'))
              : more.future,
        ),
      );
      await tester.tap(find.text('Load more trips'));
      await tester.pump();
      await tester.tap(find.text('Load more trips'), warnIfMissed: false);
      await tester.pump();
      expect(trips.cursors, [null, 'p2']);
      expect(find.bySemanticsLabel('Loading trips'), findsOneWidget);
      more.complete(const TripPage(items: [], nextCursor: null));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Loading trips'), findsNothing);
      semantics.dispose();
    });

    testWidgets('the first load shows three skeleton stubs, one status', (
      tester,
    ) async {
      _tall(tester);
      final semantics = tester.ensureSemantics();
      final first = Completer<TripPage>();
      await _pump(
        tester,
        settle: false,
        trips: FakeTripsRepository(onList: (_) => first.future),
      );
      await tester.pump();
      expect(find.byType(TripsSkeleton), findsOneWidget);
      expect(find.bySemanticsLabel('Loading trips'), findsOneWidget);
      expect(find.text('Updated 09:00'), findsNothing);
      first.complete(TripPage(items: ledgerTrips(), nextCursor: null));
      await tester.pumpAndSettle();
      expect(find.byType(TripsSkeleton), findsNothing);
      expect(find.text('The Harbourfront'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('stubs rise in once on the first load; under reduced motion '
        'they only fade', (tester) async {
      for (final reduced in [false, true]) {
        _tall(tester);
        await _pump(tester, disableAnimations: reduced, settle: false);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        final card = find.ancestor(
          of: find.text('The Harbourfront'),
          matching: find.byType(Opacity),
        );
        expect(tester.widget<Opacity>(card.first).opacity, lessThan(1));
        final moved = find.ancestor(
          of: find.text('The Harbourfront'),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Transform && widget.transform.getTranslation().y != 0,
          ),
        );
        expect(moved, reduced ? findsNothing : findsOneWidget);
        await tester.pumpAndSettle();
        expect(card, findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a kind this build cannot show is listed once with the '
        'receipt glyph and no route', (tester) async {
      _tall(tester);
      await _pump(
        tester,
        trips: FakeTripsRepository(
          onList: (_) async =>
              TripPage(items: [transferTrip()], nextCursor: null),
        ),
      );
      expect(find.text('Synthetic Airport Transfer'), findsOneWidget);
      expect(findTravelIcon(TravelIcons.receipt), findsOneWidget);
      expect(find.byType(TripRoute), findsNothing);
      expect(find.text('USD 99.00'), findsOneWidget);
    });

    testWidgets('the list reloads once after returning from a receipt', (
      tester,
    ) async {
      _tall(tester);
      final trips = await _pump(tester);
      expect(trips.cursors, hasLength(1));
      await tester.tap(find.text('The Harbourfront'));
      await tester.pumpAndSettle();
      expect(find.byType(ReceiptPage), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(trips.cursors, hasLength(2));
    });
  });

  group('single flight across accounts and receipts', () {
    testWidgets('a read sent before the account changed never lists that '
        'account\'s trips; the next account reads its own at once', (
      tester,
    ) async {
      _tall(tester);
      final transport = FakeTransport()
        ..on('DELETE', '/v1/session', (_) => <String, dynamic>{});
      final session = await testSession(
        transport: transport,
        signedInAs: 'traveler_A',
      );
      final reads = <Completer<TripPage>>[];
      await _pump(
        tester,
        session: session,
        settle: false,
        trips: FakeTripsRepository(
          onList: (_) {
            final read = Completer<TripPage>();
            reads.add(read);
            return read.future;
          },
        ),
      );
      await tester.pump();
      expect(reads, hasLength(1));
      // Traveler A leaves while A's trips are on their way; B signs in.
      await session.signOut();
      transport.on('POST', '/v1/session', (_) => sessionJson('traveler_B'));
      expect(await session.signIn('traveler_B'), isTrue);
      await tester.pump();
      expect(reads, hasLength(2));
      reads.first.complete(TripPage(items: [stayTrip()], nextCursor: null));
      await tester.pump();
      expect(find.text('The Harbourfront'), findsNothing);
      expect(find.byType(TripsSkeleton), findsOneWidget);
      reads.last.complete(TripPage(items: [fareTrip()], nextCursor: null));
      await tester.pumpAndSettle();
      expect(find.text('Synthetic Air 101'), findsOneWidget);
      expect(find.text('The Harbourfront'), findsNothing);
    });

    testWidgets('two accessibility taps on a trip (TalkBack, or an '
        'automation double click) open one receipt, and the list reloads '
        'once on return', (tester) async {
      // Accessibility actions are not stopped by the pointer absorber the
      // navigator raises for the frame after a push, nor by the receipt's
      // modal barrier: two clicks delivered before the next frame pushed
      // two receipts with the unguarded stub.
      _tall(tester);
      final semantics = tester.ensureSemantics();
      final trips = await _pump(tester);
      final id = tester
          .getSemantics(
            find.bySemanticsLabel(
              'View trip: The Harbourfront, Booking confirmed, Jan 8 to Jan 10',
            ),
          )
          .id;
      final owner = tester.binding.renderViews.first.owner!.semanticsOwner!;
      void click() => owner.performAction(id, SemanticsAction.tap);
      click();
      click();
      await tester.pumpAndSettle();
      expect(find.byType(ReceiptPage), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ReceiptPage), findsNothing);
      expect(trips.cursors, hasLength(2));
      // Allowed again once back: the next tap opens a receipt.
      await tester.tap(find.text('The Harbourfront'));
      await tester.pumpAndSettle();
      expect(find.byType(ReceiptPage), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a Retry-After wait holds Load more and the reload after a '
        'receipt; once it is over, both read again', (tester) async {
      _tall(tester);
      var calls = 0;
      final trips = await _pump(
        tester,
        platform: TargetPlatform.android,
        trips: FakeTripsRepository(
          onList: (cursor) async {
            calls++;
            if (calls == 2) {
              throw const TravelFailure(
                'service_busy',
                status: 503,
                uncertain: true,
                retryAfter: Duration(seconds: 30),
              );
            }
            return TripPage(
              items: ledgerTrips(),
              nextCursor: cursor == null ? 'p2' : null,
            );
          },
        ),
      );
      await tester.tap(find.byTooltip('Refresh trips'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Try again in 30 seconds.'), findsOneWidget);
      VoidCallback? loadMore() => tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Load more trips'),
          )
          .onPressed;
      // Denied: Load more is held, and a receipt opened and closed during
      // the wait reads nothing on return.
      expect(loadMore(), isNull);
      await tester.tap(find.text('The Harbourfront'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(trips.cursors, [null, null]);
      // Allowed: once the wait is over, Load more reads the next page.
      await tester.pump(const Duration(seconds: 31));
      expect(loadMore(), isNotNull);
      await tester.tap(find.text('Load more trips'));
      await tester.pumpAndSettle();
      expect(trips.cursors, [null, null, 'p2']);
    });
  });

  group('refresh', () {
    testWidgets('iOS: the glass circle beside the large title, single '
        'flight', (tester) async {
      _tall(tester);
      final semantics = tester.ensureSemantics();
      final again = Completer<TripPage>();
      var calls = 0;
      final trips = await _pump(
        tester,
        platform: TargetPlatform.iOS,
        trips: FakeTripsRepository(
          onList: (_) => calls++ == 0
              ? Future.value(TripPage(items: ledgerTrips(), nextCursor: null))
              : again.future,
        ),
      );
      final circle = find.byWidgetPredicate(
        (widget) => widget is FrostedCircle && widget.label == 'Refresh trips',
      );
      expect(circle, findsOneWidget);
      expect(find.byTooltip('Refresh trips'), findsNothing);
      await tester.tap(circle);
      await tester.pump();
      await tester.tap(circle);
      await tester.pump();
      expect(trips.cursors, [null, null]);
      // The list stays while it is read again, under a progress line.
      expect(find.text('The Harbourfront'), findsOneWidget);
      expect(find.bySemanticsLabel('Loading trips'), findsOneWidget);
      again.complete(TripPage(items: [fareTrip()], nextCursor: null));
      await tester.pumpAndSettle();
      expect(find.text('The Harbourfront'), findsNothing);
      expect(find.text('Synthetic Air 101'), findsOneWidget);
      semantics.dispose();
    });

    for (final target in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets('$target: Refresh trips keeps keyboard focus while the list '
          'is read again; a second press sends nothing', (tester) async {
        _tall(tester);
        final again = Completer<TripPage>();
        var calls = 0;
        final trips = await _pump(
          tester,
          platform: target,
          trips: FakeTripsRepository(
            onList: (_) => calls++ == 0
                ? Future.value(TripPage(items: ledgerTrips(), nextCursor: null))
                : again.future,
          ),
        );
        final control = target == TargetPlatform.iOS
            ? find.byWidgetPredicate(
                (w) => w is FrostedCircle && w.label == 'Refresh trips',
              )
            : find.byTooltip('Refresh trips');
        final node = Focus.of(
          tester.element(
            find.descendant(
              of: control,
              matching: findTravelIcon(TravelIcons.refresh),
            ),
          ),
        );
        node.requestFocus();
        await tester.pump();
        expect(node.hasPrimaryFocus, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(trips.cursors, [null, null]);
        expect(find.bySemanticsLabel('Loading trips'), findsOneWidget);
        // Allowed: focus stays on the control while the list is read.
        expect(node.hasPrimaryFocus, isTrue);
        // Denied: a second press while reading sends nothing.
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(trips.cursors, [null, null]);
        again.complete(TripPage(items: ledgerTrips(), nextCursor: null));
        await tester.pumpAndSettle();
        expect(node.hasPrimaryFocus, isTrue);
      });
    }

    testWidgets('Android: an icon button in the top bar', (tester) async {
      _tall(tester);
      final trips = await _pump(tester, platform: TargetPlatform.android);
      expect(find.byType(FrostedCircle), findsNothing);
      await tester.tap(find.byTooltip('Refresh trips'));
      await tester.pumpAndSettle();
      expect(trips.cursors, [null, null]);
    });

    testWidgets('pull to refresh reads the list again', (tester) async {
      _tall(tester);
      final trips = await _pump(tester);
      await tester.fling(find.text('My Trips'), const Offset(0, 900), 1200);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(trips.cursors, [null, null]);
    });

    testWidgets('a failed refresh keeps the list, holds Retry for '
        'Retry-After, then retries', (tester) async {
      _tall(tester);
      var calls = 0;
      final trips = await _pump(
        tester,
        platform: TargetPlatform.android,
        trips: FakeTripsRepository(
          onList: (_) async {
            calls++;
            if (calls == 2) {
              throw const TravelFailure(
                'service_busy',
                status: 503,
                uncertain: true,
                retryAfter: Duration(seconds: 3),
              );
            }
            return TripPage(items: ledgerTrips(), nextCursor: null);
          },
        ),
      );
      await tester.tap(find.byTooltip('Refresh trips'));
      await tester.pump();
      await tester.pump();
      expect(
        find.text('The service is busy. Wait a moment, then try again.'),
        findsOneWidget,
      );
      expect(find.text('Try again in 3 seconds.'), findsOneWidget);
      expect(find.text('The Harbourfront'), findsOneWidget);
      Finder retry() => find.widgetWithText(TextButton, 'Retry');
      expect(tester.widget<TextButton>(retry()).onPressed, isNull);
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: findTravelIcon(TravelIcons.refresh),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.widget<TextButton>(retry()).onPressed, isNotNull);
      await tester.tap(retry());
      await tester.pumpAndSettle();
      expect(trips.cursors, hasLength(3));
      expect(
        find.text('The service is busy. Wait a moment, then try again.'),
        findsNothing,
      );
    });

    testWidgets('a lost connection is a Warning notice with the wifi-off '
        'glyph', (tester) async {
      _tall(tester);
      await _pump(
        tester,
        trips: FakeTripsRepository(
          onList: (_) async =>
              throw const TravelFailure('offline', uncertain: true),
        ),
      );
      final notice = tester.widget<InlineNotice>(find.byType(InlineNotice));
      expect(notice.tone, DjlTone.warning);
      expect(
        find.text(
          'Connection interrupted. Check your connection and try again.',
        ),
        findsOneWidget,
      );
      expect(findTravelIcon(TravelIcons.offline), findsOneWidget);
    });
  });

  group('without trips', () {
    testWidgets('empty: the exact sentence and one pill to Explore', (
      tester,
    ) async {
      _tall(tester);
      var explored = 0;
      await _pump(
        tester,
        trips: FakeTripsRepository(),
        onExplore: () => explored++,
      );
      expect(
        find.text(
          'No bookings yet. Search Hotels, Flights or Cars to plan a trip.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Start a search'));
      expect(explored, 1);
      expect(find.text('Upcoming'), findsNothing);
    });

    testWidgets('empty without a way to Explore offers no action', (
      tester,
    ) async {
      _tall(tester);
      await _pump(tester, trips: FakeTripsRepository());
      expect(find.text('Start a search'), findsNothing);
    });

    testWidgets('signed out: the invitation opens the sheet in each mode, '
        'and signing in lists the trips', (tester) async {
      _tall(tester);
      final transport = FakeTransport()
        ..on('POST', '/v1/session', (_) => sessionJson('traveler_A'));
      final session = await testSession(transport: transport);
      final trips = await _pump(tester, session: session);
      expect(trips.cursors, isEmpty);
      expect(find.byType(TripsSignedOut), findsOneWidget);
      expect(find.byType(FrostedCircle), findsNothing);
      expect(find.text('Updated 09:00'), findsNothing);

      await openSignIn(tester, createAccount: true);
      expect(find.text('Create your account'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      await openSignIn(tester);
      expect(find.text('Sign in with email'), findsOneWidget);
      await tester.ensureVisible(find.text('Sign in as Traveler A'));
      await tester.tap(find.text('Sign in as Traveler A'));
      await tester.pumpAndSettle();
      expect(session.alias, 'traveler_A');
      expect(find.text('Sign in with email'), findsNothing);
      expect(trips.cursors, [null]);
      expect(find.text('The Harbourfront'), findsOneWidget);
    });

    testWidgets('a session that ends leaves no trips of that account', (
      tester,
    ) async {
      _tall(tester);
      final transport = FakeTransport()
        ..on('DELETE', '/v1/session', (_) => <String, dynamic>{});
      final session = await testSession(
        transport: transport,
        signedInAs: 'traveler_A',
      );
      await _pump(tester, session: session);
      expect(find.text('The Harbourfront'), findsOneWidget);
      await session.signOut();
      await tester.pumpAndSettle();
      expect(find.text('The Harbourfront'), findsNothing);
      expect(find.byType(TripsSignedOut), findsOneWidget);
    });
  });

  group('pending purchase', () {
    testWidgets('a retry that books opens that trip\'s receipt', (
      tester,
    ) async {
      _tall(tester);
      final transport = FakeTransport();
      final session = await sessionWithPendingPurchase(transport: transport);
      await _pump(tester, session: session);
      expect(
        find.text(
          'Payment confirmation is pending. Retry to check the same purchase.',
        ),
        findsOneWidget,
      );
      transport.on('POST', '/v1/bookings', (_) => stayTrip().toJson());
      await tester.tap(find.text('Retry same purchase'));
      await tester.pumpAndSettle();
      expect(find.byType(ReceiptPage), findsOneWidget);
      expect(session.pendingPurchase, isNull);
    });

    testWidgets('a retry held by Retry-After keeps the key and waits', (
      tester,
    ) async {
      _tall(tester);
      final transport = FakeTransport();
      final session = await sessionWithPendingPurchase(transport: transport);
      await _pump(tester, session: session);
      transport.on(
        'POST',
        '/v1/bookings',
        (_) => throw const TravelFailure(
          'rate_limited',
          status: 429,
          retryAfter: Duration(seconds: 5),
        ),
      );
      final key = session.pendingPurchase!.key;
      await tester.tap(find.text('Retry same purchase'));
      await tester.pump();
      await tester.pump();
      expect(session.pendingPurchase?.key, key);
      expect(find.text('Too many attempts.'), findsOneWidget);
      expect(find.text('Try again in 5 seconds.'), findsOneWidget);
      final pill = find.widgetWithText(FilledButton, 'Retry same purchase');
      expect(tester.widget<FilledButton>(pill).onPressed, isNull);
      await tester.pump(const Duration(seconds: 6));
      expect(tester.widget<FilledButton>(pill).onPressed, isNotNull);
    });
  });

  group('trips without dates', () {
    Finder stub(String id) => find.byKey(ValueKey('trip-$id'));
    Finder card(String id) =>
        find.descendant(of: stub(id), matching: find.byType(DjlDocument));

    FakeTripsRepository mixed() => FakeTripsRepository(
      onList: (_) async => TripPage(
        items: [
          stayTrip(startDate: '2021-01-08', endDate: '2021-01-10'),
          undatedStayTrip(),
        ],
        nextCursor: null,
      ),
    );

    testWidgets('a trip without dates has no date gutter; its stub lines up '
        'with the dated ones', (tester) async {
      _tall(tester);
      await _pump(tester, trips: mixed());
      expect(find.text('Other bookings'), findsNWidgets(2));
      // The dated stay keeps its gutter; the undated one draws none.
      expect(
        find.descendant(
          of: stub('SYN-7Q4K-28MX'),
          matching: find.byType(DateGutter),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: stub('SYN-3H7J-41RA'),
          matching: find.byType(DateGutter),
        ),
        findsNothing,
      );
      expect(find.byType(DateGutter), findsOneWidget);
      expect(
        tester.getTopLeft(card('SYN-3H7J-41RA')).dx,
        tester.getTopLeft(card('SYN-7Q4K-28MX')).dx,
      );
      expect(
        find.bySemanticsLabel('View trip: Lakeshore Inn, Booking confirmed'),
        findsOneWidget,
      );
    });

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets('$platform: from 175% a dated trip gets its dated line and '
          'an undated one no empty line', (tester) async {
        _tall(tester, width: 390);
        tester.platformDispatcher.textScaleFactorTestValue = 1.75;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _pump(tester, platform: platform, trips: mixed());
        expect(tester.takeException(), isNull);
        expect(find.byType(DateGutter), findsNothing);
        // The dated stay: its line above the card.
        expect(find.text('Fri, Jan 8'), findsOneWidget);
        expect(
          tester.getTopLeft(card('SYN-7Q4K-28MX')).dy,
          greaterThan(tester.getTopLeft(stub('SYN-7Q4K-28MX')).dy),
        );
        // The undated stay: the card starts at the top of its entry, with no
        // empty line above it.
        expect(
          tester.getTopLeft(card('SYN-3H7J-41RA')).dy,
          tester.getTopLeft(stub('SYN-3H7J-41RA')).dy,
        );
        expect(
          find.descendant(of: stub('SYN-3H7J-41RA'), matching: find.text('')),
          findsNothing,
        );
      });
    }
  });

  group('large text', () {
    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets('$platform: the ledger lays out at 200%', (tester) async {
        _tall(tester, width: 390);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _pump(
          tester,
          platform: platform,
          trips: FakeTripsRepository(
            onList: (_) async =>
                TripPage(items: ledgerTrips(), nextCursor: 'p2'),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('My Trips'), findsOneWidget);
        // From 175% the gutter becomes a dated line above each stub.
        expect(find.text('Sun, Feb 7'), findsOneWidget);
      });
    }
  });
}

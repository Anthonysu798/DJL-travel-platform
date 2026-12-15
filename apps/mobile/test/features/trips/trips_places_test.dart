// Guest shortcuts take travelers to the selected search or the public guide.
import 'package:djl_travel/features/home/presentation/pages/travel_home.dart';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/home/presentation/widgets/explore_boards.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../home/fake_home_browse.dart';
import 'trip_fixtures.dart';

const _lead = 'Sign in to book, see your trips and manage cancellations.';
const _title = 'Coast to coast, and beyond';
const _unavailable =
    'Live prices are unavailable right now. Search still works once the '
    'service is back.';

Future<AppServices> _services({
  required HomeBrowse browse,
  String? signedInAs,
  FakeHotelsRepository? hotels,
  DateTime? today,
}) async {
  final base = testServices(
    await testSession(signedInAs: signedInAs),
    hotels: hotels,
    trips: FakeTripsRepository(
      onList: (_) async => TripPage(items: ledgerTrips(), nextCursor: null),
    ),
    today: today,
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
  );
}

/// The shell on a phone, then My Trips from the section bar.
Future<void> _openTrips(
  WidgetTester tester,
  AppServices services, {
  TargetPlatform? platform,
  bool settle = true,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(411, 2000);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    TestApp(
      services: services,
      platform: platform,
      home: HomeShell(services: services),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  await tester.tap(
    find.descendant(
      of: find.byType(DjlTabBar),
      matching: find.text('My Trips'),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
  expect(
    tester.widget<DjlTabBar>(find.byType(DjlTabBar)).selected,
    DjlSection.trips,
  );
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    group('${platform.name}:', () {
      for (final (label, index) in [
        ('Find a stay', 0),
        ('Find a flight', 1),
        ('Rent a car', 2),
        ('Explore destinations', 3),
      ]) {
        testWidgets(
          'guest shortcut opens $label',
          (t) async {
            final browse = FakeHomeBrowse();
            await _openTrips(
              t,
              await _services(browse: browse),
              platform: platform,
            );
            expect(find.text(_lead), findsOneWidget);
            expect(find.byType(PlacesBoard), findsNothing);
            await t.ensureVisible(find.text(label));
            await t.tap(find.text(label));
            await t.pumpAndSettle();
            expect(
              t.widget<DjlTabBar>(find.byType(DjlTabBar)).selected,
              index == 3 ? DjlSection.explore : DjlSection.home,
            );
            if (index < 3) {
              expect(
                t.state<TravelHomeState>(find.byType(TravelHome)).selected,
                index,
              );
            } else {
              expect(find.byKey(const ValueKey('guide-pages')), findsOneWidget);
            }
          },
          variant: TargetPlatformVariant.only(platform),
        );
      }

      testWidgets(
        'a failed sample search shows no board and no notice',
        (tester) async {
          await _openTrips(
            tester,
            await _services(
              browse: FakeHomeBrowse(
                stays: () => Future.error(StateError('x')),
              ),
            ),
            platform: platform,
          );
          expect(find.text(_lead), findsOneWidget);
          expect(find.text(_title), findsNothing);
          expect(find.byType(PlacesBoard), findsNothing);
          expect(find.byType(BoardsLoading), findsNothing);
          expect(find.text(_unavailable), findsNothing);
        },
        variant: TargetPlatformVariant.only(platform),
      );

      testWidgets('a catalog with no places, or sample dates that have '
          'passed, show no board', (tester) async {
        await _openTrips(
          tester,
          await _services(
            browse: FakeHomeBrowse(stays: () async => const <Offer>[]),
          ),
          platform: platform,
        );
        expect(find.text(_title), findsNothing);
        expect(find.byType(BoardsLoading), findsNothing);

        final passed = FakeHomeBrowse();
        await _openTrips(
          tester,
          await _services(browse: passed, today: DateTime(2027, 2, 7, 9)),
          platform: platform,
        );
        expect(passed.stayCalls, 0);
        expect(find.text(_lead), findsOneWidget);
        expect(find.text(_title), findsNothing);
      }, variant: TargetPlatformVariant.only(platform));

      testWidgets(
        'signed in, My Trips lists the trips and shows no board',
        (tester) async {
          final browse = FakeHomeBrowse();
          await _openTrips(
            tester,
            await _services(browse: browse, signedInAs: 'traveler_A'),
            platform: platform,
          );
          expect(find.text('Upcoming'), findsNWidgets(2));
          expect(find.text(_lead), findsNothing);
          expect(find.text(_title), findsNothing);
          expect(find.byType(PlacesBoard), findsNothing);
          expect(find.byType(BoardsLoading), findsNothing);
        },
        variant: TargetPlatformVariant.only(platform),
      );
    });
  }
}

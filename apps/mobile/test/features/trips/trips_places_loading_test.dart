import 'dart:async';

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

const _title = 'Coast to coast, and beyond';

Future<AppServices> _services(HomeBrowse browse) async {
  final base = testServices(await testSession());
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

/// The shell, then My Trips, while the sample search is still held.
Future<void> _openTrips(WidgetTester tester, AppServices services) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(402, 2000);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    TestApp(
      services: services,
      home: HomeShell(services: services),
    ),
  );
  await tester.pump();
  await tester.tap(
    find.descendant(
      of: find.byType(DjlTabBar),
      matching: find.text('My Trips'),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final outcome in ['prices', 'empty', 'error']) {
      testWidgets(
        '$platform guest trips stay usable while sample stays resolve to $outcome',
        (t) async {
          final held = Completer<List<Offer>>();
          final browse = FakeHomeBrowse(stays: () => held.future);
          await _openTrips(t, await _services(browse));
          expect(find.byType(BoardsLoading), findsNothing);
          expect(find.text('Explore destinations'), findsOneWidget);
          final start = t.getTopLeft(find.text('Find a stay'));
          if (outcome == 'error' && browse.stayCalls > 0) {
            held.completeError(StateError('offline'));
          } else {
            held.complete(outcome == 'prices' ? sampleCatalog() : []);
          }
          await t.pumpAndSettle();
          expect(t.getTopLeft(find.text('Find a stay')), start);
          expect(find.text(_title), findsNothing);
          expect(find.byType(BoardsLoading), findsNothing);
          expect(t.takeException(), isNull);
        },
        variant: TargetPlatformVariant.only(platform),
      );
    }
  }
}

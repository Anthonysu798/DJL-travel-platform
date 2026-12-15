// Round 4 navigation and motion goldens (PM decisions 104 and 105; finish
// review F1, F2, F17; motion review MF1, MF2, MF6, MF7): frames held in the
// middle of a gesture or a transition, so the PNG shows what the traveler
// sees while it runs.
//
// * Android predictive Back from hotel, fare and vehicle detail: the
//   preview reveals the results, never Explore (F1, MF1).
// * iOS edge swipe from hotel detail, held mid-way: the results under it.
// * Android predictive Back on the hotel dates sheet: the sheet shrinks and
//   drops (MF6), and only drops under Remove animations.
// * iOS push from results to detail at 150 ms, with motion (a slide and the
//   flying photo) and under Reduce Motion (a fade in place, the photo held
//   at its destination) (F2, MF2).
// * iOS card-to-detail flight late in the push: the Waterfront pill rides
//   under the photo (MF7).
//
// The harness's devices, fonts, reader settings, device chrome, precache
// and settle are used as in `shootScreen`; the app here also carries the
// router (detail opens on the app's navigator) and the app's own builder
// ([DjlMotionScope], [DjlReaderSettings]), which `themed` has no slot for.
// Update with:
//   flutter test test/goldens/r4_nav_goldens_test.dart --update-goldens
import 'dart:ui' show AccessibilityFeatures;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/drivers/hotel_search_driver.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';
import 'harness.dart';

const _images = <ImageProvider>[
  AssetImage('assets/images/home/hero-cove.webp'),
  AssetImage('assets/images/stays/harbourfront.webp'),
];

/// The Harbourfront, as the API sends it for Feb 6 to Feb 8, 2027.
final _stay = Offer.fromJson({
  ...hotelOffer.toJson(),
  'id': 'hotel-toronto-harbourfront',
  'title': 'The Harbourfront',
  'subtitle': 'Toronto, Ontario, Canada',
  'totalMinor': 48600,
  'baseMinor': 43000,
  'taxMinor': 5600,
  'unitMinor': 24300,
  'details': {
    ...hotelOffer.details,
    'guests': 1,
    'room': 'Lake View King',
    'photoPath': '/images/stays/harbourfront.webp',
    'category': 'waterfront',
    'timeZone': 'America/Toronto',
    'localCheckInTime': '15:00',
    'localCheckOutTime': '11:00',
  },
});

/// iOS Reduce Motion as the platform reports it: no `disableAnimations`.
const _iosReduceMotion = FakeAccessibilityFeatures(reduceMotion: true);

Future<void> _gesture(
  WidgetTester tester,
  String method, [
  Map<String, Object?>? arguments,
]) => tester.binding.defaultBinaryMessenger.handlePlatformMessage(
  'flutter/backgesture',
  const StandardMethodCodec().encodeMethodCall(MethodCall(method, arguments)),
  (_) {},
);

/// Starts the Android predictive Back and holds it at [progress].
Future<void> _holdBack(WidgetTester tester, double progress) async {
  await _gesture(tester, 'startBackGesture', {
    'touchOffset': [5.0, 500.0],
    'progress': 0.0,
    'swipeEdge': 0,
  });
  await tester.pump();
  await _gesture(tester, 'updateBackGestureProgress', {
    'touchOffset': [5.0 + 300 * progress, 500.0],
    'progress': progress,
    'swipeEdge': 0,
  });
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Renders the app on [device], lets [prepare] move it to the frame under
/// test, and compares it with `r4/nav/<device>/<name>.png`. With [hold]
/// the frame is taken as [prepare] leaves it (mid-transition); otherwise
/// the harness's fixed settle runs first, as in `shootScreen`.
Future<void> _shoot(
  WidgetTester tester, {
  required String name,
  required Device device,
  required Future<void> Function(WidgetTester tester) prepare,
  Reader reader = const Reader(),
  AccessibilityFeatures? features,
  bool hold = false,
}) async {
  await tester.runAsync(loadBrandFonts);
  applyDevice(tester, device, reader);
  if (features != null) {
    tester.platformDispatcher.accessibilityFeaturesTestValue = features;
  }
  tester.view.physicalSize = device.physical;
  final services = testServices(
    await testSession(),
    hotels: FakeHotelsRepository((_) async => [_stay]),
  );
  debugDisableShadows = false;
  try {
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: travelAppTheme(platform: device.platform),
          onGenerateRoute: AppRouter.onGenerateRoute,
          onUnknownRoute: AppRouter.onUnknownRoute,
          builder: (context, child) => DjlMotionScope(
            child: DjlReaderSettings(
              child: DeviceChrome(device: device, child: child!),
            ),
          ),
          home: Material(
            color: DjlColor.paper,
            child: HomeShell(
              services: services,
              tabBarStyle: DjlTabBarStyle.floating,
            ),
          ),
        ),
      ),
    );
    await precache(tester, _images);
    await settle(tester);
    await prepare(tester);
    if (!hold) await settle(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('r4/nav/${device.name}/$name.png'),
    );
  } finally {
    debugDisableShadows = true;
  }
}

/// Searches Toronto stays and opens The Harbourfront's detail.
Future<void> _openHotelDetail(WidgetTester tester) async {
  await hotelSearch.enterDestination(tester, 'Toronto');
  await hotelSearch.search(tester);
  await _tap(tester, resultCard(_stay.title));
}

/// Searches Toronto stays and taps The Harbourfront, leaving the push
/// [into] its transition.
Future<void> _pushHotelDetail(WidgetTester tester, Duration into) async {
  await hotelSearch.enterDestination(tester, 'Toronto');
  await hotelSearch.search(tester);
  await tester.ensureVisible(resultCard(_stay.title));
  await tester.pumpAndSettle();
  await tester.tap(resultCard(_stay.title));
  await tester.pump();
  await tester.pump(into);
}

void main() {
  group('F1 and MF1: Android predictive Back from detail previews results', () {
    testWidgets('hotel detail', (tester) async {
      await _shoot(
        tester,
        name: 'f1_hotel_detail_back_preview',
        device: androidPhone,
        prepare: (tester) async {
          await _openHotelDetail(tester);
          await _holdBack(tester, .9);
        },
      );
    });

    testWidgets('fare detail', (tester) async {
      await _shoot(
        tester,
        name: 'f1_fare_detail_back_preview',
        device: androidPhone,
        prepare: (tester) async {
          await _tap(tester, vertical('Flights'));
          await _tap(tester, find.text('Search flights'));
          await _tap(tester, resultCard(flightOffer.title));
          await _holdBack(tester, .9);
        },
      );
    });

    testWidgets('vehicle detail', (tester) async {
      await _shoot(
        tester,
        name: 'f1_vehicle_detail_back_preview',
        device: androidPhone,
        prepare: (tester) async {
          await _tap(tester, vertical('Cars'));
          await _tap(tester, find.text('Search cars'));
          await _tap(tester, resultCard(carOffer.title));
          await _holdBack(tester, .9);
        },
      );
    });

    testWidgets('iOS: the edge swipe held mid-way shows the results', (
      tester,
    ) async {
      late TestGesture swipe;
      await _shoot(
        tester,
        name: 'f1_hotel_detail_edge_swipe_mid',
        device: iPhone17Pro,
        hold: true,
        prepare: (tester) async {
          await _openHotelDetail(tester);
          swipe = await tester.startGesture(const Offset(4, 500));
          await swipe.moveBy(const Offset(40, 0));
          await swipe.moveBy(const Offset(140, 0));
          await tester.pump();
        },
      );
      await swipe.up();
      await tester.pumpAndSettle();
    });
  });

  group('MF6: the dates sheet previews the predictive Back', () {
    Future<void> openDates(WidgetTester tester) async {
      await tester.tap(cell('Check-in'));
      await tester.pumpAndSettle();
      await _holdBack(tester, .6);
    }

    testWidgets('with motion: it shrinks and drops', (tester) async {
      await _shoot(
        tester,
        name: 'mf6_dates_sheet_back_preview',
        device: androidPhone,
        prepare: openDates,
      );
    });

    testWidgets('Remove animations: it only drops', (tester) async {
      await _shoot(
        tester,
        name: 'mf6_dates_sheet_back_preview_reduced',
        device: androidPhone,
        reader: const Reader(reduceMotion: true),
        prepare: openDates,
      );
    });
  });

  group('F2 and MF2: the iOS push from results to detail at 150 ms', () {
    testWidgets('with motion: a slide, the photo in flight', (tester) async {
      await _shoot(
        tester,
        name: 'f2_push_150ms_motion',
        device: iPhone17Pro,
        hold: true,
        prepare: (tester) =>
            _pushHotelDetail(tester, const Duration(milliseconds: 150)),
      );
      await tester.pumpAndSettle();
    });

    testWidgets('Reduce Motion: a fade in place, the photo held', (
      tester,
    ) async {
      await _shoot(
        tester,
        name: 'f2_push_150ms_reduce_motion',
        device: iPhone17Pro,
        features: _iosReduceMotion,
        hold: true,
        prepare: (tester) =>
            _pushHotelDetail(tester, const Duration(milliseconds: 150)),
      );
      await tester.pumpAndSettle();
    });
  });

  testWidgets('MF7: late in the flight the Waterfront pill rides under the '
      'photo', (tester) async {
    await _shoot(
      tester,
      name: 'mf7_landing_late_flight',
      device: iPhone17Pro,
      hold: true,
      prepare: (tester) =>
          _pushHotelDetail(tester, const Duration(milliseconds: 330)),
    );
    await tester.pumpAndSettle();
  });
}

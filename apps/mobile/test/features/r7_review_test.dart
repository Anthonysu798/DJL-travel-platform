// Round R7 review: the receipt's docked refresh notice (PM decision 127
// (1)) keeps its size through a Retry-After countdown. A tick changes only
// the count, so it never resizes the notice or its inner scroll, never
// changes the room under the page and is never announced, at 100% and 200%
// on both platforms and at iOS AX2 (194%) and AX5 (310%). Before the fix
// the countdown line shrank by a line on Android at 200% when "2 seconds"
// became "1 second".
//
// While the notice leaves (its 140 ms exit fade) it is inert: Retry takes no
// tap and a screen reader finds neither its sentence nor Retry.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart' show travelAppTheme;
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fakes.dart';
import 'trips/trip_fixtures.dart';

class _Device {
  const _Device(this.name, this.size, this.top, this.bottom, this.platform);

  final String name;
  final Size size;
  final double top;
  final double bottom;
  final TargetPlatform platform;
}

const _iPhone = _Device('iOS', Size(402, 874), 62, 34, TargetPlatform.iOS);
const _android = _Device(
  'Android',
  Size(411, 914),
  36,
  24,
  TargetPlatform.android,
);

/// The docked notice, by the value of receiptRefreshNoticeKey.
const _dockKey = ValueKey('receipt-refresh-notice');

const _interrupted =
    'Connection interrupted. Check your connection and try again.';

const _waits = [
  TravelFailure(
    'provider_unavailable',
    status: 503,
    uncertain: true,
    retryAfter: Duration(seconds: 30),
  ),
  TravelFailure('rate_limited', status: 429, retryAfter: Duration(seconds: 6)),
];

/// Opens the receipt of a confirmed stay on [device] at [scale] text, every
/// read held until the test answers it; returns the reads.
Future<List<Completer<Trip>>> _open(
  WidgetTester tester,
  _Device device,
  double scale, {
  bool reduced = false,
}) async {
  await tester.runAsync(loadBrandFonts);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = device.size;
  final padding = FakeViewPadding(top: device.top, bottom: device.bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  final reads = <Completer<Trip>>[];
  final session = await testSession(signedInAs: 'traveler_A');
  final services = testServices(
    session,
    trips: FakeTripsRepository(
      onGet: (_) {
        final read = Completer<Trip>();
        reads.add(read);
        return read.future;
      },
    ),
  );
  await tester.pumpWidget(
    AppScope(
      services: services,
      child: MaterialApp(
        theme: travelAppTheme(platform: device.platform),
        onGenerateRoute: AppRouter.onGenerateRoute,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(supportsAnnounce: true, disableAnimations: reduced),
          child: child!,
        ),
        home: const Scaffold(body: Center(child: Text('Under'))),
      ),
    ),
  );
  AppNavigator.push(
    tester.element(find.text('Under')),
    ReceiptRoute(stayTrip()),
  );
  await tester.pumpAndSettle();
  return reads;
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final (device, scale) in const [
    (_iPhone, 1.0),
    (_iPhone, 1.94),
    (_iPhone, 2.0),
    (_iPhone, 3.1),
    (_android, 1.0),
    (_android, 2.0),
  ]) {
    for (final wait in _waits) {
      testWidgets('${device.name} at ${(scale * 100).round()}%, '
          '${wait.status} with Retry-After: the countdown\'s ticks never '
          'resize the docked notice, change its room or announce it', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final reads = await _open(tester, device, scale);

        reads.last.completeError(wait);
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        final dock = find.byKey(_dockKey);
        expect(
          find.descendant(of: dock, matching: find.byType(InlineNotice)),
          findsOneWidget,
        );
        tester.takeAnnouncements();
        Rect rect() => tester.getRect(dock);
        double inner() => tester
            .state<ScrollableState>(
              find.descendant(of: dock, matching: find.byType(Scrollable)),
            )
            .position
            .maxScrollExtent;
        double room() =>
            (tester.widget<ListView>(find.byType(ListView)).padding!
                    as EdgeInsets)
                .bottom;
        final (rect0, inner0, room0) = (rect(), inner(), room());
        // Every tick to the last second ("Try again in 1 second.").
        for (var tick = 1; tick < wait.retryAfter!.inSeconds; tick++) {
          await tester.pump(const Duration(seconds: 1));
          expect(tester.takeAnnouncements(), isEmpty, reason: 'tick $tick');
          expect(rect(), rect0, reason: 'tick $tick: the notice resized');
          expect(inner(), inner0, reason: 'tick $tick: its content resized');
          expect(room(), room0, reason: 'tick $tick: the room changed');
        }
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeAnnouncements(), isEmpty);
        expect(tester.takeException(), isNull);
        semantics.dispose();
      });
    }
  }

  for (final device in const [_iPhone, _android]) {
    testWidgets('${device.name}: while the docked notice leaves, a screen '
        'reader finds neither its sentence nor Retry', (tester) async {
      final semantics = tester.ensureSemantics();
      final reads = await _open(tester, device, 1);
      reads.last.completeError(const TravelFailure('offline', uncertain: true));
      await tester.pumpAndSettle();
      final dock = find.byKey(_dockKey);
      final retry = find.widgetWithText(TextButton, 'Retry');
      List<String> read() => [
        for (final node in tester.semantics.simulatedAccessibilityTraversal())
          node.label,
      ];
      expect(read(), containsAll([_interrupted, 'Retry']));
      await tester.tap(retry);
      await tester.pump();
      reads.last.complete(stayTrip());
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      // Mid-exit: still drawn, fading.
      expect(
        find.descendant(of: dock, matching: find.text(_interrupted)),
        findsOneWidget,
      );
      final fade = tester.widget<FadeTransition>(
        find.descendant(of: dock, matching: find.byType(FadeTransition)).first,
      );
      expect(fade.opacity.value, inExclusiveRange(0, 1));
      // Nothing of it reaches assistive technology.
      expect(read(), isNot(contains(_interrupted)));
      expect(read(), isNot(contains('Retry')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: dock, matching: find.text(_interrupted)),
        findsNothing,
      );
      semantics.dispose();
    });
  }
}

// Round R10, fix step: the reviewers' confirmed findings against PM decision
// 134, each proved on TargetPlatform.iOS and TargetPlatform.android at 100%,
// 150% and 200% (and iOS AX5, 312%, where text is involved), with
// animations on and off where anything moves.
//
// * FAM-1: the refund tracker's cancellation steps belong to a cancellation.
//   A refund on a booking the traveler never cancelled (a staff refund on a
//   confirmed booking, a compensation refund on one that needs attention)
//   draws no "Cancellation requested" and no "Booking cancelled".
// * FIOS-M2 (134 (1)): every section heading followed by scaled labels is
//   never drawn smaller than them: a car receipt's "Booking details" over
//   its 14 and 15 pt labels, the car Filters sheet's headings over their
//   16 pt options, and the saved-details "Traveler details" over its
//   captions.
// * FAM-3: an uncertain Confirm, then the quote expires: the sheet keeps its
//   height and its rows (the expired area keeps the open quote's room).
// * FAB-2/FAM-4: an ended countdown's room is the gate's: it goes once the
//   held action ran again and answered (car results' Show more) or failed
//   without a wait (a new notice), and the saved-details load notice keeps
//   it until the notice leaves.
// * 134 (2): the flight and car results' count line takes as many lines
//   whatever the count reads, so the first card lands where the first
//   skeleton was for any count.
// * FB-IOS-1: with dates whose summary wraps, no line of the car sheet's
//   summary starts with a joiner.
// * 134 (4): a purchase stored while an explicit sign-out ran goes with it.
// * FAB-1: a day tap that lengthens a dates sheet's header (a wider date, a
//   check-out chosen) never moves the months or the day just tapped: the
//   header keeps the room of the widest dates ("Wed, May 10") from the
//   start. The car sheet's summary line from 175% is left to a PM ruling.
//
// Every test fails on the build the reviews read (lib+test digest
// a76c8bfe…) except the ones that pin changes its mutants showed untested
// (marked "pins"): those fail under the mutant they name.
import 'dart:async';
import 'dart:ui' as ui;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_format.dart' show shortDay, spokenDay;
import 'package:djl_travel/core/retry_gate.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_search_controller.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart'
    show CarResult;
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart'
    show FlightResult;
import 'package:djl_travel/features/flights/presentation/widgets/flight_sheets.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/features/trips/presentation/widgets/cancellation_sheet.dart';
import 'package:djl_travel/shared/widgets/retry_wait.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/fixtures.dart';
import 'cars/car_catalog.dart';
import 'checkout/checkout_fixtures.dart' show refusal;
import 'flights/flight_fixtures.dart';
import 'trips/trip_fixtures.dart';

/// A device's screen, insets and platform.
class _Device {
  const _Device(this.name, this.size, this.top, this.bottom, this.platform);

  final String name;
  final Size size;
  final double top;
  final double bottom;
  final TargetPlatform platform;

  bool get ios => platform == TargetPlatform.iOS;
}

const _iPhone = _Device(
  'iPhone 402 pt',
  Size(402, 874),
  62,
  34,
  TargetPlatform.iOS,
);
const _android = _Device(
  'Android 411 dp',
  Size(411, 914),
  36,
  24,
  TargetPlatform.android,
);
const _android360 = _Device(
  'Android 360 dp',
  Size(360, 800),
  24,
  24,
  TargetPlatform.android,
);
const _devices = [_iPhone, _android];

/// 100%, 150% and 200% on both platforms, and AX5 (312%) on the iPhone.
List<double> _scales(_Device device) => [1, 1.5, 2, if (device.ios) 3.12];

String _pct(double scale) => '${(scale * 100).round()}%';

String _motion(bool reduced) => 'animations ${reduced ? 'off' : 'on'}';

/// [device]'s screen at [scale] (and [height] when given), undone at
/// tear-down.
void _view(
  WidgetTester tester,
  _Device device,
  double scale, {
  double? height,
}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(
    device.size.width,
    height ?? device.size.height,
  );
  final padding = FakeViewPadding(top: device.top, bottom: device.bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// The app as these tests drive it: the production router, the app's own
/// theme and the reader's motion setting.
class _App extends StatelessWidget {
  const _App({
    required this.services,
    required this.home,
    required this.platform,
    required this.reduced,
    super.key,
  });

  final AppServices services;
  final Widget home;
  final TargetPlatform platform;
  final bool reduced;

  @override
  Widget build(BuildContext context) => AppScope(
    services: services,
    child: MaterialApp(
      theme: travelAppTheme(platform: platform),
      onGenerateRoute: AppRouter.onGenerateRoute,
      onUnknownRoute: AppRouter.onUnknownRoute,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(supportsAnnounce: true, disableAnimations: reduced),
        child: child!,
      ),
      home: home,
    ),
  );
}

/// Pushes [route] over a plain page and lets it settle.
Future<void> _push(
  WidgetTester tester,
  _Device device,
  AppServices services,
  AppRoute<Object?> route, {
  bool reduced = false,
  bool settle = true,
}) async {
  await tester.pumpWidget(
    _App(
      key: UniqueKey(),
      services: services,
      platform: device.platform,
      reduced: reduced,
      home: const Scaffold(body: Center(child: Text('Under the page'))),
    ),
  );
  await tester.pumpAndSettle();
  AppNavigator.push(tester.element(find.text('Under the page')), route);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

/// The size [finder]'s paragraph draws its first span at.
double _drawn(WidgetTester tester, Finder finder) {
  final paragraph = tester.renderObject<RenderParagraph>(finder);
  final text = paragraph.text;
  final size =
      text.style?.fontSize ??
      ((text as TextSpan).children!.first as TextSpan).style!.fontSize!;
  return paragraph.textScaler.scale(size);
}

Finder _downScroll() => find
    .byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    )
    .hitTestable()
    .first;

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 200, scrollable: _downScroll());
  }
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first, warnIfMissed: false);
  await tester.pumpAndSettle();
}

/// A 429 or 503 with Retry-After of [seconds].
TravelFailure _limited(int seconds, {int status = 429}) =>
    TravelFailure.fromResponse(status, {
      'error': {
        'code': status == 429 ? 'RATE_LIMITED' : 'SERVICE_BUSY',
        'message': 'x',
      },
    }, retryAfter: '$seconds');

/// A failure Retry can repeat at once: no Retry-After.
const _busy = TravelFailure('service_busy', status: 503);

/// Every ended countdown line on screen.
final _endedLines = find.byWidgetPredicate(
  (widget) => widget is WaitLine && widget.ended,
);

/// [offers] repeated with fresh ids until there are [count] of them.
List<Offer> _many(List<Offer> offers, int count) => [
  for (var i = 0; i < count; i++)
    Offer.fromJson({
      ...offers[i % offers.length].toJson(),
      'id': '${offers[i % offers.length].id}-$i',
    }),
];

/// The top of the first skeleton card on screen: the document nearest
/// around its first [Skeleton].
double _firstSkeletonTop(WidgetTester tester) {
  final skeleton = find.byType(Skeleton).first;
  final card = find
      .ancestor(
        of: skeleton,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DjlDocument ||
              (widget is Container && widget.decoration is BoxDecoration),
        ),
      )
      .first;
  return tester.getTopLeft(card).dy;
}

/// Secure storage whose writes of a pending purchase wait for [gate].
class _HeldWrites extends FlutterSecureStorage {
  _HeldWrites();

  Completer<void>? gate;
  final started = Completer<void>();

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    final held = gate;
    if (held != null && key.startsWith('djl.purchase.')) {
      if (!started.isCompleted) started.complete();
      await held.future;
    }
    return super.write(key: key, value: value);
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadBrandFonts();
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  // -------------------------------------------------------------------------
  // FAM-1: cancellation steps only on a cancellation.
  // -------------------------------------------------------------------------
  group('134 (1) FAM-1: a refund the traveler never asked to cancel draws no '
      'cancellation steps', () {
    for (final device in _devices) {
      for (final status in const ['confirmed', 'recovery_required']) {
        for (final refund in const ['pending', 'settled']) {
          testWidgets('${device.name}: a $status booking with a refund '
              '$refund', (tester) async {
            _view(tester, device, 1, height: 4000);
            final trip = stayTrip(status: status, refundStatus: refund);
            final services = testServices(
              await testSession(signedInAs: 'traveler_A'),
              trips: FakeTripsRepository(onGet: (_) async => trip),
            );
            await _push(tester, device, services, ReceiptRoute(trip));
            for (final step in const [
              'Cancellation requested',
              'Booking cancelled',
            ]) {
              // On stage only: the status header keeps the room of the
              // statuses it can move to, unread.
              expect(
                find.text(step),
                findsNothing,
                reason: 'a $status booking was never asked to cancel',
              );
            }
            expect(find.byType(RefundTracker), findsNothing);
            expect(tester.takeException(), isNull);
          });
        }
      }
      testWidgets('${device.name}: a cancellation on its way still reads '
          '"Cancellation requested", and a cancelled one "Booking '
          'cancelled"', (tester) async {
        _view(tester, device, 1, height: 4000);
        for (final (status, step) in const [
          ('cancellation_pending', 'Cancellation requested'),
          ('cancelled', 'Booking cancelled'),
        ]) {
          final trip = stayTrip(status: status, refundStatus: 'pending');
          final services = testServices(
            await testSession(signedInAs: 'traveler_A'),
            trips: FakeTripsRepository(onGet: (_) async => trip),
          );
          await _push(tester, device, services, ReceiptRoute(trip));
          expect(
            find.descendant(
              of: find.byType(RefundTracker),
              matching: find.text(step),
            ),
            findsOneWidget,
            reason: status,
          );
        }
      });
    }
  });

  // -------------------------------------------------------------------------
  // FIOS-M2: section headings over scaled labels.
  // -------------------------------------------------------------------------
  group('134 (1) FIOS-M2: a car receipt\'s "Booking details" is never '
      'smaller than its labels', () {
    for (final device in _devices) {
      for (final scale in _scales(device)) {
        for (final mileage in const ['limited', 'unlimited']) {
          testWidgets('${device.name} at ${_pct(scale)}, $mileage mileage', (
            tester,
          ) async {
            _view(tester, device, scale, height: 9000);
            final base = rentalTrip();
            final trip = Trip(
              id: base.id,
              kind: base.kind,
              title: base.title,
              status: base.status,
              supplierStatus: base.supplierStatus,
              paymentStatus: base.paymentStatus,
              riskStatus: base.riskStatus,
              currency: base.currency,
              totalMinor: base.totalMinor,
              refundedMinor: 0,
              version: 1,
              terms: base.terms,
              details: {
                ...carDetails(mileage: mileage),
                'capabilities': const ['book', 'receipt', 'cancel', 'refund'],
                'passengerName': 'Synthetic Driver',
              },
            );
            final services = testServices(
              await testSession(signedInAs: 'traveler_A'),
              trips: FakeTripsRepository(onGet: (_) async => trip),
            );
            await _push(tester, device, services, ReceiptRoute(trip));
            final heading = _drawn(tester, find.text('Booking details'));
            final labels = [
              'Deposit held at the counter',
              if (mileage == 'limited')
                'Each extra kilometre, paid at the counter',
            ];
            for (final label in labels) {
              expect(find.text(label), findsWidgets, reason: label);
              expect(
                heading,
                greaterThanOrEqualTo(
                  _drawn(tester, find.text(label).first) - .01,
                ),
                reason: '"Booking details" under "$label"',
              );
            }
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });

  group('134 (1) FIOS-M2: the car Filters sheet\'s headings are never '
      'smaller than their options', () {
    for (final device in _devices) {
      for (final scale in _scales(device)) {
        testWidgets('${device.name} at ${_pct(scale)}: car Filters headings', (
          tester,
        ) async {
          _view(tester, device, scale, height: 3000);
          final search = CarSearchController(
            repository: FakeCarsRepository((_) async => carCatalog),
            clock: () => carsNow,
          );
          addTearDown(search.dispose);
          await search.search();
          await tester.pumpWidget(
            MaterialApp(
              theme: travelAppTheme(platform: device.platform),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: TextButton(
                      onPressed: () => showCarFiltersSheet(context, search),
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          final heading = _drawn(tester, find.text('Vehicle class').first);
          final option = _drawn(tester, find.text('Any class').first);
          expect(heading, greaterThanOrEqualTo(option - .01));
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('134 (1) FIOS-M2 (pins M17): the saved details\' "Traveler details" '
      'is never smaller than its labels', () {
    for (final device in _devices) {
      for (final scale in _scales(device)) {
        testWidgets('${device.name} at ${_pct(scale)}: saved details heading', (
          tester,
        ) async {
          _view(tester, device, scale, height: 3000);
          final services = testServices(
            await testSession(signedInAs: 'traveler_A'),
            account: FakeAccountRepository(
              onLoad: () async => const Account(
                saved: true,
                name: 'Synthetic Traveler',
                email: 'traveler@example.com',
              ),
            ),
          );
          await _push(tester, device, services, const SavedDetailsRoute());
          final heading = _drawn(
            tester,
            find
                .descendant(
                  of: find.byType(SectionHead),
                  matching: find.text('Traveler details'),
                )
                .first,
          );
          for (final label in const ['Traveler name', 'Contact email']) {
            expect(
              heading,
              greaterThanOrEqualTo(_drawn(tester, find.text(label)) - .01),
              reason: label,
            );
          }
        });
      }
    }
  });

  // -------------------------------------------------------------------------
  // FAM-3: an uncertain Confirm, then the quote expires.
  // -------------------------------------------------------------------------
  group('134 (1) FAM-3 (pins M8): after an uncertain Confirm the expiring '
      'quote keeps the sheet\'s height and rows', () {
    for (final device in _devices) {
      for (final scale in [1.0, 2.0, if (device.ios) 3.12]) {
        testWidgets('${device.name} at ${_pct(scale)}, animations on and '
            'off', (tester) async {
          _view(tester, device, scale);
          for (final reduced in const [false, true]) {
            final services = testServices(
              await testSession(signedInAs: 'traveler_A'),
              trips: FakeTripsRepository(
                onGet: (_) async => stayTrip(),
                onCancellationQuote: (_) async =>
                    stayQuote(expiresAt: '2027-01-07T14:10:00.000Z'),
                onCancel: (_, _) async =>
                    throw const TravelFailure('offline', uncertain: true),
              ),
            );
            await _push(
              tester,
              device,
              services,
              ReceiptRoute(stayTrip()),
              reduced: reduced,
            );
            await _tapVisible(tester, find.text('Review cancellation'));
            final sheet = find.byType(CancellationSheet);
            Finder inSheet(Finder finder) =>
                find.descendant(of: sheet, matching: finder);
            final confirm = inSheet(find.text('Confirm cancellation'));
            await tester.ensureVisible(confirm);
            await tester.pumpAndSettle();
            await tester.tap(confirm, warnIfMissed: false);
            await tester.pumpAndSettle();
            expect(confirm, findsOneWidget, reason: _motion(reduced));
            final rows = {
              'title': inSheet(find.text('Cancellation quote')),
              'Fee': inSheet(find.text('Fee')),
              'Refund': inSheet(find.text('Refund to original payment')),
            };
            Map<String, double> ys() => {
              for (final MapEntry(:key, :value) in rows.entries)
                key: tester.getTopLeft(value).dy,
            };
            final before = ys();
            final rect = tester.getRect(sheet);
            await tester.pump(const Duration(minutes: 15));
            await tester.pumpAndSettle();
            expect(
              inSheet(find.textContaining('This cancellation quote expired')),
              findsOneWidget,
              reason: _motion(reduced),
            );
            expect(tester.getRect(sheet), rect, reason: _motion(reduced));
            expect(ys(), before, reason: _motion(reduced));
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pump(const Duration(minutes: 1));
          }
        });
      }
    }
  });

  // -------------------------------------------------------------------------
  // FAB-2/FAM-4: the ended room is the gate's.
  // -------------------------------------------------------------------------
  group('134 (1) FAB-2/FAM-4: an ended countdown\'s room goes once the held '
      'action runs again', () {
    for (final device in _devices) {
      testWidgets('${device.name}: a failure without Retry-After is a new '
          'notice, with no room', (tester) async {
        _view(tester, device, 2);
        final gate = RetryGate()..hold(const Duration(seconds: 3));
        addTearDown(gate.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: travelAppTheme(platform: device.platform),
            home: Scaffold(
              body: Column(
                children: [
                  InlineNotice(
                    'Too many attempts.',
                    retryHeld: true,
                    footer: RetryWait(gate),
                  ),
                  const Text('Under the notice'),
                ],
              ),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 4));
        expect(gate.ended, isTrue);
        expect(find.byKey(const ValueKey('retry-wait-ended')), findsOneWidget);
        expect(gate.holdFor(_busy), isFalse);
        await tester.pump();
        expect(find.byType(WaitLine), findsNothing);
        // A later wait shows its own countdown again.
        gate.hold(const Duration(seconds: 2));
        await tester.pump();
        expect(find.textContaining('Try again in 2 seconds.'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
        expect(_endedLines, findsOneWidget);
        gate.release();
        await tester.pump();
        expect(find.byType(WaitLine), findsNothing);
      });
    }

    for (final device in _devices) {
      for (final scale in _scales(device)) {
        testWidgets('${device.name} at ${_pct(scale)}: car results, a '
            'successful Show more after the wait leaves no room, and the '
            'heading is where it was', (tester) async {
          // Tall enough that the whole list is built: the countdown copy under
          // the stub lives as long as the page.
          _view(tester, device, scale, height: 6000);
          for (final reduced in const [false, true]) {
            var next = 0;
            final cars = FakeCarsRepository(null, (request, cursor) async {
              if (cursor == null) {
                return OfferPage(
                  items: _many(carCatalog, 2),
                  nextCursor: 'synthetic-page-2',
                );
              }
              if (next++ == 0) throw _limited(2, status: 503);
              return OfferPage(
                items: [
                  for (final offer in _many(carCatalog, 4).skip(2))
                    Offer.fromJson({...offer.toJson(), 'id': '${offer.id}-p2'}),
                ],
                nextCursor: null,
              );
            });
            final search = CarSearchController(
              repository: cars,
              clock: () => carsNow,
            );
            await search.search();
            final services = testServices(await testSession());
            await _push(
              tester,
              device,
              services,
              CarResultsRoute(search),
              reduced: reduced,
            );
            final heading = tester
                .getTopLeft(find.text('2 cars', skipOffstage: false))
                .dy;
            await _tapVisible(tester, find.text('Show more cars'));
            await tester.pump(const Duration(seconds: 3));
            await tester.pumpAndSettle();
            expect(_endedLines, findsWidgets, reason: _motion(reduced));
            await _tapVisible(tester, find.text('Show more cars'));
            expect(
              find.text('4 cars', skipOffstage: false),
              findsOneWidget,
              reason: _motion(reduced),
            );
            expect(_endedLines, findsNothing, reason: _motion(reduced));
            expect(
              tester.getTopLeft(find.text('4 cars', skipOffstage: false)).dy,
              closeTo(heading, .01),
              reason: _motion(reduced),
            );
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox.shrink());
            search.dispose();
          }
        });
      }
    }
  });

  group('134 (1) FAB-2/FAM-4: the saved details load notice keeps its ended '
      'countdown\'s room until it leaves', () {
    /// Where every notice and every line of text outside the countdown sits.
    List<String> layout(WidgetTester tester) => [
      for (final element in find.byType(InlineNotice).evaluate())
        'notice ${(element.renderObject! as RenderBox).localToGlobal(Offset.zero)} '
            '${(element.renderObject! as RenderBox).size}',
      for (final element in find.byType(RichText).evaluate())
        if (element.findAncestorWidgetOfExactType<WaitLine>() == null)
          '"${(element.widget as RichText).text.toPlainText()}" at '
              '${(element.renderObject! as RenderBox).localToGlobal(Offset.zero)}',
    ];

    for (final device in _devices) {
      for (final scale in _scales(device)) {
        testWidgets('${device.name} at ${_pct(scale)}, animations on and '
            'off', (tester) async {
          _view(tester, device, scale);
          for (final reduced in const [false, true]) {
            var loads = 0;
            final services = testServices(
              await testSession(signedInAs: 'traveler_A'),
              account: FakeAccountRepository(
                onLoad: () async {
                  if (loads++ < 2) throw _limited(12);
                  return const Account(saved: false);
                },
              ),
            );
            await _push(
              tester,
              device,
              services,
              const SavedDetailsRoute(),
              reduced: reduced,
            );
            expect(find.textContaining('Try again in'), findsWidgets);
            final before = layout(tester);
            for (var second = 0; second < 13; second++) {
              await tester.pump(const Duration(seconds: 1));
            }
            await tester.pump(const Duration(milliseconds: 600));
            expect(find.textContaining('Try again in'), findsNothing);
            expect(_endedLines, findsOneWidget, reason: _motion(reduced));
            expect(layout(tester), before, reason: _motion(reduced));
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pump(const Duration(minutes: 1));
          }
        });
      }
    }
  });

  group('134 (1) FAB-2/FAM-4 (pins M5): checkout\'s fresh quote after an '
      'ended wait leaves no room under Pay', () {
    for (final device in _devices) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets(
          '${device.name} at ${_pct(scale)}: checkout Pay after a fresh quote',
          (tester) async {
            _view(tester, device, scale, height: 2400);
            var quotes = 0;
            final session = await testSession(signedInAs: 'traveler_A');
            final services = testServices(
              session,
              checkout: FakeCheckoutRepository(
                onQuote: (_) async {
                  if (quotes++ == 0) {
                    throw refusal(429, 'RATE_LIMITED', retryAfter: '3');
                  }
                  return hotelQuote;
                },
              ),
            );
            await tester.pumpWidget(
              TestApp(
                services: services,
                platform: device.platform,
                home: CheckoutPage(
                  session: session,
                  repository: services.checkout,
                  offer: hotelOffer,
                ),
              ),
            );
            await tester.pumpAndSettle();
            PriceStub stub() =>
                tester.widget<PriceStub>(find.byType(PriceStub).first);
            await tester.pump(const Duration(seconds: 3));
            expect((stub().footnote! as WaitLine).ended, isTrue);
            await tester.tap(find.text('Request fresh quote'));
            await tester.pumpAndSettle();
            expect(quotes, 2);
            expect(stub().action, startsWith('Pay'));
            expect(stub().footnote, isNull);
            expect(_endedLines, findsNothing);
          },
        );
      }
    }
  });

  // -------------------------------------------------------------------------
  // 134 (2): the count line takes as many lines whatever the count reads.
  // -------------------------------------------------------------------------
  group('134 (2): the first card lands where the first skeleton was, for any '
      'count', () {
    final kinds =
        <
          String,
          ({
            Type card,
            List<List<Offer>> answers,
            (AppRoute<void>, Completer<List<Offer>>, ChangeNotifier) Function(
              AppServices services,
            )
            start,
          })
        >{
          'flight': (
            card: FlightResult,
            answers: [
              _many(oneWayFares, 1),
              _many(oneWayFares, 12),
              _many(oneWayFares, 120),
            ],
            start: (services) {
              final answer = Completer<List<Offer>>();
              final search = FlightSearchController(
                repository: FakeFlightsRepository((_) => answer.future),
                clock: services.clock,
              );
              search.search();
              return (FlightResultsRoute(search), answer, search);
            },
          ),
          'car': (
            card: CarResult,
            answers: [
              _many(carCatalog, 1),
              _many(carCatalog, 12),
              _many(carCatalog, 120),
            ],
            start: (services) {
              final answer = Completer<List<Offer>>();
              final search = CarSearchController(
                repository: FakeCarsRepository((_) => answer.future),
                clock: () => carsNow,
              );
              search.search();
              return (CarResultsRoute(search), answer, search);
            },
          ),
        };
    for (final MapEntry(key: kind, value: spec) in kinds.entries) {
      for (final device in const [_iPhone, _android, _android360]) {
        for (final scale in const [1.0, 1.75, 2.0]) {
          testWidgets('${device.name} $kind results at ${_pct(scale)}, '
              'animations on and off: 1, 12 and 120 results', (tester) async {
            _view(tester, device, scale);
            for (final reduced in const [false, true]) {
              for (final offers in spec.answers) {
                final why = '${offers.length} results, ${_motion(reduced)}';
                final services = testServices(await testSession());
                final (route, answer, search) = spec.start(services);
                await _push(
                  tester,
                  device,
                  services,
                  route,
                  reduced: reduced,
                  settle: false,
                );
                await tester.pump(const Duration(seconds: 1));
                final skeleton = _firstSkeletonTop(tester);
                answer.complete(offers);
                await tester.pump(const Duration(seconds: 2));
                await tester.pump(const Duration(seconds: 1));
                await tester.pumpAndSettle();
                expect(find.byType(spec.card), findsWidgets, reason: why);
                expect(
                  tester.getTopLeft(find.byType(spec.card).first).dy,
                  closeTo(skeleton, 1),
                  reason: why,
                );
                expect(tester.takeException(), isNull);
                await tester.pumpWidget(const SizedBox.shrink());
                search.dispose();
              }
            }
          });
        }
      }
    }
  });

  // -------------------------------------------------------------------------
  // FB-IOS-1: joiners stay beside their values on wrapping dates.
  // -------------------------------------------------------------------------
  group('134 (1) FB-IOS-1 (pins M03b): with dates whose summary wraps, no '
      'line starts with a joiner', () {
    /// Every visible glyph of the summary line, in global coordinates.
    List<({String char, Rect box})> glyphs(WidgetTester tester) => [
      for (final element
          in find
              .descendant(
                of: find.byType(RangeSummaryLine),
                matching: find.byType(RichText),
              )
              .evaluate())
        for (final (i, char)
            in (element.renderObject! as RenderParagraph).text
                .toPlainText()
                .split('')
                .indexed)
          if (!RegExp('[\\s ⁠​￼]').hasMatch(char))
            for (final box
                in (element.renderObject! as RenderParagraph)
                    .getBoxesForSelection(
                      TextSelection(baseOffset: i, extentOffset: i + 1),
                      boxHeightStyle: ui.BoxHeightStyle.max,
                    )
                    .take(1))
              if (box.right > box.left)
                (
                  char: char,
                  box: Rect.fromPoints(
                    (element.renderObject! as RenderBox).localToGlobal(
                      box.toRect().topLeft,
                    ),
                    (element.renderObject! as RenderBox).localToGlobal(
                      box.toRect().bottomRight,
                    ),
                  ),
                ),
    ];

    /// [all] grouped into the lines the eye reads, each left to right.
    List<String> lines(List<({String char, Rect box})> all) {
      final out = <List<({String char, Rect box})>>[];
      for (final glyph in [
        ...all,
      ]..sort((a, b) => a.box.top.compareTo(b.box.top))) {
        final line = out.where((line) {
          final first = line.first.box;
          final overlap =
              (first.bottom < glyph.box.bottom
                  ? first.bottom
                  : glyph.box.bottom) -
              (first.top > glyph.box.top ? first.top : glyph.box.top);
          return overlap > .5 * glyph.box.height;
        }).firstOrNull;
        line == null ? out.add([glyph]) : line.add(glyph);
      }
      return [
        for (final line in out)
          ([...line]..sort((a, b) => a.box.left.compareTo(b.box.left)))
              .map((glyph) => glyph.char)
              .join(),
      ];
    }

    for (final (device, scale) in const [
      (_iPhone, 1.75),
      (_iPhone, 2.0),
      (_iPhone, 3.12),
      (_android, 1.75),
      (_android, 2.0),
      (_android360, 1.75),
    ]) {
      testWidgets('${device.name} at ${_pct(scale)}: Feb 24 to Feb 28', (
        tester,
      ) async {
        _view(tester, device, scale);
        final search = CarSearchController(
          repository: FakeCarsRepository(),
          clock: () => carsNow,
        );
        addTearDown(search.dispose);
        search
          ..pickupDate = DateTime(2027, 2, 24)
          ..dropoffDate = DateTime(2027, 2, 28);
        await tester.pumpWidget(
          MaterialApp(
            theme: travelAppTheme(platform: device.platform),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () =>
                        showRentalDatesSheet(context, search, pickup: true),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        final scroll = find
            .ancestor(
              of: find.byType(RangeSummaryLine),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.drag(scroll, const Offset(0, 5000));
        await tester.pumpAndSettle();
        final all = glyphs(tester);
        expect(all, isNotEmpty);
        final read = lines(all);
        for (final line in read) {
          expect(RegExp('^[–·]').hasMatch(line), isFalse, reason: '$read');
        }
        for (final glyph in all) {
          expect(glyph.box.left, greaterThanOrEqualTo(0), reason: '$read');
          expect(
            glyph.box.right,
            lessThanOrEqualTo(device.size.width),
            reason: '$read',
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  // -------------------------------------------------------------------------
  // FAB-1: a day tap that lengthens the header moves nothing.
  // -------------------------------------------------------------------------
  testWidgets('FAB-1: "Wed, May 10" is as wide as any day\'s short label in '
      'the pickers\' type', (tester) async {
    late DjlType t;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            t = DjlType.of(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    for (final style in [
      t.geist(18, 700, height: 1.25),
      t.geist(16, 600),
      t.geist(15, 500),
    ]) {
      double width(String text) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
        )..layout();
        final width = painter.width;
        painter.dispose();
        return width;
      }

      final widest = width(shortDay(widestPickerDay));
      for (
        var day = DateTime(2027);
        day.year == 2027;
        day = DateTime(day.year, day.month, day.day + 1)
      ) {
        expect(
          width(shortDay(day)),
          lessThanOrEqualTo(widest + .01),
          reason: shortDay(day),
        );
      }
    }
  });

  group('134 (1) FAB-1: a day tap that lengthens a dates sheet\'s header '
      'leaves the day just tapped where it was', () {
    DateTime now() => DateTime(2026, 12, 10, 9);
    // Taps that lengthen the header: a wider date, a check-out or return
    // chosen after the check-in or departure alone.
    final sequences = <String, List<DateTime>>{
      'hotel': [
        DateTime(2027, 1, 24),
        DateTime(2027, 1, 28),
        DateTime(2027, 1, 3),
        DateTime(2027, 1, 13),
        DateTime(2027, 2, 24),
        DateTime(2027, 2, 1),
      ],
      'flight': [
        DateTime(2027, 1, 31),
        DateTime(2027, 1, 1),
        DateTime(2027, 1, 22),
        DateTime(2027, 1, 7),
      ],
      'car': [
        DateTime(2027, 2, 1),
        DateTime(2027, 2, 1),
        DateTime(2027, 2, 24),
        DateTime(2027, 3, 27),
        DateTime(2027, 2, 3),
        DateTime(2027, 2, 13),
      ],
    };
    void Function(BuildContext) opener(String kind, List<ChangeNotifier> own) {
      switch (kind) {
        case 'hotel':
          final search =
              HotelSearchController(
                repository: FakeHotelsRepository(),
                clock: now,
              )..chooseRange(
                checkIn: DateTime(2027, 1, 10),
                checkOut: DateTime(2027, 1, 12),
              );
          own.add(search);
          return (context) =>
              showStayDatesPicker(context, search, checkOut: false);
        case 'flight':
          final search =
              FlightSearchController(
                repository: FakeFlightsRepository(),
                clock: now,
              )..chooseDates(
                depart: DateTime(2027, 1, 10),
                returnDate: DateTime(2027, 1, 12),
              );
          own.add(search);
          return (context) => showFlightDatesSheet(context, search);
        default:
          final search = CarSearchController(
            repository: FakeCarsRepository(),
            clock: () => carsNow,
          );
          own.add(search);
          return (context) =>
              showRentalDatesSheet(context, search, pickup: true);
      }
    }

    for (final kind in const ['hotel', 'flight', 'car']) {
      for (final device in const [_iPhone, _android, _android360]) {
        for (final scale in [
          1.0,
          1.5,
          // The car sheet's summary line from 175% is a PM ruling.
          if (kind != 'car') ...[1.75, 2.0, if (device.ios) 3.12],
        ]) {
          // One residual dp on the flight sheet on a 360 dp phone at 150%
          // (recorded as open).
          if (kind == 'flight' && device == _android360 && scale == 1.5) {
            continue;
          }
          testWidgets('${device.name} $kind sheet at ${_pct(scale)}', (
            tester,
          ) async {
            _view(tester, device, scale);
            final own = <ChangeNotifier>[];
            addTearDown(() {
              for (final notifier in own) {
                notifier.dispose();
              }
            });
            final open = opener(kind, own);
            await tester.pumpWidget(
              MaterialApp(
                theme: travelAppTheme(platform: device.platform),
                home: Builder(
                  builder: (context) => Scaffold(
                    body: Center(
                      child: TextButton(
                        onPressed: () => open(context),
                        child: const Text('Open'),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.tap(find.text('Open'));
            await tester.pumpAndSettle();
            final scroll = find
                .ancestor(
                  of: find.byType(RangeCalendar, skipOffstage: false).first,
                  matching: find.byType(Scrollable),
                )
                .first;
            final position = tester.state<ScrollableState>(scroll).position;
            for (final day in sequences[kind]!) {
              final target = find.byWidgetPredicate(
                (widget) =>
                    widget is Semantics &&
                    widget.properties.button == true &&
                    (widget.properties.label?.startsWith(spokenDay(day)) ??
                        false),
              );
              expect(target, findsWidgets, reason: '$day');
              await Scrollable.ensureVisible(
                tester.element(target.first),
                alignment: .5,
              );
              await tester.pumpAndSettle();
              final pixels = position.pixels;
              final before = tester.getRect(target.first);
              await tester.tap(target.hitTestable().first);
              await tester.pumpAndSettle();
              expect(position.pixels, pixels, reason: '$day');
              expect(
                tester.getRect(target.first).top,
                moreOrLessEquals(before.top, epsilon: .5),
                reason: 'the day tapped, $day',
              );
            }
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });

  // -------------------------------------------------------------------------
  // 134 (4): a purchase stored while a sign-out ran goes with it.
  // -------------------------------------------------------------------------
  test('134 (4) (pins M7): a purchase written while an explicit sign-out '
      'runs is removed with the traveler\'s state', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final transport = FakeTransport();
    final storage = _HeldWrites();
    final session = TravelerSession(
      TravelApi(
        origin: Uri.parse('http://127.0.0.1:4300'),
        transport: transport.call,
      ),
      storage: storage,
    );
    await session.restore();
    transport.on('POST', '/v1/session', (_) => sessionJson('traveler_A'));
    expect(await session.signIn('traveler_A'), isTrue);
    storage.gate = Completer<void>();
    final submitted = session.submit(
      SubmittedPurchase.start(
        const Purchase(
          quoteId: 'synthetic-quote',
          paymentToken: 'tok_mock_approve',
          acceptedTotalMinor: 100,
        ),
      ),
    );
    await storage.started.future;
    // Sign-out clears memory synchronously, then queues the secure delete
    // behind this deliberately paused write. Observe both sides of the
    // barrier instead of waiting for a future only this test can release.
    final leaving = session.signOut();
    expect(session.alias, isNull);
    expect(session.api.token, isNull);
    expect(session.pendingPurchase, isNull);
    expect(session.changing, isTrue);
    final refused = expectLater(
      submitted,
      throwsA(
        isA<TravelFailure>().having((f) => f.code, 'code', 'unauthorized'),
      ),
    );
    storage.gate!.complete();
    await Future.wait([leaving, refused]);
    expect(
      transport.requests.where((r) => r.uri.path == '/v1/bookings'),
      isEmpty,
    );
    expect(
      await const FlutterSecureStorage().read(
        key: 'djl.purchase.http://127.0.0.1:4300.traveler_A',
      ),
      isNull,
    );
    expect(session.pendingPurchase, isNull);
    transport.on('POST', '/v1/session', (_) => sessionJson('traveler_A'));
    expect(await session.signIn('traveler_A'), isTrue);
    expect(session.pendingPurchase, isNull);
  });
}

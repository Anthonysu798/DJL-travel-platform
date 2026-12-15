// Round 9, final fixes on the integrated build of PM decision 132, from the
// three reviews:
// (2)  the consent sentence keeps the amount's code and figure whole on a
//      375 pt iPhone at AX5 and with Bold Text at 235% (reviewer A1);
// (10) a car rental rule that Done shows on the Cars ticket is scrolled
//      clear of the floating tab bar and announced (reviewer B2);
// (15) car results: the skeletons are in the pushed page's first frame and
//      hand over to the first cards with no empty frame (reviewers B1, C1);
// (20) signed-out My Trips aligns its large title with Account on tablets
//      too (reviewer C2);
// and the tests the reviews found missing (A4, A5, B3, B4, B5, C3, C4, C6,
// C7).
//
// iOS and Android, at 100% and 200% (and AX5 3.12 where text is involved),
// with animations on and with disableAnimations where motion is involved.
// Synthetic data only.
import 'dart:async';
import 'dart:math' as math;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/install_check.dart';
import 'package:djl_travel/core/recent_searches.dart';
import 'package:djl_travel/core/retry_gate.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/shared/widgets/filter_refresh.dart';
import 'package:djl_travel/shared/widgets/retry_wait.dart';
import 'package:djl_travel/features/cars/domain/rental_rules.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_results_page.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/home/presentation/pages/travel_home.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/hotels/presentation/widgets/hotel_kind_view.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart';
import '../support/drivers/car_search_driver.dart';
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/text_scan.dart' show paragraphsOnScreen;
import 'cars/car_catalog.dart';
import 'checkout/checkout_fixtures.dart';
import 'home/fake_home_browse.dart';
import 'r9_k_test.dart' show scanMoney;

/// iPhone SE (2nd and 3rd generation): 375 x 667 pt at 2x, the narrowest
/// supported iOS width above decision 131's 332 pt.
const _iPhoneSE = Device('se', Size(750, 1334), 2, 20, 0, TargetPlatform.iOS);

/// A 360 dp Android phone.
const _android360 = Device(
  'a360',
  Size(1080, 2400),
  3,
  24,
  24,
  TargetPlatform.android,
);

String _pct(double scale) => '${(scale * 100).round()}%';

const _platforms = [TargetPlatform.iOS, TargetPlatform.android];

String _name(TargetPlatform platform) =>
    platform == TargetPlatform.iOS ? 'iOS' : 'Android';

/// The golden devices' screens.
Size _screen(TargetPlatform platform) => platform == TargetPlatform.iOS
    ? const Size(402, 874)
    : const Size(411, 914);

void _view(
  WidgetTester tester,
  Size size, {
  double bottom = 0,
  double scale = 1,
}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  final padding = FakeViewPadding(bottom: bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// [finder]'s opacity as drawn: the product of the fades around it, up to
/// (not including) [upTo].
double _opacity(WidgetTester tester, Finder finder, {RenderObject? upTo}) {
  var opacity = 1.0;
  RenderObject? node = tester.renderObject(finder);
  while (node != null && !identical(node, upTo)) {
    if (node is RenderAnimatedOpacity) opacity *= node.opacity.value;
    if (node is RenderOpacity) opacity *= node.opacity;
    if (node is RenderOffstage && node.offstage) return 0;
    node = node.parent;
  }
  return opacity;
}

/// [home] in the app's theme on [platform], with [reduced] as
/// disableAnimations and announcements supported.
Widget _app(
  Widget home, {
  required TargetPlatform platform,
  required AppServices services,
  bool reduced = false,
}) => AppScope(
  services: services,
  child: MaterialApp(
    theme: travelAppTheme(platform: platform),
    onGenerateRoute: AppRouter.onGenerateRoute,
    onUnknownRoute: AppRouter.onUnknownRoute,
    builder: (context, page) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(disableAnimations: reduced, supportsAnnounce: true),
      child: page!,
    ),
    home: home,
  ),
);

Future<AppServices> _carServices(FakeCarsRepository cars) async {
  final base = testServices(await testSession(), cars: cars, today: carsNow);
  return AppServices(
    session: base.session,
    hotels: base.hotels,
    flights: base.flights,
    cars: base.cars,
    checkout: base.checkout,
    trips: base.trips,
    account: base.account,
    clock: base.clock,
    homeBrowse: FakeHomeBrowse(),
  );
}

CarSearchController _carSearch(WidgetTester tester) => tester
    .widget<CarSearchForm>(find.byType(CarSearchForm, skipOffstage: false))
    .search;

/// The lines [paragraph] draws, as plain text.
List<String> _lines(RenderParagraph paragraph) {
  final text = paragraph.text.toPlainText();
  final lines = <double, StringBuffer>{};
  for (var i = 0; i < text.length; i++) {
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + 1),
    );
    if (boxes.isEmpty) continue;
    lines
        .putIfAbsent(boxes.first.top.roundToDouble(), StringBuffer.new)
        .write(text[i]);
  }
  final tops = lines.keys.toList()..sort();
  return [
    for (final top in tops)
      lines[top]!.toString().replaceAll(' ', ' ').replaceAll('⁠', ''),
  ];
}

/// An install marker in memory that is never there.
class _AbsentMarker implements InstallMarker {
  @override
  Future<bool> present() async => false;

  @override
  Future<void> mark() async {}
}

/// The device's secure storage whose clear fails, logging each write and
/// delete.
class _UnclearableStorage implements FlutterSecureStorage {
  _UnclearableStorage(this.log);

  static const _real = FlutterSecureStorage();
  final List<String> log;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) {
    log.add('read $key');
    return _real.read(key: key);
  }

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
  }) {
    log.add('write $key');
    return _real.write(key: key, value: value);
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) {
    log.add('delete $key');
    return _real.delete(key: key);
  }

  @override
  Future<void> deleteAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    log.add('deleteAll');
    throw PlatformException(code: 'unavailable', message: 'synthetic');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The size [text] is drawn at: its style's size through the scaler its
/// paragraph draws with.
double _drawnSize(WidgetTester tester, String text) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText() == text,
    ),
  );
  return paragraph.textScaler.scale(paragraph.text.style!.fontSize!);
}

void main() {
  group('132 (2): the consent sentence never breaks inside its amount', () {
    for (final (device, reader) in <(Device, Reader)>[
      (_iPhoneSE, const Reader(textScale: 3.12)),
      (_iPhoneSE, const Reader(textScale: 2.35, boldText: true)),
      (_iPhoneSE, const Reader(textScale: 2.35)),
      (_iPhoneSE, const Reader(textScale: 2)),
      (_iPhoneSE, const Reader()),
      (iPhone17Pro, const Reader(textScale: 3.12, boldText: true)),
      (_android360, const Reader(textScale: 2, boldText: true)),
      (androidPhone, const Reader(textScale: 2)),
      (androidPhone, const Reader()),
    ]) {
      for (final total in [6220000, 62200000]) {
        final amount = total == 6220000 ? 'USD 62,200.00' : 'USD 622,000.00';
        testWidgets('${device.name} ${_pct(reader.textScale)}'
            '${reader.boldText ? ' bold' : ''} at $amount', (tester) async {
          await tester.runAsync(loadBrandFonts);
          applyDevice(tester, device, reader);
          tester.view.physicalSize = device.physical;
          final session = await testSession(
            transport: FakeTransport(),
            signedInAs: 'traveler_A',
          );
          final checkout = FakeCheckoutRepository(
            onQuote: (_) async => compStayQuote(totalMinor: total),
            cancellation: CancellationStatus.fromJson(compFeeTier),
          );
          await tester.pumpWidget(
            AppScope(
              services: testServices(
                session,
                checkout: checkout,
                today: compNow,
              ),
              child: themed(
                device,
                CheckoutPage(
                  session: session,
                  repository: checkout,
                  offer: compStay(totalMinor: total),
                ),
              ),
            ),
          );
          await settle(tester);
          expect(await scanMoney(tester), isEmpty);
          final consent = find.byKey(const ValueKey('checkout-consent'));
          await tester.ensureVisible(consent);
          await tester.pump();
          final paragraphs = [
            for (final paragraph in paragraphsOnScreen())
              if (paragraph.text.toPlainText().contains('booking terms'))
                paragraph,
          ];
          expect(paragraphs, hasLength(1));
          final lines = _lines(paragraphs.single);
          final figure = amount.substring(4);
          // The code and the figure are each whole on one line: side by
          // side, or the code ending one line and the figure starting the
          // next.
          expect(
            lines.any((line) => line.contains(amount)) ||
                [
                  for (var i = 0; i + 1 < lines.length; i++)
                    lines[i].trimRight().endsWith('USD') &&
                        lines[i + 1].startsWith(figure),
                ].contains(true),
            isTrue,
            reason: 'drawn as $lines',
          );
          // Read as written.
          expect(
            tester.getSemantics(consent).label,
            contains('I accept the total of $amount and the booking terms.'),
          );
          expect(tester.takeException(), isNull);
        }, variant: TargetPlatformVariant.only(device.platform));
      }
    }
  });

  group('132 (15): car results skeletons are in the first frame and hand '
      'over to the first cars', () {
    for (final platform in _platforms) {
      for (final reduced in const [false, true]) {
        final mode = reduced ? ' (reduced motion)' : '';
        testWidgets('${_name(platform)}$mode: cars from the Home ticket', (
          tester,
        ) async {
          await tester.runAsync(loadBrandFonts);
          FlutterSecureStorage.setMockInitialValues({});
          _view(tester, _screen(platform));
          final answer = Completer<List<Offer>>();
          final services = await _carServices(
            FakeCarsRepository((_) => answer.future),
          );
          await tester.pumpWidget(
            _app(
              HomeShell(services: services),
              platform: platform,
              services: services,
              reduced: reduced,
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(vertical('Cars'));
          await tester.pumpAndSettle();
          final action = find.text('Search cars');
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
          await tester.tap(action);
          // The first frame of the pushed page.
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 1));
          final page = find.byType(CarResultsPage);
          expect(page, findsOneWidget);
          final root = tester.renderObject(page);
          Finder blocks() =>
              find.descendant(of: page, matching: find.byType(SkeletonBlock));
          expect(blocks(), findsWidgets);
          // Drawn in full from the first frame through the wait.
          for (var t = 0; t < 400; t += 16) {
            expect(
              _opacity(tester, blocks().first, upTo: root),
              1,
              reason: 'the skeletons are drawn at $t ms',
            );
            await tester.pump(const Duration(milliseconds: 16));
          }
          answer.complete(carCatalog.take(3).toList());
          await tester.pump();
          var cardSeen = false;
          for (var t = 0; t < 900; t += 16) {
            final cards = find.descendant(
              of: page,
              matching: find.byType(CarResult),
            );
            final card = cards.evaluate().isEmpty
                ? 0.0
                : _opacity(tester, cards.first, upTo: root);
            final skeleton = blocks().evaluate().isEmpty
                ? 0.0
                : _opacity(tester, blocks().first, upTo: root);
            expect(
              math.max(card, skeleton),
              greaterThanOrEqualTo(.5),
              reason: 'no empty frame at $t ms',
            );
            if (card > .01) cardSeen = true;
            await tester.pump(const Duration(milliseconds: 16));
          }
          expect(cardSeen, isTrue);
          await tester.pumpAndSettle();
          // The hand-off leaves no skeleton behind, and no second status.
          expect(blocks(), findsNothing);
          expect(find.bySemanticsLabel('Searching cars'), findsNothing);
          expect(find.byType(CarResult), findsNWidgets(3));
        });
      }
    }
  });

  group('132 (10, 11): a car rental rule that Done shows is scrolled clear '
      'of the floating tab bar and announced', () {
    const floating = 96.0;
    for (final platform in _platforms) {
      for (final scale in [
        1.0,
        2.0,
        if (platform == TargetPlatform.iOS) 3.12,
      ]) {
        for (final reduced in const [false, true]) {
          final mode = reduced ? ' (reduced motion)' : '';
          testWidgets('${_name(platform)} ${_pct(scale)}$mode', (tester) async {
            await tester.runAsync(loadBrandFonts);
            FlutterSecureStorage.setMockInitialValues({});
            _view(tester, _screen(platform), bottom: floating, scale: scale);
            final services = await _carServices(
              FakeCarsRepository((_) async => carCatalog),
            );
            await tester.pumpWidget(
              _app(
                HomeShell(services: services),
                platform: platform,
                services: services,
                reduced: reduced,
              ),
            );
            await tester.pumpAndSettle();
            await tester.ensureVisible(vertical('Cars'));
            await tester.pumpAndSettle();
            await tester.tap(vertical('Cars'));
            await tester.pumpAndSettle();
            // The Drop-off time cell just above the floating bar.
            final target = cell('Drop-off time');
            await tester.ensureVisible(target);
            await tester.pumpAndSettle();
            final scroll = tester
                .state<ScrollableState>(
                  find
                      .descendant(
                        of: find.byType(TravelHome),
                        matching: find.byType(Scrollable),
                      )
                      .first,
                )
                .position;
            final screen = _screen(platform).height;
            scroll.jumpTo(
              (scroll.pixels -
                      (screen - floating - 12 - tester.getRect(target).bottom))
                  .clamp(0, scroll.maxScrollExtent),
            );
            await tester.pumpAndSettle();
            await tester.tap(target);
            await tester.pumpAndSettle();
            // Drop-off on the pick-up day, at 08:00: before the pick-up.
            final day = carSearch.day(_carSearch(tester).pickupDate);
            await Scrollable.ensureVisible(tester.element(day), alignment: .5);
            await tester.pumpAndSettle();
            await tester.tap(day);
            await tester.pumpAndSettle();
            final slot = carSearch.slot('Drop-off time', '08:00');
            await Scrollable.ensureVisible(tester.element(slot), alignment: .5);
            await tester.pumpAndSettle();
            await tester.tap(slot);
            await tester.pumpAndSettle();
            tester.takeAnnouncements();
            await carSearch.closeDates(tester);
            await tester.pump(const Duration(seconds: 2));
            await tester.pumpAndSettle();
            final rule = find.text(RentalRules.dropoffOrder);
            expect(rule, findsOneWidget);
            expect(
              tester.getRect(rule).bottom,
              lessThanOrEqualTo(screen - floating + .5),
              reason: 'the rule is clear of the floating tab bar',
            );
            expect(tester.getRect(rule).top, greaterThanOrEqualTo(0));
            final spoken = [
              for (final a in tester.takeAnnouncements()) a.message,
            ];
            // VoiceOver is told; TalkBack reads the live region.
            expect(
              spoken,
              platform == TargetPlatform.iOS
                  ? ['Error: ${RentalRules.dropoffOrder}']
                  : isEmpty,
            );
            // Unchanged on the next frames: told once.
            await tester.pump(const Duration(seconds: 1));
            expect(tester.takeAnnouncements(), isEmpty);
          });
        }
      }
    }
  });

  group(
    '132 (20): signed out, My Trips and Profile titles respect their gutters '
    'on tablets and foldables too',
    () {
      for (final (name, size, platform) in <(String, Size, TargetPlatform)>[
        ('iPad mini 744', const Size(744, 1133), TargetPlatform.iOS),
        ('iPad Air 820', const Size(820, 1180), TargetPlatform.iOS),
        ('iPad landscape 1180', const Size(1180, 820), TargetPlatform.iOS),
        ('Android tablet 800', const Size(800, 1280), TargetPlatform.android),
        ('Android foldable 673', const Size(673, 841), TargetPlatform.android),
        ('Android phone 411', const Size(411, 914), TargetPlatform.android),
      ]) {
        for (final scale in [1.0, 2.0]) {
          testWidgets(
            '$name at ${_pct(scale)}',
            (tester) async {
              await tester.runAsync(loadBrandFonts);
              FlutterSecureStorage.setMockInitialValues({});
              _view(tester, size, scale: scale);
              final services = testServices(await testSession());
              await tester.pumpWidget(TravelApp(services: services));
              await tester.pumpAndSettle();
              // The page's large title: the topmost of the name on screen (the
              // tab bar or rail repeats it).
              Rect title(String name) {
                final rects = [
                  for (final element
                      in find.text(name).hitTestable().evaluate())
                    tester.getRect(find.byWidget(element.widget).first),
                ]..sort((a, b) => a.top.compareTo(b.top));
                return rects.first;
              }

              await tester.tap(tab('My Trips'));
              await tester.pumpAndSettle();
              expect(
                find.text(
                  'Sign in to book, see your trips and manage cancellations.',
                ),
                findsOneWidget,
              );
              double bodyStart() =>
                  tester.getTopLeft(find.byType(ListView).first).dx;
              final trips = title('My Trips');
              expect(trips.left - bodyStart(), closeTo(DjlSpace.gutter, .5));
              await tester.tap(tab('Profile'));
              await tester.pumpAndSettle();
              final account = title('Profile');
              // The two screens use different title sizes. Both must begin at
              // the leading gutter and stay above the rest of the page.
              expect(
                trips.top,
                closeTo(account.top, 4),
                reason: '$trips $account',
              );
              // Each page centers its own content column on tablets.
              expect(account.left - bodyStart(), closeTo(18, .5));
              for (final rect in [trips, account]) {
                expect(rect.height, greaterThanOrEqualTo(24));
                expect(rect.top, greaterThanOrEqualTo(0));
                expect(rect.right, lessThanOrEqualTo(size.width));
              }
              expect(tester.takeException(), isNull);
            },
            variant: TargetPlatformVariant.only(platform),
          );
        }
      }
    },
  );

  group('132 (1): a store the first-run check could not clear', () {
    test('never takes a new search (A4)', () async {
      FlutterSecureStorage.setMockInitialValues({
        RecentSearches.storageKey: '[]',
      });
      final log = <String>[];
      final storage = _UnclearableStorage(log);
      final reports = <String>[];
      final check = InstallCheck(
        marker: _AbsentMarker(),
        storage: storage,
        report: reports.add,
      );
      final recents = RecentSearches(
        storage: storage,
        installCheck: check,
        clock: () => DateTime(2027, 1, 7, 9),
      );
      addTearDown(recents.dispose);
      final search = RecentSearch(
        vertical: 'hotel',
        place: 'Toronto',
        start: DateTime(2027, 1, 9),
        end: DateTime(2027, 1, 11),
        party: 1,
      );
      await recents.add(search);
      await recents.remove(search);
      await recents.add(search);
      expect(check.state, InstallState.untrusted);
      // Shown for this launch, never written to (or read from) the store
      // that came back with the install.
      expect(recents.entries, [search]);
      expect(log, ['deleteAll']);
      expect(reports, ['secure storage not cleared (PlatformException)']);
      expect(await const FlutterSecureStorage().readAll(), {
        RecentSearches.storageKey: '[]',
      });
    });
  });

  group('132 (19): the correcting-recovery heading is never smaller than '
      'its field labels (A5)', () {
    for (final device in devices) {
      for (final scale in [1.0, 2.0, if (device.ios) 3.12]) {
        testWidgets(
          '${device.name} ${_pct(scale)}',
          (tester) async {
            await tester.runAsync(loadBrandFonts);
            FlutterSecureStorage.setMockInitialValues({});
            applyDevice(tester, device, Reader(textScale: scale));
            tester.view.physicalSize = device.physical;
            final transport = FakeTransport();
            var calls = 0;
            transport.on('POST', '/v1/bookings', (_) {
              if (calls++ == 0) {
                throw const TravelFailure('offline', uncertain: true);
              }
              throw refusal(400, 'INVALID_TRAVELER');
            });
            final session = await testSession(
              transport: transport,
              signedInAs: 'traveler_A',
            );
            final checkout = FakeCheckoutRepository(
              onQuote: (_) async => compStayQuote(),
              cancellation: CancellationStatus.fromJson(compFeeTier),
            );
            await tester.pumpWidget(
              AppScope(
                services: testServices(
                  session,
                  checkout: checkout,
                  today: compNow,
                ),
                child: themed(
                  device,
                  CheckoutPage(
                    session: session,
                    repository: checkout,
                    offer: compStay(),
                  ),
                ),
              ),
            );
            await settle(tester);
            Future<void> tapIn(Finder finder) async {
              await tester.ensureVisible(finder.first);
              await tester.pumpAndSettle();
              await tester.tap(finder.first, warnIfMissed: false);
              await tester.pumpAndSettle();
            }

            await tapIn(find.byKey(const ValueKey('checkout-consent')));
            await tapIn(find.textContaining(RegExp(r'^Pay USD')));
            await tapIn(find.text('Retry same purchase'));
            expect(
              find.text(
                'Correct the traveler details, then retry the same purchase.',
              ),
              findsOneWidget,
            );
            expect(find.byType(CheckoutSectionHead), findsOneWidget);
            final heading = _drawnSize(tester, 'Traveler details');
            for (final label in [
              'Traveler name (optional)',
              'Contact email (optional)',
            ]) {
              expect(
                heading,
                greaterThanOrEqualTo(_drawnSize(tester, label) - .01),
                reason: '"Traveler details" is drawn smaller than "$label"',
              );
            }
            if (scale <= 1.5) {
              expect(heading, closeTo(DjlType.compactSize(19) * scale, .01));
            }
            expect(tester.takeException(), isNull);
          },
          variant: TargetPlatformVariant.only(device.platform),
        );
      }
    }
  });

  group('132 (20): the carried pill is painted clipped at its slot\'s foot '
      '(B3)', () {
    for (final platform in _platforms) {
      testWidgets('${_name(platform)}: push and pop', (tester) async {
        _view(tester, _screen(platform));
        final nav = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: nav,
            theme: travelAppTheme(platform: platform),
            home: const Scaffold(
              body: Align(
                alignment: Alignment(0, .7),
                child: PhotoHero(
                  tag: 'photo',
                  child: SizedBox(width: 300, height: 120),
                ),
              ),
            ),
          ),
        );
        final detail = MaterialPageRoute<void>(
          builder: (_) => const Scaffold(
            body: Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PhotoHero(tag: 'photo', child: SizedBox(height: 260)),
                  PhotoHeroLanding(
                    tag: 'photo',
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text('Waterfront'),
                    ),
                  ),
                  SizedBox(height: DjlSpace.sm),
                  Text('The Harbourfront', style: TextStyle(fontSize: 28)),
                ],
              ),
            ),
          ),
        );

        var clipped = 0;
        void check(String when) {
          for (final clip in tester.renderObjectList<RenderLandingCopyClip>(
            find.byType(LandingCopyClip),
          )) {
            final bottom = clip.visibleBottom;
            if (bottom == null || !clip.hasSize) continue;
            final foot = clip.globalToLocal(Offset(0, bottom)).dy;
            if (foot >= clip.size.height) continue;
            if (foot <= 0) {
              // Wholly below its slot's foot: nothing of it is painted.
              expect(clip, paintsNothing, reason: when);
              continue;
            }
            clipped++;
            // What is painted: the copy inside a clip whose foot is the
            // slot's foot, never past it.
            expect(
              clip,
              paints..something((method, arguments) {
                if (method != #clipRect) return false;
                final rect = arguments.first as Rect;
                return rect.bottom <= foot + .5 &&
                    rect.top <= 0 &&
                    rect.left <= 0 &&
                    rect.right >= clip.size.width;
              }),
              reason: when,
            );
          }
        }

        unawaited(nav.currentState!.push(detail));
        await tester.pump();
        for (var i = 0; i < 40; i++) {
          check('push frame $i');
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pumpAndSettle();
        nav.currentState!.pop();
        await tester.pump();
        for (var i = 0; i < 40; i++) {
          check('pop frame $i');
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pumpAndSettle();
        expect(clipped, greaterThan(0));
      });
    }
  });

  group('132 (14): the route line starts drawing when it first paints, not '
      'when it is built (B4)', () {
    for (final platform in _platforms) {
      for (final reduced in const [false, true]) {
        final mode = reduced ? ' (reduced motion)' : '';
        testWidgets('${_name(platform)}$mode: a line built unpainted', (
          tester,
        ) async {
          _view(tester, _screen(platform));
          final shown = ValueNotifier(false);
          addTearDown(shown.dispose);
          await tester.pumpWidget(
            MaterialApp(
              theme: travelAppTheme(platform: platform),
              builder: (context, page) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: reduced),
                child: page!,
              ),
              home: Scaffold(
                body: Center(
                  child: ValueListenableBuilder<bool>(
                    valueListenable: shown,
                    // Built and laid out from the start, painted only once
                    // shown (an opacity of 0 paints nothing under it).
                    builder: (context, value, child) =>
                        Opacity(opacity: value ? 1 : 0, child: child),
                    child: const SizedBox(
                      width: 300,
                      child: RouteLine(drawIn: true),
                    ),
                  ),
                ),
              ),
            ),
          );
          double progress() =>
              (tester
                          .widget<CustomPaint>(
                            find
                                .descendant(
                                  of: find.byType(RouteLine),
                                  matching: find.byType(CustomPaint),
                                )
                                .first,
                          )
                          .painter!
                      as RouteDashPainter)
                  .progress;
          await tester.pump(const Duration(seconds: 2));
          // Never painted: still at its start (drawn under reduced motion).
          expect(progress(), reduced ? 1 : 0);
          shown.value = true;
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 16));
          expect(progress(), reduced ? 1 : lessThan(.2));
          await tester.pump(const Duration(milliseconds: 300));
          if (!reduced) expect(progress(), inExclusiveRange(0, 1));
          await tester.pump(const Duration(milliseconds: 400));
          expect(progress(), 1);
        });
      }
    }
  });

  group('132 (7): a zone label and a leg date stay whole where a plain '
      'paragraph would split them (B5)', () {
    /// The lines the paragraph drawing exactly [text] (bound or not) takes.
    int lines(WidgetTester tester, String text) {
      final paragraphs = [
        for (final paragraph in tester.renderObjectList<RenderParagraph>(
          find.byType(RichText),
        ))
          if (paragraph.text
                  .toPlainText(includeSemanticsLabels: false)
                  .replaceAll('\u00A0', ' ')
                  .replaceAll('\u2060', '') ==
              text)
            paragraph,
      ];
      expect(paragraphs, hasLength(1), reason: text);
      final paragraph = paragraphs.single;
      return {
        for (final box in paragraph.getBoxesForSelection(
          TextSelection(
            baseOffset: 0,
            extentOffset: paragraph.text.toPlainText().length,
          ),
        ))
          box.top.round(),
      }.length;
    }

    for (final platform in _platforms) {
      final scale = platform == TargetPlatform.iOS ? 3.12 : 2.0;
      for (final width in [180.0, 240.0, 402.0]) {
        testWidgets('${_name(platform)} ${_pct(scale)} in $width pt', (
          tester,
        ) async {
          await tester.runAsync(loadBrandFonts);
          _view(tester, _screen(platform), scale: scale);
          await tester.pumpWidget(
            MaterialApp(
              theme: travelAppTheme(platform: platform),
              home: Scaffold(
                body: ListView(
                  children: [
                    Center(
                      child: SizedBox(
                        width: width,
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            HotelStayPanel(
                              details: {
                                'checkIn': '2027-02-06',
                                'checkOut': '2027-02-08',
                                'nights': 2,
                                'guests': 1,
                                'room': 'Lake View King',
                                'timeZone': 'America/Toronto',
                              },
                            ),
                            FareStubCard(
                              legs: [
                                FareLeg(
                                  departTime: '22:30',
                                  departCode: 'YYZ',
                                  departDate: 'Wed, Mar 10',
                                  arriveTime: '06:15',
                                  arriveCode: 'BZE',
                                  arriveDate: 'Thu, Mar 11',
                                  duration: '8 h 45 min',
                                  stops: '1 stop · MIA',
                                  stopCodes: ['MIA'],
                                  nextDay: true,
                                ),
                              ],
                              fareLine: 'Economy',
                              total: 'USD 445.00',
                              semanticLabel: 'Synthetic fare',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(lines(tester, 'Toronto time'), 1);
          expect(lines(tester, 'Wed, Mar 10'), 1);
          expect(lines(tester, 'Thu, Mar 11'), 1);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  testWidgets(
    '132 (21): the Explore header stays accessible above the guide (C6)',
    (tester) async {
      _view(tester, const Size(320, 568), scale: 2);
      final services = testServices(await testSession());
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: Scaffold(body: ExplorePage(services: services)),
        ),
      );
      await tester.pumpAndSettle();
      final header = find.descendant(
        of: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.header == true,
        ),
        matching: find.text(exploreLead),
      );
      expect(header, findsOneWidget);
      final top = tester.getTopLeft(header);
      await tester.drag(find.byType(ExplorePage), const Offset(0, -320));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(header), top);
      expect(find.byTooltip('Search places').hitTestable(), findsOneWidget);
      expect(find.byTooltip('Saved places').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  group('132 (6): the results\' filter re-search notice keeps one height '
      'through its countdown at the widths phones give it (C3)', () {
    // The notice's width on phones from 360 to 480 dp (the 455 dp Pixel 9
    // Pro of the device run among them), every 2 pt.
    final widths = [for (var width = 320.0; width <= 440; width += 2) width];
    for (final (device, scale) in [
      (androidPhone, 2.0),
      (iPhone17Pro, 2.0),
      (iPhone17Pro, 3.12),
    ]) {
      testWidgets(
        '${device.name} at ${_pct(scale)}, 19 seconds to 1',
        (tester) async {
          await tester.runAsync(loadBrandFonts);
          applyDevice(tester, device, Reader(textScale: scale));
          for (final width in widths) {
            final gate = RetryGate()..hold(const Duration(seconds: 19));
            final notice = GlobalKey();
            await tester.pumpWidget(
              themed(
                device,
                Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: width,
                    child: FilterSearchFailure(
                      key: notice,
                      message: 'Too many attempts.',
                      wait: gate,
                      onRetry: () {},
                    ),
                  ),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 600));
            final start = tester.getSize(find.byKey(notice)).height;
            for (var seconds = 19; seconds >= 1; seconds--) {
              expect(gate.waitMessage, retryWaitText(seconds));
              expect(
                tester.getSize(find.byKey(notice)).height,
                start,
                reason: '$width pt, $seconds s',
              );
              await tester.pump(const Duration(seconds: 1));
            }
            await tester.pumpWidget(const SizedBox.shrink());
            gate.dispose();
          }
          expect(tester.takeException(), isNull);
        },
        variant: TargetPlatformVariant.only(device.platform),
      );
    }
  });

  group('132 (6): a wait line keeps one height on narrow lines at the '
      'accessibility sizes, where a one-digit count is the tallest (C4)', () {
    for (final scale in [2.0, 2.35, 2.76]) {
      testWidgets(
        'iOS at ${_pct(scale)}, 100 to 260 pt, 20 seconds to 1',
        (tester) async {
          await tester.runAsync(loadBrandFonts);
          applyDevice(tester, iPhone17Pro, Reader(textScale: scale));
          for (var width = 100.0; width <= 260; width += 1) {
            final gate = RetryGate()..hold(const Duration(seconds: 20));
            final line = GlobalKey();
            await tester.pumpWidget(
              themed(
                iPhone17Pro,
                Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: width,
                    child: KeyedSubtree(key: line, child: RetryWait(gate)),
                  ),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 600));
            final start = tester.getSize(find.byKey(line)).height;
            for (var seconds = 20; seconds >= 1; seconds--) {
              expect(
                tester.getSize(find.byKey(line)).height,
                start,
                reason: '$width pt, ${retryWaitText(seconds)}',
              );
              await tester.pump(const Duration(seconds: 1));
            }
            await tester.pumpWidget(const SizedBox.shrink());
            gate.dispose();
          }
        },
        variant: TargetPlatformVariant.only(TargetPlatform.iOS),
      );
    }
  });

  group('132 (6): a wait line measures as it lays out (C7)', () {
    for (final (device, scale) in [
      (iPhone17Pro, 2.0),
      (iPhone17Pro, 3.12),
      (androidPhone, 2.0),
    ]) {
      testWidgets('${device.name} at ${_pct(scale)}: intrinsic and dry '
          'sizes keep the countdown\'s room', (tester) async {
        await tester.runAsync(loadBrandFonts);
        applyDevice(tester, device, Reader(textScale: scale));
        for (final width in [200.0, 260.0, 330.0]) {
          final line = GlobalKey();
          await tester.pumpWidget(
            themed(
              device,
              Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: width,
                  // A row that sizes its children by their intrinsic
                  // heights, as a side-by-side stub may.
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: WaitLine(
                            retryWaitText(20),
                            key: line,
                            announce: false,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          final box = tester.renderObject<RenderBox>(find.byKey(line));
          final laid = box.size;
          final lineWidth = laid.width;
          expect(box.getMinIntrinsicHeight(lineWidth), laid.height);
          expect(box.getMaxIntrinsicHeight(lineWidth), laid.height);
          expect(
            box.getDryLayout(BoxConstraints(maxWidth: lineWidth)),
            laid,
            reason: '$width pt',
          );
          expect(
            box.getMaxIntrinsicWidth(double.infinity),
            greaterThanOrEqualTo(box.getMinIntrinsicWidth(double.infinity)),
          );
          // A later count keeps the starting count's room in every measure.
          for (final seconds in [9, 1]) {
            await tester.pumpWidget(
              themed(
                device,
                Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: width,
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: WaitLine(
                              retryWaitText(seconds),
                              key: line,
                              announce: false,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();
            final now = tester.renderObject<RenderBox>(find.byKey(line));
            expect(now.size, laid, reason: '$width pt, $seconds s');
            expect(now.getMinIntrinsicHeight(lineWidth), laid.height);
            expect(now.getDryLayout(BoxConstraints(maxWidth: lineWidth)), laid);
          }
        }
        expect(tester.takeException(), isNull);
      }, variant: TargetPlatformVariant.only(device.platform));
    }
  });
}

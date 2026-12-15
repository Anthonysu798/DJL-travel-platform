// Round R8b, lane D (design system and account), PM decision 129:
//
// * (7) every calendar day and car time slot is a target of at least 44 pt
//   on iOS and 48 dp on Android, also on a 360 dp Android phone, and a slot
//   gives press feedback;
// * (8) a route line is never clipped by its span tag, a tag keeps its
//   units together, and a trip stub keeps its end rings at My Trips' 100%
//   widths;
// * (14) the sign-in, create-account and saved-details editor titles keep
//   the 1.5x title cap; a removal that fails offline is the Warning notice
//   with the wifi-off glyph and Retry; a failed re-read on resume keeps the
//   saved details already shown, masked, under the notice;
// * (18, part) the fallback late-tier note uses the caption role.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart' show travelAppTheme;
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/account/presentation/widgets/form_sheet.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_search_controller.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/flights/presentation/widgets/flight_sheets.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/shared/offer_kinds/offer_kind_view.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/drivers/sign_in_driver.dart';
import '../support/fakes.dart';
import '../support/text_scan.dart';
import 'account/account_driver.dart';
import 'checkout/checkout_fixtures.dart';

DateTime _now() => DateTime(2027, 1, 7, 9);

const _platforms = [TargetPlatform.iOS, TargetPlatform.android];

String _name(TargetPlatform platform) =>
    platform == TargetPlatform.iOS ? 'iOS' : 'Android';

double _target(TargetPlatform platform) => platform == TargetPlatform.iOS
    ? DjlSpace.targetIos
    : DjlSpace.targetAndroid;

/// The golden devices: a 402 pt iPhone and a 411 dp Android phone.
double _goldenWidth(TargetPlatform platform) =>
    platform == TargetPlatform.iOS ? 402 : 411;

void _view(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

Widget _app(
  Widget home, {
  double scale = 1,
  TargetPlatform platform = TargetPlatform.iOS,
  bool reduce = false,
  bool highContrast = false,
}) => MaterialApp(
  theme: travelAppTheme(platform: platform),
  builder: (context, page) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(scale),
      disableAnimations: reduce,
      highContrast: highContrast,
    ),
    child: page!,
  ),
  home: home,
);

Widget _opener(void Function(BuildContext context) open) => Scaffold(
  body: Center(
    child: Builder(
      builder: (context) =>
          TextButton(onPressed: () => open(context), child: const Text('Open')),
    ),
  ),
);

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

/// Every calendar day laid out: the day's own node (its full date and
/// role).
Finder _days() => find.descendant(
  of: find.byType(RangeCalendar),
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        widget.properties.button == true &&
        RegExp(r', 20\d\d').hasMatch(widget.properties.label ?? ''),
    description: 'calendar day',
  ),
);

/// Opens the dates sheet [sheet] ("hotel", "flight", "car") on a phone
/// [width] wide.
Future<void> _openDates(
  WidgetTester tester,
  String sheet, {
  required TargetPlatform platform,
  required double width,
  bool reduce = false,
}) async {
  _view(tester, Size(width, 860));
  final Widget opener;
  switch (sheet) {
    case 'hotel':
      final search = HotelSearchController(
        repository: FakeHotelsRepository(),
        clock: _now,
      );
      addTearDown(search.dispose);
      opener = _opener(
        (context) => showStayDatesPicker(context, search, checkOut: false),
      );
    case 'flight':
      final search =
          FlightSearchController(
            repository: FakeFlightsRepository(),
            clock: _now,
          )..chooseDates(
            depart: DateTime(2027, 2, 7),
            returnDate: DateTime(2027, 2, 14),
          );
      addTearDown(search.dispose);
      opener = _opener(
        (context) =>
            showFlightDatesSheet(context, search, end: FlightDateEnd.ret),
      );
    default:
      final search = CarSearchController(
        repository: FakeCarsRepository(),
        clock: _now,
      );
      addTearDown(search.dispose);
      opener = _opener(
        (context) => showRentalDatesSheet(context, search, pickup: true),
      );
  }
  await tester.pumpWidget(_app(opener, platform: platform, reduce: reduce));
  await _open(tester);
}

/// The RenderParagraph drawing [text] (the first one found).
RenderParagraph _paragraph(WidgetTester tester, Finder text) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)).first,
    );

const _saved = Account(
  saved: true,
  name: 'Example Traveler',
  email: 'traveler@example.com',
);

/// Opens the saved details page (as Account does) for [repository].
Future<void> _pumpSavedDetails(
  WidgetTester tester,
  FakeAccountRepository repository, {
  required TargetPlatform platform,
  String? signedInAs = 'traveler_A',
}) async {
  _view(tester, const Size(420, 1200));
  final session = await testSession(signedInAs: signedInAs);
  await tester.pumpWidget(
    TestApp(
      services: testServices(session, account: repository),
      platform: platform,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () =>
                  AppNavigator.push(context, const SavedDetailsRoute()),
              child: const Text('Open details'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open details'));
  await tester.pumpAndSettle();
}

Future<void> _resume(WidgetTester tester) async {
  final binding = tester.binding;
  binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();
}

Finder _inNotice(Finder finder) =>
    find.descendant(of: find.byType(InlineNotice), matching: finder);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadBrandFonts();
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('decision 129 (7): calendar days are targets of the platform '
      'minimum', () {
    for (final sheet in const ['hotel', 'flight', 'car']) {
      for (final platform in _platforms) {
        for (final width in [360.0, _goldenWidth(platform)]) {
          testWidgets('${_name(platform)} $sheet dates on a '
              '${width.round()} wide phone: every day is at least '
              '${_target(platform).round()} square, and a tap on a drawn '
              'day picks that day', (tester) async {
            await _openDates(tester, sheet, platform: platform, width: width);
            expect(tester.takeException(), isNull);
            final target = _target(platform);
            final days = _days().evaluate().toList();
            expect(days, isNotEmpty);
            for (final day in days) {
              final box = day.renderObject! as RenderBox;
              final rect = box.localToGlobal(Offset.zero) & box.size;
              expect(
                rect.width,
                greaterThanOrEqualTo(target - .01),
                reason: '${day.widget} is ${rect.size}',
              );
              expect(rect.height, greaterThanOrEqualTo(target - .01));
            }
            // The first, a middle and the last column of a week, each
            // picked by a tap on its drawn numeral.
            for (final weekday in const ['Sunday', 'Wednesday', 'Saturday']) {
              final day = find.descendant(
                of: find.byType(RangeCalendar),
                matching: find.byWidgetPredicate((widget) {
                  if (widget is! Semantics) return false;
                  final label = widget.properties.label ?? '';
                  return widget.properties.button == true &&
                      label.startsWith('$weekday, February') &&
                      !label.contains('unavailable');
                }),
              );
              final first = day.first;
              final label = tester.widget<Semantics>(first).properties.label!;
              final numeral = RegExp(r'February (\d+),').firstMatch(label)![1]!;
              await tester.ensureVisible(first);
              await tester.pumpAndSettle();
              await tester.tap(
                find.descendant(of: first, matching: find.text(numeral)),
              );
              await tester.pumpAndSettle();
              final picked = find.descendant(
                of: find.byType(RangeCalendar),
                matching: find.byWidgetPredicate(
                  (widget) =>
                      widget is Semantics &&
                      (widget.properties.label ?? '').startsWith(
                        '$weekday, February $numeral,',
                      ),
                ),
              );
              expect(
                tester.widget<Semantics>(picked).properties.selected,
                isTrue,
                reason: '$weekday, February $numeral is picked',
              );
            }
          });
        }
      }
    }

    testWidgets('Android, 360 dp: the hotel sheet opens on the check-in\'s '
        'month exactly as on the 411 dp golden phone (the month height it '
        'estimates is the drawn one)', (tester) async {
      Future<double> june(double width) async {
        _view(tester, Size(width, 860));
        final search =
            HotelSearchController(
              repository: FakeHotelsRepository(),
              clock: _now,
            )..chooseRange(
              checkIn: DateTime(2027, 6, 10),
              checkOut: DateTime(2027, 6, 12),
            );
        addTearDown(search.dispose);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          _app(
            _opener(
              (context) =>
                  showStayDatesPicker(context, search, checkOut: false),
            ),
            platform: TargetPlatform.android,
          ),
        );
        await _open(tester);
        final heading = find.text('June 2027');
        expect(heading, findsOneWidget);
        final months = find
            .ancestor(
              of: find.byType(RangeCalendar).first,
              matching: find.byType(Scrollable),
            )
            .first;
        return tester.getTopLeft(heading).dy - tester.getTopLeft(months).dy;
      }

      final golden = await june(411);
      final narrow = await june(360);
      expect(narrow, closeTo(golden, 1));
    });
  });

  group('decision 129 (7): car time slots are targets of the platform '
      'minimum, with press feedback', () {
    for (final platform in _platforms) {
      for (final reduce in const [false, true]) {
        testWidgets('${_name(platform)}${reduce ? ', reduced motion' : ''}: '
            'every slot is at least ${_target(platform).round()} tall, '
            '${reduce ? 'stays still' : 'scales'} while pressed, clicks and '
            'is picked', (tester) async {
          final haptics = <String>[];
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            (call) async {
              if (call.method == 'HapticFeedback.vibrate') {
                haptics.add('${call.arguments}');
              }
              return null;
            },
          );
          addTearDown(
            () => tester.binding.defaultBinaryMessenger
                .setMockMethodCallHandler(SystemChannels.platform, null),
          );
          await _openDates(
            tester,
            'car',
            platform: platform,
            width: 360,
            reduce: reduce,
          );
          Finder slot(String time) => find.ancestor(
            of: find.descendant(
              of: find.byWidgetPredicate(
                (w) => w is SlotRail && w.label == 'Pick-up time',
              ),
              matching: find.text(time),
            ),
            matching: find.byType(Pressable),
          );
          final slots = find.descendant(
            of: find.byType(SlotRail),
            matching: find.byType(Pressable),
          );
          expect(slots, findsWidgets);
          for (final element in slots.evaluate()) {
            final box = element.renderObject! as RenderBox;
            expect(
              box.size.height,
              greaterThanOrEqualTo(_target(platform) - .01),
            );
          }
          final target = slot('14:00');
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          final gesture = await tester.startGesture(tester.getCenter(target));
          await tester.pump(DjlMotion.press);
          final scale = tester
              .widget<AnimatedScale>(
                find.descendant(
                  of: target,
                  matching: find.byType(AnimatedScale),
                ),
              )
              .scale;
          expect(scale, reduce ? 1 : lessThan(1));
          await gesture.up();
          await tester.pumpAndSettle();
          expect(haptics, contains('HapticFeedbackType.selectionClick'));
          expect(tester.widget<Pressable>(target).selected, isTrue);
        });
      }
    }
  });

  group('decision 129 (8): a route line never clips its span tag', () {
    for (final platform in _platforms) {
      for (final scale in const [1.0, 1.3, 1.5, 2.0, 3.1]) {
        testWidgets('${_name(platform)} at ${(scale * 100).round()}%: the '
            'line is at least as tall as its tag', (tester) async {
          _view(tester, const Size(402, 600));
          await tester.pumpWidget(
            _app(
              const Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 320,
                    child: RouteLine(middle: RouteTag('2 nights')),
                  ),
                ),
              ),
              scale: scale,
              platform: platform,
            ),
          );
          final line = tester.getRect(find.byType(RouteLine));
          final tag = tester.getRect(find.byType(RouteTag));
          // The tag's natural height: its words at this size and its
          // padding.
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.byType(RouteTag),
              matching: find.byType(RichText),
            ),
          );
          final words = paragraph.getMaxIntrinsicHeight(double.infinity);
          expect(paragraph.size.height, closeTo(words, .01));
          expect(tag.height, closeTo(words + RouteTag.padding.vertical, .01));
          expect(line.height, greaterThanOrEqualTo(28));
          expect(tag.top, greaterThanOrEqualTo(line.top - .01));
          expect(tag.bottom, lessThanOrEqualTo(line.bottom + .01));
          if (scale == 1) expect(line.height, 28, reason: '100% unchanged');
        });
      }
    }

    testWidgets('a line with no middle keeps its height', (tester) async {
      await tester.pumpWidget(
        _app(
          const Scaffold(
            body: Center(
              child: SizedBox(width: 200, child: RouteLine(height: 14)),
            ),
          ),
          scale: 2,
        ),
      );
      expect(tester.getSize(find.byType(RouteLine)).height, 14);
    });
  });

  group('decision 129 (8): a route tag keeps its units together', () {
    for (final platform in _platforms) {
      for (final scale in const [1.5, 2.0, 3.1]) {
        testWidgets('${_name(platform)} at ${(scale * 100).round()}%: '
            '"12 h 15 min · 2 stops" never splits a count from its noun', (
          tester,
        ) async {
          _view(tester, const Size(402, 900));
          for (final width in const [
            120.0,
            135.0,
            150.0,
            165.0,
            180.0,
            200.0,
            220.0,
            260.0,
          ]) {
            await tester.pumpWidget(
              _app(
                Scaffold(
                  body: Center(
                    child: SizedBox(
                      width: width,
                      child: const Align(
                        alignment: Alignment.centerLeft,
                        child: RouteTag('12 h 15 min · 2 stops'),
                      ),
                    ),
                  ),
                ),
                scale: scale,
                platform: platform,
              ),
            );
            final paragraph = tester.renderObject<RenderParagraph>(
              find.descendant(
                of: find.byType(RouteTag),
                matching: find.byType(RichText),
              ),
            );
            final drawn = drawnLines(
              paragraph,
            ).map((line) => line.replaceAll(' ', ' ').trim()).toList();
            expect(
              paragraphDefects(paragraph),
              isEmpty,
              reason: 'at ${width.round()} wide',
            );
            for (final line in drawn) {
              expect(line, isNot(endsWith(' 2')), reason: '$drawn');
              expect(line, isNot(startsWith('stops')), reason: '$drawn');
              expect(line, isNot(startsWith('min')), reason: '$drawn');
            }
          }
        });
      }
    }

    testWidgets('at 100% the tag reads and draws its words as written', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(const Scaffold(body: Center(child: RouteTag('4 h 55 min')))),
      );
      expect(find.bySemanticsLabel('4 h 55 min'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('decision 129 (8): a trip stub keeps its end rings at My Trips\' '
      '100% widths', () {
    for (var width = 110.0; width < 122; width += 2) {
      testWidgets('a ${width.round()} pt route line draws both rings', (
        tester,
      ) async {
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: Center(
                child: SizedBox(
                  width: width,
                  child: const RouteLine(middle: RouteTag('2 nights')),
                ),
              ),
            ),
          ),
        );
        final paint = find.descendant(
          of: find.byType(RouteLine),
          matching: find.byType(CustomPaint),
        );
        expect(
          paint.first,
          paints
            ..circle(x: 3.5, radius: 3)
            ..circle(x: width - 3.5, radius: 3),
        );
      });
    }

    testWidgets('a line too short for dashes still draws no rings', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const Scaffold(
            body: Center(child: SizedBox(width: 100, child: RouteLine())),
          ),
        ),
      );
      expect(
        find
            .descendant(
              of: find.byType(RouteLine),
              matching: find.byType(CustomPaint),
            )
            .first,
        isNot(paints..circle()),
      );
    });

    testWidgets('the Mar 12 – Mar 14 stub route at the My Trips iPhone '
        'width keeps its rings', (tester) async {
      _view(tester, const Size(402, 600));
      await tester.pumpWidget(
        _app(
          const Scaffold(
            body: Center(
              child: SizedBox(
                // The stub's route column at 100% on the 402 pt iPhone.
                width: 275,
                child: TripRoute(
                  from: 'Mar 12',
                  to: 'Mar 14',
                  span: '2 nights',
                ),
              ),
            ),
          ),
        ),
      );
      final line = tester.getSize(find.byType(RouteLine)).width;
      // The compact type scale narrows the dates, leaving a longer line.
      expect(line, inInclusiveRange(110, 140));
      expect(
        find
            .descendant(
              of: find.byType(RouteLine),
              matching: find.byType(CustomPaint),
            )
            .first,
        paints
          ..circle(x: 3.5)
          ..circle(x: line - 3.5),
      );
    });
  });

  group('decision 129 (14): form sheet titles keep the 1.5x title cap', () {
    for (final platform in _platforms) {
      for (final scale in [2.0, if (platform == TargetPlatform.iOS) 3.1]) {
        for (final (title, create) in const [
          ('Sign in', false),
          ('Create your account', true),
        ]) {
          testWidgets('${_name(platform)} at ${(scale * 100).round()}%: '
              '"$title" is set at most 1.5x and stays the sheet\'s heading', (
            tester,
          ) async {
            final semantics = tester.ensureSemantics();
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            await _pumpSavedDetails(
              tester,
              FakeAccountRepository(onLoad: () async => _saved),
              platform: platform,
              signedInAs: null,
            );
            await openSignIn(tester, createAccount: create);
            // The sheet's title (the primary below reads "Sign in" too in
            // some modes): the first "$title" in the sheet.
            final heading = find
                .descendant(
                  of: find.byType(FormSheet),
                  matching: find.text(title),
                )
                .first;
            final paragraph = _paragraph(tester, heading);
            expect(
              paragraph.textScaler.scale(28),
              lessThanOrEqualTo(28 * DjlType.titleScaleCap + .01),
            );
            expect(
              tester.getSemantics(heading),
              containsSemantics(isHeader: true, namesRoute: true),
            );
            expect(tester.takeException(), isNull);
            semantics.dispose();
          });
        }

        testWidgets('${_name(platform)} at ${(scale * 100).round()}%: the '
            'saved details editor\'s "Traveler details" is set at most 1.5x', (
          tester,
        ) async {
          final semantics = tester.ensureSemantics();
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await _pumpSavedDetails(
            tester,
            FakeAccountRepository(onLoad: () async => _saved),
            platform: platform,
          );
          await openDetailsEditor(tester);
          final heading = find.descendant(
            of: find.byType(FormSheet),
            matching: find.text('Traveler details'),
          );
          expect(heading, findsOneWidget);
          expect(
            _paragraph(tester, heading).textScaler.scale(28),
            lessThanOrEqualTo(28 * DjlType.titleScaleCap + .01),
          );
          expect(
            tester.getSemantics(heading),
            containsSemantics(isHeader: true, namesRoute: true),
          );
          semantics.dispose();
        });
      }
    }
  });

  group('decision 129 (14): removing saved details that fails', () {
    for (final platform in _platforms) {
      testWidgets('${_name(platform)}: offline, the Warning notice with the '
          'wifi-off glyph and Retry inside; Retry removes without asking '
          'again', (tester) async {
        var removes = 0;
        final account = FakeAccountRepository(
          onLoad: () async => _saved,
          onRemove: () async {
            if (removes++ == 0) {
              throw const TravelFailure('offline', uncertain: true);
            }
            return const Account(saved: false);
          },
        );
        await _pumpSavedDetails(tester, account, platform: platform);
        await tester.tap(find.text('Remove saved details'));
        await tester.pumpAndSettle();
        await confirmNative(tester, 'Remove');
        final notice = tester.widget<InlineNotice>(find.byType(InlineNotice));
        expect(notice.tone, DjlTone.warning);
        expect(notice.icon, TravelIcons.offline);
        expect(
          find.text(
            'Connection interrupted. Check your connection and try again.',
          ),
          findsOneWidget,
        );
        final retry = _inNotice(find.text('Retry removing details'));
        expect(retry, findsOneWidget);
        // The saved details stay as they were.
        expect(find.text('E•••• T••••'), findsOneWidget);
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(find.text('Remove saved details?'), findsNothing);
        expect(account.removes, 2);
        expect(find.byType(InlineNotice), findsNothing);
        expect(find.text('Add traveler details'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      });

      testWidgets('${_name(platform)}: a server error is the Error notice '
          'with the mapped sentence and Retry inside', (tester) async {
        await _pumpSavedDetails(
          tester,
          FakeAccountRepository(
            onLoad: () async => _saved,
            onRemove: () async =>
                throw const TravelFailure('unavailable', status: 500),
          ),
          platform: platform,
        );
        await tester.tap(find.text('Remove saved details'));
        await tester.pumpAndSettle();
        await confirmNative(tester, 'Remove');
        final notice = tester.widget<InlineNotice>(find.byType(InlineNotice));
        expect(notice.tone, DjlTone.error);
        expect(notice.icon, isNull);
        expect(notice.onRetry, isNotNull);
        expect(_inNotice(find.text('Retry removing details')), findsOneWidget);
      });
    }
  });

  group('decision 129 (14): a failed re-read on resume keeps the saved '
      'details already shown', () {
    for (final platform in _platforms) {
      testWidgets('${_name(platform)}: the notice sits above the masked '
          'details with Show; Retry reads again and the notice goes', (
        tester,
      ) async {
        var offline = false;
        var loads = 0;
        await _pumpSavedDetails(
          tester,
          FakeAccountRepository(
            onLoad: () async {
              loads++;
              if (offline) {
                throw const TravelFailure('offline', uncertain: true);
              }
              return _saved;
            },
          ),
          platform: platform,
        );
        expect(find.text('E•••• T••••'), findsOneWidget);
        offline = true;
        await _resume(tester);
        expect(loads, 2);
        final notice = find.byType(InlineNotice);
        expect(notice, findsOneWidget);
        expect(tester.widget<InlineNotice>(notice).tone, DjlTone.warning);
        expect(_inNotice(find.text('Retry loading details')), findsOneWidget);
        // The details already shown stay, still masked with Show, under
        // the notice.
        final name = find.text('E•••• T••••');
        expect(name, findsOneWidget);
        expect(find.text('t•••••@example.com'), findsOneWidget);
        expect(find.text('Example Traveler'), findsNothing);
        expect(find.text('Show'), findsOneWidget);
        expect(
          tester.getBottomLeft(notice).dy,
          lessThan(tester.getTopLeft(name).dy),
        );
        offline = false;
        await tester.tap(_inNotice(find.text('Retry loading details')));
        await tester.pumpAndSettle();
        expect(loads, 3);
        expect(find.byType(InlineNotice), findsNothing);
        expect(find.text('E•••• T••••'), findsOneWidget);
      });
    }

    for (final platform in _platforms) {
      testWidgets('${_name(platform)}: a re-read refused with Retry-After '
          'shows one countdown, in the notice that owns the wait (round R8 '
          'review)', (tester) async {
        var limited = false;
        await _pumpSavedDetails(
          tester,
          FakeAccountRepository(
            onLoad: () async {
              if (limited) {
                throw const TravelFailure(
                  'rate_limited',
                  status: 429,
                  retryAfter: Duration(seconds: 20),
                );
              }
              return _saved;
            },
          ),
          platform: platform,
        );
        limited = true;
        await _resume(tester);
        expect(find.text('E•••• T••••'), findsOneWidget);
        expect(find.byType(InlineNotice), findsOneWidget);
        // Denied: a second countdown for the same wait under the details.
        expect(find.byType(WaitLine), findsOneWidget);
        expect(_inNotice(find.byType(WaitLine)), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is RichText &&
                w.text
                    .toPlainText()
                    .replaceAll('\u00a0', ' ')
                    .contains('20 seconds'),
          ),
          findsOneWidget,
        );
        await tester.pump(const Duration(seconds: 21));
        await tester.pumpAndSettle();
      });

      testWidgets('${_name(platform)}: Edit under a failed re-read opens on '
          'the saved details shown (round R8 review)', (tester) async {
        var offline = false;
        await _pumpSavedDetails(
          tester,
          FakeAccountRepository(
            onLoad: () async {
              if (offline) {
                throw const TravelFailure('offline', uncertain: true);
              }
              return _saved;
            },
          ),
          platform: platform,
        );
        offline = true;
        await _resume(tester);
        expect(find.byType(InlineNotice), findsOneWidget);
        await tester.tap(find.text('Edit').hitTestable());
        await tester.pumpAndSettle();
        final values = [
          for (final field in tester.widgetList<EditableText>(
            find.byType(EditableText),
          ))
            field.controller.text,
        ];
        // Denied: empty fields over the details the page shows.
        expect(
          values,
          containsAll(['Example Traveler', 'traveler@example.com']),
        );
      });
    }

    testWidgets('a failure on opening still shows the notice alone', (
      tester,
    ) async {
      await _pumpSavedDetails(
        tester,
        FakeAccountRepository(
          onLoad: () async =>
              throw const TravelFailure('offline', uncertain: true),
        ),
        platform: TargetPlatform.android,
      );
      expect(find.byType(InlineNotice), findsOneWidget);
      expect(find.text('Remove saved details'), findsNothing);
      expect(find.text('Add traveler details'), findsNothing);
    });
  });

  group('decision 129 (18): the fallback late-tier note uses the caption '
      'role', () {
    for (final contrast in const [false, true]) {
      testWidgets(
        '${contrast ? 'Increase Contrast: Ink' : 'standard: '
                  'Secondary'}, caption size',
        (tester) async {
          final lines = offerKindView('hotel')!.cancellationBeforePurchase(
            compStay().details,
            const CancellationStatus(
              tier: 'late',
              feeMinor: 1500,
              deadlineAt: '2027-02-06T15:00:00.000Z',
              lateFeeMinor: 1500,
            ),
            'USD',
            DateTime.utc(2027, 1, 7, 9),
            refundable: true,
          );
          await tester.pumpWidget(
            _app(
              Scaffold(body: Column(children: lines)),
              highContrast: contrast,
            ),
          );
          final note = find.text('Free cancellation has ended.');
          expect(note, findsOneWidget);
          final style = _paragraph(tester, note).text.style!;
          final caption = DjlType.resolve(highContrast: contrast).caption;
          expect(style.color, contrast ? DjlColor.ink : DjlColor.secondary);
          expect(style.fontSize, caption.fontSize);
          expect(style.fontWeight, caption.fontWeight);
        },
      );
    }
  });
}

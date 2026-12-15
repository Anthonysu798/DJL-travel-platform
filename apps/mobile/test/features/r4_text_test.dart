// R4 text lane (PM decisions 100, 107, 109 and 112; finish review F3 to F6,
// F8 and F16; the My Trips capsule): large text on iOS and Android, set in
// Geist as the devices set it. Each fix has its allowed and denied path, at
// 100% and 200% where layout is the subject, on both platforms where the
// behaviour could differ, and under reduced motion where motion is.
import 'package:djl_travel/app/travel_app.dart' show HomeShell, travelAppTheme;
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/retry_gate.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/account/presentation/widgets/account_controls.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_search_controller.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/flights/presentation/widgets/flight_sheets.dart';
import 'package:djl_travel/features/home/data/home_boards.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/home/presentation/widgets/explore_boards.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/features/trips/presentation/widgets/cancellation_sheet.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/icons.dart';
import '../support/text_scan.dart';
import 'trips/trip_fixtures.dart';

DateTime _now() => DateTime(2027, 1, 7, 9);

const _platforms = [TargetPlatform.iOS, TargetPlatform.android];

String _name(TargetPlatform platform) =>
    platform == TargetPlatform.iOS ? 'iOS' : 'Android';

void _view(WidgetTester tester, {Size size = const Size(402, 874)}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

/// The app's theme for [platform] at [scale] text, with [home] on a page.
Widget _app(
  Widget home, {
  double scale = 1,
  TargetPlatform platform = TargetPlatform.iOS,
  bool reduce = false,
  TextScaler? scaler,
  AppServices? services,
}) {
  final app = MaterialApp(
    theme: travelAppTheme(platform: platform),
    builder: (context, page) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: scaler ?? TextScaler.linear(scale),
        disableAnimations: reduce,
      ),
      child: page!,
    ),
    home: home,
  );
  return services == null ? app : AppScope(services: services, child: app);
}

/// A component on the desk in a column [width] wide.
Widget _host(
  Widget child, {
  double scale = 1,
  double width = 362,
  TargetPlatform platform = TargetPlatform.iOS,
  bool reduce = false,
  TextScaler? scaler,
}) => _app(
  Scaffold(
    body: SingleChildScrollView(
      child: Center(
        child: SizedBox(width: width, child: child),
      ),
    ),
  ),
  scale: scale,
  platform: platform,
  reduce: reduce,
  scaler: scaler,
);

/// A page with one button that opens [open] (a picker sheet).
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

/// Android 14's nonlinear font scaling at the system's 200% setting: small
/// sizes double, large ones barely grow (FontScaleConverterFactory's table).
class _AndroidNonlinear200 extends TextScaler {
  const _AndroidNonlinear200();

  static const _from = [8.0, 10, 12, 14, 18, 20, 24, 30, 100];
  static const _to = [16.0, 20, 24, 26, 30, 34, 36, 38, 100];

  @override
  double scale(double fontSize) {
    if (fontSize <= _from.first) return fontSize * 2;
    for (var i = 1; i < _from.length; i++) {
      if (fontSize <= _from[i]) {
        final t = (fontSize - _from[i - 1]) / (_from[i] - _from[i - 1]);
        return _to[i - 1] + (_to[i] - _to[i - 1]) * t;
      }
    }
    return fontSize;
  }

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => 2;
}

Finder _footer() => find.byKey(sheetFooterKey);

/// The paragraph [text] (a [Text] or [Text.rich] found by any finder)
/// draws.
RenderParagraph _paragraph(WidgetTester tester, Finder text) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)).first,
    );

/// Whether [finder]'s widget scrolls (sits inside a scroll view).
bool _scrolls(Finder finder) => find
    .ancestor(of: finder, matching: find.byType(Scrollable))
    .evaluate()
    .isNotEmpty;

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadBrandFonts();
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('the reader\'s text size is read where every platform scales '
      'linearly', () {
    testWidgets('allowed: Android 14\'s nonlinear 200% reads as 200%, so the '
        'large-text layouts follow it', (tester) async {
      late double scale;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) {
              scale = djlTextScale(context);
              return const SizedBox();
            },
          ),
          scaler: const _AndroidNonlinear200(),
          platform: TargetPlatform.android,
        ),
      );
      expect(scale, 2);
      expect(const _AndroidNonlinear200().scale(100), 100);
    });

    testWidgets('denied: 100% reads as 100%', (tester) async {
      late double scale;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) {
              scale = djlTextScale(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(scale, 1);
    });
  });

  group('F3 and decision 113: picker sheets scroll as one; Done is pinned '
      'at every size', () {
    Future<void> openHotelDates(
      WidgetTester tester, {
      required double scale,
      required TargetPlatform platform,
    }) async {
      _view(tester);
      final search = HotelSearchController(
        repository: FakeHotelsRepository(),
        clock: _now,
      );
      addTearDown(search.dispose);
      await tester.pumpWidget(
        _app(
          _opener((context) {
            showStayDatesPicker(context, search, checkOut: false);
          }),
          scale: scale,
          platform: platform,
        ),
      );
      await _open(tester);
    }

    Future<FlightSearchController> openFlightDates(
      WidgetTester tester, {
      required double scale,
      required TargetPlatform platform,
    }) async {
      _view(tester);
      final search =
          FlightSearchController(
            repository: FakeFlightsRepository(),
            clock: _now,
          )..chooseDates(
            depart: DateTime(2027, 2, 7),
            returnDate: DateTime(2027, 2, 14),
          );
      addTearDown(search.dispose);
      await tester.pumpWidget(
        _app(
          _opener((context) {
            showFlightDatesSheet(context, search, end: FlightDateEnd.ret);
          }),
          scale: scale,
          platform: platform,
        ),
      );
      await _open(tester);
      return search;
    }

    Future<void> openCarDates(
      WidgetTester tester, {
      required double scale,
      required TargetPlatform platform,
    }) async {
      _view(tester);
      final search = CarSearchController(
        repository: FakeCarsRepository(),
        clock: _now,
      );
      addTearDown(search.dispose);
      await tester.pumpWidget(
        _app(
          _opener((context) {
            showRentalDatesSheet(context, search, pickup: true);
          }),
          scale: scale,
          platform: platform,
        ),
      );
      await _open(tester);
    }

    final sheets =
        <String, Future<void> Function(WidgetTester, double, TargetPlatform)>{
          'hotel dates': (tester, scale, platform) =>
              openHotelDates(tester, scale: scale, platform: platform),
          'flight dates': (tester, scale, platform) =>
              openFlightDates(tester, scale: scale, platform: platform),
          'car dates and times': (tester, scale, platform) =>
              openCarDates(tester, scale: scale, platform: platform),
        };

    for (final MapEntry(key: sheet, value: open) in sheets.entries) {
      for (final platform in _platforms) {
        for (final scale in const [1.0, 1.5, 1.75, 2.0]) {
          testWidgets('${_name(platform)} $sheet at ${(scale * 100).round()}%: '
              'no overflow; the footer stays pinned, the header '
              '${scale < 1.5 ? 'too' : 'scrolls with the months'}', (
            tester,
          ) async {
            await open(tester, scale, platform);
            expect(tester.takeException(), isNull, reason: 'no overflow');
            final done = find.descendant(
              of: _footer(),
              matching: find.byType(FilledButton),
            );
            // From 175% the header is one summary line; below, two fields.
            expect(
              find.byType(RangeSummaryLine, skipOffstage: false),
              scale >= 1.75 ? findsOneWidget : findsNothing,
            );
            if (scale < 1.5) {
              // Allowed: pinned under the scroll, on screen at once.
              expect(_footer(), findsOneWidget);
              expect(_scrolls(_footer()), isFalse);
              expect(tester.getBottomLeft(_footer()).dy, lessThan(874.5));
              expect(find.byType(PinnedHeaderSliver), findsOneWidget);
            } else {
              // Decision 113: from 150% the header scrolls with the
              // months (decision 109) and the footer stays pinned under
              // them, on screen at once.
              expect(find.byType(PinnedHeaderSliver), findsNothing);
              expect(_footer(), findsOneWidget);
              expect(_scrolls(_footer()), isFalse);
              expect(tester.getBottomLeft(_footer()).dy, lessThan(874.5));
              expect(
                tester.getTopLeft(_footer()).dy,
                greaterThanOrEqualTo(
                  tester
                          .getBottomLeft(
                            find
                                .ancestor(
                                  of: find.byType(RangeCalendar).first,
                                  matching: find.byType(Scrollable),
                                )
                                .first,
                          )
                          .dy -
                      .5,
                ),
              );
              expect(tester.takeException(), isNull);
            }
            expect(done, findsOneWidget);
            expect(splitWordsOnScreen(), isEmpty);
            expect(linesStartingWithDot(), isEmpty);
          });
        }
      }
    }

    testWidgets('allowed: at 200% the summary line\'s dates are still the '
        'fields: Check-out reads as the field and sets the check-out', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await openHotelDates(tester, scale: 2, platform: TargetPlatform.iOS);
      // The sheet opens on the check-in's month; the summary line heads the
      // scroll above it.
      await tester.drag(
        find
            .ancestor(
              of: find.byType(RangeCalendar).first,
              matching: find.byType(Scrollable),
            )
            .first,
        const Offset(0, 6000),
      );
      await tester.pumpAndSettle();
      final checkOut = find.bySemanticsLabel(RegExp('^Check-out, '));
      expect(checkOut, findsOneWidget);
      expect(
        tester.getSemantics(checkOut),
        containsSemantics(isButton: true, isSelected: false),
      );
      await tester.tap(checkOut);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(checkOut),
        containsSemantics(isButton: true, isSelected: true),
      );
      // The range is one polite live region, read whole.
      expect(
        find.bySemanticsLabel('Sat, Feb 6 – Mon, Feb 8 · 2 nights'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('denied: at 100% the end fields stay two labelled fields and '
        'the summary sits by Done', (tester) async {
      await openHotelDates(tester, scale: 1, platform: TargetPlatform.android);
      expect(find.byType(RangeSummaryLine), findsNothing);
      expect(keptText('Check-in'), findsOneWidget);
      expect(keptText('Check-out'), findsOneWidget);
      expect(
        find.descendant(
          of: _footer(),
          matching: keptText('Sat, Feb 6 – Mon, Feb 8 · 2 nights'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('allowed: at 200% the flight sheet\'s Done, reached at the '
        'end of the scroll, applies the dates', (tester) async {
      final search = await openFlightDates(
        tester,
        scale: 2,
        platform: TargetPlatform.android,
      );
      // Opened on its Return end, the next day sets the return.
      final day = find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            (widget.properties.label?.startsWith(
                  'Tuesday, February 16, 2027',
                ) ??
                false),
      );
      await tester.scrollUntilVisible(
        day,
        300,
        scrollable: find
            .ancestor(
              of: find.byType(RangeCalendar).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(day);
      await tester.pumpAndSettle();
      await tester.tap(day);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Done'),
        600,
        scrollable: find
            .ancestor(
              of: find.byType(RangeCalendar).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(search.returnDate, DateTime(2027, 2, 16));
      expect(find.byType(FlightDatesSheet), findsNothing);
    });

    testWidgets('allowed: the car sheet\'s rails scroll with the months from '
        '130%; denied: on a tall screen below it they stay pinned', (
      tester,
    ) async {
      await openCarDates(tester, scale: 1, platform: TargetPlatform.iOS);
      final rail = find.byType(SlotRail).first;
      expect(
        find.ancestor(of: rail, matching: find.byType(PinnedHeaderSliver)),
        findsOneWidget,
      );
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await openCarDates(tester, scale: 1.5, platform: TargetPlatform.iOS);
      expect(
        find.ancestor(
          of: find.byType(SlotRail).first,
          matching: find.byType(PinnedHeaderSliver),
        ),
        findsNothing,
      );
    });

    group('the calendar\'s weekday heads', () {
      Widget calendar() => RangeCalendar(
        months: [DateTime(2027, 2)],
        today: DateTime(2027, 1, 7),
        firstDay: DateTime(2027, 1, 7),
        lastDay: DateTime(2028, 1, 7),
        onDay: (_) {},
      );

      for (final platform in _platforms) {
        testWidgets('${_name(platform)} allowed: from 150% single letters, '
            'one line each, carrying the full day', (tester) async {
          _view(tester, size: const Size(402, 1600));
          await tester.pumpWidget(
            _host(calendar(), scale: 2, platform: platform),
          );
          final heads = [
            for (final element in find.byType(Text).evaluate())
              if (element.widget case final Text text
                  when text.semanticsLabel?.endsWith('day') ?? false)
                text,
          ];
          expect(
            [for (final head in heads) head.data],
            ['S', 'M', 'T', 'W', 'T', 'F', 'S'],
          );
          expect(
            [for (final head in heads) head.semanticsLabel],
            [
              'Sunday',
              'Monday',
              'Tuesday',
              'Wednesday',
              'Thursday',
              'Friday',
              'Saturday',
            ],
          );
          for (final head in heads) {
            expect(head.maxLines, 1);
            expect(head.softWrap, isFalse);
          }
          expect(splitWordsOnScreen(), isEmpty);
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('denied: below 150% the short names stay', (tester) async {
        _view(tester, size: const Size(402, 1600));
        await tester.pumpWidget(_host(calendar(), scale: 1.3));
        expect(find.text('Wed'), findsOneWidget);
        expect(find.text('W'), findsNothing);
      });
    });
  });

  group('F4: the Explore header at 200%', () {
    testWidgets('allowed: the "Local demo" pill drops under the wordmark, '
        'which stays one line at 1.5x', (tester) async {
      await tester.pumpWidget(
        _host(const BrandRow(showLocalDemo: true), scale: 2, width: 280),
      );
      final wordmark = find.byType(Wordmark);
      expect(MediaQuery.textScalerOf(tester.element(wordmark)).scale(10), 15);
      expect(
        tester.getTopLeft(find.text('Local demo')).dy,
        greaterThan(tester.getBottomLeft(wordmark).dy),
      );
      expect(splitWordsOnScreen(), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('denied: at 100% the pill stays beside the wordmark', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const BrandRow(showLocalDemo: true)));
      final wordmark = tester.getCenter(find.byType(Wordmark));
      final pill = tester.getCenter(find.text('Local demo'));
      expect((pill.dy - wordmark.dy).abs(), lessThan(1));
      expect(pill.dx, greaterThan(wordmark.dx));
    });

    const choices = [
      VerticalChoice('Hotels', TravelIcons.hotel),
      VerticalChoice('Flights', TravelIcons.flight),
      VerticalChoice('Cars', TravelIcons.car),
    ];

    Widget verticalSwitch(int selected, ValueChanged<int> onSelected) =>
        VerticalSwitch(
          choices: choices,
          selected: selected,
          onSelected: onSelected,
        );

    Rect rectOf(WidgetTester tester, String label) =>
        tester.getRect(vertical(label));

    bool inside(Rect outer, Rect inner) =>
        inner.left >= outer.left - .5 && inner.right <= outer.right + .5;

    for (final platform in _platforms) {
      testWidgets('${_name(platform)} allowed: at 200% the switch scrolls '
          'sideways, glyphs dropped, Cars in view from the first frame and '
          'each change keeps the selection in view', (tester) async {
        var selected = 2;
        late StateSetter select;
        await tester.pumpWidget(
          _host(
            StatefulBuilder(
              builder: (context, setState) {
                select = setState;
                return verticalSwitch(
                  selected,
                  (index) => setState(() => selected = index),
                );
              },
            ),
            scale: 2,
            platform: platform,
          ),
        );
        await tester.pump();
        final bounds = tester.getRect(find.byType(VerticalSwitch));
        expect(
          find.descendant(
            of: find.byType(VerticalSwitch),
            matching: find.byType(SingleChildScrollView),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(VerticalSwitch),
            matching: findTravelIcon(TravelIcons.car),
          ),
          findsNothing,
        );
        // Cars, the last segment, was revealed after the first frame.
        expect(inside(bounds, rectOf(tester, 'Cars')), isTrue);
        expect(inside(bounds, rectOf(tester, 'Hotels')), isFalse);
        // A change from outside (another vertical chosen elsewhere) is
        // revealed too.
        select(() => selected = 0);
        await tester.pumpAndSettle();
        expect(inside(bounds, rectOf(tester, 'Hotels')), isTrue);
        select(() => selected = 2);
        await tester.pumpAndSettle();
        expect(inside(bounds, rectOf(tester, 'Cars')), isTrue);
        expect(splitWordsOnScreen(), isEmpty);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('allowed under reduced motion: a new selection is revealed '
        'at once, with no slide', (tester) async {
      var selected = 0;
      late StateSetter select;
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, setState) {
              select = setState;
              return verticalSwitch(
                selected,
                (index) => setState(() => selected = index),
              );
            },
          ),
          scale: 2,
          reduce: true,
        ),
      );
      await tester.pump();
      final bounds = tester.getRect(find.byType(VerticalSwitch));
      expect(inside(bounds, rectOf(tester, 'Cars')), isFalse);
      select(() => selected = 2);
      // One frame to rebuild, one for the reveal: nothing animates.
      await tester.pump();
      await tester.pump();
      expect(inside(bounds, rectOf(tester, 'Cars')), isTrue);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('denied: at 175% the glyphs drop but the thirds stay, with '
        'no scrolling', (tester) async {
      await tester.pumpWidget(_host(verticalSwitch(2, (_) {}), scale: 1.75));
      expect(
        find.descendant(
          of: find.byType(VerticalSwitch),
          matching: find.byType(SingleChildScrollView),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(VerticalSwitch),
          matching: findTravelIcon(TravelIcons.car),
        ),
        findsNothing,
      );
    });

    testWidgets('denied: at 150% each segment keeps its glyph', (tester) async {
      await tester.pumpWidget(_host(verticalSwitch(0, (_) {}), scale: 1.5));
      expect(
        find.descendant(
          of: find.byType(VerticalSwitch),
          matching: findTravelIcon(TravelIcons.car),
        ),
        findsOneWidget,
      );
    });

    testWidgets('allowed: Explore at 200% selects Cars and keeps it in '
        'view, with "Explore" capped at 150% and whole', (tester) async {
      _view(tester, size: const Size(402, 3000));
      final services = testServices(await testSession());
      await tester.pumpWidget(
        _app(HomeShell(services: services), scale: 2, services: services),
      );
      await tester.pumpAndSettle();
      await tester.tap(tab('Explore'));
      await tester.pumpAndSettle();
      final display = find.descendant(
        of: find.byType(ExplorePage),
        matching: find.text('Explore'),
      );
      expect(
        tester.renderObject<RenderParagraph>(display).textScaler.scale(10),
        lessThanOrEqualTo(15),
      );
      expect(splitWords(_paragraph(tester, display)), isEmpty);
      await tester.tap(tab('Home'));
      await tester.pumpAndSettle();
      await tester.tap(vertical('Cars'));
      await tester.pumpAndSettle();
      expect(find.text('Search cars'), findsOneWidget);
      final bounds = tester.getRect(find.byKey(const ValueKey('home-ticket')));
      expect(inside(bounds, tester.getRect(vertical('Cars'))), isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('F5: capsules and segmented switches take the full width', () {
    BoxDecoration capsule(WidgetTester tester) =>
        tester
                .widget<Container>(
                  find
                      .descendant(
                        of: find.byType(SearchStub),
                        matching: find.byType(Container),
                      )
                      .first,
                )
                .decoration!
            as BoxDecoration;

    Widget bar(SearchStub stub) => Row(
      children: [
        const SizedBox(width: 44, height: 44),
        const SizedBox(width: 10),
        Expanded(child: stub),
      ],
    );

    for (final platform in _platforms) {
      testWidgets('${_name(platform)} allowed: a capsule that wraps past two '
          'lines takes the control radius at full width', (tester) async {
        await tester.pumpWidget(
          _host(
            bar(
              const SearchStub(
                title: 'YYZ → YVR',
                subtitle: 'Fri, Jan 8, 10:00 → Mon, Jan 11, 10:00',
              ),
            ),
            scale: 2,
            platform: platform,
          ),
        );
        expect(tester.getSize(find.byType(SearchStub)).width, 362 - 54);
        expect(
          tester
              .getSize(
                find
                    .descendant(
                      of: find.byType(SearchStub),
                      matching: find.byType(Container),
                    )
                    .first,
              )
              .width,
          362 - 54,
        );
        expect(
          capsule(tester).borderRadius,
          BorderRadius.circular(DjlRadius.control),
        );
        expect(splitWordsOnScreen(), isEmpty);
        expect(tester.takeException(), isNull);
      });

      testWidgets('${_name(platform)} denied: a capsule of two lines keeps the '
          'pill radius, at full width even when its words are short', (
        tester,
      ) async {
        await tester.pumpWidget(
          _host(
            bar(const SearchStub(title: 'Toronto', subtitle: '1 guest')),
            platform: platform,
          ),
        );
        expect(tester.getSize(find.byType(SearchStub)).width, 362 - 54);
        expect(
          capsule(tester).borderRadius,
          BorderRadius.circular(DjlRadius.pill),
        );
      });
    }

    testWidgets('allowed: at 200% the sign-in switch stacks as 14 radius '
        'rows that read as selected buttons and still switch', (tester) async {
      final semantics = tester.ensureSemantics();
      var selected = 0;
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, setState) => SegmentSwitch(
              labels: const ['Sign in', 'Create account'],
              selected: selected,
              onSelected: (index) => setState(() => selected = index),
            ),
          ),
          scale: 2,
        ),
      );
      expect(find.byType(StackedSegments<int>), findsOneWidget);
      expect(find.byType(AnimatedAlign), findsNothing);
      final rows = find.descendant(
        of: find.byType(StackedSegments<int>),
        matching: find.byType(AnimatedContainer),
      );
      for (final row in rows.evaluate()) {
        final box =
            (row.widget as AnimatedContainer).decoration! as BoxDecoration;
        expect(box.borderRadius, BorderRadius.circular(DjlRadius.control));
      }
      expect(
        tester.getSemantics(find.bySemanticsLabel('Sign in')),
        containsSemantics(isButton: true, isSelected: true),
      );
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(selected, 1);
      expect(
        tester.getSize(rows.last).width,
        closeTo(362 - 2 * DjlSpace.xxs, .5),
      );
      expect(splitWordsOnScreen(), isEmpty);
      semantics.dispose();
    });

    testWidgets('denied: at 100% the switch keeps its sliding pill', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          SegmentSwitch(
            labels: const ['Sign in', 'Create account'],
            selected: 0,
            onSelected: (_) {},
          ),
        ),
      );
      expect(find.byType(StackedSegments<int>), findsNothing);
      expect(find.byType(AnimatedAlign), findsOneWidget);
    });

    testWidgets('allowed: at 200% One way and Round trip stack as Lemon 14 '
        'radius rows, the trip type still a single choice', (tester) async {
      _view(tester, size: const Size(375, 2400));
      final search = FlightSearchController(
        repository: FakeFlightsRepository(),
        clock: _now,
      );
      addTearDown(search.dispose);
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: FlightsPage(
              repository: search.repository,
              clock: search.clock,
              controller: search,
            ),
          ),
          scale: 2,
          platform: TargetPlatform.android,
        ),
      );
      await tester.pumpAndSettle();
      final rows = find.byType(StackedSegments<bool>);
      expect(rows, findsOneWidget);
      final chosen = find.descendant(
        of: rows,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is AnimatedContainer &&
              (widget.decoration as BoxDecoration?)?.color == DjlColor.lemon,
        ),
      );
      expect(chosen, findsOneWidget);
      await tester.tap(find.text('Round trip'));
      await tester.pumpAndSettle();
      expect(search.roundTrip, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('F6: no word is ever broken inside', () {
    testWidgets('allowed: a title caps at 150% and a word too wide for its '
        'column is set smaller, never split', (tester) async {
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => FitText.title(
              'Cancellation quote',
              style: DjlType.of(context).title2,
            ),
          ),
          scale: 2,
          width: 150,
        ),
      );
      final title = tester.renderObject<RenderParagraph>(
        find.text('Cancellation quote'),
      );
      expect(title.textScaler.scale(22), lessThanOrEqualTo(33));
      expect(title.textScaler.scale(22), greaterThanOrEqualTo(16));
      expect(splitWords(title), isEmpty);
    });

    testWidgets('denied: a title whose words fit keeps the capped size; '
        'text that is not a title follows the reader to 200%', (tester) async {
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => Column(
              children: [
                FitText.title('Account', style: DjlType.of(context).largeTitle),
                FitText('Recommended', style: DjlType.of(context).body),
              ],
            ),
          ),
          scale: 2,
        ),
      );
      expect(
        tester.renderObject<RenderParagraph>(find.text('Account')).textScaler,
        const TextScaler.linear(1.5),
      );
      expect(tester.widget<Text>(find.text('Recommended')).textScaler, isNull);
    });

    testWidgets('allowed: choice rows ("Recommended") and the stepper '
        '("Passengers") are set smaller rather than broken at 300%', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          Column(
            children: [
              ChoiceGroup<int>(
                options: const [
                  ChoiceOption(0, 'Recommended'),
                  ChoiceOption(1, 'Lowest price'),
                ],
                value: 0,
                onChanged: (_) {},
              ),
              DjlStepper(
                label: 'Passengers',
                value: 1,
                min: 1,
                max: 9,
                onChanged: (_) {},
                describe: (value) => '$value passenger',
              ),
            ],
          ),
          scale: 3,
          width: 320,
        ),
      );
      for (final word in ['Recommended', 'Passengers']) {
        final paragraph = tester.renderObject<RenderParagraph>(find.text(word));
        expect(splitWords(paragraph), isEmpty, reason: word);
        expect(paragraph.textScaler.scale(16), lessThan(48), reason: word);
      }
    });

    testWidgets('allowed: sheet titles ("Dates and times") cap at 150%', (
      tester,
    ) async {
      _view(tester);
      final search = CarSearchController(
        repository: FakeCarsRepository(),
        clock: _now,
      );
      addTearDown(search.dispose);
      await tester.pumpWidget(
        _app(
          _opener((context) {
            showRentalDatesSheet(context, search, pickup: true);
          }),
          scale: 2,
        ),
      );
      await _open(tester);
      final title = tester.renderObject<RenderParagraph>(
        find.text('Dates and times'),
      );
      expect(title.textScaler.scale(22), lessThanOrEqualTo(33));
      expect(splitWords(title), isEmpty);
    });

    testWidgets('allowed: the Account title at 200% is capped and whole', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) =>
                FitText.title('Account', style: DjlType.of(context).largeTitle),
          ),
          scale: 2,
          width: 200,
        ),
      );
      final title = tester.renderObject<RenderParagraph>(find.text('Account'));
      expect(title.textScaler.scale(34), lessThanOrEqualTo(51));
      expect(splitWords(title), isEmpty);
    });

    testWidgets('allowed: "Check-in" never breaks at its hyphen', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => FitText(
              keepUnitsTogether('Check-in'),
              style: DjlType.of(context).ticketLabel,
            ),
          ),
          scale: 3,
          width: 60,
        ),
      );
      final label = _paragraph(tester, keptText('Check-in'));
      expect(drawnLines(label), hasLength(1));
    });
  });

  group('F6: the Explore board city names', () {
    Widget board() => PlacesBoard(
      places: const [
        PlaceEntry(
          place: OfferPlace('Vancouver', 'British Columbia', 'Canada'),
          stays: 2,
          fromPerNightMinor: 27100,
          currency: 'USD',
          photoAsset: 'assets/images/destinations/vancouver-160.webp',
        ),
      ],
      onPlace: (_) {},
    );

    testWidgets('allowed: on Android\'s nonlinear 200% the row stacks and '
        '"Vancouver" stays whole', (tester) async {
      await tester.pumpWidget(
        _host(
          board(),
          scaler: const _AndroidNonlinear200(),
          platform: TargetPlatform.android,
        ),
      );
      final city = _paragraph(tester, find.text('Vancouver'));
      expect(splitWords(city), isEmpty);
      expect(
        tester.getTopLeft(find.text('From')).dy,
        greaterThan(tester.getBottomLeft(find.text('Vancouver')).dy),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('allowed: a city wider than its column at 300% is set '
        'smaller, never split', (tester) async {
      await tester.pumpWidget(_host(board(), scale: 3, width: 200));
      final city = _paragraph(tester, find.text('Vancouver'));
      expect(splitWords(city), isEmpty);
      expect(city.textScaler.scale(21), lessThan(63));
    });

    testWidgets('denied: at 100% the city keeps the reader\'s size beside '
        'its price', (tester) async {
      await tester.pumpWidget(_host(board()));
      expect(tester.widget<Text>(find.text('Vancouver')).textScaler, isNull);
      expect(
        (tester.getCenter(find.text('From')).dy -
                tester.getCenter(find.text('Vancouver')).dy)
            .abs(),
        lessThan(40),
      );
    });
  });

  group('F8 and decision 100: sheets with money actions unpin from 150%', () {
    Widget priceDetails() => PriceDetailsSheet(
      rows: const [
        LedgerRow('Per night', 'USD 243.00'),
        LedgerRow('Taxes', 'USD 56.00'),
      ],
      total: const LedgerTotal(
        'Stay total',
        'USD 486.00',
        caption: '2 nights · 1 guest',
      ),
      stub: PriceStub(
        lead: 'USD 486.00',
        caption: '2 nights · Feb 6 – 8',
        action: 'Review final quote',
        inFlow: true,
        sheetOpen: true,
        onAction: () {},
        onOpen: () {},
      ),
    );

    for (final platform in _platforms) {
      testWidgets('${_name(platform)} allowed: at 200% the price stub ends '
          'the sheet\'s scroll, under the total', (tester) async {
        _view(tester);
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: priceDetails(),
              ),
            ),
            scale: 2,
            platform: platform,
          ),
        );
        await tester.pumpAndSettle();
        final stub = find.byType(PriceStub);
        expect(_scrolls(stub), isTrue);
        expect(
          tester.getTopLeft(stub).dy,
          greaterThan(tester.getBottomLeft(keptText('Stay total')).dy),
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('denied: below 150% the stub stays pinned at the foot', (
      tester,
    ) async {
      _view(tester);
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: priceDetails(),
            ),
          ),
          scale: 1.3,
        ),
      );
      await tester.pumpAndSettle();
      expect(_scrolls(find.byType(PriceStub)), isFalse);
    });

    Widget cancellation() {
      final flow = CancellationFlow()..quoted(stayQuote());
      final gate = RetryGate();
      return Builder(
        builder: (context) => Material(
          child: CancellationSheet(
            flow: flow,
            trip: stayTrip(),
            gate: gate,
            onConfirm: () {},
            onKeep: () {},
            onReview: () {},
          ),
        ),
      );
    }

    for (final platform in _platforms) {
      testWidgets('${_name(platform)} allowed: at 200% Confirm cancellation '
          'and Keep booking follow the fee and the refund in the scroll', (
        tester,
      ) async {
        _view(tester);
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: cancellation(),
              ),
            ),
            scale: 2,
            platform: platform,
          ),
        );
        await tester.pumpAndSettle();
        final confirm = find.text('Confirm cancellation');
        await tester.scrollUntilVisible(
          find.text('Keep booking'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        expect(_scrolls(confirm), isTrue);
        expect(
          tester.getTopLeft(confirm).dy,
          greaterThan(
            tester.getBottomLeft(find.text('Refund to original payment')).dy,
          ),
        );
        final title = tester.renderObject<RenderParagraph>(
          find.text('Cancellation quote'),
        );
        expect(title.textScaler.scale(22), lessThanOrEqualTo(33));
        expect(linesStartingWithDot(), isEmpty);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('denied: at 100% the actions stay pinned under the quote', (
      tester,
    ) async {
      _view(tester);
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: cancellation(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_scrolls(find.text('Confirm cancellation')), isFalse);
    });
  });

  group('My Trips: the duration capsule never clips', () {
    Widget route() => const TripRoute(
      from: 'YYZ',
      to: 'BZE',
      span: '4 h 45 min',
      codes: true,
    );

    testWidgets('allowed: on a row the line is as tall as its capsule at '
        '120%', (tester) async {
      await tester.pumpWidget(_host(route(), scale: 1.2, width: 320));
      final line = tester.getRect(find.byType(RouteLine));
      final tag = tester.getRect(find.byType(RouteTag));
      expect(tag.top, greaterThanOrEqualTo(line.top - .5));
      expect(tag.bottom, lessThanOrEqualTo(line.bottom + .5));
    });

    testWidgets('allowed: Android 14\'s nonlinear 200% stacks the anchors, '
        'the capsule whole beneath the first', (tester) async {
      await tester.pumpWidget(
        _host(
          route(),
          scaler: const _AndroidNonlinear200(),
          platform: TargetPlatform.android,
          width: 320,
        ),
      );
      expect(find.byType(RouteLine), findsNothing);
      final tag = tester.getRect(find.byType(RouteTag));
      expect(tag.top, greaterThan(tester.getBottomLeft(find.text('YYZ')).dy));
      expect(splitWordsOnScreen(), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('denied: at 100% the anchors sit on one route line', (
      tester,
    ) async {
      await tester.pumpWidget(_host(route(), width: 320));
      expect(find.byType(RouteLine), findsOneWidget);
    });
  });

  group('decision 112: a stamp keeps its date and time together', () {
    const value = 'Wed, Dec 9, 2026 · 08:59 (Toronto time)';

    for (final platform in _platforms) {
      testWidgets('${_name(platform)} allowed: where the date and time fit a '
          'line they keep it and only "(Toronto time)" moves, whole; it reads '
          'the exact words', (tester) async {
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(
          _host(
            const StampRow(label: 'Quote expires', value: value),
            platform: platform,
            width: 300,
          ),
        );
        final stamp = keptText(value);
        expect(stamp, findsOneWidget);
        final lines = drawnLines(_paragraph(tester, stamp));
        expect(
          [for (final line in lines) plainText(line).trim()],
          ['Wed, Dec 9, 2026 · 08:59', '(Toronto time)'],
        );
        expect(plainText(tester.widget<Text>(stamp).data!), value);
        expect(tester.widget<Text>(stamp).semanticsLabel, value);
        expect(
          find.bySemanticsLabel(RegExp(r'^Quote expires\n.*\(Toronto time\)$')),
          findsOneWidget,
        );
        semantics.dispose();
      });

      testWidgets('${_name(platform)} allowed: at 200% no line starts with '
          'the dot, no word breaks and "(Toronto time)" stays whole', (
        tester,
      ) async {
        await tester.pumpWidget(
          _host(
            const StampRow(label: 'Quote expires', value: value),
            scale: 2,
            platform: platform,
          ),
        );
        final lines = [
          for (final line in drawnLines(_paragraph(tester, keptText(value))))
            plainText(line).trim(),
        ];
        // "(Toronto time)" is whole on one line, at the end.
        expect(lines.last, endsWith('(Toronto time)'));
        expect(
          lines.where(
            (line) => line.contains('(Toronto') != line.contains('time)'),
          ),
          isEmpty,
        );
        expect(lines.where((line) => line.startsWith('\u00B7')), isEmpty);
        expect(linesStartingWithDot(), isEmpty);
        expect(splitWordsOnScreen(), isEmpty);
      });
    }

    test('allowed: where the line fits, every space of the date and time is '
        'bound and only the space before the place breaks', () {
      final drawn = keepStampTogether(
        value,
        style: const TextStyle(fontSize: 10),
        width: 10000,
      );
      expect(
        drawn,
        'Wed,\u00A0Dec\u00A09,\u00A02026\u00A0·\u00A008:59 '
        '(Toronto\u00A0time)',
      );
      expect(plainText(drawn), value);
    });

    test('denied: where the date and time cannot keep one line, they break '
        'only after the separator\'s dot, never before it', () {
      const style = TextStyle(fontSize: 10);
      final head = WordFit.widestWord(
        keepUnitsTogether('Wed, Dec 9, 2026 · 08:59'),
        style,
      );
      final drawn = keepStampTogether(value, style: style, width: head + 1);
      expect(
        drawn,
        'Wed,\u00A0Dec\u00A09,\u00A02026\u00A0· 08:59 '
        '(Toronto\u00A0time)',
      );
      expect(plainText(drawn), value);
      expect(drawn, isNot(contains(' ·')));
    });
  });

  group('F16 and decision 107: the route arrow is the glyph', () {
    for (final platform in _platforms) {
      testWidgets('${_name(platform)} allowed: "YYZ → BZE" draws the '
          'stroke-rounded arrow between word joiners, sized to the cap '
          'height and centred on the codes; the stub reads its own label', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(
          _host(
            const SearchStub(
              title: 'YYZ → BZE',
              subtitle: 'Sat, Jan 9 · 1 passenger',
              semanticLabel: 'Edit search: YYZ to BZE, Sat, Jan 9, 1 passenger',
            ),
            platform: platform,
          ),
        );
        final line = routeText('YYZ → BZE');
        expect(line, findsOneWidget);
        // The codes and their arrow are one unit of the line: its paragraph
        // holds one placeholder, whose own single line reads "YYZ", the
        // glyph, "BZE".
        final paragraphs = find.descendant(
          of: line,
          matching: find.byType(RichText),
        );
        expect(
          tester
              .renderObject<RenderParagraph>(paragraphs.first)
              .text
              .toPlainText(),
          '\uFFFC',
        );
        final unit = tester.renderObject<RenderParagraph>(paragraphs.last);
        expect(unit.text.toPlainText(), 'YYZ\uFFFCBZE');
        expect(findTravelIcon(TravelIcons.routeArrow), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            'Edit search: YYZ to BZE, Sat, Jan 9, 1 passenger',
          ),
          findsOneWidget,
        );
        // Sized to the cap height and sitting on the codes' baseline, so it
        // is centred on their capitals.
        final arrow = tester.getRect(find.byType(RouteArrow));
        expect(
          arrow.height,
          closeTo(DjlType.compactSize(16) * RouteText.capHeightEm, .5),
        );
        final baseline =
            tester.getRect(paragraphs.last).top +
            unit.computeDistanceToActualBaseline(TextBaseline.alphabetic);
        expect(arrow.bottom, closeTo(baseline, 1));
        // No U+2192 character is drawn anywhere.
        for (final p in paragraphsOnScreen()) {
          expect(p.text.toPlainText(), isNot(contains('→')));
        }
        semantics.dispose();
      });
    }

    testWidgets('allowed: on its own the glyph reads "to"; the line reads '
        '"YYZ to BZE"', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) =>
                RouteText('YYZ → BZE', style: DjlType.of(context).label),
          ),
        ),
      );
      expect(find.bySemanticsLabel('YYZ to BZE'), findsOneWidget);
      expect(
        tester
            .widget<Semantics>(
              find
                  .descendant(
                    of: find.byType(RouteArrow),
                    matching: find.byType(Semantics),
                  )
                  .first,
            )
            .properties
            .label,
        'to',
      );
      expect(
        spokenRoute('Fri, Jan 8, 10:00 → Mon, Jan 11, 10:00'),
        'Fri, Jan 8, 10:00 to Mon, Jan 11, 10:00',
      );
      semantics.dispose();
    });

    testWidgets('allowed: a pick-up to drop-off line may break after the '
        'arrow, never before it; denied: two codes never part', (tester) async {
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => Column(
              children: [
                RouteText(
                  keepUnitsTogether('Fri, Jan 8, 10:00 → Mon, Jan 11, 10:00'),
                  style: DjlType.of(context).caption,
                ),
                RouteText(
                  keepUnitsTogether('YYZ → BZE'),
                  style: DjlType.of(context).caption,
                ),
              ],
            ),
          ),
          scale: 2,
          width: 200,
        ),
      );
      final times = drawnLines(
        _paragraph(tester, routeText('Fri, Jan 8, 10:00 → Mon, Jan 11, 10:00')),
      );
      // The pick-up time and its arrow are one unit (U+FFFC): it ends its
      // line and the drop-off starts the next; no line starts with the
      // arrow.
      expect(times.length, greaterThan(1));
      final unit = times.indexWhere((line) => line.contains('\uFFFC'));
      expect(unit, greaterThanOrEqualTo(0));
      expect(
        times[unit].replaceAll('\u200B', '').trimRight().endsWith('\uFFFC'),
        isTrue,
      );
      expect(times[unit + 1], startsWith('Mon,'));
      final route = tester.renderObject<RenderParagraph>(
        find
            .descendant(
              of: routeText('Fri, Jan 8, 10:00 → Mon, Jan 11, 10:00'),
              matching: find.byType(RichText),
            )
            .last,
      );
      expect(route.text.toPlainText(), '10:00\uFFFC');
      expect(
        drawnLines(_paragraph(tester, routeText('YYZ → BZE'))),
        hasLength(1),
      );
    });

    testWidgets('denied: a stub line with no arrow stays a plain Text', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const SearchStub(title: 'Toronto', subtitle: 'Sat, Feb 6 · 1 guest'),
        ),
      );
      expect(find.byType(RouteText), findsNothing);
      expect(find.text('Toronto'), findsOneWidget);
    });
  });
}

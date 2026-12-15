// Round 4 independent review: defects found after the four lanes were
// merged, each with a test that fails if the defect comes back.
//
// * Decision 112: a server sentence drawn through keepParenthesesWhole (the
//   cancellation tier line and block, a booking line's value, a timeline
//   step, a stamp without a width) broke before the " · " separator, so a
//   line started with the dot (components/android/quote_150.png: "Free
//   until Fri, Feb 5, 2027" / "· 10:00 (Toronto time)"; also at 100% in
//   p3/ios/trip_sections.png and at 130% in components/android/money_130).
// * Decisions 93 and 95: the counter-hours sentence on the Cars ticket and
//   in the dates and times sheet split "(Toronto" / "time)." at 200%
//   (r4/text/android/car_dates_200.png) and "07:00–" / "23:00." at 120% on
//   iOS (r4/results/ios/cars_ticket_120.png).
import 'package:djl_travel/app/travel_app.dart' show travelAppTheme;
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/cars/domain/rental_counters.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/shared/widgets/travel_widgets.dart' show BookingLine;
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/drivers/car_search_driver.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/text_scan.dart';
import 'cars/car_catalog.dart';

const _platforms = [TargetPlatform.iOS, TargetPlatform.android];

String _name(TargetPlatform platform) =>
    platform == TargetPlatform.iOS ? 'iOS' : 'Android';

/// [child] on a page in a column [width] wide, at [scale] text.
Widget _host(
  Widget child, {
  required double width,
  required double scale,
  required TargetPlatform platform,
}) => MaterialApp(
  theme: travelAppTheme(platform: platform),
  builder: (context, page) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: page!,
  ),
  home: Scaffold(
    body: SingleChildScrollView(
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: width, child: child),
      ),
    ),
  ),
);

/// The column widths swept, from a narrow card column to a tablet pane.
final _widths = [for (var width = 150.0; width <= 430; width += 4) width];

const _scales = [1.0, 1.3, 1.5, 1.75, 2.0];

/// Pumps [build] at every swept width and text size and returns the drawn
/// lines that start with the separator's dot, with where they were seen.
Future<List<String>> _sweep(
  WidgetTester tester,
  Widget Function() build, {
  required TargetPlatform platform,
}) async {
  final found = <String>[];
  for (final scale in _scales) {
    for (final width in _widths) {
      await tester.pumpWidget(
        _host(build(), width: width, scale: scale, platform: platform),
      );
      for (final line in linesStartingWithDot()) {
        found.add('$line at ${width.round()} pt, ${(scale * 100).round()}%');
      }
    }
  }
  return found;
}

void main() {
  setUpAll(loadBrandFonts);

  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.single;
    view.devicePixelRatio = 1;
    view.physicalSize = const Size(480, 2400);
  });

  tearDown(
    () => TestWidgetsFlutterBinding.instance.platformDispatcher.views.single
        .reset(),
  );

  group('decision 112: a sentence kept by keepParenthesesWhole never starts '
      'a line with the dot', () {
    const tier = 'Free until Fri, Feb 5, 2027 · 10:00 (Toronto time)';
    const fee = 'USD 25.00 fee until Fri, Feb 5, 2027 · 15:00';
    const booked = 'Free until Thu, Jan 7, 2027 · 15:00 (Toronto time)';

    test('the dot is held to the word before it; the drawing differs only '
        'by no-break spaces and reads as the exact words', () {
      final drawn = keepParenthesesWhole(tier);
      expect(drawn, contains('2027\u00A0· 10:00'));
      expect(drawn, endsWith('(Toronto\u00A0time)'));
      expect(drawn.replaceAll('\u00A0', ' '), tier);
      expect(plainText(drawn), tier);
      // Text with no separator and no place is unchanged.
      expect(
        keepParenthesesWhole('Nonrefundable once booked.'),
        'Nonrefundable once booked.',
      );
    });

    for (final platform in _platforms) {
      testWidgets('${_name(platform)} allowed: the tier block, the tier line '
          'and a booking line never start a line with " · " at any width '
          'from 150 to 430 pt and any size from 100% to 200%', (tester) async {
        final found = await _sweep(
          tester,
          () => const Column(
            children: [
              TierBlock(tier, tier: TierTone.free, label: 'Cancellation'),
              TierLine(fee, tier: TierTone.fee),
              BookingLine('Cancellation', booked),
            ],
          ),
          platform: platform,
        );
        expect(found, isEmpty);
      });
    }

    testWidgets('allowed: they still read as the exact sentences', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          const Column(
            children: [
              TierLine(fee, tier: TierTone.fee),
              BookingLine('Cancellation', booked),
            ],
          ),
          width: 220,
          scale: 2,
          platform: TargetPlatform.android,
        ),
      );
      expect(keptText(fee), findsOneWidget);
      expect(keptText(booked), findsOneWidget);
      expect(tester.widget<Text>(keptText(fee)).semanticsLabel, fee);
      expect(tester.widget<Text>(keptText(booked)).semanticsLabel, booked);
      expect(find.bySemanticsLabel(fee), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('denied: the same sentence drawn as plain text does start a '
        'line with the dot at some width, so the sweep would see the defect', (
      tester,
    ) async {
      final found = await _sweep(
        tester,
        () => Builder(
          builder: (context) => Text(
            tier,
            style: DjlType.of(context).geist(15, 540, height: 1.35),
          ),
        ),
        platform: TargetPlatform.android,
      );
      expect(found, isNotEmpty);
    });
  });

  group('decisions 93 and 95: the counter-hours sentence keeps "(Toronto '
      'time)" and "07:00–23:00" whole', () {
    final sentence = counterHoursSentence(rentalLocations.first);

    /// The paragraph drawing the counter-hours sentence.
    RenderParagraph hoursParagraph(WidgetTester tester) =>
        tester.renderObject<RenderParagraph>(
          find.descendant(
            of: keptText(sentence),
            matching: find.byType(RichText),
          ),
        );

    /// The drawn lines of [paragraph] that cut the place or the hours.
    List<String> cuts(RenderParagraph paragraph) => [
      for (final line in drawnLines(paragraph))
        if (line.contains('(Toronto') != line.contains('time).') ||
            line.trimRight().endsWith('–') ||
            line.trimRight().endsWith('–\u2060'))
          line,
    ];

    test('drawn through keepParenthesesWhole it reads as the exact words', () {
      final drawn = keepParenthesesWhole(sentence);
      expect(drawn, contains('(Toronto\u00A0time)'));
      expect(drawn, contains('07:00–\u206023:00.'));
      expect(plainText(drawn), sentence);
    });

    for (final platform in _platforms) {
      testWidgets('${_name(platform)} allowed: at any width from 300 to 430 '
          'pt and any size from 100% to 200% no line cuts the place or the '
          'hours range', (tester) async {
        for (final scale in _scales) {
          for (var width = 300.0; width <= 430; width += 2) {
            await tester.pumpWidget(
              _host(
                Builder(
                  builder: (context) => Text(
                    keepParenthesesWhole(sentence),
                    semanticsLabel: sentence,
                    style: DjlType.of(context).caption,
                  ),
                ),
                width: width,
                scale: scale,
                platform: platform,
              ),
            );
            expect(
              cuts(hoursParagraph(tester)),
              isEmpty,
              reason: '${width.round()} pt at ${(scale * 100).round()}%',
            );
          }
        }
      });
    }

    testWidgets('denied: drawn as plain text the same sentence is cut at '
        'some width, so the sweep would see the defect', (tester) async {
      var cut = false;
      for (final scale in _scales) {
        for (var width = 300.0; width <= 430 && !cut; width += 2) {
          await tester.pumpWidget(
            _host(
              Builder(
                builder: (context) =>
                    Text(sentence, style: DjlType.of(context).caption),
              ),
              width: width,
              scale: scale,
              platform: TargetPlatform.android,
            ),
          );
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.text(sentence),
              matching: find.byType(RichText),
            ),
          );
          cut = cuts(paragraph).isNotEmpty;
        }
      }
      expect(cut, isTrue);
    });

    Future<AppServices> pumpCars(
      WidgetTester tester, {
      required TargetPlatform platform,
      required double scale,
      Size size = const Size(402, 2400),
    }) async {
      final view = tester.view;
      view.devicePixelRatio = 1;
      view.physicalSize = size;
      final cars = FakeCarsRepository((_) async => carCatalog);
      final services = testServices(
        await testSession(),
        cars: cars,
        today: carsNow,
      );
      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(
            theme: travelAppTheme(platform: platform),
            builder: (context, page) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: page!,
            ),
            home: Scaffold(
              body: CarsPage(repository: cars, clock: services.clock),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return services;
    }

    testWidgets('iOS at 120%: the Cars ticket keeps "07:00–23:00" on one '
        'line and reads the exact sentence', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpCars(tester, platform: TargetPlatform.iOS, scale: 1.2);
      expect(keptText(sentence), findsOneWidget);
      expect(cuts(hoursParagraph(tester)), isEmpty);
      expect(splitWords(hoursParagraph(tester)), isEmpty);
      expect(tester.widget<Text>(keptText(sentence)).semanticsLabel, sentence);
      expect(find.bySemanticsLabel(sentence), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('Android at 200%: the dates and times sheet keeps "(Toronto '
        'time)" whole on one line', (tester) async {
      await pumpCars(
        tester,
        platform: TargetPlatform.android,
        scale: 2,
        size: const Size(411, 914),
      );
      await carSearch.openDates(tester, 'Pick-up date');
      expect(find.byType(RentalDatesSheet), findsOneWidget);
      final hours = find.descendant(
        of: find.byType(RentalDatesSheet),
        matching: keptText(sentence),
      );
      await tester.scrollUntilVisible(
        hours,
        -300,
        scrollable: find
            .descendant(
              of: find.byType(RentalDatesSheet),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: hours, matching: find.byType(RichText)),
      );
      expect(cuts(paragraph), isEmpty);
      expect(splitWords(paragraph), isEmpty);
      expect(tester.takeException(), isNull);
    });
  });
}

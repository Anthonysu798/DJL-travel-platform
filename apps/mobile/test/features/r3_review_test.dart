// R3 review: what screen readers are given where the round draws words kept
// together (PM decisions 91, 93 and 95). No-break spaces (U+00A0) and word
// joiners (U+2060) are drawing devices only: every spoken label, value, hint
// and tooltip on every screen the booking journeys pass through stays the
// plain sentence.
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_details.dart';
import 'package:djl_travel/features/flights/presentation/pages/fare_details_page.dart';
import 'package:djl_travel/features/hotels/presentation/widgets/hotel_kind_view.dart';
import 'package:djl_travel/ui/shell/shell.dart' show StatusBarEdge;
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/booking_journey.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';

/// Every spoken string on screen that carries a drawing device, with where
/// it was found.
Set<String> _drawnSpacing(SemanticsNode root) {
  final found = <String>{};
  bool visit(SemanticsNode node) {
    final data = node.getSemanticsData();
    for (final (kind, text) in [
      ('label', data.label),
      ('value', data.value),
      ('hint', data.hint),
      ('tooltip', data.tooltip),
      ('increased', data.increasedValue),
      ('decreased', data.decreasedValue),
      for (final action in data.customSemanticsActionIds ?? const <int>[])
        ('action', CustomSemanticsAction.getAction(action)?.label ?? ''),
    ]) {
      if (text.contains('\u00A0') || text.contains('\u2060')) {
        found.add('$kind: ${text.replaceAll('\u00A0', '<nbsp>')}');
      }
    }
    node.visitChildren(visit);
    return true;
  }

  visit(root);
  return found;
}

/// Watches every semantics update from now on and collects what
/// [_drawnSpacing] finds in it.
Set<String> _watch(WidgetTester tester) {
  final found = <String>{};
  final owner = tester.binding.renderViews.first.owner!.semanticsOwner!;
  void check() {
    final root = owner.rootSemanticsNode;
    if (root != null) found.addAll(_drawnSpacing(root));
  }

  owner.addListener(check);
  addTearDown(() => owner.removeListener(check));
  return found;
}

void main() {
  void tall(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 2400);
    addTearDown(tester.view.reset);
  }

  group('drawn spacing never reaches screen readers', () {
    testWidgets('allowed: the hotel and flight journeys read plain sentences '
        'on every screen they pass through', (tester) async {
      tall(tester);
      final semantics = tester.ensureSemantics();
      final found = _watch(tester);
      await runBookingJourney(tester);
      expect(found, isEmpty);
      semantics.dispose();
    });

    testWidgets('allowed: the car journey reads plain sentences on every '
        'screen it passes through', (tester) async {
      tall(tester);
      final semantics = tester.ensureSemantics();
      final found = _watch(tester);
      await runCarJourney(tester);
      expect(found, isEmpty);
      semantics.dispose();
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('allowed: each kind\'s detail page and price details sheet '
          'read plain sentences at ${(scale * 100).round()}%', (tester) async {
        tester.view.devicePixelRatio = 1;
        // Tall enough that the stub unpinned at 200% is built.
        tester.view.physicalSize = const Size(402, 9000);
        addTearDown(tester.view.reset);
        final semantics = tester.ensureSemantics();
        final found = _watch(tester);
        for (final (page, caption) in [
          (hotelOfferDetails(hotelOffer), '2 nights · Feb 6 – 8'),
          (const FareDetailsPage(offer: flightOffer), 'One way · 1 passenger'),
          (CarOfferDetails(offer: carOffer), carPriceStubCaption(carOffer)!),
        ]) {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(
            TestApp(
              services: testServices(await testSession()),
              home: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: page,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final facts = find.descendant(
            of: priceStub(),
            matching: keptText(caption),
          );
          await tester.ensureVisible(facts);
          await tester.pumpAndSettle();
          await tester.tap(facts);
          await tester.pumpAndSettle();
          expect(find.byType(PriceDetailsSheet), findsOneWidget);
        }
        expect(found, isEmpty);
        semantics.dispose();
      });
    }

    testWidgets('denied: a kept caption drawn without its plain label is '
        'caught (the check sees the drawing devices)', (tester) async {
      final semantics = tester.ensureSemantics();
      final found = _watch(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Text(keepUnitsTogether('2 nights · Jan 8 – 10')),
          ),
        ),
      );
      expect(found, isNotEmpty);
      semantics.dispose();
    });
  });

  group('units kept together where R3 left them free', () {
    /// A host for one component at [scale] text in [width] points.
    Widget host(Widget child, {double scale = 1, double width = 402}) =>
        MaterialApp(
          theme: travelAppTheme(platform: TargetPlatform.iOS),
          builder: (context, page) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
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

    /// The line of the character at [offset] in the paragraph of [text].
    int lineOf(WidgetTester tester, Finder text, int offset) {
      final paragraph = tester.renderObject<RenderParagraph>(
        find
            .descendant(
              of: text,
              matching: find.byType(RichText),
              matchRoot: true,
            )
            .first,
      );
      final box = paragraph
          .getBoxesForSelection(
            TextSelection(baseOffset: offset, extentOffset: offset + 1),
          )
          .first;
      return (box.top / paragraph.preferredLineHeight).floor();
    }

    /// Whether [first] and [second] (substrings of the drawn text of
    /// [finder]) start on the same line.
    bool together(
      WidgetTester tester,
      Finder finder,
      String first,
      String second,
    ) {
      final drawn = switch (tester.widget(finder)) {
        Text(:final data?) => data,
        _ => throw StateError('not a Text'),
      };
      final a = drawn.indexOf(first);
      final b = drawn.indexOf(second, a + first.length);
      expect(a, isNot(-1), reason: first);
      expect(b, isNot(-1), reason: second);
      return lineOf(tester, finder, a) == lineOf(tester, finder, b);
    }

    test('allowed: a short hyphenated word is joined at its hyphen; denied: '
        'a long hyphenated name keeps its hyphens as break points', () {
      expect(
        keepUnitsTogether('Pick-up 10:00 · Drop-off 10:00'),
        'Pick-⁠up 10:00 · Drop-⁠off 10:00',
      );
      expect(
        plainText(keepUnitsTogether('Pick-up 10:00 · Drop-off 10:00')),
        'Pick-up 10:00 · Drop-off 10:00',
      );
      expect(
        keepUnitsTogether('Saint-Jean-sur-Richelieu · 1 guest'),
        'Saint-Jean-sur-Richelieu · 1 guest',
      );
    });

    const tripLine = 'Pick-up 10:00 · Drop-off 10:00';

    /// The paragraph that draws [finder].
    RenderParagraph paragraphOf(WidgetTester tester, Finder finder) =>
        tester.renderObject<RenderParagraph>(
          find
              .descendant(
                of: finder,
                matching: find.byType(RichText),
                matchRoot: true,
              )
              .first,
        );

    testWidgets('allowed: a trip stub line keeps "Drop-off 10:00" whole at '
        '200%, breaking at its dot; denied: bound without the join, the same '
        'paragraph leaves "Drop-" behind', (tester) async {
      // 680 pt holds "Pick-up 10:00 · Drop-" on one line of the card's
      // paragraph in the test font, but not the whole line.
      await tester.pumpWidget(
        host(
          const TripStubCard(
            title: 'Compact · Toyota Corolla',
            status: SizedBox(),
            semanticLabel: 'Trip',
            detail: tripLine,
            total: 'USD 132.21',
          ),
          scale: 2,
          width: 680,
        ),
      );
      final line = keptText(tripLine);
      expect(together(tester, line, 'Drop', 'off'), isTrue);
      expect(together(tester, line, 'Drop', '10:00'), isTrue);
      expect(together(tester, line, '10:00', 'Drop'), isFalse);
      final drawn = paragraphOf(tester, line);
      final width = drawn.constraints.maxWidth;
      final style = drawn.text.style;
      // Denied: the units bound but the hyphen free (as R3 drew it).
      final unjoined = keepUnitsTogether(tripLine).replaceAll('\u2060', '');
      await tester.pumpWidget(
        host(
          SizedBox(
            width: width,
            child: Text(unjoined, style: style),
          ),
          scale: 2,
          width: 640,
        ),
      );
      final plain = find.text(unjoined);
      final text = tester.widget<Text>(plain).data!;
      final drop = text.indexOf('Drop');
      expect(
        lineOf(tester, plain, drop),
        isNot(lineOf(tester, plain, text.indexOf('off', drop))),
      );
    });

    const subtitle = 'Lake View King · 1 guest';
    for (final (name, kept) in [('quote', true), ('plain', false)]) {
      testWidgets(
        '${kept ? 'allowed' : 'denied'}: "$subtitle" under a $name title at '
        '200% ${kept ? 'keeps "1 guest" whole and reads the plain words' : 'splits "1" from "guest"'}',
        (tester) async {
          final semantics = tester.ensureSemantics();
          await tester.pumpWidget(
            host(
              switch (name) {
                'quote' => const QuoteDocument(
                  title: 'The Harbourfront',
                  subtitle: subtitle,
                  state: QuoteState.requesting,
                ),
                _ => const Text(subtitle),
              },
              scale: 2,
              width: 300,
            ),
          );
          final line = kept ? keptText(subtitle) : find.text(subtitle);
          expect(line, findsOneWidget);
          expect(together(tester, line, '1', 'guest'), kept);
          if (kept) {
            expect(find.bySemanticsLabel(subtitle), findsOneWidget);
          }
          semantics.dispose();
        },
      );
    }

    testWidgets('allowed: a stay card\'s room line never splits a date at '
        '200%; denied: the plain line does', (tester) async {
      const room = 'Queen Room · Sat, Feb 6 – Mon, Feb 8';
      await tester.pumpWidget(
        host(
          const StayStubCard(
            name: 'Hôtel Rive Gauche',
            place: 'Québec City',
            roomLine: room,
            stubLabel: 'Stay total · 2 nights',
            total: 'USD 318.00',
            semanticLabel: 'Stay',
          ),
          scale: 2,
          // A line of the card's paragraph holds "Queen Room · Sat, Feb" in
          // the test font, but not "6" after it.
          width: 680,
        ),
      );
      final line = keptText(room);
      expect(together(tester, line, 'Feb', '6'), isTrue);
      expect(together(tester, line, 'Mon', '8'), isTrue);
      final drawn = paragraphOf(tester, line);
      await tester.pumpWidget(
        host(
          SizedBox(
            width: drawn.constraints.maxWidth,
            child: Text(room, style: drawn.text.style),
          ),
          scale: 2,
          width: 640,
        ),
      );
      final plain = find.text(room);
      expect(
        together(tester, plain, 'Feb', '6') &&
            together(tester, plain, 'Mon', '8'),
        isFalse,
      );
    });
  });

  group('ReserveRoom and HoldRoom answer dry layout as they lay out', () {
    testWidgets('allowed: the reserve\'s height, and the held room; denied: '
        'no reserve and nothing held give the child\'s height', (tester) async {
      Widget box({Widget? reserve, bool hold = false, double child = 40}) =>
          Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 200,
                child: HoldRoom(
                  hold: hold,
                  child: ReserveRoom(
                    reserve: reserve,
                    child: SizedBox(height: child),
                  ),
                ),
              ),
            ),
          );
      const width = BoxConstraints.tightFor(width: 200);
      Size dry<T extends RenderBox>() => tester
          .renderObject<T>(
            find.byType(T == RenderReserveRoom ? ReserveRoom : HoldRoom),
          )
          .getDryLayout(width);
      await tester.pumpWidget(box(reserve: const SizedBox(height: 90)));
      expect(dry<RenderReserveRoom>().height, 90);
      expect(tester.getSize(find.byType(ReserveRoom)).height, 90);
      // Held, with the reserve gone and a shorter child: the room stays.
      await tester.pumpWidget(box(hold: true, child: 20));
      expect(tester.getSize(find.byType(HoldRoom)).height, 90);
      expect(dry<RenderHoldRoom>().height, 90);
      expect(dry<RenderReserveRoom>().height, 20);
      // Denied: a fresh box, never laid out free, holds nothing.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(box(hold: true, child: 20));
      expect(dry<RenderHoldRoom>().height, 20);
    });
  });

  group('a deadline passing on an open detail page (PM decision 92)', () {
    const deadline = '2027-02-05T15:00:00.000Z';
    final tenBefore = DateTime.parse(
      deadline,
    ).subtract(const Duration(minutes: 10)).toLocal();
    final car = carOfferWith(
      details: {
        ...carDetails(),
        'cancellation': {
          'tier': 'free',
          'feeMinor': 0,
          'deadlineAt': deadline,
          'lateFeeMinor': 1500,
        },
      },
    );
    const endedCar =
        'Free cancellation ended at Fri, Feb 5, 2027 · 10:00 (Toronto time).';

    /// How many semantics nodes have a label containing [words].
    int spokenCount(WidgetTester tester, String words) {
      var count = 0;
      bool visit(SemanticsNode node) {
        if (node.label.contains(words)) count++;
        node.visitChildren(visit);
        return true;
      }

      visit(
        tester
            .binding
            .renderViews
            .first
            .owner!
            .semanticsOwner!
            .rootSemanticsNode!,
      );
      return count;
    }

    Future<void> pumpCar(WidgetTester tester, DateTime today) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 5200);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession(), today: today),
          home: CarOfferDetails(offer: car),
        ),
      );
      await tester.pump();
    }

    testWidgets('allowed: on the vehicle detail the timeline swaps its step '
        'in place and nothing after it moves', (tester) async {
      await pumpCar(tester, tenBefore);
      expect(keptText(endedCar), findsNothing);
      final price = tester.getTopLeft(find.text('Price details')).dy;
      await tester.pump(const Duration(minutes: 10));
      expect(keptText(endedCar), findsOneWidget);
      expect(tester.getTopLeft(find.text('Price details')).dy, price);
    });

    testWidgets('denied: a vehicle detail opened after the deadline keeps '
        'no room for a reading it never showed', (tester) async {
      await pumpCar(tester, tenBefore.add(const Duration(minutes: 20)));
      expect(keptText(endedCar), findsOneWidget);
      final hold = find.ancestor(
        of: keptText(endedCar),
        matching: find.byType(HoldRoom),
      );
      final reserve = find.descendant(
        of: hold,
        matching: find.byType(ReserveRoom),
      );
      expect(tester.getSize(hold).height, tester.getSize(reserve).height);
      expect(
        tester.renderObject<RenderReserveRoom>(reserve).childCount,
        1,
        reason: 'no reserve after the deadline',
      );
    });

    testWidgets('allowed: before the deadline the reserved reading is laid '
        'out but never found on stage nor read; denied: it is not spoken '
        'until the deadline passes', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpCar(tester, tenBefore);
      // The reserve is built (found off stage) and takes room ...
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              plainText(widget.data ?? widget.textSpan?.toPlainText() ?? '') ==
                  endedCar,
          skipOffstage: false,
        ),
        findsOneWidget,
      );
      // ... but is neither on stage nor in the semantics tree (walked
      // node by node: the reserve is off stage for finders too).
      expect(keptText(endedCar), findsNothing);
      expect(spokenCount(tester, 'Free cancellation ended'), 0);
      expect(spokenCount(tester, 'Until Fri, Feb 5, 2027'), 1);
      await tester.pump(const Duration(minutes: 10));
      expect(spokenCount(tester, 'Free cancellation ended'), 1);
      semantics.dispose();
    });
  });

  group('DatedRoute never cuts its span capsule', () {
    testWidgets('allowed: at every width, side by side only while the whole '
        'capsule fits on the line; denied: stacked once it would not', (
      tester,
    ) async {
      const route = DatedRoute(
        from: RouteAnchor(label: 'Check-in', value: '15:00', detail: 'Fri'),
        to: RouteAnchor(label: 'Check-out', value: '11:00', detail: 'Sun'),
        span: '2 nights · 1 guest',
      );
      var sideBySide = 0;
      var stacked = 0;
      // Every width from where the ends stack to where all of it fits, in
      // the test font: the window where the capsule's own padding decides.
      for (var width = 360.0; width <= 820; width += 2) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: width, child: route),
            ),
          ),
        );
        final tag = tester.renderObject<RenderBox>(find.byType(RouteTag));
        if (find.byType(RouteLine).evaluate().isEmpty) {
          stacked++;
          continue;
        }
        sideBySide++;
        expect(
          tag.size.width,
          greaterThanOrEqualTo(tag.getMaxIntrinsicWidth(double.infinity) - .5),
          reason: 'the capsule is squeezed at $width',
        );
        expect(
          tag.size.height,
          lessThanOrEqualTo(tag.getMinIntrinsicHeight(double.infinity) + .5),
          reason: 'the capsule wraps at $width',
        );
      }
      expect(sideBySide, greaterThan(0));
      expect(stacked, greaterThan(0));
    });
  });

  group('reduced motion holds on the round\'s surfaces', () {
    Widget edge({required bool visible, required bool reduced}) => MediaQuery(
      data: MediaQueryData(
        padding: const EdgeInsets.only(top: 62),
        disableAnimations: reduced,
      ),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topCenter,
          child: StatusBarEdge(visible: visible),
        ),
      ),
    );
    double opacity(WidgetTester tester) => tester
        .widget<FadeTransition>(
          find.descendant(
            of: find.byType(StatusBarEdge),
            matching: find.byType(FadeTransition),
          ),
        )
        .opacity
        .value;

    testWidgets('allowed: under reduced motion the status bar edge appears at '
        'once; denied: otherwise it eases in over 150 ms', (tester) async {
      await tester.pumpWidget(edge(visible: false, reduced: true));
      await tester.pumpWidget(edge(visible: true, reduced: true));
      await tester.pump();
      expect(opacity(tester), 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(edge(visible: false, reduced: false));
      await tester.pumpWidget(edge(visible: true, reduced: false));
      await tester.pump(const Duration(milliseconds: 50));
      expect(opacity(tester), allOf(greaterThan(0), lessThan(1)));
      await tester.pump(const Duration(milliseconds: 150));
      expect(opacity(tester), 1);
    });

    testWidgets('allowed: the stay panel\'s route line is still under reduced '
        'motion; nothing on the detail keeps animating', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 2600);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession()),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: hotelOfferDetails(hotelOffer),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(HotelStayPanel),
          matching: find.byType(TweenAnimationBuilder<double>),
        ),
        findsNothing,
      );
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });
}

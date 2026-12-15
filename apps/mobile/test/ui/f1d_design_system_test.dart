// F1d, the last design-system round: allowed and denied outcomes for every
// item in the F1d list (component behaviour, semantics and the layout
// rules the screen packages adopt next). The look is pinned by the goldens.
import 'dart:async';
import 'dart:io';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/retry_gate.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/core/travel_theme.dart';
import 'package:djl_travel/features/account/presentation/widgets/form_sheet_route.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_kind_view.dart';
import 'package:djl_travel/features/hotels/presentation/widgets/hotel_kind_view.dart';
import 'package:djl_travel/shared/offer_kinds/offer_kind_view.dart';
import 'package:djl_travel/shared/widgets/filter_refresh.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:djl_travel/shared/widgets/travel_widgets.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';

import '../goldens/harness.dart' as harness;
import '../support/fakes.dart';
import '../support/finders.dart' show keptText, tab;
import '../support/fixtures.dart';
import '../support/icons.dart';

Widget host(
  Widget child, {
  TargetPlatform platform = TargetPlatform.android,
  bool reduce = false,
  double scale = 1,
  double width = 402,
  bool scroll = true,
}) => MaterialApp(
  theme: TravelTheme.light(platform: platform),
  builder: (context, page) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(disableAnimations: reduce, textScaler: TextScaler.linear(scale)),
    child: page!,
  ),
  home: Scaffold(
    body: scroll
        ? SingleChildScrollView(
            child: Center(
              child: SizedBox(width: width, child: child),
            ),
          )
        : Center(
            child: SizedBox(width: width, child: child),
          ),
  ),
);

void tall(WidgetTester tester, {Size size = const Size(1200, 6000)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// A phone-sized view (402 by 874).
void phone(WidgetTester tester) => tall(tester, size: const Size(402, 874));

const _freeDeadline = '2027-02-05T15:00:00.000Z';

/// A bookable stay whose server tier is free until [_freeDeadline].
Offer _freeStay({List<String> capabilities = const ['book', 'cancel']}) =>
    Offer(
      id: 'stay-free',
      kind: 'hotel',
      title: hotelOffer.title,
      subtitle: hotelOffer.subtitle,
      currency: 'USD',
      totalMinor: hotelOffer.totalMinor,
      baseMinor: hotelOffer.baseMinor,
      taxMinor: hotelOffer.taxMinor,
      propertyFeeMinor: 0,
      unitMinor: hotelOffer.unitMinor,
      terms: hotelOffer.terms,
      capabilities: capabilities,
      details: {
        ...hotelOffer.details,
        'cancellation': {
          'tier': 'free',
          'feeMinor': 0,
          'deadlineAt': _freeDeadline,
          'lateFeeMinor': 1500,
        },
      },
    );

/// A hotel view that adopts every detail hook.
class _HookedStayView extends HotelKindView {
  const _HookedStayView();

  static const leadKey = ValueKey('lead');
  static const heroKey = ValueKey('hero');

  @override
  Widget? offerHero(BuildContext context, Offer offer) => const ColoredBox(
    key: heroKey,
    color: DjlColor.desk,
    child: SizedBox.expand(),
  );

  @override
  List<Widget> offerLead(BuildContext context, Offer offer) => const [
    Text('Waterfront', key: leadKey),
  ];

  @override
  Widget? offerCancellationTimeline(
    BuildContext context,
    Offer offer,
    DateTime now,
  ) => const CancellationTimeline(
    live: false,
    steps: [
      TimelineStep(when: 'When you book', what: 'USD 316.00 online'),
      TimelineStep(
        when: 'Cancelling now',
        what: 'Free until Fri, Feb 5',
        tier: TierTone.free,
        current: true,
      ),
    ],
  );
}

/// The car view with its sheet-only tier hook adopted.
class _CarWithSheetTier extends CarKindView {
  const _CarWithSheetTier();

  @override
  Widget? priceDetailsTier(Offer offer, DateTime now) =>
      const TierBlock('Free until Fri, Feb 5', tier: TierTone.free);
}

Future<void> _details(
  WidgetTester tester,
  Widget page, {
  TargetPlatform platform = TargetPlatform.android,
}) async {
  phone(tester);
  final services = testServices(await testSession(signedInAs: 'traveler_A'));
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    TestApp(services: services, platform: platform, home: page),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  // Every test here measures real Geist, as the device does.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadGeist();
  });

  group('1, 26: offer details', () {
    testWidgets('the top bar is the shell nav bar on Android: the Material '
        'back arrow drawing Hugeicons, no stock AppBar', (tester) async {
      final semantics = tester.ensureSemantics();
      await _details(
        tester,
        Navigator(
          onGenerateRoute: (settings) => MaterialPageRoute<void>(
            builder: (_) => const Material(child: Text('Results')),
          ),
          initialRoute: '/',
        ),
      );
      Navigator.of(tester.element(find.text('Results'))).push(
        MaterialPageRoute<void>(
          builder: (_) => OfferDetails(offer: _freeStay()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsNothing);
      expect(find.byType(DjlNavBar), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      expect(findTravelIcon(TravelIcons.backArrow), findsOneWidget);
      expect(find.byType(Icon), findsNothing);
      expect(
        tester.getSemantics(find.text('Hotel details')),
        containsSemantics(isHeader: true, namesRoute: true),
      );
      semantics.dispose();
    });

    testWidgets('on iOS Back is the glass circle', (tester) async {
      await _details(
        tester,
        Navigator(
          onGenerateRoute: (settings) =>
              _plainRoute(const Material(child: Text('Results'))),
        ),
        platform: TargetPlatform.iOS,
      );
      Navigator.of(tester.element(find.text('Results'))).push(
        MaterialPageRoute<void>(
          builder: (_) => OfferDetails(offer: _freeStay()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(FrostedCircle), findsOneWidget);
      expect(find.byTooltip('Back'), findsOneWidget);
      expect(find.byType(AppBar), findsNothing);
    });

    testWidgets('a kind this build cannot show keeps "Trip details" in the '
        'nav bar', (tester) async {
      await _details(tester, const OfferDetails(offer: unknownKindOffer));
      expect(find.byType(DjlNavBar), findsOneWidget);
      expect(find.text('Trip details'), findsOneWidget);
      expect(find.byType(AppBar), findsNothing);
    });

    testWidgets('an unavailable offer keeps its sentence and offers "Back to '
        'results", which returns to the results', (tester) async {
      phone(tester);
      final services = testServices(await testSession());
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: const Material(child: Text('Explore root')),
        ),
      );
      final navigator = Navigator.of(tester.element(find.text('Explore root')));
      navigator.push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: HotelResultsRoute.pathName),
          builder: (_) => const Material(child: Text('Results page')),
        ),
      );
      await tester.pumpAndSettle();
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              OfferDetails(offer: _freeStay(capabilities: const ['cancel'])),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(OfferDetails.backToResultsLabel),
        200,
      );
      expect(find.text(OfferDetails.unavailableMessage), findsOneWidget);
      expect(find.text(OfferDetails.reviewFinalQuoteLabel), findsNothing);
      // The page's taller total (PM decision 92) can leave the action at the
      // viewport's edge after the scroll steps: bring it fully into view.
      await tester.ensureVisible(find.text(OfferDetails.backToResultsLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text(OfferDetails.backToResultsLabel));
      await tester.pumpAndSettle();
      expect(find.byType(OfferDetails), findsNothing);
      expect(find.text('Results page'), findsOneWidget);
    });

    testWidgets('denied: a bookable offer has no "Back to results"', (
      tester,
    ) async {
      await _details(tester, OfferDetails(offer: _freeStay()));
      await tester.scrollUntilVisible(
        find.text(OfferDetails.reviewFinalQuoteLabel),
        200,
      );
      expect(find.text(OfferDetails.backToResultsLabel), findsNothing);
      expect(find.text(OfferDetails.unavailableMessage), findsNothing);
    });

    testWidgets('hooks: photo, lead, name, place; the title stays the route '
        'name while the photo shows and fades in once it has scrolled away', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _details(
        tester,
        OfferDetails(offer: _freeStay(), kindView: const _HookedStayView()),
        platform: TargetPlatform.iOS,
      );
      final hero = tester.getRect(find.byKey(_HookedStayView.heroKey));
      expect(hero.top, 0);
      expect(hero.width, 402);
      expect(hero.height, OfferDetails.heroHeight);
      final lead = tester.getRect(find.byKey(_HookedStayView.leadKey));
      final name = tester.getRect(find.text(hotelOffer.title));
      final place = tester.getRect(find.text(hotelOffer.subtitle));
      expect(lead.top, greaterThan(hero.top));
      // The sheet rides 28 pt over the photo's foot.
      expect(lead.top, lessThan(OfferDetails.heroHeight + DjlSpace.xl + 1));
      expect(name.top, greaterThan(lead.bottom));
      expect(place.top, greaterThan(name.bottom));
      // Over the photo: a clear bar (Back on its glass disc), the title
      // drawn clear but read.
      DjlNavBar bar() => tester.widget<DjlNavBar>(find.byType(DjlNavBar));
      expect(bar().overPhoto, isTrue);
      expect(bar().background.a, 0);
      final title = find.text('Hotel details');
      expect(title, findsOneWidget);
      double opacity() => tester
          .widget<Opacity>(
            find.ancestor(of: title, matching: find.byType(Opacity)),
          )
          .opacity;
      expect(opacity(), 0);
      expect(
        tester.getSemantics(title),
        containsSemantics(isHeader: true, namesRoute: true),
      );
      // The bar is read before the page under it, whatever is drawn.
      final order = tester.semantics.simulatedAccessibilityTraversal().toList();
      int at(String label) =>
          order.indexWhere((node) => node.label.contains(label));
      expect(at('Hotel details'), greaterThanOrEqualTo(0));
      expect(at('Hotel details'), lessThan(at('Waterfront')));
      // Scrolled past the photo: the Paper bar with its title.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await tester.pump();
      expect(
        find.ancestor(of: title, matching: find.byType(Opacity)),
        findsNothing,
      );
      expect(bar().overPhoto, isFalse);
      expect(bar().background, DjlColor.paper);
      semantics.dispose();
    });

    testWidgets('denied: without a hero the page keeps its plain bar with the '
        'title drawn', (tester) async {
      await _details(tester, OfferDetails(offer: _freeStay()));
      expect(find.byType(CustomScrollView), findsNothing);
      expect(
        find.ancestor(
          of: find.text('Hotel details'),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
    });

    testWidgets('hooks: the Cancellation section comes before Price details, '
        'its terms and timeline one live region, and nothing repeats under '
        'the price', (tester) async {
      await _details(
        tester,
        OfferDetails(offer: _freeStay(), kindView: const _HookedStayView()),
      );
      final heading = find.text('Cancellation');
      await tester.scrollUntilVisible(heading, 200);
      final price = find.text('Price details');
      await tester.scrollUntilVisible(price, 200);
      expect(
        tester.getTopLeft(heading).dy,
        lessThan(tester.getTopLeft(price).dy),
      );
      final terms = find.text(hotelOffer.terms);
      expect(terms, findsOneWidget);
      final region = find.ancestor(
        of: find.text('Cancelling now'),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.liveRegion == true &&
              widget.properties.label == null,
        ),
      );
      expect(region, findsOneWidget);
      expect(find.descendant(of: region, matching: terms), findsOneWidget);
      // The default tier lines under the price are gone.
      expect(
        find.byType(BookingLine).evaluate().where((e) {
          final line = e.widget as BookingLine;
          return line.label == 'Cancellation';
        }),
        isEmpty,
      );
    });

    testWidgets('denied: a kind without a timeline keeps its terms and tier '
        'lines under the price', (tester) async {
      await _details(tester, OfferDetails(offer: _freeStay()));
      final line = find.byWidgetPredicate(
        (widget) => widget is BookingLine && widget.label == 'Cancellation',
      );
      await tester.scrollUntilVisible(line, 200);
      expect(
        tester.getTopLeft(line).dy,
        greaterThan(tester.getTopLeft(find.text('Price details')).dy),
      );
      expect(find.byType(CancellationTimeline), findsNothing);
    });

    testWidgets('the price details sheet shows the tier on its toned block, '
        'labelled Cancellation', (tester) async {
      await _details(tester, OfferDetails(offer: _freeStay(), priceStub: true));
      await tester.tap(find.bySemanticsLabel(RegExp('^USD 316.00')));
      await tester.pumpAndSettle();
      final sheet = find.byType(PriceDetailsSheet);
      final block = find.descendant(
        of: sheet,
        matching: find.byType(TierBlock),
      );
      expect(block, findsOneWidget);
      expect(tester.widget<TierBlock>(block).label, 'Cancellation');
      expect(tester.widget<TierBlock>(block).tier, TierTone.free);
      expect(
        find.descendant(of: sheet, matching: find.textContaining('Free until')),
        findsOneWidget,
      );
    });

    testWidgets('denied: a car shows no tier block in the sheet until its '
        'kind gives one (the sheet-only hook)', (tester) async {
      final view = offerKindView('car')!;
      expect(view.priceDetailsTier(carOffer, DateTime(2027, 1, 7)), isNull);
      const hooked = _CarWithSheetTier();
      expect(
        hooked.priceDetailsTier(carOffer, DateTime(2027, 1, 7)),
        isA<TierBlock>(),
      );
      await _details(
        tester,
        OfferDetails(offer: carOffer, priceStub: true, kindView: hooked),
      );
      await tester.tap(find.bySemanticsLabel(RegExp('^USD 132.21')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(PriceDetailsSheet),
          matching: find.byType(TierBlock),
        ),
        findsOneWidget,
      );
    });

    test('the cancellation summary words every tier as the page does', () {
      const view = HotelKindView();
      final now = DateTime.utc(2027, 1, 7);
      CancellationSummary? summary(Map<String, dynamic> status) =>
          view.cancellationSummary(
            {'cancellation': status},
            CancellationStatus.fromJson(status),
            'USD',
            now,
            refundable: true,
          );
      expect(
        summary({
          'tier': 'free',
          'feeMinor': 0,
          'deadlineAt': _freeDeadline,
        })?.tone,
        TierTone.free,
      );
      final late = summary({
        'tier': 'late',
        'feeMinor': 1500,
        'deadlineAt': _freeDeadline,
      })!;
      expect(late.tone, TierTone.late);
      expect(late.note, 'Free cancellation has ended.');
      expect(late.sentence, startsWith('USD 15.00 fee until'));
      expect(summary({'tier': 'none'})!.sentence, closedRefundableRate);
      final ended = view.cancellationSummary(
        const {},
        const CancellationStatus(
          tier: 'free',
          deadlineAt: '2027-01-01T00:00:00Z',
        ),
        'USD',
        now,
      )!;
      expect(ended.tone, TierTone.ended);
      expect(view.cancellationSummary(const {}, null, 'USD', now), isNull);
      expect(
        const CancellationSummary('a', TierTone.fee),
        const CancellationSummary('a', TierTone.fee),
      );
      expect(
        const CancellationSummary('a', TierTone.fee).hashCode,
        const CancellationSummary('a', TierTone.fee).hashCode,
      );
      expect(
        const CancellationSummary('a', TierTone.fee).toString(),
        contains('fee'),
      );
    });
  });

  group('2: travel icons', () {
    test('the amenity, copy and help glyphs are stroke-rounded Hugeicons', () {
      expect(TravelIcons.wifi, same(HugeIcons.strokeRoundedWifi01));
      expect(TravelIcons.airVent, same(HugeIcons.strokeRoundedAirVent));
      expect(TravelIcons.pool, same(HugeIcons.strokeRoundedSwimming));
      expect(TravelIcons.copy, same(HugeIcons.strokeRoundedCopy01));
      expect(TravelIcons.help, same(HugeIcons.strokeRoundedHelpCircle));
    });
  });

  group('3: price stub', () {
    Widget stub({
      required String caption,
      Widget? footnote,
      String lead = 'USD 438.50',
    }) => PriceStub(
      lead: lead,
      caption: caption,
      action: 'Pay',
      inFlow: true,
      onAction: () {},
      onOpen: () {},
      footnote: footnote,
    );

    Text captionText(WidgetTester tester, String caption) =>
        tester.widget<Text>(keptText(caption));

    testWidgets('a caption that does not fit one line takes a second line '
        'beside the action; it is never cut', (tester) async {
      tall(tester);
      const caption = 'Round trip · 1 passenger';
      await tester.pumpWidget(host(stub(caption: caption), width: 420));
      expect(find.byType(Perforation), findsOneWidget);
      final text = captionText(tester, caption);
      expect(text.overflow, isNot(TextOverflow.ellipsis));
      expect(text.maxLines, anyOf(1, 2));
    });

    testWidgets('a caption that would need more than two lines stacks the '
        'stub and wraps freely', (tester) async {
      tall(tester);
      const caption =
          'Round trip · 1 passenger · Economy Light · carry-on only · '
          'Toronto to Belize City and back';
      await tester.pumpWidget(host(stub(caption: caption), width: 420));
      final text = captionText(tester, caption);
      expect(text.maxLines, isNull);
      expect(text.overflow, isNot(TextOverflow.ellipsis));
    });

    testWidgets('a footnote sits under the action inside the stub, which '
        'stacks', (tester) async {
      tall(tester);
      await tester.pumpWidget(
        host(
          stub(
            caption: '2 nights',
            lead: 'USD 1.00',
            footnote: const WaitLine(
              'Try again in 5 seconds.',
              color: DjlColor.onInkQuiet,
            ),
          ),
          width: 1000,
        ),
      );
      final wait = find.text('Try again in 5 seconds.');
      expect(wait, findsOneWidget);
      expect(
        tester.getTopLeft(wait).dy,
        greaterThan(tester.getBottomLeft(find.text('Pay')).dy),
      );
      expect(
        find.ancestor(of: wait, matching: find.byType(PriceStub)),
        findsOneWidget,
      );
    });

    testWidgets('denied: without a footnote a short stub stays side by side', (
      tester,
    ) async {
      tall(tester);
      await tester.pumpWidget(
        host(stub(caption: '2 nights', lead: 'USD 1.00'), width: 1000),
      );
      expect(
        tester.getTopLeft(find.text('Pay')).dy,
        lessThan(tester.getBottomLeft(keptText('2 nights')).dy),
      );
    });

    testWidgets('the layout follows the keyboard inside a Scaffold body and '
        'keeps the page (focus and text) when the stub moves', (tester) async {
      phone(tester);
      final controller = TextEditingController(text: 'kept');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: TravelTheme.light(),
          home: Scaffold(
            body: PriceStubLayout(
              stub: PriceStub(
                lead: 'USD 1.00',
                caption: 'Total',
                action: 'Pay',
                onAction: () {},
              ),
              builder: (context, footer) => ListView(
                children: [
                  TextField(controller: controller),
                  footer,
                ],
              ),
            ),
          ),
        ),
      );
      final field = find.byType(TextField);
      await tester.tap(field);
      await tester.pump();
      final state = tester.state(field);
      expect(
        find.descendant(
          of: find.byType(ListView),
          matching: find.byType(PriceStub),
        ),
        findsNothing,
      );
      // The keyboard opens: the Scaffold hides it from its body, the view
      // does not.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump();
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(ListView),
          matching: find.byType(PriceStub),
        ),
        findsOneWidget,
      );
      expect(identical(tester.state(field), state), isTrue);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue,
      );
      expect(controller.text, 'kept');
      // Closed again: the stub floats.
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pump();
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(ListView),
          matching: find.byType(PriceStub),
        ),
        findsNothing,
      );
      expect(identical(tester.state(field), state), isTrue);
    });
  });

  group('4: range calendar', () {
    Widget calendar(double scale) => host(
      RangeCalendar(
        months: [DateTime(2027, 2)],
        today: DateTime(2027, 2, 1),
        firstDay: DateTime(2027, 2, 1),
        lastDay: DateTime(2027, 12, 31),
        start: DateTime(2027, 2, 27),
        end: DateTime(2027, 2, 28),
        onDay: (_) {},
      ),
      scale: scale,
      // A narrow sheet: a seventh of it is 46 pt.
      width: 320,
    );

    testWidgets('at 200% a numeral is set to fit its disc', (tester) async {
      tall(tester);
      await tester.pumpWidget(calendar(2));
      final numeral = find.text('28');
      final disc = find.ancestor(of: numeral, matching: find.byType(FittedBox));
      expect(
        tester.getSize(numeral).width,
        greaterThan(tester.getSize(disc).width),
      );
      // Drawn scaled down inside the disc: its painted box fits.
      final box = tester.renderObject<RenderBox>(numeral);
      final painted = MatrixUtils.transformRect(
        box.getTransformTo(null),
        Offset.zero & box.size,
      );
      expect(painted.width, lessThanOrEqualTo(tester.getSize(disc).width + .1));
    });

    testWidgets('denied: at 100% the numeral keeps its size', (tester) async {
      tall(tester);
      await tester.pumpWidget(calendar(1));
      final box = tester.renderObject<RenderBox>(find.text('28'));
      final painted = MatrixUtils.transformRect(
        box.getTransformTo(null),
        Offset.zero & box.size,
      );
      expect(painted.width, moreOrLessEquals(box.size.width, epsilon: .01));
    });
  });

  group('5: search ticket', () {
    Widget ticket(String lead, {double width = 402}) => host(
      SearchTicket(
        landmark: 'Find a flight',
        face: const [SizedBox(height: 10)],
        stubLead: Text(lead, style: const TextStyle(fontSize: 20)),
        action: DjlPill('Search flights', onPressed: () {}),
      ),
      width: width,
    );

    // Explore C: the lead is the form's last row and the action ends the
    // form under it at its full width, whatever the lead's words.
    for (final (lead, width) in const [
      ('Passengersandcabinclasses', 402.0),
      ('1 x', 900.0),
    ]) {
      testWidgets('the action ends the form under "$lead" at its full width '
          'in ${width.round()} pt', (tester) async {
        tall(tester);
        await tester.pumpWidget(ticket(lead, width: width));
        expect(
          tester.getTopLeft(find.text('Search flights')).dy,
          greaterThan(tester.getBottomLeft(find.text(lead)).dy),
        );
      });
    }
  });

  group('6: chips', () {
    testWidgets('a chip keeps its width when it turns on', (tester) async {
      Widget chip(bool on) => host(
        Center(
          child: DjlChip(
            label: 'Lowest total',
            selected: on,
            onSelected: (_) {},
          ),
        ),
      );
      await tester.pumpWidget(chip(false));
      final off = tester.getSize(find.byType(FilterChip));
      await tester.pumpWidget(chip(true));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(FilterChip)).width, off.width);
      expect(findTravelIcon(TravelIcons.check), findsOneWidget);
    });

    testWidgets('a label too long for the row wraps instead of overflowing', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          DjlChip(
            label: 'Free cancellation only, every class and company',
            selected: false,
            onSelected: (_) {},
          ),
          width: 220,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(FilterChip)).width, lessThan(221));
      // More than one line, none of it clipped.
      final label = find.text(
        'Free cancellation only, every class and company',
      );
      final line = tester.renderObject<RenderParagraph>(label);
      expect(line.size.height, greaterThan(30));
      expect(line.didExceedMaxLines, isFalse);
    });

    // Reviewer (F1d review): the label stopped at three lines and dropped
    // the rest with no ellipsis ("Free / cancellation / only, every" at
    // 200% in 260 pt lost "class").
    testWidgets('a label that needs more than three lines keeps every word', (
      tester,
    ) async {
      const words = 'Free cancellation only, every class';
      await tester.pumpWidget(
        host(
          DjlChip(label: words, selected: true, onSelected: (_) {}),
          width: 260,
          scale: 2,
        ),
      );
      expect(tester.takeException(), isNull);
      final line = tester.renderObject<RenderParagraph>(find.text(words));
      expect(line.didExceedMaxLines, isFalse);
      // Four lines at 200%, the last one "class", all inside the chip.
      expect(_lineCount(line, words), 4);
      final last = line.getBoxesForSelection(
        TextSelection(
          baseOffset: words.indexOf('class'),
          extentOffset: words.length,
        ),
      );
      expect(last, isNotEmpty);
      final chip = tester.getRect(find.byType(FilterChip));
      final origin = line.localToGlobal(Offset.zero);
      expect(chip.contains(last.last.toRect().bottomRight + origin), isTrue);
    });

    testWidgets('denied: a short label stays on one line', (tester) async {
      await tester.pumpWidget(
        host(
          DjlChip(label: 'Nonstop', selected: false, onSelected: (_) {}),
          width: 260,
          scale: 2,
        ),
      );
      final line = tester.renderObject<RenderParagraph>(find.text('Nonstop'));
      expect(_lineCount(line, 'Nonstop'), 1);
      expect(line.didExceedMaxLines, isFalse);
    });
  });

  group('7, 16: rails reveal within themselves', () {
    testWidgets('the slot rail scrolls itself, never the page', (tester) async {
      phone(tester);
      final page = ScrollController();
      addTearDown(page.dispose);
      Widget rail(String selected) => MaterialApp(
        theme: TravelTheme.light(),
        home: Scaffold(
          body: ListView(
            controller: page,
            children: [
              const SizedBox(height: 600),
              SlotRail(
                label: 'Pick-up time',
                slots: [for (var h = 7; h < 24; h++) '$h:00'],
                selected: selected,
                onSelected: (_) {},
              ),
              const SizedBox(height: 600),
            ],
          ),
        ),
      );
      await tester.pumpWidget(rail('7:00'));
      page.jumpTo(300);
      await tester.pump();
      await tester.pumpWidget(rail('22:00'));
      await tester.pumpAndSettle();
      expect(page.offset, 300);
      final horizontal = tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byType(SlotRail),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      expect(horizontal.pixels, greaterThan(0));
    });

    testWidgets('the vertical switch never scrolls the page holding it', (
      tester,
    ) async {
      phone(tester);
      final page = ScrollController();
      addTearDown(page.dispose);
      Widget switcher(int selected) => MaterialApp(
        theme: TravelTheme.light(),
        home: Scaffold(
          body: ListView(
            controller: page,
            children: [
              const SizedBox(height: 300),
              VerticalSwitch(
                choices: const [
                  VerticalChoice('Hotels', TravelIcons.hotel),
                  VerticalChoice('Flights', TravelIcons.flight),
                  VerticalChoice('Cars', TravelIcons.car),
                ],
                selected: selected,
                onSelected: (_) {},
              ),
              const SizedBox(height: 1200),
            ],
          ),
        ),
      );
      await tester.pumpWidget(switcher(0));
      await tester.pumpAndSettle();
      expect(page.offset, 0);
      await tester.pumpWidget(switcher(2));
      await tester.pumpAndSettle();
      expect(page.offset, 0);
    });

    for (final (scale, glyphs, stackedGlyph, scrolls) in const [
      (1.0, true, false, false),
      (1.5, true, true, false),
      (1.75, false, false, false),
      (2.0, false, false, true),
    ]) {
      testWidgets('vertical switch at ${(scale * 100).round()}%: glyphs '
          '$glyphs, scroll $scrolls', (tester) async {
        tall(tester);
        await tester.pumpWidget(
          host(
            VerticalSwitch(
              choices: const [
                VerticalChoice('Hotels', TravelIcons.hotel),
                VerticalChoice('Flights', TravelIcons.flight),
                VerticalChoice('Cars', TravelIcons.car),
              ],
              selected: 1,
              onSelected: (_) {},
            ),
            // The switch on a 402 pt phone, inside the 20 pt gutters.
            width: 362,
            scale: scale,
          ),
        );
        await tester.pumpAndSettle();
        final rail = find.descendant(
          of: find.byType(VerticalSwitch),
          matching: find.byType(SingleChildScrollView),
        );
        expect(rail, scrolls ? findsOneWidget : findsNothing);
        expect(
          findTravelIcon(TravelIcons.hotel),
          glyphs ? findsOneWidget : findsNothing,
        );
        if (glyphs) {
          final glyph = tester.getRect(findTravelIcon(TravelIcons.flight));
          final label = tester.getRect(find.text('Flights'));
          expect(
            glyph.bottom <= label.top + .5,
            stackedGlyph,
            reason: 'glyph above the label',
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('8: task sheets', () {
    Future<void> open(
      WidgetTester tester, {
      String? title,
      DjlSheetSize size = DjlSheetSize.large,
    }) async {
      phone(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: TravelTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showTaskSheet<void>(
                  context,
                  title: title,
                  size: size,
                  builder: (_) => const Text('Choices'),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    testWidgets('a titled sheet names its route', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, title: 'Dates');
      expect(
        tester.getSemantics(find.text('Dates')),
        containsSemantics(isHeader: true, namesRoute: true),
      );
      expect(find.byTooltip('Close'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a medium sheet is as tall as its content', (tester) async {
      await open(tester, title: 'Driver age', size: DjlSheetSize.medium);
      final sheet = tester.getSize(find.byType(BottomSheet));
      expect(sheet.height, lessThan(874 * .5));
      expect(find.text('Driver age'), findsOneWidget);
      expect(find.text('Choices'), findsOneWidget);
    });

    testWidgets('denied: a large sheet without a title has no heading of its '
        'own and opens at the large detent', (tester) async {
      await open(tester);
      // No heading names the sheet (the content's first heading would).
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                widget.properties.header == true &&
                widget.properties.namesRoute == true,
          ),
        ),
        findsNothing,
      );
      final sheet = tester.getSize(find.byType(BottomSheet));
      expect(sheet.height, greaterThan(874 * .8));
    });
  });

  group('9: brand field', () {
    testWidgets('the suffix is its own control; the helper is the field\'s '
        'hint', (tester) async {
      final semantics = tester.ensureSemantics();
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        host(
          BrandField(
            controller: controller,
            label: 'Password',
            helper: 'Use at least 15 characters',
            suffix: IconButton(
              tooltip: 'Show password',
              onPressed: () {},
              icon: const TravelIcon(TravelIcons.showPassword),
            ),
          ),
        ),
      );
      final field = tester.getSemantics(find.byType(TextField));
      expect(
        field,
        containsSemantics(
          isTextField: true,
          label: 'Password',
          hint: 'Use at least 15 characters',
        ),
      );
      final suffix = tester.getSemantics(find.byTooltip('Show password'));
      expect(
        suffix,
        containsSemantics(isButton: true, tooltip: 'Show password'),
      );
      expect(suffix.isMergedIntoParent, isFalse);
      semantics.dispose();
    });

    testWidgets('denied: an error replaces the helper as the hint', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        host(
          BrandField(
            controller: controller,
            label: 'Email',
            helper: 'Optional',
            error: 'Enter a valid email address.',
          ),
          reduce: true,
        ),
      );
      final field = tester.getSemantics(find.byType(TextField));
      expect(field.hint, isNot(contains('Optional')));
      expect(find.text('Optional'), findsNothing);
      semantics.dispose();
    });

    testWidgets('the placeholder wraps at large text', (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      Future<double> height(double scale) async {
        await tester.pumpWidget(
          host(
            BrandField(
              controller: controller,
              label: 'Search',
              placeholder: 'Search city, airport or code',
            ),
            scale: scale,
            width: 300,
          ),
        );
        return tester.getSize(find.byType(TextField)).height;
      }

      final one = await height(1);
      final large = await height(2);
      expect(tester.takeException(), isNull);
      // More than one line at twice the size.
      expect(large, greaterThan(one * 1.8));
    });
  });

  group('10, 11: rows and inline glyphs', () {
    double glyph(WidgetTester tester, TravelIconData icon) =>
        tester.getSize(findTravelIcon(icon)).width;

    testWidgets('inline glyphs grow with the text, capped at 1.5x', (
      tester,
    ) async {
      Widget rows(double scale) => host(
        Column(
          children: [
            InsetRow(title: 'Help', icon: TravelIcons.help, onTap: () {}),
            TextAction('Copy', icon: TravelIcons.copy, onPressed: () {}),
            DjlPill('Search', icon: TravelIcons.search, onPressed: () {}),
          ],
        ),
        scale: scale,
      );
      await tester.pumpWidget(rows(1));
      final help = glyph(tester, TravelIcons.help);
      final chevron = glyph(tester, TravelIcons.next);
      final copy = glyph(tester, TravelIcons.copy);
      final search = glyph(tester, TravelIcons.search);
      await tester.pumpWidget(rows(1.3));
      expect(glyph(tester, TravelIcons.help), moreOrLessEquals(help * 1.3));
      await tester.pumpWidget(rows(2));
      expect(glyph(tester, TravelIcons.help), help * 1.5);
      expect(glyph(tester, TravelIcons.next), chevron * 1.5);
      expect(glyph(tester, TravelIcons.copy), copy * 1.5);
      expect(glyph(tester, TravelIcons.search), search * 1.5);
    });

    testWidgets('a busy action row stays a disabled button; a row with '
        'nothing behind it is not a button', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        host(
          const Column(
            children: [
              InsetRow(title: 'Sign out', destructive: true),
              InsetRow(title: 'Retry loading', button: true),
              InsetRow(title: 'Version', value: '1.0.0'),
            ],
          ),
        ),
      );
      expect(
        tester.getSemantics(find.text('Sign out')),
        containsSemantics(
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
        ),
      );
      expect(
        tester.getSemantics(find.text('Retry loading')),
        containsSemantics(isButton: true, isEnabled: false),
      );
      expect(
        tester.getSemantics(find.text('Version')),
        isNot(containsSemantics(isButton: true)),
      );
      semantics.dispose();
    });

    testWidgets('the group header starts where the rows\' text does', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          InsetGroup(
            header: 'About',
            children: [InsetRow(title: 'Version', value: '1.0.0')],
          ),
        ),
      );
      expect(
        tester.getTopLeft(find.text('About')).dx,
        tester.getTopLeft(find.text('Version')).dx,
      );
    });
  });

  group('12: inline notice', () {
    Widget notice(double width) => host(
      InlineNotice(
        'Connection interrupted. Check your connection and try again.',
        onRetry: () {},
      ),
      width: width,
    );

    testWidgets('Retry moves under the sentence when beside it the sentence '
        'would be squeezed', (tester) async {
      tall(tester);
      await tester.pumpWidget(notice(220));
      expect(
        tester.renderObject<RenderFitRow>(find.byType(FitRow)).isStacked,
        isTrue,
      );
      expect(
        tester.getTopLeft(find.text('Retry')).dy,
        greaterThan(tester.getTopLeft(find.textContaining('Connection')).dy),
      );
    });

    testWidgets('denied: with room Retry stays beside it', (tester) async {
      tall(tester);
      await tester.pumpWidget(notice(1100));
      expect(
        tester.renderObject<RenderFitRow>(find.byType(FitRow)).isStacked,
        isFalse,
      );
    });
  });

  group('13: documents and controls', () {
    testWidgets('the quote face alone: no money, the footer under the face', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          const QuoteDocument.face(
            title: 'The Harbourfront',
            subtitle: 'Lake View King',
            footer: [Text('Request failed')],
          ),
        ),
      );
      expect(find.text('The Harbourfront'), findsOneWidget);
      expect(find.text('Request failed'), findsOneWidget);
      expect(find.text('Final total'), findsNothing);
      expect(find.byType(DoubleRule), findsNothing);
      expect(
        tester.widget<QuoteDocument>(find.byType(QuoteDocument)).faceOnly,
        isTrue,
      );
    });

    testWidgets('the terms slot follows the tier; denied: none when not '
        'given', (tester) async {
      Widget quote({Widget? terms}) => host(
        QuoteDocument(
          title: 'Stay',
          state: QuoteState.quoted,
          total: 'USD 486.00',
          tier: const TierBlock('Free', tier: TierTone.free),
          terms: terms,
        ),
      );
      await tester.pumpWidget(quote(terms: const Text('Generic terms')));
      expect(
        tester.getTopLeft(find.text('Generic terms')).dy,
        greaterThan(tester.getTopLeft(find.text('Free')).dy),
      );
      await tester.pumpWidget(quote());
      expect(find.text('Generic terms'), findsNothing);
    });

    testWidgets('a tier block with its label and note reads as one node', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        host(
          const TierBlock(
            'USD 15.00 fee until Thu, Jan 7',
            tier: TierTone.late,
            label: 'Cancellation',
            note: 'Free cancellation has ended.',
          ),
        ),
      );
      expect(
        find.bySemanticsLabel(
          RegExp(
            r'^Cancellation\nUSD 15.00 fee until Thu, Jan 7\nFree cancellation '
            r'has ended.$',
          ),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.text('Cancellation')).dx,
        tester.getTopLeft(find.text('USD 15.00 fee until Thu, Jan 7')).dx,
      );
      semantics.dispose();
    });

    const route = DatedRoute(
      from: RouteAnchor(label: 'Check-in', value: '15:00', detail: 'Fri'),
      to: RouteAnchor(label: 'Check-out', value: '11:00', detail: 'Sun'),
      span: '2 nights',
    );

    testWidgets('a dated route stacks at 100% when its ends do not fit', (
      tester,
    ) async {
      await tester.pumpWidget(host(route, width: 200));
      expect(find.byType(RouteLine), findsNothing);
      expect(find.text('2 nights'), findsOneWidget);
    });

    testWidgets('denied: ends that fit stay on one line', (tester) async {
      await tester.pumpWidget(host(route, width: 500));
      expect(find.byType(RouteLine), findsOneWidget);
    });

    testWidgets('a cancelled route is struck and muted', (tester) async {
      await tester.pumpWidget(
        host(
          const DatedRoute(
            from: RouteAnchor(label: 'Check-in', value: '15:00'),
            to: RouteAnchor(label: 'Check-out', value: '11:00'),
            span: '2 nights',
            struck: true,
          ),
          width: 500,
        ),
      );
      final value = tester.widget<Text>(find.text('15:00'));
      expect(value.style!.decoration, TextDecoration.lineThrough);
      expect(value.style!.color, DjlColor.secondary);
    });

    testWidgets('the consent row keys its tile', (tester) async {
      await tester.pumpWidget(
        host(
          ConsentRow(
            text: 'I accept the total of USD 1.00 and the booking terms.',
            value: false,
            onChanged: (_) {},
            tileKey: const ValueKey('checkout-consent'),
          ),
        ),
      );
      expect(
        tester.widget(find.byKey(const ValueKey('checkout-consent'))),
        isA<CheckboxListTile>(),
      );
    });

    testWidgets('iOS: the selected choice carries an Ink disc with a white '
        'check; denied: other rows carry none', (tester) async {
      await tester.pumpWidget(
        host(
          ChoiceGroup<int>(
            options: const [ChoiceOption(1, 'One'), ChoiceOption(2, 'Two')],
            value: 1,
            onChanged: (_) {},
          ),
          platform: TargetPlatform.iOS,
        ),
      );
      final check = findTravelIcon(TravelIcons.check);
      expect(check, findsOneWidget);
      expect(tester.widget<TravelIcon>(check).color, DjlColor.onInk);
      final disc = tester.widget<DecoratedBox>(
        find.ancestor(of: check, matching: find.byType(DecoratedBox)).first,
      );
      final decoration = disc.decoration as BoxDecoration;
      expect(decoration.shape, BoxShape.circle);
      expect(decoration.color, DjlColor.ink);
    });

    testWidgets('a stamp keeps its parenthetical place on one line and reads '
        'the exact words', (tester) async {
      final semantics = tester.ensureSemantics();
      const value = 'Wed, Dec 9, 2026 · 08:59 (Toronto time)';
      await tester.pumpWidget(
        host(const StampRow(label: 'Quote expires', value: value)),
      );
      expect(find.text(value), findsNothing);
      expect(
        keptText('Wed, Dec 9, 2026 · 08:59 (Toronto time)'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp(r'^Quote expires\n.*\(Toronto time\)$')),
        findsOneWidget,
      );
      expect(keepParenthesesWhole('a b (c d) e f'), 'a b (c d) e f');
      expect(keepParenthesesWhole('no place'), 'no place');
      semantics.dispose();
    });
  });

  group('14: busy ring', () {
    testWidgets('it turns while shown and is still under reduced motion, so '
        'the page settles', (tester) async {
      await tester.pumpWidget(
        host(const DjlPill('Pay', busy: true), reduce: true),
      );
      await tester.pumpAndSettle();
      final still = tester.widget<CircularProgressIndicator>(
        find.byType(CircularProgressIndicator),
      );
      expect(still.value, BusyRing.stillValue);
      await tester.pumpWidget(host(const DjlPill('Pay', busy: true)));
      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .value,
        isNull,
      );
    });
  });

  group('15: the ledger', () {
    testWidgets('a trip without dates keeps the stub column', (tester) async {
      tall(tester);
      Widget card({DateGutter? gutter}) => TripStubCard(
        gutter: gutter,
        datedLine: gutter == null ? null : 'Fri, Jan 8',
        title: 'Synthetic stay',
        status: const StatusPill('Booking confirmed'),
        semanticLabel: 'View trip: Synthetic stay',
        onTap: () {},
      );
      await tester.pumpWidget(
        host(
          Column(
            children: [
              card(
                gutter: const DateGutter(
                  weekday: 'Fri',
                  day: '8',
                  month: 'Jan',
                ),
              ),
              card(),
            ],
          ),
        ),
      );
      expect(find.byType(DateGutter), findsOneWidget);
      final stubs = find.byType(DjlDocument);
      expect(
        tester.getTopLeft(stubs.at(1)).dx,
        tester.getTopLeft(stubs.at(0)).dx,
      );
    });

    testWidgets('a trip without dates at very large text has no dated line', (
      tester,
    ) async {
      tall(tester);
      await tester.pumpWidget(
        host(
          TripStubCard(
            title: 'Synthetic stay',
            status: const StatusPill('Booking confirmed'),
            semanticLabel: 'View trip: Synthetic stay',
            onTap: () {},
          ),
          scale: 2,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Fri, Jan 8'), findsNothing);
    });
  });

  group('17: travel scroll', () {
    testWidgets('the bottom inset is padding inside the list, not a band '
        'above it', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(402, 874),
              padding: EdgeInsets.only(bottom: 90),
            ),
            child: TravelScroll(children: [Container(height: 10)]),
          ),
        ),
      );
      final list = tester.widget<ListView>(find.byType(ListView));
      expect((list.padding! as EdgeInsets).bottom, DjlSpace.xxl + 90);
      expect(tester.getBottomLeft(find.byType(ListView)).dy, 600);
    });
  });

  group('18: shared photo', () {
    testWidgets('a stay card with a hero tag shares its photo', (tester) async {
      Widget card(Object? tag, {bool reduce = false}) => host(
        StayStubCard(
          name: 'Stay',
          place: 'Toronto',
          roomLine: 'Room',
          stubLabel: 'Stay total',
          total: 'USD 1.00',
          semanticLabel: 'View room: Stay',
          heroTag: tag,
        ),
        reduce: reduce,
      );
      await tester.pumpWidget(card(stayPhotoHeroTag('a')));
      expect(tester.widget<Hero>(find.byType(Hero)).tag, 'stay-photo:a');
      expect(tester.widget<Hero>(find.byType(Hero)).createRectTween, isNull);
      await tester.pumpWidget(card(stayPhotoHeroTag('a'), reduce: true));
      final held = tester.widget<Hero>(find.byType(Hero));
      final rect = held.createRectTween!(
        const Rect.fromLTWH(0, 0, 10, 10),
        const Rect.fromLTWH(50, 50, 20, 20),
      );
      expect(rect.transform(.5), const Rect.fromLTWH(50, 50, 20, 20));
      expect(held.flightShuttleBuilder, isNotNull);
      await tester.pumpWidget(card(null));
      expect(find.byType(Hero), findsNothing);
    });

    testWidgets('under reduced motion the photo crossfades in place', (
      tester,
    ) async {
      const tag = 'photo';
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const Scaffold(
                      body: Align(
                        alignment: Alignment.bottomRight,
                        child: PhotoHero(
                          tag: tag,
                          child: SizedBox(width: 80, height: 80),
                        ),
                      ),
                    ),
                  ),
                ),
                child: const PhotoHero(
                  tag: tag,
                  child: SizedBox(width: 40, height: 40),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(
        find
            .ancestor(
              of: find.byType(PhotoHero),
              matching: find.byType(GestureDetector),
            )
            .first,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      // In flight: two faded copies, held at the destination.
      expect(find.byType(FadeTransition), findsWidgets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    // Reviewer (F1d review): the pop crossfaded in the last 150 ms of the
    // transition, holding the detail's photo over the card until then.
    Future<GlobalKey<NavigatorState>> photoPair(
      WidgetTester tester, {
      required bool reduce,
    }) async {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          theme: TravelTheme.light(platform: TargetPlatform.android),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
            child: child!,
          ),
          home: const Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: PhotoHero(
                tag: 'photo',
                child: SizedBox(key: ValueKey('card'), width: 40, height: 20),
              ),
            ),
          ),
        ),
      );
      return nav;
    }

    Route<void> detailRoute() => MaterialPageRoute<void>(
      builder: (_) => const Scaffold(
        body: Align(
          alignment: Alignment.bottomRight,
          child: PhotoHero(
            tag: 'photo',
            child: SizedBox(key: ValueKey('detail'), width: 80, height: 80),
          ),
        ),
      ),
    );

    /// The shuttle's opacity for the photo keyed [key] while in flight.
    double flying(WidgetTester tester, String key) => tester
        .widget<FadeTransition>(
          find
              .ancestor(
                of: find.byKey(ValueKey(key)),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;

    testWidgets('under reduced motion the crossfade takes the first 150 ms '
        'of the push and of the pop', (tester) async {
      final nav = await photoPair(tester, reduce: true);
      final route = detailRoute();
      unawaited(nav.currentState!.push(route));
      await tester.pump();
      // The transition outlasts the crossfade, so its timing shows.
      expect(
        (route as PageRoute).transitionDuration,
        greaterThan(PhotoHero.reducedFade * 2),
      );
      await tester.pump(const Duration(milliseconds: 50));
      // Under way on the push: the card's photo fading out, the detail's in.
      expect(flying(tester, 'detail'), inExclusiveRange(0, 1));
      expect(flying(tester, 'card'), inExclusiveRange(0, 1));
      await tester.pump(const Duration(milliseconds: 110));
      expect(flying(tester, 'detail'), 1);
      await tester.pumpAndSettle();

      nav.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      // Under way on the pop too, at its start rather than its end.
      expect(flying(tester, 'detail'), inExclusiveRange(0, 1));
      expect(flying(tester, 'card'), inExclusiveRange(0, 1));
      await tester.pump(const Duration(milliseconds: 110));
      // Done by 150 ms: the card's own photo shows at its place.
      expect(flying(tester, 'card'), 1);
      expect(flying(tester, 'detail'), 0);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('denied: with motion on the photo flies, with no crossfade', (
      tester,
    ) async {
      final nav = await photoPair(tester, reduce: false);
      unawaited(nav.currentState!.push(detailRoute()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      // One shuttle, the destination's photo, on its way: no copy of the
      // card's photo crossfading at a held place.
      expect(find.byKey(const ValueKey('card')), findsNothing);
      final flight = tester.getRect(find.byKey(const ValueKey('detail')));
      expect(flight.size, isNot(const Size(80, 80)));
      expect(flight.size, isNot(const Size(40, 20)));
      await tester.pumpAndSettle();
    });
  });

  group('19: stepper', () {
    testWidgets('the round buttons take keyboard focus and Enter presses '
        'them', (tester) async {
      var value = 1;
      await tester.pumpWidget(
        host(
          StatefulBuilder(
            builder: (context, setState) => DjlStepper(
              label: 'Guests',
              value: value,
              min: 1,
              max: 4,
              onChanged: (next) => setState(() => value = next),
              describe: (v) => '$v guests',
            ),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      // The minus is disabled at the minimum, so focus lands on the plus.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(value, 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(value, 3);
    });

    testWidgets('denied: a locked stepper takes no focus', (tester) async {
      await tester.pumpWidget(
        host(
          DjlStepper(
            label: 'Guests',
            value: 2,
            min: 1,
            max: 4,
            onChanged: null,
            describe: (v) => '$v guests',
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(DjlStepper),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Focus && (widget.focusNode?.hasFocus ?? false),
          ),
        ),
        findsNothing,
      );
    });
  });

  group('20: filter re-search', () {
    testWidgets('a lost connection is a Warning notice with the wifi-off '
        'glyph; any other failure an Error one', (tester) async {
      final gate = RetryGate();
      addTearDown(gate.dispose);
      Widget failure(String message) => host(
        FilterSearchFailure(message: message, wait: gate, onRetry: () {}),
      );
      await tester.pumpWidget(failure(FilterSearchFailure.offlineMessage));
      var notice = tester.widget<InlineNotice>(find.byType(InlineNotice));
      expect(notice.tone, DjlTone.warning);
      expect(notice.icon, same(TravelIcons.offline));
      expect(
        FilterSearchFailure.offlineMessage,
        TravelFailure.messageForCode('offline'),
      );
      await tester.pumpWidget(
        failure('This action could not be completed. Try again.'),
      );
      notice = tester.widget<InlineNotice>(find.byType(InlineNotice));
      expect(notice.tone, DjlTone.error);
      expect(notice.icon, isNull);
    });

    testWidgets('the line under the chips and the visible caption, which is '
        'the one "Updating results" node', (tester) async {
      final semantics = tester.ensureSemantics();
      Widget page(bool updating) => host(
        Column(
          children: [
            UpdatingLine(updating: updating),
            Row(
              children: [
                const Text('2 stays'),
                UpdatingCaption(updating: updating),
              ],
            ),
            UpdatingResults(
              updating: updating,
              indicator: false,
              child: const Text('Cards'),
            ),
          ],
        ),
      );
      await tester.pumpWidget(page(false));
      final rest = tester.getSize(find.byType(UpdatingLine));
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.bySemanticsLabel(updatingResultsLabel), findsNothing);
      await tester.pumpWidget(page(true));
      expect(tester.getSize(find.byType(UpdatingLine)), rest);
      expect(rest.height, UpdatingLine.height);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.bySemanticsLabel(updatingResultsLabel), findsOneWidget);
      expect(
        tester.getSemantics(find.text(updatingResultsLabel)),
        containsSemantics(isLiveRegion: true),
      );
      semantics.dispose();
    });

    testWidgets('denied: by default the list still carries its own line and '
        'label', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        host(const UpdatingResults(updating: true, child: Text('Cards'))),
      );
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('^$updatingResultsLabel')),
        findsOneWidget,
      );
      semantics.dispose();
    });
  });

  group('21, 24: titles', () {
    testWidgets('a large heading is a document title', (tester) async {
      await tester.pumpWidget(host(const Heading('Stay', large: true)));
      expect(find.byType(DocumentTitle), findsOneWidget);
      await tester.pumpWidget(host(const Heading('Section')));
      expect(find.byType(DocumentTitle), findsNothing);
    });

    test('a hyphenated compound may break after its hyphen', () {
      expect(WordFit.words('Montréal-Trudeau Airport'), [
        'Montréal-',
        'Trudeau',
        'Airport',
      ]);
      // A hyphen before a figure joins (a range, a code).
      expect(WordFit.words('Rooms 1-4'), ['Rooms', '1-4']);
      expect(WordFit.floorSize, closeTo(DjlType.compactSize(16), .001));
    });

    test('decision 82: a title is never set below the body size', () {
      const style = TextStyle(fontSize: 28);
      final fitted = WordFit.scalerFor('Kingfisherpromenadehaus', style, 100);
      expect(fitted.scale(28), closeTo(WordFit.floorSize, .001));
    });
  });

  group('22: trip state for the receipt', () {
    testWidgets('tripSectionsFor is tripSections by default', (tester) async {
      late List<Widget> plain;
      late List<Widget> cancelled;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              const view = HotelKindView();
              final booked = trip();
              plain = view.tripSections(context, booked);
              cancelled = view.tripSectionsFor(
                context,
                booked,
                const TripSectionsState(cancelled: true),
              );
              return const SizedBox();
            },
          ),
        ),
      );
      expect(cancelled.length, plain.length);
      expect(TripSectionsState.live, const TripSectionsState());
      expect(
        const TripSectionsState(cancelled: true),
        isNot(TripSectionsState.live),
      );
      expect(
        const TripSectionsState(pending: true).hashCode,
        const TripSectionsState(pending: true).hashCode,
      );
    });
  });

  group('23: the status bar scroll edge', () {
    testWidgets('it shows once Explore has scrolled; denied at rest', (
      tester,
    ) async {
      // A short phone, so Explore always scrolls.
      tall(tester, size: const Size(402, 600));
      final services = testServices(await testSession());
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: HomeShell(services: services),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(tab('Explore'));
      await tester.pumpAndSettle();
      double opacity() => tester
          .widget<AnimatedOpacity>(
            find.descendant(
              of: find.byType(StatusBarEdge),
              matching: find.byType(AnimatedOpacity),
            ),
          )
          .opacity;
      expect(find.byType(StatusBarEdge), findsOneWidget);
      expect(opacity(), 0);
      await tester.dragFrom(const Offset(200, 440), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(opacity(), 1);
    });
  });

  group('25: sheet chrome', () {
    Future<void> present(
      WidgetTester tester,
      TargetPlatform platform, {
      required bool sheet,
    }) async {
      phone(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: travelAppTheme(platform: platform),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () {
                  Widget page(BuildContext context) => Scaffold(
                    body: DjlNavBar(
                      title: 'Departure airport',
                      leading: DjlNavBar.sheetLeadingOf(context),
                    ),
                  );
                  Navigator.of(context).push(
                    sheet
                        ? DjlFormSheetRoute<void>(builder: page)
                        : MaterialPageRoute<void>(builder: page),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    testWidgets('iOS: a grabber and "Cancel", which closes the sheet', (
      tester,
    ) async {
      await present(tester, TargetPlatform.iOS, sheet: true);
      expect(find.byType(DjlGrabber), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Cancel'), findsOneWidget);
      expect(find.byType(FrostedCircle), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Departure airport'), findsNothing);
    });

    testWidgets('Android: the full-screen dialog\'s Close', (tester) async {
      await present(tester, TargetPlatform.android, sheet: true);
      expect(find.byTooltip('Close'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      expect(find.byType(DjlGrabber), findsNothing);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Departure airport'), findsNothing);
    });

    testWidgets('denied: pushed as a page it keeps Back (Android)', (
      tester,
    ) async {
      await present(tester, TargetPlatform.android, sheet: false);
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.byTooltip('Close'), findsNothing);
    });

    testWidgets('denied: pushed as a page it keeps Back (iOS)', (tester) async {
      await present(tester, TargetPlatform.iOS, sheet: false);
      expect(find.byType(FrostedCircle), findsOneWidget);
      expect(find.text('Cancel'), findsNothing);
      expect(find.byType(DjlGrabber), findsNothing);
    });

    testWidgets('"Close" where a sheet has nothing to discard', (tester) async {
      phone(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: travelAppTheme(platform: TargetPlatform.iOS),
          home: const Scaffold(
            body: DjlNavBar(title: 'Help', leading: DjlBarLeading.close),
          ),
        ),
      );
      expect(find.widgetWithText(TextButton, 'Close'), findsOneWidget);
    });

    // Reviewer (F1d review): the iOS "Cancel" had no pressed state at all
    // (a transparent overlay and no scale), unlike every other control.
    for (final reduce in [false, true]) {
      testWidgets(
        reduce
            ? 'denied: under reduced motion "Cancel" stays still when pressed'
            : 'iOS: "Cancel" scales to 0.96 while pressed',
        (tester) async {
          phone(tester);
          await tester.pumpWidget(
            MaterialApp(
              theme: travelAppTheme(platform: TargetPlatform.iOS),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: reduce),
                child: child!,
              ),
              home: const Scaffold(
                body: DjlNavBar(
                  title: 'Departure airport',
                  leading: DjlBarLeading.cancel,
                ),
              ),
            ),
          );
          double scale() => tester
              .widget<AnimatedScale>(
                find.ancestor(
                  of: find.widgetWithText(TextButton, 'Cancel'),
                  matching: find.byType(AnimatedScale),
                ),
              )
              .scale;
          expect(scale(), 1);
          final press = await tester.startGesture(
            tester.getCenter(find.text('Cancel')),
          );
          await tester.pump();
          expect(scale(), reduce ? 1 : DjlMotion.pressScale);
          await press.up();
          await tester.pumpAndSettle();
          expect(scale(), 1);
        },
      );
    }
  });

  group('27: the golden harness', () {
    for (final (name, style, light) in const [
      ('a photo asks for light glyphs', SystemUiOverlayStyle.light, true),
      ('denied: Paper keeps dark glyphs', SystemUiOverlayStyle.dark, false),
    ]) {
      testWidgets('the device chrome reads the screen\'s status bar style: '
          '$name', (tester) async {
        harness.applyDevice(
          tester,
          harness.iPhone17Pro,
          const harness.Reader(),
        );
        tester.view.physicalSize = harness.iPhone17Pro.physical;
        await tester.pumpWidget(
          MaterialApp(
            theme: travelAppTheme(platform: TargetPlatform.iOS),
            home: harness.DeviceChrome(
              device: harness.iPhone17Pro,
              child: AnnotatedRegion<SystemUiOverlayStyle>(
                value: style,
                child: const ColoredBox(color: DjlColor.desk),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        final clock = tester.widget<Text>(find.text('9:41'));
        expect(clock.style!.color, light ? DjlColor.onInk : DjlColor.ink);
      });
    }

    test('the harness themes with the app theme', () {
      final source = File('test/goldens/harness.dart').readAsStringSync();
      expect(source, contains('theme: travelAppTheme(platform:'));
    });
  });

  group('28: retired components', () {
    test('no car stub card ships: cars render their own result card', () {
      final cards = File('lib/ui/cards.dart').readAsStringSync();
      expect(cards, isNot(contains('class CarStubCard')));
      expect(cards, isNot(contains('class CarSpec')));
    });
  });
}

/// A plain page route for a test navigator's first page.
Route<void> _plainRoute(Widget page) =>
    MaterialPageRoute<void>(builder: (_) => page);

Future<void> _loadGeist() async {
  final bytes = File('assets/fonts/Geist-Latin.ttf').readAsBytesSync();
  final loader = FontLoader(DjlType.family)
    ..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
  await loader.load();
}

/// The lines [paragraph] sets [text] on: its distinct line tops.
int _lineCount(RenderParagraph paragraph, String text) => paragraph
    .getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: text.length),
    )
    .map((box) => box.top.round())
    .toSet()
    .length;

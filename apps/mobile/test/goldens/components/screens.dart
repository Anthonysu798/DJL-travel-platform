// Screen compositions of the design system (F1c follow-ups): components
// composed at full screen size through the harness (shootScreen) on iOS and
// Android, so the PNGs live with the component goldens under
// components/screens/.
//
// - Checkout's quote document with the floating price stub in the pay phase
//   (PM decision 74), at rest and checking payment; the title keeps every
//   word whole at 150% and 200% with the photo under it (decision 75).
// - The trip receipt with the refund tracker pending and settled (the pill
//   after the fill, rails joined marker to marker).
// - My Trips' stubs, whose titles never break inside a word.
// - The price details sheet over a pushed detail route: the status bar and
//   home indicator draw above the navigator and its scrim.
// - F1d: the offer detail laid out through every OfferKindView hook (the
//   hero photograph under the glass back, the category lead, the
//   Cancellation section before Price details, the floating price stub),
//   at rest and scrolled to the Paper bar.
//
// Composition only: synthetic data, lib/ui components, no feature screens
// (the screen packages own those goldens). Registered by
// components_goldens_test.dart; update with:
//   flutter test test/goldens/components_goldens_test.dart --update-goldens \
//     --name 'screen'
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/hotels/presentation/widgets/hotel_kind_view.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/fixtures.dart';
import '../component_sheets.dart' show stayPhoto;
import '../harness.dart';

void _noop() {}
void _noopBool(bool _) {}

const _payPhase = ['Pay USD 486.00', 'Checking payment'];

/// Checkout's top: the quote document, the payment group and the consent
/// row, with the price stub floating over the page's foot.
class _Checkout extends StatelessWidget {
  const _Checkout({this.busy = false});

  final bool busy;

  @override
  Widget build(BuildContext context) {
    final action = busy ? 'Checking payment' : 'Pay USD 486.00';
    return Scaffold(
      backgroundColor: DjlColor.desk,
      body: PriceStubLayout(
        stub: PriceStub(
          lead: 'The Harbourfront',
          caption: 'Jan 8 – 10 · 2 nights',
          action: action,
          leadIsAmount: false,
          busy: busy,
          onAction: _noop,
          onOpen: _noop,
          ground: DjlColor.desk,
          // Only the pay phase's other label (decision 74).
          reserveLabels: _payPhase.where((label) => label != action),
        ),
        builder: (context, footer) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const DjlNavBar(title: 'Checkout', onBack: _noop),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  DjlSpace.document,
                  DjlSpace.xxs,
                  DjlSpace.document,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const QuoteDocument(
                      title: 'The Harbourfront',
                      subtitle: 'Lake View King · 1 guest',
                      photo: stayPhoto,
                      state: QuoteState.quoted,
                      route: DatedRoute(
                        from: RouteAnchor(
                          label: 'Check-in',
                          value: '15:00',
                          detail: 'Fri, Jan 8, 2027',
                        ),
                        to: RouteAnchor(
                          label: 'Check-out',
                          value: '11:00',
                          detail: 'Sun, Jan 10, 2027',
                        ),
                        span: '2 nights',
                      ),
                      zoneNote: 'Times shown in Toronto time',
                      total: 'USD 486.00',
                      expires: 'Wed, Dec 9, 2026 · 08:59 (Toronto time)',
                      tier: TierBlock(
                        'USD 25.00 fee until Thu, Jan 7, 2027 · 15:00 '
                        '(Toronto time)',
                        tier: TierTone.fee,
                      ),
                    ),
                    const SizedBox(height: DjlSpace.xxl),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4),
                      child: SectionHead('Test payment'),
                    ),
                    const SizedBox(height: DjlSpace.sm),
                    ChoiceGroup<String>(
                      label: 'Mock payment method',
                      value: 'approved',
                      onChanged: busy ? null : (_) {},
                      options: const [
                        ChoiceOption('approved', 'Approved test payment'),
                        ChoiceOption('declined', 'Declined test payment'),
                        ChoiceOption(
                          'verify',
                          'Test payment with verification',
                        ),
                      ],
                    ),
                    const SizedBox(height: DjlSpace.md),
                    ConsentRow(
                      text:
                          'I accept the total of USD 486.00 and the booking '
                          'terms.',
                      emphasis: 'USD 486.00',
                      value: true,
                      onChanged: busy ? null : _noopBool,
                    ),
                    footer,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

DateGutter _gutter(
  String weekday,
  String day,
  String month, {
  bool next = false,
  bool struck = false,
}) => DateGutter(
  weekday: weekday,
  day: day,
  month: month,
  next: next,
  struck: struck,
);

/// My Trips' ledger: the large title, then trips grouped by date.
class _Trips extends StatelessWidget {
  const _Trips();

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final padding = MediaQuery.paddingOf(context);
    Widget group(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(4, DjlSpace.xl, 4, DjlSpace.sm),
      child: Semantics(
        header: true,
        child: Text(title, style: t.geist(17, 680)),
      ),
    );
    return Scaffold(
      backgroundColor: DjlColor.desk,
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          DjlSpace.document,
          padding.top + DjlSpace.sm,
          DjlSpace.document,
          padding.bottom + DjlSpace.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Semantics(
                header: true,
                child: Text('My Trips', style: t.largeTitle),
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text('Updated 09:41', style: t.caption),
            ),
            group('Upcoming'),
            TripStubCard(
              gutter: _gutter('Fri', '8', 'Jan', next: true),
              datedLine: 'Fri, Jan 8',
              icon: TravelIcons.hotel,
              title: 'The Harbourfront',
              route: const TripRoute(
                from: 'Jan 8',
                to: 'Jan 10',
                span: '2 nights',
              ),
              status: const StatusPill(
                'Booking confirmed',
                tone: DjlTone.success,
                icon: TravelIcons.check,
              ),
              meta: 'Toronto · Lake View King',
              total: 'USD 486.00',
              semanticLabel:
                  'View trip: The Harbourfront, Booking confirmed, Jan 8 to '
                  'Jan 10',
              onTap: _noop,
            ),
            const SizedBox(height: DjlSpace.sm),
            TripStubCard(
              gutter: _gutter('Sun', '14', 'Mar'),
              datedLine: 'Sun, Mar 14',
              icon: TravelIcons.hotel,
              title: 'Kingfisherpromenade Suites',
              route: const TripRoute(
                from: 'Mar 14',
                to: 'Mar 16',
                span: '2 nights',
              ),
              status: const StatusPill(
                'Booking confirmed',
                tone: DjlTone.success,
                icon: TravelIcons.check,
              ),
              meta: 'Halifax · Harbour Queen',
              total: 'USD 312.00',
              semanticLabel:
                  'View trip: Kingfisherpromenade Suites, Booking confirmed, '
                  'Mar 14 to Mar 16',
              onTap: _noop,
            ),
            group('Cancelled and declined'),
            TripStubCard(
              gutter: _gutter('Sat', '6', 'Feb', struck: true),
              datedLine: 'Sat, Feb 6',
              icon: TravelIcons.hotel,
              title: 'Hôtel Rive Gauche',
              route: const TripRoute(
                from: 'Feb 6',
                to: 'Feb 8',
                span: '2 nights',
                struck: true,
              ),
              status: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: const [
                  StatusPill('Booking cancelled'),
                  StatusPill('Refund settled', tone: DjlTone.success),
                ],
              ),
              meta: 'Québec City · Queen Room',
              cancelled: true,
              semanticLabel:
                  'View trip: Hôtel Rive Gauche, Booking cancelled, Feb 6 to '
                  'Feb 8',
              onTap: _noop,
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens hotel detail over this page, then its price details sheet, once
/// the first frame is up.
class _SheetOverRoute extends StatefulWidget {
  const _SheetOverRoute();

  @override
  State<_SheetOverRoute> createState() => _SheetOverRouteState();
}

class _SheetOverRouteState extends State<_SheetOverRoute> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const _Detail()));
    });
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(backgroundColor: DjlColor.desk);
}

class _Detail extends StatefulWidget {
  const _Detail();

  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      showPriceDetailsSheet(
        context,
        const PriceDetailsSheet(
          rows: [
            LedgerRow('Per night', 'USD 243.00'),
            LedgerRow('Base price', 'USD 432.00'),
            LedgerRow('Taxes', 'USD 54.00'),
          ],
          total: LedgerTotal(
            'Stay total',
            'USD 486.00',
            caption: '2 nights · 1 guest',
          ),
          tier: TierBlock(
            'USD 25.00 fee until Thu, Jan 7, 2027 · 15:00 (Toronto time)',
            tier: TierTone.fee,
          ),
          stub: Padding(
            padding: EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: PriceStub(
              lead: 'USD 486.00',
              caption: '2 nights · Jan 8 – 10',
              action: 'Review final quote',
              onAction: _noop,
              onOpen: _noop,
              sheetOpen: true,
              inFlow: true,
            ),
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Scaffold(
      backgroundColor: DjlColor.paper,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DjlNavBar(
            title: 'Hotel details',
            background: DjlColor.paper,
            onBack: _noop,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              DjlSpace.gutter,
              DjlSpace.xs,
              DjlSpace.gutter,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PhotoFrame(image: stayPhoto, aspectRatio: 1.6),
                const SizedBox(height: DjlSpace.lg),
                DocumentTitle('The Harbourfront', style: t.title1),
                const SizedBox(height: 4),
                Text('Toronto', style: t.geist(16, 450, color: t.secondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A stay as the API sends it (synthetic), with its photo, category,
/// amenities, local times and a fee tier.
final _stay = Offer.fromJson({
  ...hotelOffer.toJson(),
  'id': 'hotel-toronto-harbourfront',
  'title': 'The Harbourfront',
  'subtitle': 'Toronto, Ontario, Canada',
  'totalMinor': 48600,
  'baseMinor': 43000,
  'taxMinor': 5600,
  'unitMinor': 24300,
  'terms': 'Cancel before the deadline for a refund less a USD 25.00 fee.',
  'details': {
    ...hotelOffer.details,
    'guests': 1,
    'room': 'Lake View King',
    'photoPath': '/images/stays/harbourfront.webp',
    'category': 'waterfront',
    'amenities': ['Wi-Fi', 'Air conditioning', 'Pool'],
    'timeZone': 'America/Toronto',
    'localCheckInTime': '15:00',
    'localCheckOutTime': '11:00',
    'cancellationDeadline': '2027-02-05T15:00:00',
    'cancellationTimeZone': 'America/Toronto',
    'cancellationDeadlineAt': '2027-02-05T20:00:00.000Z',
    'cancellation': {
      'tier': 'fee',
      'feeMinor': 2500,
      'deadlineAt': '2027-02-05T20:00:00.000Z',
    },
  },
});

/// The hotel view with every detail hook adopted, as a screen package will
/// adopt them: the photograph as the hero (out of the page), the category
/// as the lead, and the cancellation timeline as its own section.
class _HookedStayView extends HotelKindView {
  const _HookedStayView();

  @override
  Widget? offerHero(BuildContext context, Offer offer) => PhotoHero(
    tag: stayPhotoHeroTag(offer.id),
    child: const PhotoFrame(
      image: stayPhoto,
      radius: 0,
      semanticLabel: 'The Harbourfront · synthetic property photo',
    ),
  );

  @override
  List<Widget> offerLead(BuildContext context, Offer offer) {
    final t = DjlType.of(context);
    return [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: DjlColor.desk,
            borderRadius: BorderRadius.circular(DjlRadius.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const TravelIcon(
                TravelIcons.property,
                size: 16,
                color: DjlColor.ink,
                scaleWithText: true,
              ),
              const SizedBox(width: 6),
              Text('Waterfront', style: t.label),
            ],
          ),
        ),
      ),
    ];
  }

  /// The kind's sections from the stay panel on: the photo is the hero
  /// and the category the lead.
  @override
  List<Widget> offerSections(BuildContext context, Offer offer) {
    final sections = super.offerSections(context, offer);
    final panel = sections.indexWhere((section) => section is HotelStayPanel);
    return sections.sublist(panel);
  }

  @override
  Widget? offerCancellationTimeline(
    BuildContext context,
    Offer offer,
    DateTime now,
  ) => const CancellationTimeline(
    live: false,
    steps: [
      TimelineStep(when: 'When you book', what: 'USD 486.00 online'),
      TimelineStep(
        when: 'Cancelling now',
        what: 'USD 25.00 fee until Fri, Feb 5, 2027 · 15:00 (Toronto time)',
        tier: TierTone.fee,
        current: true,
      ),
      TimelineStep(
        when: 'Check-in · Sat, Feb 6 15:00',
        what: 'No refund after check-in',
      ),
    ],
  );
}

/// The hooked detail with the app's services (clock, navigator) in scope,
/// pushed over a blank page so it shows its Back.
Future<Widget> _heroDetail() async {
  final services = testServices(await testSession());
  return AppScope(
    services: services,
    child: Navigator(
      pages: [
        const MaterialPage<void>(child: ColoredBox(color: DjlColor.desk)),
        MaterialPage<void>(
          child: OfferDetails(
            offer: _stay,
            priceStub: true,
            priceStubCaption: '2 nights · Feb 6 – 8',
            kindView: const _HookedStayView(),
          ),
        ),
      ],
      onDidRemovePage: (_) {},
    ),
  );
}

Future<void> _shoot(
  WidgetTester tester,
  Device device,
  String name,
  Widget screen, {
  Reader reader = const Reader(),
}) => shootScreen(
  tester,
  path: 'components/screens/${device.name}/${name}_${reader.tag}.png',
  device: device,
  reader: reader,
  screen: screen,
  images: const [stayPhoto],
);

/// Registers the screen compositions' golden tests (called from
/// components_goldens_test.dart, so the paths resolve under test/goldens).
void screenGoldens() {
  for (final device in devices) {
    group('${device.name} screen', () {
      for (final scale in const [1.0, 1.5, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('checkout, pay phase, at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            device,
            'checkout_pay',
            const _Checkout(),
            reader: reader,
          );
        });

        testWidgets('My Trips at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            device,
            'my_trips',
            const _Trips(),
            reader: reader,
          );
        });
      }

      testWidgets('checkout, checking payment: one seam', (tester) async {
        await _shoot(
          tester,
          device,
          'checkout_checking',
          const _Checkout(busy: true),
        );
      });

      for (final scale in const [1.0, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('offer detail under its hero at ${reader.tag}%', (
          tester,
        ) async {
          final screen = await _heroDetail();
          await _shoot(
            tester,
            device,
            'offer_detail_hero',
            screen,
            reader: reader,
          );
          expect(find.text('Hotel details'), findsOneWidget);
        });
      }

      testWidgets('offer detail scrolled to the Paper bar', (tester) async {
        final screen = await _heroDetail();
        await shootScreen(
          tester,
          path:
              'components/screens/${device.name}/offer_detail_hero_'
              'scrolled_100.png',
          device: device,
          screen: screen,
          images: const [stayPhoto],
          prepare: (tester) async {
            await tester.drag(
              find.byType(CustomScrollView),
              const Offset(0, -520),
            );
            await settle(tester);
          },
        );
      });

      testWidgets('the price details sheet over a pushed route keeps the '
          'status bar', (tester) async {
        await _shoot(
          tester,
          device,
          'price_details_over_route',
          const _SheetOverRoute(),
        );
        // The pushed route and its sheet are up.
        expect(find.text('Hotel details'), findsOneWidget);
        expect(find.text('Price details'), findsOneWidget);
      });
    });
  }
}

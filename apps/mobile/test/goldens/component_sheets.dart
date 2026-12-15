// The component sheets the goldens render: every component of
// docs/design/mobile.md section 5 in its listed states, with synthetic data
// only.
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/shared/widgets/travel_widgets.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;

import 'harness.dart';

const stayPhoto = AssetImage('assets/images/stays/harbourfront.webp');
const covePhoto = AssetImage('assets/images/home/hero-cove.webp');

void _noop() {}
void _noopBool(bool _) {}

/// A sheet builder and the images it needs precached.
class SheetSpec {
  const SheetSpec(this.name, this.build, {this.images = const []});

  final String name;
  final Widget Function() build;
  final List<ImageProvider> images;
}

final sheets = <SheetSpec>[
  SheetSpec('actions', actionsSheet, images: const [covePhoto]),
  SheetSpec('money', moneySheet),
  SheetSpec('ledger', ledgerSheet),
  SheetSpec('route', routeSheet),
  SheetSpec('documents', documentsSheet, images: const [stayPhoto]),
  SheetSpec('fields', fieldsSheet),
  SheetSpec('pickers', pickersSheet),
  SheetSpec('search', searchSheet, images: const [covePhoto]),
  SheetSpec('notices', noticesSheet),
  SheetSpec('price_stub', priceStubSheet),
  SheetSpec('cards', cardsSheet, images: const [stayPhoto]),
  SheetSpec('trips', tripsSheet),
  SheetSpec('quote', quoteSheet, images: const [stayPhoto]),
  SheetSpec('chrome', chromeSheet, images: const [stayPhoto]),
];

Widget actionsSheet() => Sheet('Actions', [
  const Specimen(
    'DjlPill · ink · rest, busy, disabled',
    Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        DjlPill('Search hotels', icon: TravelIcons.search, onPressed: _noop),
        DjlPill('Checking payment', busy: true, onPressed: _noop),
        DjlPill('Pay USD 486.00'),
      ],
    ),
  ),
  const Specimen(
    'DjlPill · outline · rest, disabled',
    Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        DjlPill('Back to results', tone: PillTone.outline, onPressed: _noop),
        DjlPill('Show more cars', tone: PillTone.outline),
      ],
    ),
  ),
  const Specimen(
    'DjlPill · lemon on Ink · rest, busy, disabled',
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DjlPill(
          'Review final quote',
          tone: PillTone.lemon,
          large: true,
          expand: true,
          onPressed: _noop,
        ),
        SizedBox(height: 10),
        DjlPill(
          'Checking purchase',
          tone: PillTone.lemon,
          large: true,
          expand: true,
          busy: true,
          onPressed: _noop,
        ),
        SizedBox(height: 10),
        DjlPill(
          'Pay USD 486.00',
          tone: PillTone.lemon,
          large: true,
          expand: true,
        ),
      ],
    ),
    onInk: true,
  ),
  const Specimen(
    'DjlPill · expand · trailing glyph',
    DjlPill(
      'Check My Trips',
      expand: true,
      trailingIcon: TravelIcons.next,
      onPressed: _noop,
    ),
  ),
  const Specimen(
    'DjlPill · busy keeps the width: ink, outline, a glyph, trailing',
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BusyPair(DjlPill('Save details', onPressed: _noop)),
        _BusyPair(DjlPill('Retry', tone: PillTone.outline, onPressed: _noop)),
        _BusyPair(
          DjlPill('Search', icon: TravelIcons.search, onPressed: _noop),
        ),
        _BusyPair(
          DjlPill(
            'Next',
            trailingIcon: TravelIcons.next,
            tone: PillTone.outline,
            onPressed: _noop,
          ),
        ),
      ],
    ),
  ),
  const Specimen(
    'DjlPill · expand, rest and busy (the ring beside its label)',
    Column(
      children: [
        DjlPill('Save traveler details', expand: true, onPressed: _noop),
        SizedBox(height: 10),
        DjlPill(
          'Save traveler details',
          expand: true,
          busy: true,
          onPressed: _noop,
        ),
      ],
    ),
  ),
  const Specimen(
    'TextAction · rest, disabled',
    Wrap(
      spacing: 18,
      children: [
        TextAction('Use saved details', onPressed: _noop),
        TextAction('Create account'),
      ],
    ),
  ),
  Specimen(
    'FrostedCircle · back, refresh over a photograph',
    SizedBox(
      height: 120,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const PhotoFrame(image: covePhoto, radius: DjlRadius.card),
          Positioned(
            left: 16,
            top: 16,
            child: FrostedCircle(
              icon: TravelIcons.back,
              label: 'Back',
              onPressed: _noop,
            ),
          ),
          Positioned(
            right: 16,
            top: 16,
            child: FrostedCircle(
              icon: TravelIcons.refresh,
              label: 'Refresh trips',
              onPressed: _noop,
            ),
          ),
        ],
      ),
    ),
  ),
  Specimen(
    'Pressable · a labelled region',
    Pressable(
      onTap: _noop,
      semanticLabel: 'Open Toronto',
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: DjlColor.paper,
          borderRadius: BorderRadius.circular(DjlRadius.control),
        ),
        child: const Text('Toronto, Ontario'),
      ),
    ),
  ),
  const Specimen(
    'TextAction · a glyph on the first line (F1d: Copy)',
    Wrap(
      spacing: 16,
      children: [
        TextAction('Copy', icon: TravelIcons.copy, onPressed: _noop),
        TextAction('Booking help', icon: TravelIcons.help, onPressed: _noop),
      ],
    ),
  ),
  Specimen(
    'BusyRing · still under reduced motion (F1d)',
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: const Wrap(
          spacing: 10,
          children: [
            DjlPill('Checking payment', busy: true, onPressed: _noop),
            DjlPill(
              'Saving',
              tone: PillTone.outline,
              busy: true,
              onPressed: _noop,
            ),
          ],
        ),
      ),
    ),
  ),
]);

Widget moneySheet() => Sheet('Money and status', [
  Specimen(
    'Amount · XL, L, M, S, on Ink',
    Builder(
      builder: (context) {
        final t = DjlType.of(context);
        return Wrap(
          spacing: 16,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            Amount('USD 486.00', figure: t.figXL),
            Amount('USD 486.00', figure: t.figL),
            const Amount('USD 486.00'),
            Amount('USD 213.50', figure: t.figS),
            Container(
              padding: const EdgeInsets.all(10),
              color: DjlColor.ink,
              child: const Amount('USD 438.50', onInk: true),
            ),
          ],
        );
      },
    ),
  ),
  const Specimen(
    'StatusPill · success, warning, error, neutral, ink, glyph',
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        StatusPill('Booking confirmed', tone: DjlTone.success),
        StatusPill('Payment pending', tone: DjlTone.warning),
        StatusPill('Payment declined', tone: DjlTone.error),
        StatusPill('Cancelled'),
        StatusPill('Issued', tone: DjlTone.ink),
        StatusPill(
          'Refund settled',
          tone: DjlTone.success,
          icon: TravelIcons.included,
        ),
      ],
    ),
  ),
  const Specimen(
    'TierLine · free, fee, late, ended, none',
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TierLine(
          'Free cancellation until Thu, Jan 7, 2027 · 15:00 (Toronto time)',
          tier: TierTone.free,
        ),
        SizedBox(height: 8),
        TierLine(
          'USD 25.00 fee until Thu, Jan 7, 2027 · 15:00 (Toronto time)',
          tier: TierTone.fee,
        ),
        SizedBox(height: 8),
        TierLine('USD 60.00 fee until check-in', tier: TierTone.late),
        SizedBox(height: 8),
        TierLine('Free cancellation has ended.', tier: TierTone.ended),
        SizedBox(height: 8),
        TierLine('No refund after booking.', tier: TierTone.none),
      ],
    ),
  ),
  const Specimen(
    'TierBlock · free, fee, ended, none',
    Column(
      children: [
        TierBlock('Free cancellation until Thu, Jan 7', tier: TierTone.free),
        SizedBox(height: 8),
        TierBlock(
          'USD 25.00 fee until Thu, Jan 7, 2027 · 15:00 (Toronto time)',
          tier: TierTone.fee,
        ),
        SizedBox(height: 8),
        TierBlock(
          'The cancellation deadline has passed.',
          tier: TierTone.ended,
        ),
        SizedBox(height: 8),
        TierBlock('No refund after booking.', tier: TierTone.none),
      ],
    ),
  ),
  const Specimen(
    'TierBlock · labelled, with the late note (F1d)',
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TierBlock(
          'USD 40.00 fee until Thu, Jan 7, 2027 · 15:00 (Toronto time)',
          tier: TierTone.late,
          label: 'Cancellation',
          note: 'Free cancellation has ended.',
        ),
        SizedBox(height: 8),
        TierBlock(
          'No refund after booking.',
          tier: TierTone.none,
          label: 'Cancellation',
        ),
      ],
    ),
  ),
]);

Widget ledgerSheet() => Sheet('Ledger', [
  Specimen(
    'LedgerRow · amounts, a toned amount, a note, text values',
    _paper(
      const Column(
        children: [
          LedgerRow('Per night', 'USD 243.00'),
          LedgerRow('Base price', 'USD 432.00'),
          LedgerRow('Taxes', 'USD 54.00', note: 'Included in the total'),
          LedgerRow('Due at property', 'USD 15.00', tone: DjlTone.warning),
          LedgerRow.text('Traveler', 'Sample Traveler'),
          LedgerRow.text('Payment', 'Paid'),
        ],
      ),
    ),
  ),
  Specimen(
    'LedgerTotal · under the double rule',
    _paper(
      const LedgerTotal(
        'Stay total',
        'USD 486.00',
        caption: '2 nights · 1 guest',
      ),
    ),
  ),
  Specimen(
    'Hairline, DoubleRule',
    _paper(
      const Column(children: [Hairline(), SizedBox(height: 16), DoubleRule()]),
    ),
  ),
  const Specimen(
    'StampRow · quote expires, updated',
    Column(
      children: [
        StampRow(
          label: 'Quote expires',
          value: 'Wed, Dec 9, 2026 · 08:59 (Toronto time)',
        ),
        SizedBox(height: 8),
        StampRow(label: 'Updated', value: '09:41', icon: TravelIcons.refresh),
      ],
    ),
  ),
  Specimen(
    'BookingLine (shared) · amount, text value, total',
    _paper(
      const Column(
        children: [
          BookingLine('Pay now', 'USD 471.00'),
          BookingLine(
            'Cancellation',
            'Free until Thu, Jan 7, 2027 · 15:00 (Toronto time)',
          ),
          BookingLine('Stay total', 'USD 486.00', emphasis: true),
        ],
      ),
    ),
  ),
]);

Widget routeSheet() => Sheet('Route', [
  const Specimen(
    'RouteLine · with a tag, with the plane disc, RouteTag, PlaneDisc',
    Column(
      children: [
        RouteLine(middle: RouteTag('2 nights')),
        SizedBox(height: 10),
        RouteLine(middle: PlaneDisc()),
        SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            RouteTag('4 h 55 min'),
            RouteTag('3 days'),
            PlaneDisc(size: 36),
          ],
        ),
      ],
    ),
  ),
  Specimen(
    'DatedRoute · times with dates',
    _paper(
      const DatedRoute(
        from: RouteAnchor(
          label: 'Check-in',
          value: '15:00',
          detail: 'Fri, Jan 8',
        ),
        to: RouteAnchor(
          label: 'Check-out',
          value: '11:00',
          detail: 'Sun, Jan 10',
        ),
        span: '2 nights',
      ),
    ),
  ),
  Specimen(
    'DatedRoute · in a 280 pt column the ends fit but not the span between '
    'them: it stacks with the span whole instead of cutting it (R3)',
    _paper(
      const Align(
        alignment: AlignmentDirectional.centerStart,
        child: SizedBox(
          width: 280,
          child: DatedRoute(
            from: RouteAnchor(
              label: 'Depart',
              value: '22:30',
              detail: 'Sun, Feb 7',
            ),
            to: RouteAnchor(
              label: 'Arrive',
              value: '06:15',
              detail: 'Mon, Feb 8',
            ),
            span: '12 h 15 min · 2 stops',
          ),
        ),
      ),
    ),
  ),
  Specimen(
    'DatedRoute · on Ink',
    const DatedRoute(
      from: RouteAnchor(label: 'Pick-up', value: '10:00', detail: 'Fri, Jan 8'),
      to: RouteAnchor(label: 'Drop-off', value: '10:00', detail: 'Mon, Jan 11'),
      span: '3 days',
      onInk: true,
    ),
    onInk: true,
  ),
  Specimen(
    'CancellationTimeline · fee in force, then ended and none',
    _paper(
      const CancellationTimeline(
        steps: [
          TimelineStep(when: 'When you book', what: 'USD 486.00 online'),
          TimelineStep(
            when: 'Cancelling now',
            what: 'USD 25.00 fee until Thu, Jan 7, 2027 · 15:00 (Toronto time)',
            tier: TierTone.fee,
            current: true,
          ),
          TimelineStep(
            when: 'Check-in · Fri, Jan 8, 2027 · 15:00',
            what: 'No refund after check-in.',
            tier: TierTone.none,
          ),
        ],
      ),
    ),
  ),
  Specimen(
    'CancellationTimeline · free, ended step',
    _paper(
      const CancellationTimeline(
        steps: [
          TimelineStep(
            when: 'Until Thu, Jan 7 · 15:00',
            what: 'Free cancellation',
            tier: TierTone.free,
            ended: true,
          ),
          TimelineStep(
            when: 'Cancelling now',
            what: 'Free cancellation has ended.',
            tier: TierTone.ended,
            current: true,
          ),
        ],
      ),
    ),
  ),
  const Specimen(
    'DatedRoute · ends that do not fit stack at 100% (220 pt column, F1d)',
    Align(
      alignment: AlignmentDirectional.centerStart,
      child: SizedBox(
        width: 220,
        child: DatedRoute(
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
      ),
    ),
  ),
  const Specimen(
    'DatedRoute · a cancelled booking, struck and muted (F1d)',
    DatedRoute(
      from: RouteAnchor(
        label: 'Check-in',
        value: '15:00',
        detail: 'Fri, Jan 8',
      ),
      to: RouteAnchor(
        label: 'Check-out',
        value: '11:00',
        detail: 'Sun, Jan 10',
      ),
      span: '2 nights',
      struck: true,
    ),
  ),
]);

Widget documentsSheet() => Sheet('Documents', [
  const Specimen(
    'PhotoFrame · loaded, missing',
    Row(
      children: [
        Expanded(child: PhotoFrame(image: stayPhoto, aspectRatio: 1.4)),
        SizedBox(width: 12),
        Expanded(child: PhotoFrame(image: null, aspectRatio: 1.4)),
      ],
    ),
  ),
  Specimen(
    'DjlDocument · face, seam, stub',
    DjlDocument(
      padding: const EdgeInsets.all(DjlSpace.xs),
      child: Builder(
        builder: (context) {
          final t = DjlType.of(context);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text('The Harbourfront', style: t.cardTitle),
              ),
              const Hairline(),
              const SizedBox(height: 8),
              const DjlStub(
                child: LedgerRow(
                  'Stay total · 2 nights',
                  'USD 486.00',
                  strong: true,
                ),
              ),
            ],
          );
        },
      ),
    ),
  ),
  const Specimen(
    'SectionHead · with a text action',
    SectionHead(
      'Traveler details',
      action: 'Use saved details',
      onAction: _noop,
    ),
  ),
  const Specimen(
    'StatusCard · warning, neutral, error',
    Column(
      children: [
        StatusCard(
          message:
              'Payment confirmation is pending. Retry to check the same purchase.',
          detail: 'The payment service did not answer in time.',
          tone: DjlTone.warning,
        ),
        SizedBox(height: 8),
        StatusCard(message: TravelFailure.quoteUsedMessage),
        SizedBox(height: 8),
        StatusCard(
          message:
              'The test payment was declined. Choose another test payment and try again.',
          tone: DjlTone.error,
        ),
      ],
    ),
  ),
  const Specimen(
    'StampRow · the place never breaks inside its parentheses (F1d)',
    Align(
      alignment: AlignmentDirectional.centerStart,
      child: SizedBox(
        width: 250,
        child: StampRow(
          label: 'Quote expires',
          value: 'Wed, Dec 9, 2026 · 08:59 (Toronto time)',
        ),
      ),
    ),
  ),
]);

Widget fieldsSheet() => Sheet('Fields', [
  Specimen(
    'BrandField · rest with helper, error, read-only',
    Column(
      children: [
        BrandField(
          controller: TextEditingController(text: 'Sample Traveler'),
          label: 'Traveler name (optional)',
          helper: 'As shown on the travel document',
        ),
        const SizedBox(height: 16),
        BrandField(
          controller: TextEditingController(text: 'sample@'),
          label: 'Contact email (optional)',
          error:
              'Enter a contact email like name@example.com, or leave it blank.',
        ),
        const SizedBox(height: 16),
        BrandField(
          controller: TextEditingController(text: 'Sample Traveler'),
          label: 'Lead driver name',
          readOnly: true,
        ),
      ],
    ),
  ),
  Specimen('BrandField · focused', _FocusedField()),
  Specimen(
    'ConsentRow · unchecked, checked, disabled',
    _paper(
      const Column(
        children: [
          ConsentRow(
            text: 'I accept the total of USD 486.00 and the booking terms.',
            emphasis: 'USD 486.00',
            value: false,
            onChanged: _noopBool,
          ),
          ConsentRow(
            text: 'I accept the total of USD 486.00 and the booking terms.',
            emphasis: 'USD 486.00',
            value: true,
            onChanged: _noopBool,
          ),
          ConsentRow(
            text: 'I accept the total of USD 486.00 and the booking terms.',
            emphasis: 'USD 486.00',
            value: true,
            onChanged: null,
          ),
        ],
      ),
    ),
  ),
  Specimen(
    'ChoiceGroup · selected, unselected, disabled',
    ChoiceGroup<String>(
      label: 'Mock payment method',
      value: 'approved',
      onChanged: (_) {},
      options: const [
        ChoiceOption('approved', 'Approved test payment'),
        ChoiceOption('declined', 'Declined test payment'),
        ChoiceOption(
          'verify',
          'Test payment with verification',
          enabled: false,
        ),
      ],
    ),
  ),
  Specimen(
    'DjlStepper · at min, in between, at max',
    Column(
      children: [
        for (final value in [1, 2, 9])
          DjlStepper(
            label: 'Guests',
            value: value,
            min: 1,
            max: 9,
            onChanged: (_) {},
            describe: (n) => n == 1 ? '1 guest' : '$n guests',
          ),
      ],
    ),
  ),
  Specimen(
    'BrandField · the suffix its own control, the helper its hint; a long '
    'placeholder wraps (F1d)',
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BrandField(
          controller: TextEditingController(),
          label: 'Password',
          helper: 'Use at least 15 characters',
          obscureText: true,
          suffix: IconButton(
            tooltip: 'Show password',
            onPressed: _noop,
            icon: const TravelIcon(
              TravelIcons.showPassword,
              size: 20,
              color: DjlColor.ink,
            ),
          ),
        ),
        const SizedBox(height: 14),
        BrandField(
          controller: TextEditingController(),
          label: 'Where from?',
          placeholder: 'Search city, airport or a three-letter code',
          privateInput: false,
        ),
      ],
    ),
  ),
]);

class _FocusedField extends StatefulWidget {
  @override
  State<_FocusedField> createState() => _FocusedFieldState();
}

class _FocusedFieldState extends State<_FocusedField> {
  final _focus = FocusNode();
  final _text = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BrandField(
    controller: _text,
    focusNode: _focus,
    label: 'Destination',
    placeholder: 'City, area or property name',
  );
}

Widget pickersSheet() => Sheet('Pickers', [
  Specimen(
    'RangeCalendar · today, struck days, start, Lemon range, end',
    _paper(
      RangeCalendar(
        months: [DateTime(2027, 1)],
        today: DateTime(2027, 1, 5),
        firstDay: DateTime(2027, 1, 5),
        lastDay: DateTime(2027, 1, 28),
        start: DateTime(2027, 1, 8),
        end: DateTime(2027, 1, 12),
        onDay: (_) {},
      ),
    ),
  ),
  Specimen(
    'SlotRail · selected Lemon, outside hours struck',
    SlotRail(
      label: 'Pick-up time',
      slots: const ['06:00', '06:30', '07:00', '07:30', '10:00', '10:30'],
      selected: '10:00',
      onSelected: (_) {},
      isAvailable: (slot) => slot.compareTo('07:00') >= 0,
    ),
  ),
]);

const _verticals = [
  VerticalChoice('Hotels', TravelIcons.hotel),
  VerticalChoice('Flights', TravelIcons.flight),
  VerticalChoice('Cars', TravelIcons.car),
];

Widget searchSheet() => Sheet('Search', [
  Specimen(
    'VerticalSwitch · frosted over the cove, Desk tray',
    Column(
      children: [
        // The photo grows with the switch (its glyphs stack above the
        // labels at 150%).
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 92),
          child: Stack(
            children: [
              const Positioned.fill(
                child: PhotoFrame(image: covePhoto, radius: DjlRadius.card),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: VerticalSwitch(
                  choices: _verticals,
                  selected: 0,
                  onSelected: (_) {},
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        VerticalSwitch(
          choices: _verticals,
          selected: 1,
          frosted: false,
          onSelected: (_) {},
        ),
      ],
    ),
  ),
  Specimen(
    'SearchTicket · filled',
    SearchTicket(
      landmark: 'Find a stay',
      face: [
        TicketCell(
          label: 'Destination',
          icon: TravelIcons.location,
          value: 'Toronto',
          valueStyle: const TextStyle(fontSize: 24),
          onTap: _noop,
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Hairline(),
        ),
        const _Dates(),
      ],
      stubLead: const TicketCell(
        label: 'Guests',
        icon: TravelIcons.guests,
        value: '1 guest',
        onTap: _noop,
      ),
      action: const DjlPill(
        'Search hotels',
        icon: TravelIcons.search,
        large: true,
        onPressed: _noop,
      ),
    ),
  ),
  const Specimen(
    'SearchTicket · empty with the next dot, invalid, error line',
    SearchTicket(
      landmark: 'Find a stay',
      face: [
        TicketCell(
          label: 'Destination',
          icon: TravelIcons.location,
          placeholder: 'Where to?',
          next: true,
          error: 'Enter a destination.',
          onTap: _noop,
        ),
      ],
      stubLead: TicketCell(
        label: 'Guests',
        icon: TravelIcons.guests,
        value: '1 guest',
        onTap: _noop,
      ),
      action: DjlPill('Search hotels', large: true, onPressed: _noop),
      error: 'Enter a destination.',
    ),
  ),
  const Specimen(
    'SearchTicket · locked while a search runs',
    SearchTicket(
      landmark: 'Rent a car',
      locked: true,
      face: [
        TicketCell(
          label: 'Pick-up',
          value: 'YYZ',
          detail: 'Toronto Pearson Airport',
          onTap: _noop,
        ),
        TicketCell(
          label: 'Drop-off',
          placeholder: 'Choose a counter',
          next: true,
        ),
      ],
      stubLead: TicketCell(label: 'Driver age', value: '25–69'),
      action: DjlPill('Search cars', large: true, busy: true, onPressed: _noop),
    ),
  ),
  const Specimen(
    'TicketCell · the next dot beside a trailing label with a glyph',
    SearchTicket(
      landmark: 'Find a flight',
      face: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TicketCell(
                label: 'Depart',
                value: 'Sat, Jan 9',
                detail: '2027',
                spokenValue: 'Sat, Jan 9, 2027',
                icon: TravelIcons.calendar,
                onTap: _noop,
              ),
            ),
            Expanded(
              child: TicketCell(
                label: 'Return',
                placeholder: 'Add return',
                icon: TravelIcons.calendar,
                next: true,
                end: true,
                onTap: _noop,
              ),
            ),
          ],
        ),
      ],
      stubLead: TicketCell(
        label: 'Passengers',
        icon: TravelIcons.guests,
        value: '1 passenger · Any cabin',
        onTap: _noop,
      ),
      action: DjlPill('Search flights', large: true, onPressed: _noop),
    ),
  ),
  const Specimen(
    'TicketCell · the next dot in the stub, inside its margin at every size',
    SearchTicket(
      landmark: 'Find a stay',
      face: [
        TicketCell(
          label: 'Destination',
          icon: TravelIcons.location,
          value: 'Toronto',
          onTap: _noop,
        ),
      ],
      stubLead: TicketCell(
        label: 'Guests',
        icon: TravelIcons.guests,
        placeholder: 'Add guests',
        next: true,
        onTap: _noop,
      ),
      action: DjlPill('Search hotels', large: true, onPressed: _noop),
    ),
  ),
  const Specimen(
    'SearchStub · results header',
    SearchStub(
      title: 'Toronto',
      subtitle: 'Fri, Jan 8 – Sun, Jan 10 · 1 guest',
      onTap: _noop,
    ),
  ),
  const Specimen(
    'DjlChip · off, on, held, disabled',
    Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        DjlChip(
          label: 'Refundable only',
          selected: false,
          onSelected: _noopBool,
        ),
        DjlChip(label: 'Lowest total', selected: true, onSelected: _noopBool),
        DjlChip(
          label: 'Nonstop',
          selected: true,
          held: true,
          onSelected: _noopBool,
        ),
        DjlChip(label: 'Manual', selected: false, onSelected: null),
      ],
    ),
  ),
  Specimen(
    'SearchTicket · a party too long beside the action stacks at 100% '
    '(300 pt, F1d)',
    Align(
      alignment: AlignmentDirectional.centerStart,
      child: SizedBox(
        width: 300,
        child: SearchTicket(
          landmark: 'Find a flight',
          face: const [SizedBox(height: 4)],
          stubLead: const TicketCell(
            label: 'Passengers',
            value: '9 passengers',
            detail: 'Premium Economy',
            icon: TravelIcons.guests,
            onTap: _noop,
          ),
          action: const DjlPill(
            'Search flights',
            icon: TravelIcons.search,
            large: true,
            onPressed: _noop,
          ),
        ),
      ),
    ),
  ),
  const Specimen(
    'DjlChip · off and on keep one width; a long label wraps between '
    'words (260 pt, F1d)',
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            DjlChip(label: 'Nonstop', selected: false, onSelected: _noopBool),
            DjlChip(label: 'Nonstop', selected: true, onSelected: _noopBool),
          ],
        ),
        SizedBox(height: 8),
        // Wide enough for the label's longest word at 200% beside the
        // check, as a phone's chip row is, so the label wraps between words.
        SizedBox(
          width: 260,
          child: DjlChip(
            label: 'Free cancellation only, every class',
            selected: true,
            onSelected: _noopBool,
          ),
        ),
      ],
    ),
  ),
]);

class _Dates extends StatelessWidget {
  const _Dates();

  @override
  Widget build(BuildContext context) {
    const checkIn = TicketCell(
      label: 'Check-in',
      value: 'Fri, Jan 8',
      detail: '2027',
      spokenValue: 'Fri, Jan 8, 2027',
      expand: false,
      onTap: _noop,
    );
    const checkOut = TicketCell(
      label: 'Check-out',
      value: 'Sun, Jan 10',
      detail: '2027',
      spokenValue: 'Sun, Jan 10, 2027',
      end: true,
      expand: false,
      onTap: _noop,
    );
    if (djlStacks(context)) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          checkIn,
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: RouteTag('2 nights'),
          ),
          TicketCell(
            label: 'Check-out',
            value: 'Sun, Jan 10',
            detail: '2027',
            spokenValue: 'Sun, Jan 10, 2027',
            expand: false,
            onTap: _noop,
          ),
        ],
      );
    }
    // The anchors size to their dates; the route line takes the middle.
    return const Row(
      children: [
        checkIn,
        Expanded(child: RouteLine(middle: RouteTag('2 nights'))),
        checkOut,
      ],
    );
  }
}

Widget noticesSheet() => Sheet('Notices and states', [
  Specimen(
    'InlineNotice · error with Retry, Retry-After held, 4xx without Retry',
    const Column(
      children: [
        InlineNotice(
          'This action could not be completed. Try again.',
          onRetry: _noop,
        ),
        SizedBox(height: 8),
        InlineNotice(
          TravelFailure.rateLimitedWaitMessage,
          retryHeld: true,
          footer: WaitLine('Try again in 12 seconds.', color: DjlColor.error),
        ),
        SizedBox(height: 8),
        InlineNotice('Choose a different arrival airport.'),
      ],
    ),
  ),
  const Specimen(
    'InlineNotice · warning offline, neutral',
    Column(
      children: [
        InlineNotice(
          'Connection interrupted. Check your connection and try again.',
          tone: DjlTone.warning,
          icon: TravelIcons.offline,
          onRetry: _noop,
        ),
        SizedBox(height: 8),
        InlineNotice(
          'Live prices are unavailable right now. Search still works once the service is back.',
          tone: DjlTone.neutral,
          live: false,
        ),
      ],
    ),
  ),
  const Specimen(
    'WaitLine · Retry paused',
    WaitLine('Try again in 3 seconds.'),
  ),
  Specimen(
    'Skeleton · static (reduced motion)',
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: _paper(
          const Skeleton(
            label: 'Searching hotels',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBlock(height: 120, radius: DjlRadius.inner),
                SizedBox(height: 12),
                SkeletonBlock(width: 220, height: 20),
                SizedBox(height: 8),
                SkeletonBlock(width: 160),
              ],
            ),
          ),
        ),
      ),
    ),
  ),
  Specimen(
    'Toast (iOS) · transient success',
    Builder(
      // Room for the toast at the reader's text size (it wraps at 200%).
      builder: (context) => SizedBox(
        height: 34 + 2 * MediaQuery.textScalerOf(context).scale(15) * 1.3,
        child: const Stack(
          children: [
            // Held past the harness's settle frames (4.8 s), so the golden
            // shows the toast rather than the space it left.
            DjlToast(
              message: 'Traveler details saved.',
              onDone: _noop,
              bottom: 4,
              hold: Duration(minutes: 1),
            ),
          ],
        ),
      ),
    ),
  ),
  const Specimen(
    'UnsupportedKindNotice, UnavailableState',
    Column(
      children: [
        UnsupportedKindNotice(
          'Details for this trip type are not available in this version of the app. Update the app to see them.',
        ),
        UnavailableState(),
      ],
    ),
  ),
  const Specimen(
    'InvitationBlock · signed out',
    InvitationBlock(
      lead: 'Sign in to book, see your trips and manage cancellations.',
      onSignIn: _noop,
      onCreateAccount: _noop,
    ),
  ),
  const Specimen(
    'InsetGroup · IdentityRow, rows, destructive',
    Column(
      children: [
        IdentityRow(label: 'Signed in with email'),
        SizedBox(height: 16),
        InsetGroup(
          header: 'Traveler details',
          children: [
            InsetRow(
              title: 'Saved traveler details',
              value: 'Saved',
              icon: TravelIcons.account,
              onTap: _noop,
            ),
            InsetRow(title: 'Version', value: '0.1.0'),
          ],
        ),
        SizedBox(height: 16),
        InsetGroup(
          children: [
            InsetRow(title: 'Sign out', destructive: true, onTap: _noop),
          ],
        ),
      ],
    ),
  ),
  Specimen(
    'InlineNotice · Retry under a sentence it would squeeze (260 pt, F1d)',
    Align(
      alignment: AlignmentDirectional.centerStart,
      child: SizedBox(
        width: 260,
        child: InlineNotice(
          TravelFailure.messageForCode('unavailable'),
          onRetry: _noop,
        ),
      ),
    ),
  ),
  const Specimen(
    'InsetGroup · the header on the rows\' text; the busy Sign out (F1d)',
    InsetGroup(
      header: 'About',
      children: [
        InsetRow(title: 'Version', value: '1.0.0'),
        InsetRow(
          title: 'Sign out',
          destructive: true,
          trailing: SizedBox.square(
            dimension: 18,
            child: BusyRing(color: DjlColor.error),
          ),
        ),
      ],
    ),
  ),
]);

Widget priceStubSheet() => Sheet('Price stub', [
  const Specimen(
    'PriceStub · amount lead (stacks on a phone), in flow',
    PriceStub(
      lead: 'USD 486.00',
      caption: '2 nights · Jan 8 – 10',
      action: 'Review final quote',
      onAction: _noop,
      onOpen: _noop,
      inFlow: true,
    ),
  ),
  const Specimen(
    'PriceStub · title lead, side by side',
    PriceStub(
      lead: 'The Harbourfront',
      caption: 'Jan 8 – 10 · 2 nights',
      action: 'Pay USD 486.00',
      leadIsAmount: false,
      onAction: _noop,
      onOpen: _noop,
      inFlow: true,
    ),
  ),
  const Specimen(
    'PriceStub · disabled, then busy with the sheet open (one pill width)',
    Column(
      children: [
        PriceStub(
          lead: 'The Harbourfront',
          caption: 'Jan 8 – 10 · 2 nights',
          action: 'Pay USD 486.00',
          leadIsAmount: false,
          onOpen: _noop,
          inFlow: true,
          reserveLabels: ['Checking payment'],
        ),
        SizedBox(height: 12),
        PriceStub(
          lead: 'The Harbourfront',
          caption: 'Jan 8 – 10 · 2 nights',
          action: 'Checking payment',
          leadIsAmount: false,
          busy: true,
          onAction: _noop,
          onOpen: _noop,
          sheetOpen: true,
          inFlow: true,
          reserveLabels: ['Pay USD 486.00'],
        ),
      ],
    ),
  ),
  const Specimen(
    'PriceStub · checkout at phone width in the pay phase (decision 74): '
    'the pill reserves Pay and Checking payment only, so the seam holds '
    'within the phase and the title stays beside it on both phones',
    Column(
      children: [
        _CheckoutStub(
          lead: 'The Harbourfront',
          action: 'Pay USD 486.00',
          labels: _CheckoutStub.payPhase,
        ),
        SizedBox(height: 12),
        _CheckoutStub(
          lead: 'The Harbourfront',
          action: 'Checking payment',
          busy: true,
          labels: _CheckoutStub.payPhase,
        ),
      ],
    ),
  ),
  const Specimen(
    'PriceStub · the pill sized for Pay, Checking payment and Retry same '
    'purchase at once (wider than one phase needs): one pill and one seam '
    'for all three; side by side while ten or more characters of the title '
    'show (411 dp), stacked when fewer would (402 pt)',
    Column(
      children: [
        _CheckoutStub(lead: 'The Harbourfront', action: 'Pay USD 486.00'),
        SizedBox(height: 12),
        _CheckoutStub(
          lead: 'The Harbourfront',
          action: 'Checking payment',
          busy: true,
        ),
        SizedBox(height: 12),
        _CheckoutStub(lead: 'The Harbourfront', action: 'Retry same purchase'),
      ],
    ),
  ),
  const Specimen(
    'PriceStub · checkout at phone width, the pill sized for Pay alone '
    '(as in checkout_ios.png): the whole title beside it',
    _CheckoutStub(
      lead: 'The Harbourfront',
      action: 'Pay USD 486.00',
      reserve: false,
    ),
  ),
  const Specimen(
    'PriceStub · in the sheet column (inside 20 pt gutters) with the '
    'three labels: fewer than ten characters of the title would show, '
    'so it stacks',
    PriceStub(
      lead: 'The Harbourfront',
      caption: 'Jan 8 – 10 · 2 nights',
      action: 'Pay USD 486.00',
      leadIsAmount: false,
      onAction: _noop,
      onOpen: _noop,
      inFlow: true,
      reserveLabels: _CheckoutStub.allLabels,
    ),
  ),
  const Specimen(
    'PriceStub · floating at phone width over the page (1 px float ring)',
    _CheckoutStub(
      lead: 'The Harbourfront',
      action: 'Pay USD 486.00',
      floating: true,
      reserve: false,
    ),
  ),
  const Specimen(
    'PriceStub · placed by the text size (floats at 100 and 130%)',
    Padding(
      padding: EdgeInsets.only(top: 40),
      child: PriceStub(
        lead: 'USD 132.21',
        caption: 'Rental total · 3 days',
        action: 'Review final quote',
        onAction: _noop,
        onOpen: _noop,
        ground: DjlColor.desk,
      ),
    ),
  ),
  const Specimen(
    'PriceDetailsSheet · ledger, double rule, tier, stub foot',
    PriceDetailsSheet(
      rows: [
        LedgerRow('Per night', 'USD 243.00'),
        LedgerRow('Base price', 'USD 432.00'),
        LedgerRow('Taxes', 'USD 54.00'),
        LedgerRow('Due at property', 'USD 15.00', tone: DjlTone.warning),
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
  ),
  const Specimen(
    'PriceStub · checkout: a caption on two lines beside the action (F1d)',
    PriceStub(
      lead: 'The Harbourfront',
      caption: 'Jan 8 – 10 · 2 nights · 1 guest',
      action: 'Pay USD 486.00',
      leadIsAmount: false,
      inFlow: true,
      onAction: _noop,
      onOpen: _noop,
    ),
  ),
  const Specimen(
    'PriceStub · the Retry-After footnote under the action (F1d)',
    PriceStub(
      lead: 'The Harbourfront',
      caption: 'Jan 8 – 10 · 2 nights',
      action: 'Retry same purchase',
      leadIsAmount: false,
      inFlow: true,
      onOpen: _noop,
      footnote: WaitLine(
        'Try again in 12 seconds.',
        announce: false,
        color: DjlColor.onInkQuiet,
      ),
    ),
  ),
  const Specimen(
    'PriceStub · side by side at phone width, the Retry-After line under '
    'the capsule (PM decision 93: the wait never stacks the stub)',
    _FullBleed(
      Padding(
        padding: EdgeInsets.symmetric(horizontal: 10),
        child: PriceStub(
          lead: 'The Harbourfront',
          caption: 'Jan 8 – 10 · 2 nights',
          action: 'Pay USD 486.00',
          leadIsAmount: false,
          inFlow: true,
          onOpen: _noop,
          ground: DjlColor.desk,
          reserveLabels: _CheckoutStub.payPhase,
          footnote: WaitLine(
            'Try again in 12 seconds.',
            announce: false,
            color: DjlColor.onInkQuiet,
          ),
        ),
      ),
    ),
  ),
]);

Widget cardsSheet() => Sheet('Result cards', [
  const Specimen(
    'StayStubCard · rest with photo, fee tier, due at property',
    StayStubCard(
      photo: stayPhoto,
      name: 'The Harbourfront',
      place: 'Toronto, Ontario, Canada',
      roomLine: 'Lake View King · Fri, Jan 8 – Sun, Jan 10',
      tierLine: 'USD 25.00 fee until Thu, Jan 7, 2027 · 15:00 (Toronto time)',
      tier: TierTone.fee,
      stubLabel: 'Stay total · 2 nights',
      unitLine: 'USD 243.00 a night',
      dueAtProperty: 'USD 15.00 due at property',
      total: 'USD 486.00',
      semanticLabel: 'View room: The Harbourfront',
      onTap: _noop,
    ),
  ),
  const Specimen(
    'StayStubCard · missing photo, ended tier',
    StayStubCard(
      name: 'Hôtel Rive Gauche',
      place: 'Québec City, Québec, Canada',
      roomLine: 'Queen Room · Sat, Feb 6 – Mon, Feb 8',
      tierLine: 'Free cancellation has ended.',
      tier: TierTone.ended,
      stubLabel: 'Stay total · 2 nights',
      total: 'USD 318.00',
      semanticLabel: 'View room: Hôtel Rive Gauche',
      onTap: _noop,
    ),
  ),
  const Specimen(
    'FareStubCard · round trip, a stop, next day',
    FareStubCard(
      legs: [
        FareLeg(
          departTime: '08:15',
          departCode: 'YYZ',
          departDate: 'Sat, Jan 9',
          arriveTime: '13:10',
          arriveCode: 'BZE',
          arriveDate: 'Sat, Jan 9',
          duration: '4 h 55 min',
          stops: 'Nonstop',
        ),
        FareLeg(
          departTime: '21:40',
          departCode: 'BZE',
          departDate: 'Sat, Jan 16',
          arriveTime: '06:05',
          arriveCode: 'YYZ',
          arriveDate: 'Sun, Jan 17',
          duration: '7 h 25 min',
          stops: '1 stop · MIA',
          stopCodes: ['MIA'],
          nextDay: true,
        ),
      ],
      fareLine: 'Maple Air · Economy',
      baggage: 'Carry-on included',
      total: 'USD 438.50',
      semanticLabel: 'Fare: YYZ to BZE, USD 438.50',
      onTap: _noop,
    ),
  ),
  const Specimen(
    'FareStubCard · two stops, one dot each on the route line',
    FareStubCard(
      legs: [
        FareLeg(
          departTime: '06:40',
          departCode: 'YVR',
          departDate: 'Sat, Feb 6',
          arriveTime: '20:55',
          arriveCode: 'HND',
          arriveDate: 'Sun, Feb 7',
          duration: '12 h 15 min',
          stops: '2 stops · YYC, NRT',
          stopCodes: ['YYC', 'NRT'],
          nextDay: true,
        ),
      ],
      fareLine: 'Maple Air · Economy Light',
      baggage: 'Personal item only',
      total: 'USD 1,212.40',
      semanticLabel: 'Fare: YVR to HND, USD 1,212.40',
      onTap: _noop,
    ),
  ),
]);

DateGutter _gutter(
  String w,
  String d,
  String m, {
  bool next = false,
  bool struck = false,
}) => DateGutter(weekday: w, day: d, month: m, next: next, struck: struck);

Widget tripsSheet() => Sheet('Ledger of trips', [
  Specimen(
    'TripStubCard · next, upcoming, past, cancelled',
    Column(
      children: [
        TripStubCard(
          gutter: _gutter('Fri', '8', 'Jan', next: true),
          datedLine: 'Fri, Jan 8',
          icon: TravelIcons.hotel,
          title: 'The Harbourfront',
          route: const TripRoute(from: 'Jan 8', to: 'Jan 10', span: '2 nights'),
          status: const StatusPill('Booking confirmed', tone: DjlTone.success),
          meta: 'Toronto · Lake View King',
          total: 'USD 486.00',
          semanticLabel: 'The Harbourfront, Fri, Jan 8',
          onTap: _noop,
        ),
        const SizedBox(height: 12),
        TripStubCard(
          gutter: _gutter('Sat', '9', 'Jan'),
          datedLine: 'Sat, Jan 9',
          icon: TravelIcons.flight,
          title: 'Maple Air · Round trip',
          route: const TripRoute(
            from: 'YYZ',
            to: 'BZE',
            span: '4 h 55 min',
            codes: true,
          ),
          detail: 'Depart 08:15 · Nonstop · Economy',
          status: const StatusPill('Payment pending', tone: DjlTone.warning),
          meta: 'Trip total',
          total: 'USD 438.50',
          semanticLabel: 'YYZ to BZE',
          onTap: _noop,
        ),
        const SizedBox(height: 12),
        TripStubCard(
          gutter: _gutter('Mon', '7', 'Dec'),
          datedLine: 'Mon, Dec 7',
          icon: TravelIcons.car,
          title: 'Compact · Toyota Corolla',
          route: const TripRoute(
            from: 'YYZ',
            to: 'YYZ',
            span: '3 days',
            codes: true,
          ),
          detail: 'Pick-up 10:00 · Drop-off 10:00',
          status: const StatusPill('Completed'),
          semanticLabel: 'Compact',
          onTap: _noop,
        ),
        const SizedBox(height: 12),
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
          status: const StatusPill('Cancelled'),
          meta: 'Québec City · Queen Room',
          cancelled: true,
          semanticLabel: 'Hôtel Rive Gauche, cancelled',
          onTap: _noop,
        ),
      ],
    ),
  ),
  Specimen(
    'TripStubCard · a one-word title: beside the kind glyph while it fits '
    'there, under the glyph (and set to fit) once it would not',
    TripStubCard(
      gutter: _gutter('Sun', '14', 'Mar'),
      datedLine: 'Sun, Mar 14',
      icon: TravelIcons.hotel,
      title: 'Kingfisherpromenadehaus',
      route: const TripRoute(from: 'Mar 14', to: 'Mar 16', span: '2 nights'),
      status: const StatusPill('Booking confirmed', tone: DjlTone.success),
      meta: 'Halifax · Harbour Queen',
      total: 'USD 312.00',
      semanticLabel: 'Kingfisherpromenadehaus, Sun, Mar 14',
      onTap: _noop,
    ),
  ),
  const Specimen(
    'RefundTracker · settled: every step filled, the Lemon check, mint pill',
    RefundTracker(
      stage: RefundStage.settled,
      refundedMinor: 48600,
      refunded: 'USD 486.00',
    ),
  ),
  const Specimen(
    'RefundTracker · cancelled, no refund state yet, nothing refunded',
    RefundTracker(stage: RefundStage.cancelled, refunded: 'USD 0.00'),
  ),
  Specimen(
    'TripStubCard · a trip without dates keeps the column (F1d)',
    TripStubCard(
      icon: TravelIcons.receipt,
      title: 'Synthetic booking',
      status: const StatusPill('Booking confirmed', tone: DjlTone.success),
      total: 'USD 120.00',
      meta: 'Trip total',
      semanticLabel: 'View trip: Synthetic booking',
      onTap: _noop,
    ),
  ),
]);

Widget quoteSheet() => Sheet('Quote document', [
  const Specimen(
    'QuoteDocument · quoted',
    QuoteDocument(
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
        'USD 25.00 fee until Thu, Jan 7, 2027 · 15:00 (Toronto time)',
        tier: TierTone.fee,
      ),
    ),
  ),
  const Specimen(
    'QuoteDocument · a one-word name too wide beside the photo: the photo '
    'moves under the title, which never breaks inside the word',
    QuoteDocument(
      // Wider than the column beside the photo on both phones at 100%.
      title: 'Kingfisherpromenadehaus',
      subtitle: 'Lake View King · 1 guest',
      photo: stayPhoto,
      state: QuoteState.quoted,
      total: 'USD 486.00',
    ),
  ),
  const Specimen(
    'QuoteDocument · repriced',
    QuoteDocument(
      title: 'The Harbourfront',
      state: QuoteState.repriced,
      total: 'USD 498.00',
      message: 'New quote. The previous total was USD 486.00.',
    ),
  ),
  Specimen(
    'QuoteDocument · requesting (static under reduced motion)',
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: const QuoteDocument(
          title: 'The Harbourfront',
          state: QuoteState.requesting,
        ),
      ),
    ),
  ),
  const Specimen(
    'QuoteDocument · expired',
    QuoteDocument(
      title: 'The Harbourfront',
      state: QuoteState.expired,
      message:
          'This offer expired. Request a fresh quote or choose another offer.',
      tier: TierBlock('Free cancellation has ended.', tier: TierTone.ended),
    ),
  ),
  Specimen(
    'QuoteDocument · pending with the accepted total',
    QuoteDocument(
      title: 'The Harbourfront',
      state: QuoteState.pending,
      message:
          'Payment confirmation is pending. Retry to check the same purchase.',
      detail: 'The payment service did not answer in time.',
      statusChildren: const [
        SizedBox(height: 8),
        LedgerRow('Accepted online total', 'USD 486.00'),
      ],
    ),
  ),
  const Specimen(
    'QuoteDocument · conflict',
    QuoteDocument(
      title: 'The Harbourfront',
      state: QuoteState.conflict,
      message: TravelFailure.idempotencyConflictMessage,
    ),
  ),
  const Specimen(
    'QuoteDocument.face · before a quote can be asked for (F1d)',
    QuoteDocument.face(
      title: 'The Harbourfront',
      subtitle: 'Lake View King · 1 guest',
      photo: stayPhoto,
      zoneNote: 'Times shown in Toronto time',
      footer: [
        SizedBox(height: 16),
        InlineNotice(
          'Connection interrupted. Check your connection and try again.',
          tone: DjlTone.warning,
          icon: TravelIcons.offline,
        ),
      ],
    ),
  ),
  const Specimen(
    'QuoteDocument · the generic terms under the tier (F1d)',
    QuoteDocument(
      title: 'Coast Rental',
      subtitle: 'Kia Rio or similar',
      state: QuoteState.quoted,
      total: 'USD 132.21',
      tier: TierBlock(
        'Free until Fri, Feb 5, 2027 · 10:00 (Toronto time)',
        tier: TierTone.free,
        label: 'Cancellation',
      ),
      terms: Text('Free cancellation until 24 hours before pick-up.'),
    ),
  ),
]);

/// A pill at rest beside the same pill busy: the two are one width.
class _BusyPair extends StatelessWidget {
  const _BusyPair(this.pill);

  final DjlPill pill;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        pill,
        DjlPill(
          pill.label,
          tone: pill.tone,
          icon: pill.icon,
          trailingIcon: pill.trailingIcon,
          busy: true,
          onPressed: pill.onPressed,
        ),
      ],
    ),
  );
}

/// Lets a specimen span the device's whole width, out of the sheet's
/// gutter, as floating chrome does on a phone (402 pt iOS, 411 dp Android).
class _FullBleed extends StatelessWidget {
  const _FullBleed(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return OverflowBox(
      minWidth: width,
      maxWidth: width,
      fit: OverflowBoxFit.deferToChild,
      child: child,
    );
  }
}

/// The checkout stub at a phone's width: the capsule 10 pt from each edge,
/// sized for every label its action takes on checkout.
class _CheckoutStub extends StatelessWidget {
  const _CheckoutStub({
    required this.lead,
    required this.action,
    this.busy = false,
    this.floating = false,
    this.reserve = true,
    this.labels = allLabels,
  });

  final String lead;
  final String action;
  final bool busy;
  final bool floating;

  /// Sizes the pill for every label in [labels]; otherwise for [action].
  final bool reserve;
  final List<String> labels;

  static const allLabels = [
    'Pay USD 486.00',
    'Checking payment',
    'Retry same purchase',
  ];

  /// The pay phase's labels (PM decision 74).
  static const payPhase = ['Pay USD 486.00', 'Checking payment'];

  @override
  Widget build(BuildContext context) {
    final stub = PriceStub(
      lead: lead,
      caption: 'Jan 8 – 10 · 2 nights',
      action: action,
      leadIsAmount: false,
      busy: busy,
      onAction: _noop,
      onOpen: _noop,
      inFlow: !floating,
      ground: DjlColor.desk,
      reserveLabels: reserve ? labels : const [],
    );
    return _FullBleed(
      floating
          // The page runs on above it; the stub's fade covers its foot.
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 8, 20, 36),
                  child: Text(
                    'Contact email (optional)\n'
                    'As shown on the travel document',
                  ),
                ),
                stub,
              ],
            )
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: stub,
            ),
    );
  }
}

Widget _paper(Widget child) => Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: DjlColor.paper,
    borderRadius: BorderRadius.circular(DjlRadius.inner),
  ),
  child: child,
);

/// Catalog names with accents (the latin subset covers é and ô) and names
/// only the latin-ext subset covers: they must fall back to GeistExt, never
/// to a missing-glyph box.
Widget glyphSheet() => Builder(
  builder: (context) {
    final t = DjlType.of(context);
    return Sheet('Latin-ext coverage', [
      for (final name in const [
        'Hôtel Rive Gauche',
        'Montréal-Trudeau Airport',
        'Québec City',
        'Señora Café · Zürich · Kraków · Ærø',
        // Latin-ext only (GeistExt): ł, ň, ș, ő.
        'Łódź · Plzeň · Brașov · Győr',
      ])
        Specimen(
          'Geist, with GeistExt for latin-ext letters',
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: t.cardTitle),
              Text(name, style: t.body),
            ],
          ),
        ),
    ]);
  },
);

/// The navigation chrome of pushed screens and sheets (F1d): the bar with
/// Back, the sheet bar with the grabber and Cancel (iOS) or Close
/// (Android), the bar over a photograph, and the status bar's scroll edge.
Widget chromeSheet() => Sheet('Navigation chrome', [
  const Specimen(
    'DjlNavBar · a pushed page: Back and the landmark',
    DjlNavBar(
      title: 'Hotel details',
      background: DjlColor.paper,
      onBack: _noop,
    ),
  ),
  const Specimen(
    'DjlNavBar · a sheet or full-screen dialog: Cancel (iOS, under the '
    'grabber) or Close (Android)',
    DjlNavBar(
      title: 'Departure airport',
      background: DjlColor.paper,
      leading: DjlBarLeading.cancel,
    ),
  ),
  const Specimen(
    'DjlNavBar · a sheet with nothing to discard: Close',
    DjlNavBar(
      title: 'Booking help',
      background: DjlColor.paper,
      leading: DjlBarLeading.close,
    ),
  ),
  Specimen(
    'DjlNavBar · over a photograph: clear, Back on glass, the title faded',
    SizedBox(
      height: 120,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const PhotoFrame(image: stayPhoto, radius: DjlRadius.card),
          Align(
            alignment: Alignment.topCenter,
            child: DjlNavBar(
              title: 'Hotel details',
              background: DjlColor.paper.withValues(alpha: 0),
              overPhoto: true,
              titleOpacity: 0,
              onBack: _noop,
            ),
          ),
        ],
      ),
    ),
  ),
  Specimen(
    'StatusBarEdge · once a root page has scrolled under the status bar',
    SizedBox(
      height: 64,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Builder(
            builder: (context) => Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Explore Canada', style: DjlType.of(context).display),
            ),
          ),
          const Align(
            alignment: Alignment.topCenter,
            child: MediaQuery(
              data: MediaQueryData(padding: EdgeInsets.only(top: 40)),
              child: StatusBarEdge(visible: true),
            ),
          ),
        ],
      ),
    ),
  ),
]);

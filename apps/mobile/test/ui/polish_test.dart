// The component polish of PM decision 66: glyphs inline with text scale
// with it (capped at 1.5x) while fixed chrome keeps its size, a busy pill
// keeps its width, the float ring is 1 px, the stacked price stub is
// concentric (38 = 26 + 12) and never cuts a title to a stub, the next dot
// sits beside its label, the refund tracker follows the server's state,
// fare legs mark their stops, and offer details can end with the stub.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/core/travel_theme.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fakes.dart';
import '../support/finders.dart' show keptText;
import '../support/fixtures.dart';

void _noop() {}

Widget host(
  Widget child, {
  TargetPlatform platform = TargetPlatform.android,
  double scale = 1,
  bool reduce = false,
  double width = 402,
}) => MaterialApp(
  theme: TravelTheme.light(platform: platform),
  builder: (context, page) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: reduce),
    child: page!,
  ),
  home: Scaffold(
    body: SingleChildScrollView(
      child: Center(
        child: SizedBox(width: width, child: child),
      ),
    ),
  ),
);

void tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The size each glyph under [within] is drawn at.
List<double> glyphs(WidgetTester tester, Finder within) => [
  for (final icon in tester.widgetList<HugeIcon>(
    find.descendant(of: within, matching: find.byType(HugeIcon)),
  ))
    icon.size!,
];

Finder button() => find.byWidgetPredicate((w) => w is ButtonStyleButton);

TicketBorder ticketOf(WidgetTester tester) {
  final box = tester.widget<Widget>(
    find
        .descendant(
          of: find.byType(PriceStub),
          matching: find.byWidgetPredicate(
            (w) =>
                (w is DecoratedBox &&
                    w.decoration is ShapeDecoration &&
                    (w.decoration as ShapeDecoration).shape is TicketBorder) ||
                (w is Container &&
                    w.decoration is ShapeDecoration &&
                    (w.decoration as ShapeDecoration).shape is TicketBorder),
          ),
        )
        .first,
  );
  final decoration = box is DecoratedBox
      ? box.decoration
      : (box as Container).decoration;
  return (decoration! as ShapeDecoration).shape as TicketBorder;
}

void main() {
  group('glyphs inline with text', () {
    testWidgets('follow the text size, capped at 1.5x', (tester) async {
      Future<double> at(double scale) async {
        late double size;
        await tester.pumpWidget(
          host(
            Builder(
              builder: (context) {
                size = TravelIcons.glyphSize(context, 18);
                return const SizedBox();
              },
            ),
            scale: scale,
          ),
        );
        return size;
      }

      expect(await at(1), 18);
      expect(await at(1.3), moreOrLessEquals(23.4));
      expect(await at(2), 27);
      expect(await at(3.1), 27);
      expect(TravelIcons.maxGlyphScale, 1.5);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('pills, cells, notices, chips, rows and stamps at '
          '${(scale * 100).round()}%; chrome stays fixed', (tester) async {
        tall(tester);
        double grow(double base) => (base * scale).clamp(0, base * 1.5);
        await tester.pumpWidget(
          host(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const DjlPill(
                  'Search hotels',
                  key: Key('pill'),
                  icon: TravelIcons.search,
                  onPressed: _noop,
                ),
                const TicketCell(
                  key: Key('cell'),
                  label: 'Guests',
                  icon: TravelIcons.guests,
                  value: '1 guest',
                ),
                const InlineNotice(
                  'This action could not be completed. Try again.',
                  key: Key('notice'),
                ),
                const DjlChip(
                  key: Key('chip'),
                  label: 'Nonstop',
                  selected: true,
                  onSelected: null,
                ),
                const InsetRow(
                  key: Key('row'),
                  title: 'Saved traveler details',
                  icon: TravelIcons.account,
                  onTap: _noop,
                ),
                const StampRow(
                  key: Key('stamp'),
                  label: 'Quote expires',
                  value: 'Wed, Dec 9, 2026 · 08:59 (Toronto time)',
                ),
                const TierLine(
                  'Free cancellation until Thu, Jan 7',
                  key: Key('tier'),
                  tier: TierTone.free,
                ),
                const StatusPill(
                  'Refund settled',
                  key: Key('status'),
                  tone: DjlTone.success,
                  icon: TravelIcons.check,
                ),
                const WaitLine('Try again in 3 seconds.', key: Key('wait')),
                const FrostedCircle(
                  key: Key('circle'),
                  icon: TravelIcons.back,
                  label: 'Back',
                  onPressed: _noop,
                ),
                const IdentityRow(
                  key: Key('identity'),
                  label: 'Signed in with email',
                ),
              ],
            ),
            scale: scale,
          ),
        );
        await tester.pumpAndSettle();
        Finder by(String key) => find.byKey(Key(key));
        expect(glyphs(tester, by('pill')), [grow(18)]);
        expect(glyphs(tester, by('cell')), [grow(16)]);
        expect(glyphs(tester, by('notice')), [grow(18)]);
        expect(glyphs(tester, by('chip')), [grow(16)]);
        expect(glyphs(tester, by('row')), [grow(20), grow(18)]);
        expect(glyphs(tester, by('stamp')), [grow(18)]);
        expect(glyphs(tester, by('tier')), [grow(16)]);
        expect(glyphs(tester, by('status')), [grow(14)]);
        expect(glyphs(tester, by('wait')), [grow(16)]);
        // Fixed chrome: the 44 pt glass circle and the 48 pt identity disc.
        expect(glyphs(tester, by('circle')), [20]);
        expect(glyphs(tester, by('identity')), [22]);
        expect(
          tester.getSize(
            find.descendant(of: by('circle'), matching: find.byType(ClipOval)),
          ),
          const Size(44, 44),
        );
        // A notice's glyph stays on its sentence's first line.
        final notice = tester.getRect(
          find.descendant(of: by('notice'), matching: find.byType(HugeIcon)),
        );
        final sentence = tester.getRect(
          find.text('This action could not be completed. Try again.'),
        );
        final line = 15 * scale * 1.4;
        expect(
          notice.center.dy,
          moreOrLessEquals(sentence.top + line / 2, epsilon: .6),
        );
      });
    }

    testWidgets('a status pill centres a one-line word in its 28 pt capsule '
        'and keeps its dot on the first line when the word wraps', (
      tester,
    ) async {
      tall(tester);
      await tester.pumpWidget(
        host(
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusPill('Cancelled', key: Key('dot')),
              StatusPill(
                'Refund settled',
                key: Key('glyph'),
                tone: DjlTone.success,
                icon: TravelIcons.check,
              ),
            ],
          ),
        ),
      );
      for (final (key, label) in [
        ('dot', 'Cancelled'),
        ('glyph', 'Refund settled'),
      ]) {
        final pill = tester.getRect(find.byKey(Key(key)));
        final word = tester.getRect(find.text(label));
        expect(pill.height, 28, reason: key);
        expect(
          word.top - pill.top,
          moreOrLessEquals(pill.bottom - word.bottom, epsilon: .01),
          reason: key,
        );
      }
      // Wrapped at 200% in a narrow column: the dot stays on line one.
      await tester.pumpWidget(
        host(
          const Align(
            alignment: Alignment.centerLeft,
            child: StatusPill('Cancellation pending', key: Key('wrap')),
          ),
          scale: 2,
          width: 150,
        ),
      );
      final word = tester.getRect(find.text('Cancellation pending'));
      expect(word.height, greaterThan(13 * 2 * 1.2 * 1.5));
      final dot = tester.getRect(
        find.descendant(
          of: find.byKey(const Key('wrap')),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.decoration is BoxDecoration &&
                (w.decoration! as BoxDecoration).shape == BoxShape.circle,
          ),
        ),
      );
      expect(
        dot.center.dy,
        moreOrLessEquals(word.top + 13 * 2 * 1.2 / 2, epsilon: .6),
      );
    });

    testWidgets('targets stay 44 pt on iOS and 48 dp on Android at 200%', (
      tester,
    ) async {
      tall(tester);
      for (final (platform, target) in [
        (TargetPlatform.iOS, 44.0),
        (TargetPlatform.android, 48.0),
      ]) {
        await tester.pumpWidget(
          host(
            const Column(
              children: [
                DjlPill('Go', onPressed: _noop),
                DjlPill('Go', icon: TravelIcons.search, onPressed: _noop),
                TextAction('Create account', onPressed: _noop),
                NoticeRetry(onPressed: _noop),
              ],
            ),
            platform: platform,
            scale: 2,
          ),
        );
        final buttons = button().evaluate().length;
        expect(buttons, 4);
        for (var i = 0; i < buttons; i++) {
          final size = tester.getSize(button().at(i));
          expect(size.height, greaterThanOrEqualTo(target));
          expect(size.width, greaterThanOrEqualTo(target));
        }
      }
    });
  });

  group('a busy pill keeps its width', () {
    final variants = <String, DjlPill Function(bool busy)>{
      'ink, no glyph': (busy) =>
          DjlPill('Save details', busy: busy, onPressed: _noop),
      'outline': (busy) => DjlPill(
        'Retry',
        tone: PillTone.outline,
        busy: busy,
        onPressed: _noop,
      ),
      'lemon': (busy) => DjlPill(
        'Pay USD 486.00',
        tone: PillTone.lemon,
        large: true,
        busy: busy,
        onPressed: _noop,
      ),
      'leading glyph': (busy) => DjlPill(
        'Search',
        icon: TravelIcons.search,
        busy: busy,
        onPressed: _noop,
      ),
      'trailing glyph': (busy) => DjlPill(
        'Next',
        trailingIcon: TravelIcons.next,
        busy: busy,
        onPressed: _noop,
      ),
      'both glyphs': (busy) => DjlPill(
        'Pay',
        icon: TravelIcons.search,
        trailingIcon: TravelIcons.next,
        busy: busy,
        onPressed: _noop,
      ),
    };
    for (final scale in [1.0, 2.0]) {
      for (final MapEntry(key: name, value: pill) in variants.entries) {
        testWidgets('$name at ${(scale * 100).round()}%', (tester) async {
          tall(tester);
          await tester.pumpWidget(
            host(Center(child: pill(false)), scale: scale),
          );
          final rest = tester.getRect(button());
          final label = tester.getRect(keptText(pill(false).label));
          await tester.pumpWidget(
            host(Center(child: pill(true)), scale: scale),
          );
          await tester.pump(const Duration(milliseconds: 100));
          expect(find.byType(CircularProgressIndicator), findsOneWidget);
          expect(tester.getRect(button()), rest);
          final busyLabel = tester.getRect(keptText(pill(false).label));
          expect(busyLabel.height, label.height);
          final ring = tester.getRect(find.byType(CircularProgressIndicator));
          final p = pill(false);
          if (p.icon != null || p.trailingIcon != null) {
            // The ring takes a glyph's slot: the label does not move.
            expect(busyLabel, label);
          } else {
            // The ring sits right beside its label.
            expect(busyLabel.left - ring.right, moreOrLessEquals(8));
          }
          expect(ring.overlaps(busyLabel), isFalse);
        });
      }
    }

    testWidgets('expanded: the ring stays beside a label that wraps at 200%', (
      tester,
    ) async {
      tall(tester);
      Widget pill(bool busy) => DjlPill(
        'Save traveler details',
        expand: true,
        busy: busy,
        onPressed: _noop,
      );
      await tester.pumpWidget(host(pill(false), scale: 2, width: 260));
      final rest = tester.getRect(button());
      final label = find.text('Save traveler details');
      expect(tester.getSize(label).height, greaterThan(40));
      await tester.pumpWidget(host(pill(true), scale: 2, width: 260));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getRect(button()), rest);
      final ring = tester.getRect(find.byType(CircularProgressIndicator));
      expect(tester.getRect(label).left - ring.right, moreOrLessEquals(8));
      // The ring grows with the text, capped at 1.5x.
      expect(ring.width, 24);
    });
  });

  group('shadows and the price stub', () {
    test('the float ring is a 1 px spread', () {
      expect(DjlShadow.float.first.spreadRadius, 1);
      expect(DjlShadow.float.first.blurRadius, 0);
      expect(DjlShadow.ring().single.spreadRadius, 1);
    });

    testWidgets('a stacked stub is concentric: radius 38 = pill 26 + 12', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          const PriceStub(
            // An amount too long for its side stacks the stub; a short
            // action keeps the pill on one 52 pt line.
            lead: 'USD 12,486.00',
            caption: '2 nights · Jan 8 – 10',
            action: 'Pay',
            onAction: _noop,
            onOpen: _noop,
            inFlow: true,
          ),
          width: 340,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final ticket = ticketOf(tester);
      expect(ticket.notchY, isNotNull);
      expect(ticket.radius, DjlRadius.priceStub);
      final pill = tester.getRect(button());
      final stub = tester.getRect(
        find
            .descendant(
              of: find.byType(PriceStub),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect(pill.height, 52);
      // Concentric: the pill's radius plus its inset is the capsule's.
      expect(stub.right - pill.right, 12);
      expect(stub.bottom - pill.bottom, 12);
      expect(pill.left - stub.left, 12);
      expect(pill.height / 2 + 12, DjlRadius.priceStub);
    });

    testWidgets('side by side keeps the pill width but never cuts the title '
        'to a stub', (tester) async {
      tall(tester);
      Future<TicketBorder> stub(
        String lead,
        String action, {
        List<String> reserve = const [],
        bool busy = false,
      }) async {
        await tester.pumpWidget(
          host(
            PriceStub(
              lead: lead,
              caption: 'Jan 8 – 10 · 2 nights',
              action: action,
              leadIsAmount: false,
              busy: busy,
              onAction: _noop,
              onOpen: _noop,
              inFlow: true,
              reserveLabels: reserve,
            ),
            width: 560,
          ),
        );
        await tester.pump();
        // Past the label's 150 ms crossfade (the busy ring never settles).
        await tester.pump(const Duration(milliseconds: 300));
        return ticketOf(tester);
      }

      // The test font sets every glyph 1 em wide. Beside "Pay USD 486.00"
      // a dozen characters of the title show: side by side.
      expect(
        (await stub('The Harbourfront', 'Pay USD 486.00')).notchX,
        isNotNull,
      );
      // Reserving "Retry the same order" widens the pill so far that fewer
      // than ten characters of the title would show: it stacks instead.
      // (Compact type: the reserved label must be longer to crowd the title.)
      const labels = ['Checking payment', 'Retry the same order'];
      final stacked = await stub(
        'The Harbourfront',
        'Pay USD 486.00',
        reserve: labels,
      );
      expect(stacked.notchX, isNull);
      expect(stacked.notchY, isNotNull);
      expect(find.text('The Harbourfront'), findsOneWidget);
      // A short title fits whole beside the same pill, and every label the
      // action takes keeps one pill and one seam.
      final pay = await stub('The Inn', 'Pay USD 486.00', reserve: labels);
      expect(pay.notchX, isNotNull);
      final width = tester.getSize(button()).width;
      for (final (action, busy) in [
        ('Checking payment', true),
        ('Retry same purchase', false),
      ]) {
        final other = await stub(
          'The Inn',
          action,
          reserve: ['Pay USD 486.00', ...labels],
          busy: busy,
        );
        expect(other.notchX, pay.notchX);
        expect(tester.getSize(button()).width, width);
      }
      expect(PriceStub.minTitleCharacters, 10);
    });

    for (final (name, width) in [('iOS', 402.0), ('Android', 411.43)]) {
      testWidgets('checkout at $name phone width in Geist: one seam, and a '
          'title that shows at least ten characters', (tester) async {
        await tester.runAsync(loadBrandFonts);
        TicketBorder? first;
        double? pill;
        for (final (action, busy) in [
          ('Pay USD 486.00', false),
          ('Checking payment', true),
          ('Retry same purchase', false),
        ]) {
          await tester.pumpWidget(
            host(
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: PriceStub(
                  lead: 'The Harbourfront',
                  caption: 'Jan 8 – 10 · 2 nights',
                  action: action,
                  leadIsAmount: false,
                  busy: busy,
                  onAction: _noop,
                  onOpen: _noop,
                  inFlow: true,
                  reserveLabels: const [
                    'Pay USD 486.00',
                    'Checking payment',
                    'Retry same purchase',
                  ],
                ),
              ),
              platform: name == 'iOS'
                  ? TargetPlatform.iOS
                  : TargetPlatform.android,
              width: width,
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          final ticket = ticketOf(tester);
          first ??= ticket;
          pill ??= tester.getSize(button()).width;
          expect(ticket.notchX, first.notchX);
          expect(ticket.notchY == null, first.notchY == null);
          expect(tester.getSize(button()).width, pill);
          final title = tester.renderObject<RenderParagraph>(
            find.text('The Harbourfront'),
          );
          if (title.didExceedMaxLines) {
            final ellipsis = TextPainter(
              text: TextSpan(text: '…', style: title.text.style),
              textDirection: TextDirection.ltr,
            )..layout();
            final shown = title
                .getPositionForOffset(
                  Offset(title.size.width - ellipsis.width, 4),
                )
                .offset;
            ellipsis.dispose();
            expect(shown, greaterThanOrEqualTo(10));
          }
        }
      });
    }
  });

  group('the next dot', () {
    Rect dotOf(WidgetTester tester, Finder cell) => tester.getRect(
      find.descendant(
        of: cell,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).color == DjlColor.lemon,
        ),
      ),
    );

    for (final scale in [1.0, 1.3, 1.5, 2.0]) {
      testWidgets('sits beside its label, never over a glyph, at '
          '${(scale * 100).round()}%', (tester) async {
        tall(tester);
        await tester.pumpWidget(
          host(
            const SearchTicket(
              landmark: 'Rent a car',
              face: [
                TicketCell(
                  key: Key('dropoff'),
                  label: 'Drop-off',
                  placeholder: 'Choose a counter',
                  next: true,
                ),
                TicketCell(
                  key: Key('return'),
                  label: 'Return',
                  icon: TravelIcons.calendar,
                  placeholder: 'Add return',
                  next: true,
                  end: true,
                  expand: false,
                ),
              ],
              stubLead: TicketCell(
                key: Key('guests'),
                label: 'Guests',
                icon: TravelIcons.guests,
                placeholder: 'Add',
                next: true,
              ),
              action: DjlPill('Search cars', large: true, onPressed: _noop),
            ),
            scale: scale,
          ),
        );
        await tester.pumpAndSettle();
        final line = 12.5 * scale * 1.2;
        for (final (key, label) in [
          ('dropoff', 'Drop-off'),
          ('return', 'Return'),
          ('guests', 'Guests'),
        ]) {
          final cell = find.byKey(Key(key));
          final dot = dotOf(tester, cell);
          final text = tester.getRect(find.text(label));
          final glyph = find.descendant(
            of: cell,
            matching: find.byType(HugeIcon),
          );
          final start = glyph.evaluate().isEmpty
              ? text
              : tester.getRect(glyph.first);
          // Beside the label's start, never over its text or its glyph.
          expect(dot.overlaps(text), isFalse, reason: key);
          expect(dot.overlaps(start), isFalse, reason: key);
          expect(dot.right, lessThanOrEqualTo(start.left - 3), reason: key);
          // Centred on the label's first line.
          expect(
            dot.center.dy,
            moreOrLessEquals(text.top + line / 2, epsilon: 1),
            reason: key,
          );
          expect(dot.width, NextDot.size * (scale.clamp(1, 1.25)));
        }
        // In the page's gutter at every size, never off the screen.
        final guests = dotOf(tester, find.byKey(const Key('guests')));
        expect(guests.left, greaterThanOrEqualTo(0));
        expect(
          guests.right,
          lessThanOrEqualTo(tester.getRect(find.byType(SearchTicket)).left),
        );
      });
    }

    testWidgets('it leaves a filled, invalid or locked row', (tester) async {
      await tester.pumpWidget(
        host(
          const Column(
            children: [
              TicketCell(label: 'Pick-up', value: 'YYZ', next: true),
              TicketCell(
                label: 'Drop-off',
                placeholder: 'Choose a counter',
                next: true,
                error: 'Choose a drop-off.',
              ),
            ],
          ),
          reduce: true,
        ),
      );
      for (final dot in tester.widgetList<NextDot>(find.byType(NextDot))) {
        expect(dot.show, isFalse);
      }
    });
  });

  group('the refund tracker', () {
    Finder lemon() => find.descendant(
      of: find.byType(RefundTracker),
      matching: find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration! as BoxDecoration).color == DjlColor.lemon,
      ),
    );

    List<double> fills(WidgetTester tester) => [
      for (final paint in tester.widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(RefundTracker),
          matching: find.byType(CustomPaint),
        ),
      ))
        if (paint.painter.runtimeType.toString() == '_RailPainter')
          (paint.painter! as dynamic).fill as double,
    ];

    Widget tracker(
      RefundStage stage, {
      int minor = 46100,
      bool reduce = false,
    }) => host(
      RefundTracker(
        key: const Key('tracker'),
        stage: stage,
        refundedMinor: minor,
        refunded: 'USD ${minor ~/ 100}.00',
        action: const Text('action'),
      ),
      reduce: reduce,
    );

    testWidgets('pending: the app strings, a Lemon current dot, later hollow', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(tracker(RefundStage.pending));
      expect(RefundTracker.defaultSteps, [
        'Booking cancelled',
        'Refund pending',
        'Refund settled',
      ]);
      for (final step in RefundTracker.defaultSteps) {
        expect(find.text(step), findsOneWidget);
      }
      // One Lemon dot (the current step), no check, no pill.
      expect(lemon(), findsOneWidget);
      expect(find.byType(StatusPill), findsNothing);
      final dot = tester.getCenter(lemon());
      expect(
        dot.dy,
        moreOrLessEquals(
          tester.getCenter(find.text('Refund pending')).dy,
          epsilon: .5,
        ),
      );
      // The later step is hollow at 30% white; its text 74% white.
      final hollow = tester.widget<Container>(
        find.descendant(
          of: find.byType(RefundTracker),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.decoration is BoxDecoration &&
                (w.decoration! as BoxDecoration).border != null,
          ),
        ),
      );
      final border = (hollow.decoration! as BoxDecoration).border! as Border;
      expect(border.top.color, DjlColor.onInk.withValues(alpha: .3));
      expect(
        tester.widget<Text>(find.text('Refund settled')).style!.color,
        DjlColor.onInkQuiet,
      );
      expect(
        tester.widget<Text>(find.text('Refund pending')).style!.color,
        DjlColor.onInk,
      );
      expect(fills(tester), [1, 0]);
      // Refunded with its amount; one polite live region; the action is
      // its own node after it.
      expect(find.text('Refunded'), findsOneWidget);
      expect(find.text('USD 461.00'), findsOneWidget);
      final node = tester.getSemantics(
        find.bySemanticsLabel(
          'Booking cancelled, Refund pending, Refunded USD 461.00',
        ),
      );
      expect(node.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
      expect(find.bySemanticsLabel('action'), findsOneWidget);
      // No dates and no estimates: nothing else is written.
      expect(
        find.descendant(
          of: find.byType(RefundTracker),
          matching: find.byType(Text),
        ),
        findsNWidgets(6),
      );
      semantics.dispose();
    });

    testWidgets('nothing refunded hides "Refunded"; a status maps to a stage', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(tracker(RefundStage.cancelled, minor: 0));
      expect(find.text('Refunded'), findsNothing);
      expect(find.bySemanticsLabel('Booking cancelled'), findsOneWidget);
      expect(fills(tester), [0, 0]);
      expect(RefundTracker.stageOf('pending'), RefundStage.pending);
      expect(RefundTracker.stageOf('settled'), RefundStage.settled);
      expect(RefundTracker.stageOf(null), RefundStage.cancelled);
      expect(RefundTracker.stageOf('unknown'), RefundStage.cancelled);
      semantics.dispose();
    });

    testWidgets('settled: every step filled, a Lemon check, a mint pill', (
      tester,
    ) async {
      await tester.pumpWidget(tracker(RefundStage.settled, minor: 48600));
      expect(fills(tester), [1, 1]);
      final pill = tester.widget<StatusPill>(find.byType(StatusPill));
      expect(pill.label, 'Refund settled');
      expect(pill.tone, DjlTone.success);
      // The last step's dot is the Lemon check.
      final check = find.descendant(
        of: lemon(),
        matching: findTravelIconOf(TravelIcons.check),
      );
      expect(check, findsOneWidget);
      expect(
        tester.getCenter(lemon()).dy,
        moreOrLessEquals(
          tester
              .getCenter(
                // The step, after the pill that says the same.
                find.text('Refund settled').last,
              )
              .dy,
          epsilon: .5,
        ),
      );
    });

    testWidgets('the fill runs once in 240 ms on a change, never on first '
        'render', (tester) async {
      // The first frame is already filled to the server's stage.
      await tester.pumpWidget(tracker(RefundStage.pending));
      expect(fills(tester), [1, 0]);
      await tester.pumpWidget(tracker(RefundStage.settled));
      expect(fills(tester), [1, 0]);
      await tester.pump(const Duration(milliseconds: 120));
      final midway = fills(tester)[1];
      expect(midway, greaterThan(0));
      expect(midway, lessThan(1));
      // The Lemon check waits for the fill to arrive.
      expect(
        find.descendant(
          of: lemon(),
          matching: findTravelIconOf(TravelIcons.check),
        ),
        findsNothing,
      );
      await tester.pump(const Duration(milliseconds: 120));
      expect(fills(tester), [1, 1]);
      expect(
        find.descendant(
          of: lemon(),
          matching: findTravelIconOf(TravelIcons.check),
        ),
        findsOneWidget,
      );
      // The same stage again does not run it again.
      await tester.pumpWidget(tracker(RefundStage.settled));
      expect(fills(tester), [1, 1]);
      await tester.pump(const Duration(milliseconds: 10));
      expect(fills(tester), [1, 1]);
    });

    testWidgets('reduced motion: the change lands at once', (tester) async {
      await tester.pumpWidget(tracker(RefundStage.pending, reduce: true));
      await tester.pumpWidget(tracker(RefundStage.settled, reduce: true));
      expect(fills(tester), [1, 1]);
      expect(
        find.descendant(
          of: lemon(),
          matching: findTravelIconOf(TravelIcons.check),
        ),
        findsOneWidget,
      );
      // A step back also lands at once.
      await tester.pumpWidget(tracker(RefundStage.pending));
      expect(fills(tester), [1, 0]);
    });
  });

  group('stops on a fare', () {
    test('one dot per stop, evenly spaced; legs default to nonstop', () {
      expect(RouteDashPainter.stopOffsets(0, 200), isEmpty);
      expect(RouteDashPainter.stopOffsets(1, 200), [100]);
      expect(RouteDashPainter.stopOffsets(2, 300), [100, 200]);
      const leg = FareLeg(
        departTime: '08:15',
        departCode: 'YYZ',
        arriveTime: '13:10',
        arriveCode: 'BZE',
        duration: '4 h 55 min',
        stops: 'Nonstop',
      );
      expect(leg.stopCodes, isEmpty);
      expect(
        RouteDashPainter(
          DjlColor.control,
          stops: 1,
        ).shouldRepaint(RouteDashPainter(DjlColor.control)),
        isTrue,
      );
    });

    testWidgets('the card draws them on the route line and reads the stops '
        'sentence', (tester) async {
      final semantics = tester.ensureSemantics();
      const sentence =
          'Fare: YVR to HND, 12 h 15 min, 2 stops · YYC, NRT, '
          'Maple Air · Economy, USD 1,212.40';
      await tester.pumpWidget(
        host(
          const FareStubCard(
            legs: [
              FareLeg(
                departTime: '08:15',
                departCode: 'YYZ',
                arriveTime: '13:10',
                arriveCode: 'BZE',
                duration: '4 h 55 min',
                stops: 'Nonstop',
              ),
              FareLeg(
                departTime: '06:40',
                departCode: 'YVR',
                arriveTime: '20:55',
                arriveCode: 'HND',
                duration: '12 h 15 min',
                stops: '2 stops · YYC, NRT',
                stopCodes: ['YYC', 'NRT'],
              ),
            ],
            fareLine: 'Maple Air · Economy',
            total: 'USD 1,212.40',
            semanticLabel: sentence,
            onTap: _noop,
          ),
        ),
      );
      final lines = tester.widgetList<RouteLine>(find.byType(RouteLine));
      expect([for (final line in lines) line.stops], [0, 2]);
      RenderObject paintOf(int stops) => tester.renderObject(
        find.byWidgetPredicate(
          (w) =>
              w is CustomPaint &&
              w.painter is RouteDashPainter &&
              (w.painter! as RouteDashPainter).stops == stops,
        ),
      );
      // A halo of the card's Paper, then the amber dot, per stop.
      expect(paintOf(0), paintsExactlyCountTimes(#drawCircle, 0));
      expect(paintOf(2), paintsExactlyCountTimes(#drawCircle, 4));
      expect(
        paintOf(2),
        paints
          ..circle(color: DjlColor.paper)
          ..circle(color: DjlColor.warning, radius: 4)
          ..circle(color: DjlColor.paper)
          ..circle(color: DjlColor.warning, radius: 4),
      );
      // The dots are decorative; the card is one node with its sentence.
      final card = tester.getSemantics(find.byType(FareStubCard));
      expect(card.label, sentence);
      expect(card.childrenCount, 0);
      expect(
        find.ancestor(
          of: find.byType(CustomPaint).last,
          matching: find.byType(ExcludeSemantics),
        ),
        findsWidgets,
      );
      // At large text the leg stacks and the sentence names the stops.
      await tester.pumpWidget(
        host(
          const FareStubCard(
            legs: [
              FareLeg(
                departTime: '06:40',
                departCode: 'YVR',
                arriveTime: '20:55',
                arriveCode: 'HND',
                duration: '12 h 15 min',
                stops: '2 stops · YYC, NRT',
                stopCodes: ['YYC', 'NRT'],
              ),
            ],
            fareLine: 'Maple Air · Economy',
            total: 'USD 1,212.40',
            semanticLabel: sentence,
          ),
          scale: 1.3,
        ),
      );
      expect(find.text('12 h 15 min · 2 stops · YYC, NRT'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a narrow line keeps its dots without dashes', (tester) async {
      await tester.pumpWidget(
        host(const RouteLine(height: 14, endRings: false, stops: 1), width: 80),
      );
      expect(
        tester.renderObject(
          find.descendant(
            of: find.byType(RouteLine),
            matching: find.byType(CustomPaint),
          ),
        ),
        paints
          ..circle(color: DjlColor.paper)
          ..circle(color: DjlColor.warning),
      );
    });
  });

  group('offer details with the price stub', () {
    Future<void> details(
      WidgetTester tester,
      Widget page, {
      double scale = 1,
    }) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 874);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final services = testServices(
        await testSession(signedInAs: 'traveler_A'),
      );
      // A fresh app each time: no route left over from a previous page.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(TestApp(services: services, home: page));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('off by default: the page keeps its own button', (
      tester,
    ) async {
      await details(tester, const OfferDetails(offer: hotelOffer));
      expect(find.byType(PriceStub), findsNothing);
      expect(find.byKey(OfferDetails.pageBodyKey), findsNothing);
      await tester.scrollUntilVisible(find.text('Review final quote'), 200);
      expect(
        find.widgetWithText(FilledButton, 'Review final quote'),
        findsOneWidget,
      );
    });

    testWidgets('the stub ends the page, repeats the total and opens the '
        'price details', (tester) async {
      final semantics = tester.ensureSemantics();
      await details(
        tester,
        const OfferDetails(offer: hotelOffer, priceStub: true),
      );
      // One action, on the stub; no page button.
      final review = find.widgetWithText(FilledButton, 'Review final quote');
      expect(review, findsOneWidget);
      expect(
        find.ancestor(of: review, matching: find.byType(PriceStub)),
        findsOneWidget,
      );
      // The total once in the page body, once in the stub.
      final body = find.byKey(OfferDetails.pageBodyKey);
      await tester.scrollUntilVisible(
        find.descendant(of: body, matching: find.text('Stay total')),
        200,
      );
      expect(
        find.descendant(of: body, matching: find.text('USD 316.00')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(PriceStub),
          matching: find.text('USD 316.00'),
        ),
        findsOneWidget,
      );
      // Semantics: the page first, then the stub's facts, then its action.
      final order = <SemanticsNode>[];
      void visit(SemanticsNode node) {
        for (final child in node.debugListChildrenInOrder(
          DebugSemanticsDumpOrder.traversalOrder,
        )) {
          order.add(child);
          visit(child);
        }
      }

      var root = tester.getSemantics(find.byType(Scaffold).first);
      while (root.parent != null) {
        root = root.parent!;
      }
      visit(root);
      int at(bool Function(String label) test) =>
          order.indexWhere((node) => test(node.label));
      final terms = at((label) => label == 'Synthetic refundable terms.');
      final facts = at((label) => label == 'USD 316.00, Stay total');
      final action = at((label) => label == 'Review final quote');
      expect(terms, isNonNegative);
      expect(facts, greaterThan(terms));
      expect(action, greaterThan(facts));
      // "Show price details" opens the sheet; its facts close it.
      final node = tester.getSemantics(
        find.bySemanticsLabel('USD 316.00, Stay total').first,
      );
      final show = node
          .getSemanticsData()
          .customSemanticsActionIds!
          .map(CustomSemanticsAction.getAction)
          .single!;
      expect(show.label, showPriceDetailsLabel);
      node.owner!.performAction(
        node.id,
        SemanticsAction.customAction,
        CustomSemanticsAction.getIdentifier(show),
      );
      await tester.pumpAndSettle();
      final sheet = find.byType(PriceDetailsSheet);
      expect(sheet, findsOneWidget);
      for (final row in ['Per night', 'Base price', 'Taxes']) {
        expect(
          find.descendant(of: sheet, matching: find.text(row)),
          findsOneWidget,
        );
      }
      // The total under the double rule, and the stub at the sheet's foot.
      expect(
        find.descendant(of: sheet, matching: keptText('Stay total')),
        findsNWidgets(2),
      );
      expect(
        find.descendant(of: sheet, matching: find.byType(LedgerTotal)),
        findsOneWidget,
      );
      expect(findTravelIconOf(TravelIcons.chevronDown), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: sheet,
          matching: find.bySemanticsLabel('USD 316.00, Stay total'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PriceDetailsSheet), findsNothing);
      // Tapping the facts opens it too; its action goes to checkout.
      await tester.tap(find.bySemanticsLabel('USD 316.00, Stay total'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(PriceDetailsSheet),
          matching: find.text('Review final quote'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PriceDetailsSheet), findsNothing);
      expect(find.text('Checkout'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the stub action opens checkout once; a property fee joins '
        'the total; the stub unpins at 150%', (tester) async {
      await details(
        tester,
        const OfferDetails(offer: hotelOffer, priceStub: true),
      );
      await tester.tap(find.text('Review final quote'));
      await tester.tap(find.text('Review final quote'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Checkout'), findsOneWidget);

      final fee = Offer.fromJson({
        ...hotelOffer.toJson(),
        'propertyFeeMinor': 1500,
      });
      await details(
        tester,
        OfferDetails(
          offer: fee,
          priceStub: true,
          priceStubCaption: '2 nights · Feb 6 – 8',
        ),
      );
      expect(
        find.descendant(
          of: find.byType(PriceStub),
          matching: find.text('USD 331.00'),
        ),
        findsOneWidget,
      );
      expect(keptText('2 nights · Feb 6 – 8'), findsOneWidget);

      await details(
        tester,
        const OfferDetails(offer: hotelOffer, priceStub: true),
        scale: 1.5,
      );
      final body = find.byKey(OfferDetails.pageBodyKey);
      // In the page: it is built when the page scrolls to its end.
      await tester.scrollUntilVisible(
        find.text('Review final quote'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.ancestor(
          of: find.byType(PriceStub),
          matching: find.byType(CustomScrollView),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: body, matching: find.byType(PriceStub)),
        findsNothing,
      );
    });

    testWidgets('an offer that cannot be booked keeps its notice', (
      tester,
    ) async {
      await details(
        tester,
        OfferDetails(
          offer: hotelOfferWith(
            id: 'sold',
            title: 'Sold out',
            capabilities: [],
          ),
          priceStub: true,
        ),
      );
      expect(find.byType(PriceStub), findsNothing);
      await tester.scrollUntilVisible(
        find.text('This offer is unavailable. Choose another option.'),
        200,
      );
    });
  });
}

/// Rendered [TravelIcon]s showing [icon].
Finder findTravelIconOf(TravelIconData icon) => find.byWidgetPredicate(
  (widget) => widget is TravelIcon && identical(widget.icon, icon),
);

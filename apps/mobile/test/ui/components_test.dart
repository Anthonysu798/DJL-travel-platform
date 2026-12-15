// Behaviour and semantics of the "Ticket and Ledger" components (lib/ui):
// taps, states, press feedback, reduced motion, large text and the spoken
// labels the screens and their tests rely on. The look is pinned by the
// goldens in test/goldens.
import 'dart:ui' as ui;

import 'package:djl_travel/core/travel_format.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/core/travel_theme.dart';
import 'package:djl_travel/shared/widgets/travel_widgets.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/finders.dart' show keptText;
import '../support/icons.dart';

Widget host(
  Widget child, {
  TargetPlatform platform = TargetPlatform.android,
  bool reduce = false,
  double scale = 1,
  bool contrast = false,
  EdgeInsets viewInsets = EdgeInsets.zero,
  double width = 402,
}) => MaterialApp(
  theme: TravelTheme.light(platform: platform),
  builder: (context, page) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      disableAnimations: reduce,
      textScaler: TextScaler.linear(scale),
      highContrast: contrast,
      viewInsets: viewInsets,
    ),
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

/// A tall surface, so long columns are all on screen.
void tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

double scaleOf(WidgetTester tester, Finder within) => tester
    .widget<AnimatedScale>(
      find.ancestor(of: within, matching: find.byType(AnimatedScale)).first,
    )
    .scale;

void main() {
  group('Pressable', () {
    testWidgets('taps, scales to 0.96 while pressed and back', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          Pressable(
            onTap: () => taps++,
            semanticLabel: 'Open Toronto',
            selectionClick: true,
            child: const Text('Toronto'),
          ),
        ),
      );
      final text = find.text('Toronto');
      final gesture = await tester.startGesture(tester.getCenter(text));
      await tester.pump();
      expect(scaleOf(tester, text), DjlMotion.pressScale);
      await gesture.up();
      await tester.pump();
      expect(scaleOf(tester, text), 1);
      expect(taps, 1);
      expect(find.bySemanticsLabel('Open Toronto'), findsOneWidget);
      // The target is at least 48 dp on Android.
      expect(
        tester.getSize(find.byType(Pressable)).height,
        greaterThanOrEqualTo(48),
      );
    });

    testWidgets('stays still under reduced motion; cards press to 0.98', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          Column(
            children: [
              Pressable(onTap: () {}, child: const Text('Still')),
              Pressable.card(onTap: () {}, child: const Text('Card')),
            ],
          ),
          reduce: true,
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Still')),
      );
      await tester.pump();
      expect(scaleOf(tester, find.text('Still')), 1);
      await gesture.up();
      await tester.pumpWidget(
        host(Pressable.card(onTap: () {}, child: const Text('Card'))),
      );
      final press = await tester.startGesture(
        tester.getCenter(find.text('Card')),
      );
      await tester.pump();
      expect(scaleOf(tester, find.text('Card')), DjlMotion.cardPressScale);
      await press.cancel();
    });

    testWidgets('disabled: no tap, announced as disabled, merged label', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        host(const Pressable(child: Text('Unavailable'))),
      );
      await tester.tap(find.text('Unavailable'), warnIfMissed: false);
      final data = tester
          .getSemantics(find.bySemanticsLabel('Unavailable'))
          .getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.flagsCollection.isEnabled, ui.Tristate.isFalse);
      semantics.dispose();
    });

    testWidgets('a keyboard activates it and shows the focus ring', (
      tester,
    ) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      final focus = FocusNode();
      addTearDown(focus.dispose);
      var taps = 0;
      await tester.pumpWidget(
        host(
          Pressable(
            onTap: () => taps++,
            focusNode: focus,
            invalid: true,
            semanticHint: 'Error: Enter a destination.',
            child: const Text('Destination'),
          ),
        ),
      );
      focus.requestFocus();
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(Pressable),
          matching: find.byWidgetPredicate(
            (w) =>
                w is DecoratedBox &&
                w.position == DecorationPosition.foreground,
          ),
        ),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(taps, 1);
    });
  });

  group('DjlPill', () {
    testWidgets('keeps the stock button types tests find', (tester) async {
      await tester.pumpWidget(
        host(
          Column(
            children: [
              DjlPill('Ink', onPressed: () {}),
              DjlPill('Lemon', tone: PillTone.lemon, onPressed: () {}),
              DjlPill('Outline', tone: PillTone.outline, onPressed: () {}),
            ],
          ),
          platform: TargetPlatform.iOS,
        ),
      );
      expect(find.widgetWithText(FilledButton, 'Ink'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Lemon'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Outline'), findsOneWidget);
    });

    testWidgets('presses, refuses taps while busy and when disabled', (
      tester,
    ) async {
      var taps = 0;
      Future<void> pump({bool busy = false, bool enabled = true}) =>
          tester.pumpWidget(
            host(
              DjlPill(
                'Pay USD 486.00',
                icon: TravelIcons.search,
                trailingIcon: TravelIcons.next,
                busy: busy,
                expand: true,
                large: true,
                onPressed: enabled ? () => taps++ : null,
              ),
            ),
          );
      await pump();
      final label = find.text('Pay USD 486.00');
      final gesture = await tester.startGesture(tester.getCenter(label));
      await tester.pump();
      expect(scaleOf(tester, label), DjlMotion.pressScale);
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 200));
      expect(taps, 1);
      expect(tester.getSize(find.byType(FilledButton)).height, 52);

      await pump(busy: true);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.tap(label);
      expect(taps, 1);

      await pump(enabled: false);
      await tester.tap(label);
      expect(taps, 1);
    });

    testWidgets('TextAction and FrostedCircle', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          Column(
            children: [
              TextAction(
                'Use saved details',
                icon: TravelIcons.account,
                onPressed: () => taps++,
              ),
              FrostedCircle(
                icon: TravelIcons.back,
                label: 'Back',
                onPressed: () => taps++,
              ),
              const FrostedCircle(icon: TravelIcons.refresh, label: 'Off'),
            ],
          ),
          contrast: true,
        ),
      );
      expect(find.widgetWithText(TextButton, 'Use saved details'), findsOne);
      await tester.tap(find.text('Use saved details'));
      await tester.tap(find.bySemanticsLabel('Back'));
      expect(taps, 2);
    });
  });

  group('money', () {
    testWidgets('Amount is one Text.rich reading the exact string', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        host(
          const Column(
            children: [Amount('USD 486.00'), Amount('486.00', onInk: true)],
          ),
        ),
      );
      final text = tester.widget<Text>(find.text('USD 486.00'));
      expect(text.data, isNull);
      expect(text.textSpan!.toPlainText(), 'USD 486.00');
      expect(find.bySemanticsLabel('USD 486.00'), findsOneWidget);
      expect(Amount.split('USD 486.00'), ('USD', '486.00'));
      expect(Amount.split('486.00'), (null, '486.00'));
      semantics.dispose();
    });

    testWidgets('ledger rows read as one node and stack at large text', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        host(
          const Column(
            children: [
              LedgerRow('Base price', 'USD 432.00', note: 'Before tax'),
              LedgerRow.text('Traveler', 'Sample Traveler'),
              LedgerTotal('Stay total', 'USD 486.00', caption: '2 nights'),
            ],
          ),
        ),
      );
      expect(
        find.bySemanticsLabel(RegExp(r'Base price[\s\S]*USD 432.00')),
        findsOneWidget,
      );
      expect(find.byType(Wrap), findsNWidgets(2));
      await tester.pumpWidget(
        host(
          const Column(
            children: [
              LedgerRow('Base price', 'USD 432.00', tone: DjlTone.warning),
              LedgerTotal('Stay total', 'USD 486.00'),
            ],
          ),
          scale: 1.5,
        ),
      );
      expect(find.byType(Wrap), findsNothing);
      semantics.dispose();
    });

    testWidgets('status pills, tier lines and blocks render each tone', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          Column(
            children: [
              for (final tone in DjlTone.values)
                StatusPill(tone.name, tone: tone),
              const StatusPill('Settled', icon: TravelIcons.included),
              for (final tier in TierTone.values) ...[
                TierLine('${tier.name} line', tier: tier),
                TierBlock('${tier.name} block', tier: tier),
              ],
              const Hairline(indent: 8),
              const DoubleRule(),
            ],
          ),
          contrast: true,
        ),
      );
      expect(findTravelIcon(TravelIcons.fee), findsNWidgets(6));
      expect(findTravelIcon(TravelIcons.excluded), findsNWidgets(2));
      expect(find.text('free block'), findsOneWidget);
      // The double rule is drawn: both lines span the column it rules, 1 pt
      // tall (a line with no width of its own lays out at zero width).
      final rule = tester.getRect(find.byType(DoubleRule));
      final lines = find.descendant(
        of: find.byType(DoubleRule),
        matching: find.byType(ColoredBox),
      );
      expect(lines, findsNWidgets(2));
      for (var i = 0; i < 2; i++) {
        final line = tester.getRect(lines.at(i));
        expect(line.width, rule.width);
        expect(line.height, 1);
      }
      expect(rule.width, greaterThan(300));
    });
  });

  group('route', () {
    testWidgets('a dated route reads as one sentence and stacks', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      const route = DatedRoute(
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
      );
      // Wide enough for both ends and the whole "2 nights" capsule in the
      // test font: the fit check now counts the capsule (it is never cut).
      await tester.pumpWidget(host(route, width: 480));
      expect(
        find.bySemanticsLabel(
          'Check-in Fri, Jan 8 15:00, Check-out Sun, Jan 10 11:00, 2 nights',
        ),
        findsOneWidget,
      );
      expect(find.byType(RouteLine), findsOneWidget);
      await tester.pumpWidget(host(route, scale: 1.3, width: 480));
      expect(find.byType(RouteLine), findsNothing);
      expect(find.text('2 nights'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the route line draws in once, already drawn when reduced', (
      tester,
    ) async {
      Widget line() => const RouteLine(
        drawIn: true,
        middle: PlaneDisc(),
        color: DjlColor.control,
      );
      await tester.pumpWidget(host(line()));
      expect(find.byType(TweenAnimationBuilder<double>), findsOneWidget);
      await tester.pump(DjlMotion.routeDraw);
      await tester.pumpWidget(host(line(), reduce: true));
      expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
      final painter = RouteDashPainter(DjlColor.control, progress: .5);
      expect(painter.shouldRepaint(RouteDashPainter(DjlColor.control)), isTrue);
      for (final size in const [Size(90, 10), Size(300, 10)]) {
        final recorder = ui.PictureRecorder();
        painter.paint(Canvas(recorder), size);
        recorder.endRecording().dispose();
      }
    });

    testWidgets('the timeline is one live region', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        host(
          const CancellationTimeline(
            steps: [
              TimelineStep(when: 'When you book', what: 'USD 486.00'),
              TimelineStep(
                when: 'Cancelling now',
                what: 'Free cancellation',
                tier: TierTone.free,
                current: true,
              ),
              TimelineStep(
                when: 'Check-in',
                what: 'No refund',
                tier: TierTone.none,
                ended: true,
              ),
            ],
          ),
        ),
      );
      final live = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.liveRegion == true,
      );
      expect(live, findsOneWidget);
      semantics.dispose();
    });
  });

  group('documents', () {
    testWidgets('a broken photo falls back to the labelled placeholder', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          Column(
            children: [
              PhotoFrame(
                image: MemoryImage(Uint8List.fromList([0, 1, 2, 3])),
                height: 80,
                semanticLabel: 'The Harbourfront',
              ),
              const PhotoFrame(image: null, aspectRatio: 2),
            ],
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      expect(find.text('Property photo unavailable'), findsNWidgets(2));
    });

    testWidgets('document, stub, stamp, section head and status cards', (
      tester,
    ) async {
      var actions = 0;
      await tester.pumpWidget(
        host(
          Column(
            children: [
              const DjlDocument(raised: true, child: Text('Face')),
              const DjlStub(child: Text('Stub')),
              const StampRow(label: 'Quote expires', value: 'Wed, Dec 9'),
              SectionHead(
                'Traveler details',
                action: 'Use saved details',
                onAction: () => actions++,
              ),
              const SectionHead('Price details'),
              for (final tone in DjlTone.values)
                StatusCard(message: tone.name, tone: tone, detail: 'why'),
            ],
          ),
          contrast: true,
        ),
      );
      await tester.tap(find.text('Use saved details'));
      expect(actions, 1);
      expect(find.text('why'), findsNWidgets(DjlTone.values.length));
    });

    testWidgets('quote document keeps its face in every state', (tester) async {
      for (final state in QuoteState.values) {
        await tester.pumpWidget(
          host(
            QuoteDocument(
              title: 'The Harbourfront',
              subtitle: 'Lake View King',
              state: state,
              zoneNote: 'Times shown in Toronto time',
              route: const Text('route'),
              total: 'USD 486.00',
              message: 'Sentence for ${state.name}',
              expires: 'Wed, Dec 9, 2026 · 08:59 (Toronto time)',
              tier: const TierBlock('Free', tier: TierTone.free),
              rows: const [LedgerRow('Pay now', 'USD 471.00')],
            ),
            reduce: true,
          ),
        );
        expect(find.text('The Harbourfront'), findsOneWidget);
        expect(
          find.text('Sentence for ${state.name}'),
          state == QuoteState.quoted || state == QuoteState.requesting
              ? findsNothing
              : findsOneWidget,
        );
      }
    });
  });

  group('fields', () {
    testWidgets('BrandField: label names the field; focus ring; error', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final controller = TextEditingController();
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);
      final changes = <String>[];
      Future<void> pump({
        String? error,
        FocusNode? node,
        bool readOnly = false,
      }) => tester.pumpWidget(
        host(
          BrandField(
            controller: controller,
            focusNode: node,
            label: 'Traveler name (optional)',
            helper: 'As shown on the travel document',
            error: error,
            readOnly: readOnly,
            onChanged: changes.add,
            suffix: const Icon(null),
          ),
        ),
      );
      await pump(node: focus);
      expect(find.byType(TextField), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Traveler name \\(optional\\)')),
        findsWidgets,
      );
      expect(find.text('As shown on the travel document'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Sample');
      expect(changes, ['Sample']);
      expect(focus.hasFocus, isTrue);
      await tester.pump(const Duration(milliseconds: 200));
      final ring = tester.widget<AnimatedContainer>(
        find
            .ancestor(
              of: find.byType(TextField),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      expect((ring.decoration! as BoxDecoration).boxShadow, isNotEmpty);

      await pump(error: 'Enter at least 2 characters for the traveler name.');
      await tester.pump();
      expect(
        find.bySemanticsLabel(
          'Error: Enter at least 2 characters for the traveler name.',
        ),
        findsOneWidget,
      );
      expect(find.text('As shown on the travel document'), findsNothing);

      await pump(readOnly: true);
      expect(
        tester
            .widget<Opacity>(
              find.ancestor(
                of: find.byType(TextField),
                matching: find.byType(Opacity),
              ),
            )
            .opacity,
        .6,
      );
      semantics.dispose();
    });

    testWidgets('ConsentRow toggles as a whole row', (tester) async {
      bool? value;
      await tester.pumpWidget(
        host(
          ConsentRow(
            text: 'I accept the total of USD 486.00 and the booking terms.',
            emphasis: 'USD 486.00',
            value: false,
            onChanged: (v) => value = v,
          ),
        ),
      );
      await tester.tap(find.textContaining('the booking terms'));
      expect(value, isTrue);
      await tester.pumpWidget(
        host(
          const ConsentRow(
            text: 'I accept the terms.',
            emphasis: 'missing',
            value: true,
            onChanged: null,
          ),
        ),
      );
      expect(find.byType(CheckboxListTile), findsOneWidget);
    });

    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      testWidgets('ChoiceGroup on ${platform.name}', (tester) async {
        final semantics = tester.ensureSemantics();
        final picks = <String>[];
        await tester.pumpWidget(
          host(
            ChoiceGroup<String>(
              label: 'Mock payment method',
              value: 'approved',
              onChanged: picks.add,
              options: const [
                ChoiceOption('approved', 'Approved test payment'),
                ChoiceOption(
                  'declined',
                  'Declined test payment',
                  detail: 'Fails',
                ),
                ChoiceOption('verify', 'With verification', enabled: false),
              ],
            ),
            platform: platform,
          ),
        );
        await tester.tap(find.text('Declined test payment'));
        await tester.tap(find.text('With verification'));
        await tester.tap(find.text('Approved test payment'));
        expect(picks, ['declined']);
        final data = tester
            .getSemantics(find.bySemanticsLabel('Approved test payment'))
            .getSemanticsData();
        expect(data.flagsCollection.isChecked, ui.CheckedState.isTrue);
        expect(data.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
        expect(
          find.byType(Radio<String>),
          platform == TargetPlatform.android ? findsNWidgets(3) : findsNothing,
        );
        if (platform == TargetPlatform.android) {
          await tester.tap(find.byType(Radio<String>).at(1));
          expect(picks, ['declined', 'declined']);
        }
        semantics.dispose();
      });
    }

    testWidgets('DjlStepper is one adjustable node with bounds', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      var value = 1;
      Future<void> pump() => tester.pumpWidget(
        host(
          StatefulBuilder(
            builder: (context, setState) => DjlStepper(
              label: 'Guests',
              value: value,
              min: 1,
              max: 2,
              onChanged: (v) => setState(() => value = v),
              describe: (n) => n == 1 ? '1 guest' : '$n guests',
            ),
          ),
        ),
      );
      await pump();
      await tester.tap(findTravelIcon(TravelIcons.minus));
      expect(value, 1);
      final plus = findTravelIcon(TravelIcons.plus);
      final press = await tester.startGesture(tester.getCenter(plus));
      await tester.pump();
      await press.up();
      await tester.pump();
      expect(value, 2);
      final node = tester.getSemantics(find.bySemanticsLabel('Guests'));
      expect(node.value, '2 guests');
      expect(node.decreasedValue, '1 guest');
      node.owner!.performAction(node.id, SemanticsAction.decrease);
      await tester.pump();
      expect(value, 1);
      semantics.dispose();
    });
  });

  group('pickers', () {
    testWidgets('RangeCalendar labels days and picks enabled ones', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final picked = <DateTime>[];
      await tester.pumpWidget(
        host(
          RangeCalendar(
            months: [DateTime(2027, 1)],
            today: DateTime(2027, 1, 5),
            firstDay: DateTime(2027, 1, 5),
            lastDay: DateTime(2027, 1, 28),
            start: DateTime(2027, 1, 8),
            end: DateTime(2027, 1, 10),
            onDay: picked.add,
          ),
        ),
      );
      expect(
        find.bySemanticsLabel('Friday, January 8, 2027, check-in'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Saturday, January 9, 2027, in your stay'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Tuesday, January 5, 2027, today'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Monday, January 4, 2027, unavailable'),
        findsOneWidget,
      );
      await tester.tap(find.text('20'));
      await tester.tap(find.text('3'));
      expect(picked, [DateTime(2027, 1, 20)]);
      semantics.dispose();
    });

    testWidgets('SlotRail selects open slots and keeps the choice in view', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      var selected = '10:00';
      await tester.pumpWidget(
        host(
          StatefulBuilder(
            builder: (context, setState) => SlotRail(
              label: 'Pick-up time',
              slots: [
                for (var h = 6; h < 24; h++)
                  '${h.toString().padLeft(2, '0')}:00',
              ],
              selected: selected,
              onSelected: (slot) => setState(() => selected = slot),
              isAvailable: (slot) => slot.compareTo('07:00') >= 0,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('06:00, unavailable'), findsOneWidget);
      await tester.tap(find.text('11:00'));
      await tester.pumpAndSettle();
      expect(selected, '11:00');
      semantics.dispose();
    });
  });

  group('search', () {
    const choices = [
      VerticalChoice('Hotels', TravelIcons.hotel),
      VerticalChoice('Flights', TravelIcons.flight),
      VerticalChoice('Cars', TravelIcons.car),
    ];

    testWidgets('VerticalSwitch selects and scrolls at very large text', (
      tester,
    ) async {
      var selected = 0;
      Widget build({double scale = 1, double width = 900}) => host(
        StatefulBuilder(
          builder: (context, setState) => VerticalSwitch(
            choices: choices,
            selected: selected,
            onSelected: (i) => setState(() => selected = i),
          ),
        ),
        scale: scale,
        width: width,
        contrast: scale > 1,
      );
      tall(tester);
      await tester.pumpWidget(build());
      await tester.tap(find.text('Flights'));
      await tester.pumpAndSettle();
      expect(selected, 1);
      await tester.tap(find.text('Flights'));
      expect(selected, 1);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      await tester.pumpWidget(build(scale: 2, width: 300));
      await tester.pumpAndSettle();
      expect(find.byType(SingleChildScrollView), findsNWidgets(2));
      expect(findTravelIcon(TravelIcons.flight), findsNothing);
      await tester.tap(find.text('Cars'), warnIfMissed: false);
      await tester.pumpAndSettle();
    });

    testWidgets('ticket cells read "label · value"; errors and locks', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      var taps = 0;
      Widget ticket({double scale = 1, bool locked = false}) => host(
        SearchTicket(
          landmark: 'Find a stay',
          namesRoute: true,
          locked: locked,
          error: 'Enter a destination.',
          face: [
            TicketCell(
              label: 'Destination',
              placeholder: 'Where to?',
              icon: TravelIcons.location,
              next: true,
              error: 'Enter a destination.',
              onTap: () => taps++,
            ),
            TicketCell(
              label: 'Check-in',
              value: 'Fri, Jan 8',
              detail: '2027',
              spokenValue: 'Fri, Jan 8, 2027',
              end: true,
              onTap: () => taps++,
            ),
          ],
          stubLead: const TicketCell(label: 'Guests', value: '1 guest'),
          action: DjlPill('Search hotels', onPressed: () {}),
          footer: const WaitLine('Try again in 3 seconds.'),
        ),
        scale: scale,
      );
      await tester.pumpWidget(ticket());
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel('Check-in · Fri, Jan 8, 2027'),
        findsOneWidget,
      );
      final destination = tester
          .getSemantics(find.bySemanticsLabel('Destination · Where to?'))
          .getSemanticsData();
      expect(destination.hint, 'Error: Enter a destination.');
      expect(
        find.bySemanticsLabel('Error: Enter a destination.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Where to?'));
      expect(taps, 1);
      await tester.pumpWidget(ticket(scale: 1.4, locked: true));
      await tester.tap(find.text('Where to?'), warnIfMissed: false);
      expect(taps, 1);
      semantics.dispose();
    });

    testWidgets('SearchStub reads as "Edit search"', (tester) async {
      final semantics = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        host(
          SearchStub(
            title: 'Toronto',
            subtitle: 'Fri, Jan 8 – Sun, Jan 10 · 1 guest',
            onTap: () => taps++,
          ),
          contrast: true,
        ),
      );
      await tester.tap(
        find.bySemanticsLabel(
          'Edit search: Toronto, Fri, Jan 8 – Sun, Jan 10 · 1 guest',
        ),
      );
      expect(taps, 1);
      expect(findTravelIcon(TravelIcons.edit), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('DjlChip is a FilterChip that holds while searching', (
      tester,
    ) async {
      final toggles = <bool>[];
      Future<void> pump({bool selected = false, bool held = false}) =>
          tester.pumpWidget(
            host(
              DjlChip(
                label: 'Refundable only',
                selected: selected,
                held: held,
                onSelected: toggles.add,
              ),
            ),
          );
      await pump();
      final chip = find.widgetWithText(FilterChip, 'Refundable only');
      await tester.tap(chip);
      expect(toggles, [true]);
      await pump(selected: true, held: true);
      await tester.pumpAndSettle();
      expect(findTravelIcon(TravelIcons.check), findsOneWidget);
      await tester.tap(chip);
      expect(toggles, [true]);
    });
  });

  group('notices and states', () {
    testWidgets('InlineNotice: Retry offered, held, or absent', (tester) async {
      var retries = 0;
      await tester.pumpWidget(
        host(
          Column(
            children: [
              InlineNotice('Failed.', onRetry: () => retries++),
              const InlineNotice(
                'Held.',
                retryHeld: true,
                footer: WaitLine('Try again in 3 seconds.'),
              ),
              const InlineNotice('Refused.', tone: DjlTone.warning),
              const InlineNotice('Neutral.', tone: DjlTone.neutral),
              const InlineNotice('Saved.', tone: DjlTone.success),
            ],
          ),
        ),
      );
      final retry = find.widgetWithText(TextButton, 'Retry');
      expect(retry, findsNWidgets(2));
      await tester.tap(retry.first);
      expect(retries, 1);
      expect(tester.widget<TextButton>(retry.last).onPressed, isNull);
      expect(tester.getSize(retry.first).height, greaterThanOrEqualTo(48));
      await tester.pumpWidget(
        host(InlineNotice('Failed.', onRetry: () {}), scale: 1.5),
      );
      expect(find.widgetWithText(TextButton, 'Retry'), findsOneWidget);
    });

    testWidgets('Skeleton sweeps a few passes, then rests', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        host(
          const Skeleton(
            label: 'Searching hotels',
            child: SkeletonBlock(width: 100),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(ShaderMask), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(ShaderMask), findsNothing);
      expect(find.bySemanticsLabel('Searching hotels'), findsOneWidget);
      await tester.pumpWidget(
        host(const Skeleton(child: SkeletonBlock(width: 100)), reduce: true),
      );
      expect(find.byType(ShaderMask), findsNothing);
      semantics.dispose();
    });

    testWidgets('a toast is an Ink capsule on iOS, a SnackBar on Android', (
      tester,
    ) async {
      for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
        await tester.pumpWidget(
          host(
            Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    showDjlToast(context, 'Traveler details saved.'),
                child: const Text('Save'),
              ),
            ),
            platform: platform,
          ),
        );
        // Let the theme finish its change of platform.
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Traveler details saved.'), findsOneWidget);
        expect(
          find.byType(SnackBar),
          platform == TargetPlatform.android ? findsOneWidget : findsNothing,
        );
        await tester.pump(DjlToast.duration);
        await tester.pumpAndSettle();
        expect(find.text('Traveler details saved.'), findsNothing);
      }
    });

    testWidgets('system states, the invitation and account blocks', (
      tester,
    ) async {
      tall(tester);
      final taps = <String>[];
      await tester.pumpWidget(
        host(
          Column(
            children: [
              const UnsupportedKindNotice('Not in this version.'),
              const UnavailableState(),
              InvitationBlock(
                lead: 'Sign in to book.',
                onSignIn: () => taps.add('sign in'),
                onCreateAccount: () => taps.add('create'),
              ),
              const IdentityRow(label: 'Signed in with email'),
              InsetGroup(
                header: 'About',
                children: [
                  InsetRow(
                    title: 'Saved traveler details',
                    value: 'Saved',
                    icon: TravelIcons.account,
                    onTap: () => taps.add('details'),
                  ),
                  const InsetRow(title: 'Version', value: '0.1.0'),
                  InsetRow(
                    title: 'Sign out',
                    destructive: true,
                    trailing: const SizedBox(width: 10),
                    onTap: () => taps.add('sign out'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
      expect(
        find.text('This screen is unavailable. Go back and try again.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(InvitationBlock.signInKey));
      await tester.tap(find.widgetWithText(TextButton, 'Create account'));
      await tester.tap(find.text('Saved traveler details'));
      await tester.tap(find.text('Sign out'));
      expect(taps, ['sign in', 'create', 'details', 'sign out']);
      expect(
        tester
            .widget<FilledButton>(find.byKey(InvitationBlock.signInKey).first)
            .onPressed,
        isNotNull,
      );
    });
  });

  group('price stub', () {
    testWidgets('facts open the sheet by tap or custom action', (tester) async {
      final semantics = tester.ensureSemantics();
      var opened = 0;
      var paid = 0;
      await tester.pumpWidget(
        host(
          PriceStub(
            lead: 'The Harbourfront',
            caption: 'Jan 8 – 10 · 2 nights',
            action: 'Pay USD 486.00',
            leadIsAmount: false,
            onAction: () => paid++,
            onOpen: () => opened++,
            inFlow: true,
          ),
          // Room for the whole action beside the facts in the test font,
          // whose glyphs are wider than Geist's.
          width: 560,
        ),
      );
      final facts = find.bySemanticsLabel(
        'The Harbourfront, Jan 8 – 10 · 2 nights',
      );
      await tester.tap(facts);
      expect(opened, 1);
      final node = tester.getSemantics(facts);
      final action = node
          .getSemanticsData()
          .customSemanticsActionIds!
          .map(CustomSemanticsAction.getAction)
          .single!;
      expect(action.label, showPriceDetailsLabel);
      node.owner!.performAction(
        node.id,
        SemanticsAction.customAction,
        CustomSemanticsAction.getIdentifier(action),
      );
      expect(opened, 2);
      await tester.tap(find.widgetWithText(FilledButton, 'Pay USD 486.00'));
      await tester.pumpAndSettle();
      expect(paid, 1);
      // Side by side: the vertical perforation, notches top and bottom.
      final shape =
          (tester
                      .widget<Container>(
                        find
                            .descendant(
                              of: find.byType(PriceStub),
                              matching: find.byType(Container),
                            )
                            .first,
                      )
                      .decoration!
                  as ShapeDecoration)
              .shape;
      expect((shape as TicketBorder).notchX, isNotNull);
      semantics.dispose();
    });

    testWidgets('an amount that does not fit stacks, never cut', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          const PriceStub(
            lead: 'USD 12,486.00',
            caption: '2 nights · Jan 8 – 10',
            action: 'Review final quote',
            busy: true,
            onOpen: _noop,
            onAction: _noop,
            inFlow: true,
          ),
          width: 340,
        ),
      );
      // The busy ring never settles; two frames lay out the notches.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('USD 12,486.00'), findsOneWidget);
      final border = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(PriceStub),
              matching: find.byWidgetPredicate(
                (w) =>
                    w is DecoratedBox &&
                    w.decoration is ShapeDecoration &&
                    (w.decoration as ShapeDecoration).shape is TicketBorder,
              ),
            )
            .first,
      );
      final ticket =
          (border.decoration as ShapeDecoration).shape as TicketBorder;
      expect(ticket.notchY, isNotNull);
      expect(ticket.scale(2), isA<TicketBorder>());
      expect(
        ticket == TicketBorder(radius: ticket.radius, notchY: ticket.notchY),
        isTrue,
      );
      expect(ticket.hashCode, isNot(0));
    });

    testWidgets('the pill keeps its width; a long action stacks', (
      tester,
    ) async {
      tall(tester);
      TicketBorder border() =>
          (tester
                          .widget<DecoratedBox>(
                            find
                                .descendant(
                                  of: find.byType(PriceStub),
                                  matching: find.byWidgetPredicate(
                                    (w) =>
                                        w is DecoratedBox &&
                                        w.decoration is ShapeDecoration,
                                  ),
                                )
                                .first,
                          )
                          .decoration
                      as ShapeDecoration)
                  .shape
              as TicketBorder;
      Future<void> stub(
        String action, {
        bool busy = false,
        bool open = false,
        Iterable<String> reserve = const [],
      }) async {
        await tester.pumpWidget(
          host(
            PriceStub(
              lead: 'The Harbourfront',
              caption: 'Jan 8 – 10 · 2 nights',
              action: action,
              leadIsAmount: false,
              busy: busy,
              sheetOpen: open,
              onAction: _noop,
              onOpen: _noop,
              inFlow: true,
              reserveLabels: reserve,
            ),
            // The test font is wider than Geist: 560 holds "Checking
            // payment" beside the facts, not "Complete test verification".
            width: 560,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
      }

      double pill() => tester.getSize(find.byType(FilledButton)).width;
      const reserve = ['Checking payment'];
      await stub('Pay USD 486.00', reserve: reserve);
      final rest = pill();
      final seam = border().notchX;
      expect(seam, isNotNull);
      expect(findTravelIcon(TravelIcons.chevronUp), findsOneWidget);
      // Pay to Checking payment (busy) and back: one width, one seam.
      await stub('Checking payment', busy: true, open: true, reserve: reserve);
      expect(pill(), rest);
      expect(border().notchX, seam);
      expect(findTravelIcon(TravelIcons.chevronDown), findsOneWidget);
      await stub('Pay USD 486.00', reserve: reserve);
      expect(pill(), rest);
      expect(border().notchX, seam);
      // Without the reserve, the shorter label makes a narrower pill.
      await stub('Pay USD 486.00');
      expect(pill(), lessThan(rest));
      // The notches centre on the vertical perforation.
      final perforation = tester.getCenter(find.byType(Perforation)).dx;
      final left = tester
          .getTopLeft(
            find
                .descendant(
                  of: find.byType(PriceStub),
                  matching: find.byType(Container),
                )
                .first,
          )
          .dx;
      expect(border().notchX, perforation - left);
      // The amount rule on its own: beside a short action, an amount too
      // long for the facts stacks, and a short one stays side by side.
      Future<void> amount(String lead) async {
        await tester.pumpWidget(
          host(
            PriceStub(
              lead: lead,
              caption: '2 nights',
              action: 'Pay',
              onAction: _noop,
              onOpen: _noop,
              inFlow: true,
            ),
            width: 560,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
      }

      // (The compact type scale needs a longer figure to run out of room.)
      const long = 'USD 1,212,486,000,000,000,000.00';
      await amount(long);
      expect(border().notchY, isNotNull);
      expect(find.text(long), findsOneWidget);
      await amount('USD 4.00');
      expect(border().notchX, isNotNull);
      // An action too long for the capsule stacks at full width rather
      // than wrapping inside it.
      await stub('Complete test verification');
      expect(border().notchX, isNull);
      expect(border().notchY, isNotNull);
      final label = tester.getSize(find.text('Complete test verification'));
      expect(label.height, lessThan(30));
    });

    testWidgets('the facts are a 48 dp target on Android, 44 pt on iOS', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      for (final (platform, target) in [
        (TargetPlatform.android, 48.0),
        (TargetPlatform.iOS, 44.0),
      ]) {
        await tester.pumpWidget(
          host(
            const PriceStub(
              lead: 'USD 486.00',
              caption: '2 nights',
              action: 'Review final quote',
              onAction: _noop,
              onOpen: _noop,
              inFlow: true,
            ),
            platform: platform,
          ),
        );
        await tester.pumpAndSettle();
        final facts = find.bySemanticsLabel('USD 486.00, 2 nights');
        expect(
          tester.getSemantics(facts).rect.height,
          greaterThanOrEqualTo(target),
        );
      }
      semantics.dispose();
    });

    testWidgets('it unpins with the keyboard open and floats otherwise', (
      tester,
    ) async {
      Widget layout({EdgeInsets insets = EdgeInsets.zero}) => MaterialApp(
        theme: TravelTheme.light(platform: TargetPlatform.android),
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(402, 874),
            viewInsets: insets,
            viewPadding: const EdgeInsets.only(bottom: 24),
          ),
          child: Scaffold(
            body: PriceStubLayout(
              stub: const PriceStub(
                lead: 'USD 486.00',
                caption: '2 nights',
                action: 'Review final quote',
                onAction: _noop,
                onOpen: _noop,
              ),
              builder: (context, footer) =>
                  ListView(children: [const SizedBox(height: 100), footer]),
            ),
          ),
        ),
      );
      await tester.pumpWidget(layout());
      await tester.pumpAndSettle();
      // Floating: the stub sits over the page above the gesture inset.
      expect(
        find.ancestor(
          of: find.byType(PriceStub),
          matching: find.byType(ListView),
        ),
        findsNothing,
      );
      expect(PriceStub.height, 76);
      // The keyboard: the view's own inset (a Scaffold hides it from the body).
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(layout());
      await tester.pumpAndSettle();
      expect(
        find.ancestor(
          of: find.byType(PriceStub),
          matching: find.byType(ListView),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the price details sheet opens over the page', (tester) async {
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showPriceDetailsSheet(
                context,
                const PriceDetailsSheet(
                  rows: [LedgerRow('Base price', 'USD 432.00')],
                  total: LedgerTotal('Stay total', 'USD 486.00'),
                  tier: TierBlock('Free', tier: TierTone.free),
                  stub: Text('stub foot'),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
          platform: TargetPlatform.iOS,
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Price details'), findsOneWidget);
      expect(find.text('stub foot'), findsOneWidget);
    });
  });

  group('cards and trips', () {
    testWidgets('result cards are one button each, and stack at large text', (
      tester,
    ) async {
      tall(tester);
      final semantics = tester.ensureSemantics();
      final taps = <String>[];
      Widget cards(double scale) => host(
        Column(
          children: [
            StayStubCard(
              name: 'The Harbourfront',
              place: 'Toronto',
              roomLine: 'Lake View King',
              tierLine: 'Free cancellation',
              tier: TierTone.free,
              stubLabel: 'Stay total · 2 nights',
              unitLine: 'USD 243.00 a night',
              dueAtProperty: 'USD 15.00 due at property',
              total: 'USD 486.00',
              semanticLabel: 'View room: The Harbourfront',
              onTap: () => taps.add('stay'),
            ),
            FareStubCard(
              legs: const [
                FareLeg(
                  departTime: '08:15',
                  departCode: 'YYZ',
                  arriveTime: '06:05',
                  arriveCode: 'BZE',
                  duration: '4 h 55 min',
                  stops: 'Nonstop',
                  nextDay: true,
                ),
                FareLeg(
                  departTime: '09:00',
                  departCode: 'BZE',
                  arriveTime: '12:00',
                  arriveCode: 'YYZ',
                  duration: '3 h',
                  stops: 'Nonstop',
                ),
              ],
              fareLine: 'Maple Air · Economy',
              baggage: 'Carry-on',
              total: 'USD 438.50',
              semanticLabel: 'Fare YYZ to BZE',
              onTap: () => taps.add('fare'),
            ),
          ],
        ),
        scale: scale,
      );
      await tester.pumpWidget(cards(1));
      await tester.tap(find.bySemanticsLabel('View room: The Harbourfront'));
      await tester.tap(find.bySemanticsLabel('Fare YYZ to BZE'));
      expect(taps, ['stay', 'fare']);
      expect(find.text('Next day'), findsOneWidget);
      await tester.pumpWidget(cards(1.5));
      expect(find.text('4 h 55 min · Nonstop'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('trip stubs, the receipt and the refund tracker', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      var taps = 0;
      Widget trips(double scale, {RefundStage stage = RefundStage.pending}) =>
          host(
            Column(
              children: [
                TripStubCard(
                  gutter: const DateGutter(
                    weekday: 'Fri',
                    day: '8',
                    month: 'Jan',
                    next: true,
                  ),
                  datedLine: 'Fri, Jan 8',
                  title: 'The Harbourfront',
                  detail: 'Jan 8 – 10',
                  route: const TripRoute(
                    from: 'Jan 8',
                    to: 'Jan 10',
                    span: '2 nights',
                    struck: true,
                  ),
                  status: const StatusPill('Booking confirmed'),
                  meta: 'Toronto · Lake View King',
                  total: 'USD 486.00',
                  cancelled: true,
                  semanticLabel: 'Trip: The Harbourfront',
                  onTap: () => taps++,
                ),
                RefundTracker(
                  stage: stage,
                  refundedMinor: 46100,
                  refunded: 'USD 461.00',
                  action: const Text('action'),
                ),
              ],
            ),
            scale: scale,
          );
      await tester.pumpWidget(trips(1));
      await tester.tap(find.bySemanticsLabel('Trip: The Harbourfront'));
      expect(taps, 1);
      expect(find.byType(DateGutter), findsOneWidget);
      // The gutter reads month, day, weekday, top to bottom (mobile.md
      // 6.12); the route sits beside the line, the money in the stub.
      expect(
        tester.getTopLeft(find.text('Jan')).dy,
        lessThan(tester.getTopLeft(find.text('8')).dy),
      );
      expect(
        tester.getTopLeft(find.text('8')).dy,
        lessThan(tester.getTopLeft(find.text('Fri')).dy),
      );
      expect(
        tester.getCenter(find.text('Jan 8')).dy,
        moreOrLessEquals(tester.getCenter(find.text('Jan 10')).dy),
      );
      expect(keptText('Toronto · Lake View King'), findsOneWidget);
      expect(find.text('USD 486.00'), findsOneWidget);
      await tester.pumpWidget(trips(1.5));
      await tester.pumpAndSettle();
      // From 130% text the route's anchors stack.
      expect(
        tester.getTopLeft(find.text('Jan 10')).dy,
        greaterThan(tester.getBottomLeft(find.text('Jan 8')).dy),
      );
      await tester.pumpWidget(trips(2, stage: RefundStage.settled));
      await tester.pumpAndSettle();
      expect(find.text('Fri, Jan 8'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('brand marks', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        host(const Row(children: [HorizonMark(), Wordmark()])),
      );
      expect(find.bySemanticsLabel('DJL Travel'), findsOneWidget);
      expect(HorizonPainter().shouldRepaint(HorizonPainter()), isFalse);
      semantics.dispose();
    });
  });

  group('tokens and formats', () {
    testWidgets('targets, text size thresholds and contrast helpers', (
      tester,
    ) async {
      final seen = <String, Object>{};
      Widget probe(TargetPlatform platform, double scale) => host(
        Builder(
          builder: (context) {
            seen['target'] = DjlSpace.target(context);
            seen['stacks'] = djlStacks(context);
            seen['unpins'] = djlUnpins(context);
            seen['hairline'] = djlHairline(context);
            seen['secondary'] = djlSecondary(context);
            seen['duration'] = DjlMotion.of(context, DjlMotion.state);
            return const SizedBox();
          },
        ),
        platform: platform,
        scale: scale,
        contrast: scale > 1,
        reduce: scale > 1,
      );
      await tester.pumpWidget(probe(TargetPlatform.iOS, 1));
      await tester.pumpAndSettle();
      expect(seen['target'], 44);
      expect(seen['stacks'], isFalse);
      expect(seen['hairline'], DjlColor.hairline);
      expect(seen['duration'], DjlMotion.state);
      await tester.pumpWidget(probe(TargetPlatform.android, 1.5));
      await tester.pumpAndSettle();
      expect(seen['target'], 48);
      expect(seen['stacks'], isTrue);
      expect(seen['unpins'], isTrue);
      expect(seen['hairline'], DjlColor.control);
      expect(seen['secondary'], DjlColor.ink);
      expect(seen['duration'], Duration.zero);
    });

    test('date ranges, short and spoken days, durations', () {
      final jan8 = DateTime(2027, 1, 8);
      final jan10 = DateTime(2027, 1, 10);
      expect(shortDay(jan8), 'Fri, Jan 8');
      expect(spokenDay(jan8), 'Friday, January 8, 2027');
      expect(monthTitle(jan8), 'January 2027');
      expect(dayRange(jan8, jan10), 'Fri, Jan 8 – Sun, Jan 10');
      expect(
        dayRange(DateTime(2026, 12, 30), DateTime(2027, 1, 2)),
        'Wed, Dec 30, 2026 – Sat, Jan 2, 2027',
      );
      expect(compactRange(jan8, jan10), 'Jan 8 – 10');
      expect(
        compactRange(DateTime(2027, 1, 31), DateTime(2027, 2, 2)),
        'Jan 31 – Feb 2',
      );
      expect(compactRange(jan8, jan8), 'Jan 8');
      expect(updatedAt(DateTime(2026, 12, 9, 9, 41)), 'Updated 09:41');
      expect(durationText(295), '4 h 55 min');
      expect(durationText(45), '45 min');
      expect(durationText(120), '2 h');
    });

    testWidgets('PressScale follows a new controller', (tester) async {
      final first = WidgetStatesController();
      final second = WidgetStatesController();
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      Future<void> pump(WidgetStatesController c) => tester.pumpWidget(
        host(PressScale(controller: c, child: const Text('Pill'))),
      );
      await pump(first);
      await pump(second);
      second.update(WidgetState.pressed, true);
      await tester.pump();
      expect(scaleOf(tester, find.text('Pill')), DjlMotion.pressScale);
      first.update(WidgetState.pressed, true);
      second.update(WidgetState.pressed, false);
      await tester.pump();
      expect(scaleOf(tester, find.text('Pill')), 1);
    });
  });

  group('shared widgets, restyled', () {
    testWidgets('Notice tones, booking lines and the stay price', (
      tester,
    ) async {
      tall(tester);
      Widget page(double scale) => host(
        const Column(
          children: [
            Notice('Saved.', tone: NoticeTone.positive),
            Notice('Failed.', tone: NoticeTone.error),
            Notice('Heads up.'),
            BookingLine('Pay now', 'USD 471.00'),
            BookingLine('Cancellation', 'Free until Thu, Jan 7'),
            StayPrice(payNow: 47100, payAtProperty: 1500, currency: 'USD'),
          ],
        ),
        scale: scale,
        contrast: scale > 1,
      );
      await tester.pumpWidget(page(1));
      // Lemon never marks a status: positive is the success tone.
      expect(findTravelIcon(TravelIcons.included), findsOneWidget);
      expect(find.text('USD 471.00'), findsNWidgets(2));
      expect(find.text('USD 486.00'), findsOneWidget);
      expect(find.byType(DoubleRule), findsOneWidget);
      // A text value sits under its label, an amount beside it.
      expect(
        tester.getTopLeft(find.text('Free until Thu, Jan 7')).dy,
        greaterThan(tester.getBottomLeft(find.text('Cancellation')).dy - 1),
      );
      await tester.pumpWidget(page(1.5));
      expect(
        tester.getTopLeft(find.text('USD 486.00')).dy,
        greaterThan(tester.getTopLeft(find.text('Stay total')).dy),
      );
    });

    testWidgets('a result card presses to 0.98 and opens', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(OfferButton(onTap: () => taps++, child: const Text('Stay'))),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Stay')),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(scaleOf(tester, find.text('Stay')), DjlMotion.cardPressScale);
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 200));
      expect(taps, 1);
    });

    testWidgets('the iOS date sheet returns the chosen day', (tester) async {
      DateTime? picked;
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) => Column(
              children: [
                DateControl(
                  label: 'Check-in',
                  date: DateTime(2027, 1, 8),
                  error: 'Choose a check-in date from today onward.',
                  onPressed: () async => picked = await pickTravelDate(
                    context,
                    initial: DateTime(2027, 1, 8),
                    first: DateTime(2027, 1, 1),
                  ),
                ),
              ],
            ),
          ),
          platform: TargetPlatform.iOS,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Check-in'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use selected date'));
      await tester.pumpAndSettle();
      expect(picked, DateTime(2027, 1, 8));
    });
  });
}

void _noop() {}

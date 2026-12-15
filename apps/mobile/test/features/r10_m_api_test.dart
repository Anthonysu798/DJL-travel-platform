// R10 lane M (PM decision 134): the primitives the fixes add. The money
// binding (KeptBinding.money, keepAmountsTogether), SectionHead's label
// floor (shared with CheckoutSectionHead and the detail pages' Heading),
// and the refund tracker's "Cancellation requested" first step.
import 'package:djl_travel/core/travel_theme.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart'
    show CheckoutSectionHead;
import 'package:djl_travel/shared/widgets/travel_widgets.dart' show Heading;
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/finders.dart' show keptText;

const _phones = [(TargetPlatform.iOS, 402.0), (TargetPlatform.android, 411.43)];

String _name(TargetPlatform platform) =>
    platform == TargetPlatform.iOS ? 'iOS' : 'Android';

Widget _page(
  Widget child, {
  required TargetPlatform platform,
  required double width,
  double scale = 1,
  bool reduce = false,
}) => MaterialApp(
  theme: TravelTheme.light(platform: platform),
  builder: (context, page) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: reduce),
    child: page!,
  ),
  home: Scaffold(
    backgroundColor: DjlColor.desk,
    body: SingleChildScrollView(
      child: Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: width,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: DjlSpace.gutter),
            child: child,
          ),
        ),
      ),
    ),
  ),
);

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

double _drawnSize(WidgetTester tester, String text) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.text(text, findRichText: true).first,
  );
  return paragraph.textScaler.scale(paragraph.text.style!.fontSize!);
}

void main() {
  group('the money binding', () {
    test('binds each amount\'s code to its figure, and nothing else', () {
      const sentence =
          'New quote. The previous total was USD 360.00 on Fri, Jan 8.';
      final bound = keepAmountsTogether(sentence);
      expect(
        bound,
        'New quote. The previous total was USD 360.00 on Fri, Jan 8.',
      );
      expect(plainText(bound), sentence);
      expect(
        keepAmountsTogether('-USD 5.00 and JPY 175,400'),
        '-USD 5.00 and JPY 175,400',
      );
      // A code without a figure, or words in capitals, stay free.
      expect(keepAmountsTogether('Pay in USD now'), 'Pay in USD now');
      expect(
        keepAmountsTogether('YYZ BZE 10:00'),
        'YYZ BZE 10:00'.replaceAll(' ', ' '),
      );
      expect(KeptText.bindings(sentence, KeptBinding.money), (
        tight: bound,
        loose: bound,
      ));
    });

    for (final (platform, phone) in _phones) {
      testWidgets('${_name(platform)}: KeptText draws the sentence as written '
          'where it keeps the amount whole, and binds it only where a line '
          'would split it', (tester) async {
        await tester.runAsync(loadBrandFonts);
        _tall(tester);
        const sentence = 'New quote. The previous total was USD 360.00.';
        final style = const TextStyle(fontSize: 14.5);
        var asWritten = 0;
        var bound = 0;
        for (var width = 120.0; width <= phone; width += 1) {
          await tester.pumpWidget(
            _page(
              const KeptText(
                sentence,
                style: TextStyle(fontSize: 14.5),
                binding: KeptBinding.money,
                plainWhenSafe: true,
              ),
              platform: platform,
              width: width + 2 * DjlSpace.gutter,
            ),
          );
          final text = tester.widget<Text>(keptText(sentence));
          if (text.data == sentence) {
            asWritten++;
          } else {
            bound++;
            expect(text.data, keepAmountsTogether(sentence));
          }
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: keptText(sentence),
              matching: find.byType(RichText),
            ),
          );
          final code = paragraph.getBoxesForSelection(
            const TextSelection(baseOffset: 36, extentOffset: 37),
          );
          final figure = paragraph.getBoxesForSelection(
            const TextSelection(baseOffset: 38, extentOffset: 39),
          );
          expect(
            figure.first.top,
            closeTo(code.first.top, .5),
            reason: 'at $width pt',
          );
        }
        expect(style.fontSize, 14.5);
        expect(asWritten, greaterThan(0));
        expect(bound, greaterThan(0));
      });
    }

    for (final (platform, phone) in _phones) {
      testWidgets('${_name(platform)}: a status card keeps an amount in its '
          'sentence whole', (tester) async {
        await tester.runAsync(loadBrandFonts);
        _tall(tester);
        const message = 'Payment confirmation is pending for USD 1,316.00.';
        for (var width = 320.0; width <= phone; width += 2) {
          await tester.pumpWidget(
            _page(
              const StatusCard(message: message, tone: DjlTone.warning),
              platform: platform,
              width: width,
              scale: 2,
            ),
          );
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: keptText(message),
              matching: find.byType(RichText),
            ),
          );
          final at = message.indexOf('USD');
          final code = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: at + 2, extentOffset: at + 3),
          );
          final figure = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: at + 4, extentOffset: at + 5),
          );
          expect(
            figure.first.top,
            closeTo(code.first.top, .5),
            reason: 'at $width pt',
          );
        }
        expect(find.bySemanticsLabel(message), findsOneWidget);
      });
    }
  });

  group('SectionHead: never smaller than the labels it introduces', () {
    for (final (platform, phone) in _phones) {
      for (final scale in [
        1.0,
        1.5,
        2.0,
        if (platform == TargetPlatform.iOS) 3.12,
      ]) {
        testWidgets('${_name(platform)} ${(scale * 100).round()}%', (
          tester,
        ) async {
          await tester.runAsync(loadBrandFonts);
          _tall(tester);
          await tester.pumpWidget(
            _page(
              Builder(
                builder: (context) {
                  final t = DjlType.of(context);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SectionHead('Booking details', labels: t.caption),
                      Text('Check-in', style: t.ticketLabel),
                      Text('Traveler', style: t.caption),
                      const SectionHead('Price details'),
                      CheckoutSectionHead(
                        'Traveler details',
                        fieldLabel: t.label,
                      ),
                      Text('Contact email (optional)', style: t.label),
                      const Heading('Your room'),
                    ],
                  );
                },
              ),
              platform: platform,
              width: phone,
              scale: scale,
            ),
          );
          final heading = _drawnSize(tester, 'Booking details');
          final capped =
              DjlType.compactSize(19) * scale.clamp(1, DjlType.titleScaleCap);
          final floored = capped > 13 * scale ? capped : 13 * scale;
          for (final label in ['Check-in', 'Traveler']) {
            expect(
              heading,
              greaterThanOrEqualTo(_drawnSize(tester, label) - .01),
            );
          }
          // The compact title scale keeps it above its 13 pt labels at the
          // cap; once the labels outgrow the cap it is exactly their size.
          expect(heading, closeTo(floored, .01));
          // A heading without labels keeps the plain cap.
          expect(_drawnSize(tester, 'Price details'), closeTo(capped, .01));
          // Checkout's heading is the shared one, with its field labels.
          expect(
            tester.widget(find.byType(CheckoutSectionHead)),
            isA<SectionHead>(),
          );
          expect(
            _drawnSize(tester, 'Traveler details'),
            greaterThanOrEqualTo(
              _drawnSize(tester, 'Contact email (optional)') - .01,
            ),
          );
          // The detail pages' section heading follows the same floor.
          expect(_drawnSize(tester, 'Your room'), closeTo(floored, .01));
          for (final title in ['Booking details', 'Your room']) {
            expect(
              tester.getSemantics(find.text(title)),
              containsSemantics(isHeader: true),
            );
          }
          expect(tester.takeException(), isNull);
        });
      }
    }

    test('capFor: the title cap, or past it the labels\' own size', () {
      const heading = TextStyle(fontSize: 19);
      const label = TextStyle(fontSize: 13);
      expect(
        SectionHead.capFor(const TextScaler.linear(2), heading, label),
        DjlType.titleScaleCap,
      );
      expect(
        SectionHead.capFor(const TextScaler.linear(3.12), heading, label),
        closeTo(13 * 3.12 / 19, 1e-9),
      );
      expect(
        CheckoutSectionHead.capFor(
          const TextScaler.linear(3.12),
          heading,
          label,
        ),
        SectionHead.capFor(const TextScaler.linear(3.12), heading, label),
      );
    });
  });

  group('RefundTracker: "Cancellation requested" until cancelled', () {
    test('the steps and the current step', () {
      expect(
        RefundTracker.stepsFor(RefundTracker.defaultSteps, cancelled: false),
        ['Cancellation requested', 'Refund pending', 'Refund settled'],
      );
      expect(
        RefundTracker.stepsFor(RefundTracker.defaultSteps, cancelled: true),
        RefundTracker.defaultSteps,
      );
      for (final stage in RefundStage.values) {
        expect(RefundTracker.currentIndex(stage, cancelled: false), 0);
        expect(RefundTracker.currentIndex(stage, cancelled: true), stage.index);
      }
    });

    for (final (platform, phone) in _phones) {
      for (final reduce in [false, true]) {
        for (final scale in [
          1.0,
          1.5,
          2.0,
          if (platform == TargetPlatform.iOS) 3.12,
        ]) {
          testWidgets('${_name(platform)} ${(scale * 100).round()}%'
              '${reduce ? ', reduced motion' : ''}: the first step keeps the '
              'room of both its readings once it read "Cancellation '
              'requested"', (tester) async {
            await tester.runAsync(loadBrandFonts);
            _tall(tester);
            Widget tracker(bool cancelled, RefundStage stage) => _page(
              RefundTracker(
                stage: stage,
                cancelled: cancelled,
                refunded: 'USD 0.00',
                refundedRoom: 'USD 486.00',
              ),
              platform: platform,
              // A narrow column, where "Cancellation requested" wraps
              // before "Booking cancelled" does.
              width: 200 + (phone - 402),
              scale: scale,
              reduce: reduce,
            );
            double height() =>
                tester.getSize(find.byType(RefundTracker)).height;
            await tester.pumpWidget(tracker(false, RefundStage.pending));
            await tester.pumpAndSettle();
            final first = height();
            expect(find.text('Cancellation requested'), findsOneWidget);
            expect(find.text('Booking cancelled'), findsNothing);
            await tester.pumpWidget(tracker(true, RefundStage.pending));
            await tester.pumpAndSettle();
            expect(find.text('Booking cancelled'), findsOneWidget);
            expect(height(), closeTo(first, .01));
            await tester.pumpWidget(tracker(true, RefundStage.settled));
            await tester.pumpAndSettle();
            expect(height(), closeTo(first, .01));
            expect(tester.takeException(), isNull);
          });
        }
      }
    }

    testWidgets('a tracker opened on a cancelled booking reserves nothing '
        'for "Cancellation requested"', (tester) async {
      _tall(tester);
      Widget tracker({required bool cancelled}) => _page(
        RefundTracker(
          stage: RefundStage.pending,
          cancelled: cancelled,
          refunded: 'USD 0.00',
          refundedRoom: 'USD 486.00',
        ),
        platform: TargetPlatform.iOS,
        width: 200,
        scale: 3.12,
      );
      await tester.pumpWidget(tracker(cancelled: true));
      final cancelled = tester.getSize(find.byType(RefundTracker)).height;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(tracker(cancelled: false));
      final requested = tester.getSize(find.byType(RefundTracker)).height;
      // "Cancellation requested" is the longer of the two: the requested
      // tracker is at least as tall, the cancelled one keeps its own size.
      expect(requested, greaterThanOrEqualTo(cancelled));
    });
  });
}

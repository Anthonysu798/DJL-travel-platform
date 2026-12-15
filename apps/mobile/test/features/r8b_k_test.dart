// Round 8b, lane K (checkout and money), PM decision 129:
// (13) while a payment is checked the price details sheet shows "Checking
//      payment" and offers no live Pay; QUOTE_EXPIRED and PRICE_CHANGED
//      answered to Pay are announced on iOS with the warning haptic (Android
//      keeps its live region); the dock measures its caption at its real
//      width; decision 125 (8)'s dock sizing (Pay sized to its label, the
//      title two lines before a cut) applies on Android too;
// (18) the money split accepts a leading minus.
import 'dart:async';
import 'dart:ui' as ui;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart';
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';
import 'checkout/checkout_fixtures.dart';

/// The readers each platform is checked at: 100% and 200%, and on iOS the
/// largest accessibility size (AX5, 310%).
List<double> _scales(Device device) => [1.0, 2.0, if (device.ios) 3.1];

String _pct(double scale) => '${(scale * 100).round()}%';

/// The stub's action pill (the stock button inside the DjlPill).
Finder _stubPill([Finder? stub]) => find.descendant(
  of: stub ?? priceStub().first,
  matching: find.byType(FilledButton),
);

/// The price details sheet's own stub.
Finder _sheetStub() =>
    find.descendant(of: find.byType(PriceDetailsSheet), matching: priceStub());

/// The rendered lines of [text] inside the page's stub.
Set<double> _lineTops(WidgetTester tester, String text) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(of: priceStub().first, matching: find.text(text)),
  );
  return paragraph
      .getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: text.length),
      )
      .map((box) => box.top)
      .toSet();
}

double _labelWidth(WidgetTester tester, String label) {
  final t = DjlType.of(tester.element(priceStub().first));
  final painter = TextPainter(
    text: TextSpan(text: label, style: t.button),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(tester.element(priceStub().first)),
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// Pumps checkout for [offer] on [device] as the golden harness renders it,
/// its purchase held on [held] when given.
Future<void> _pumpDock(
  WidgetTester tester,
  Device device, {
  Reader reader = const Reader(),
  Offer? offer,
  Quote? quote,
  Completer<Map<String, dynamic>>? held,
}) async {
  await tester.runAsync(loadBrandFonts);
  applyDevice(tester, device, reader);
  tester.view.physicalSize = device.physical;
  final transport = FakeTransport();
  final session = await testSession(
    transport: transport,
    signedInAs: 'traveler_A',
  );
  if (held != null) {
    transport.on('POST', '/v1/bookings', (_) => held.future);
  }
  final checkout = FakeCheckoutRepository(
    onQuote: (_) async => quote ?? compStayQuote(),
    cancellation: CancellationStatus.fromJson(compFeeTier),
  );
  await tester.pumpWidget(
    AppScope(
      services: testServices(session, checkout: checkout, today: compNow),
      child: themed(
        device,
        CheckoutPage(
          session: session,
          repository: checkout,
          offer: offer ?? compStay(),
        ),
      ),
    ),
  );
  await settle(tester);
}

Future<void> _consent(WidgetTester tester) async {
  final box = find.byKey(const ValueKey('checkout-consent'));
  await tester.ensureVisible(box);
  await settle(tester);
  await tester.tap(box);
  await settle(tester);
}

/// Taps the page stub's Pay (scrolled into view when the stub is in flow).
Future<void> _tapPay(WidgetTester tester, String label) async {
  expect(tester.widget<PriceStub>(priceStub().first).action, label);
  final pay = _stubPill();
  await tester.ensureVisible(pay);
  await tester.pump();
  await tester.tap(pay);
}

/// The caption's paragraph inside the page's stub ([KeptText] binds its
/// units, so its drawn string is not the caption's own).
RenderParagraph _caption(WidgetTester tester, String caption) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.descendant(
          of: priceStub().first,
          matching: find.byWidgetPredicate(
            (w) => w is KeptText && w.text == caption,
          ),
        ),
        matching: find.byType(RichText),
      ),
    );

/// Whether [element] can take a tap: no [IgnorePointer] above it ignores
/// (a label fading out of the stub's switcher is only drawn).
bool _reachable(Element element) {
  var reachable = true;
  element.visitAncestorElements((ancestor) {
    final widget = ancestor.widget;
    if (widget is IgnorePointer && widget.ignoring) {
      reachable = false;
      return false;
    }
    return true;
  });
  return reachable;
}

/// No enabled Pay anywhere: no reachable pill whose label pays is live, no
/// stub's action is live, and no enabled button in the semantics tree
/// pays.
void _expectNoLivePay(WidgetTester tester) {
  for (final element in find.byType(DjlPill).evaluate()) {
    final pill = element.widget as DjlPill;
    if (pill.label.startsWith('Pay') && _reachable(element)) {
      expect(pill.onPressed, isNull, reason: '"${pill.label}" is live');
    }
  }
  for (final stub in tester.widgetList<PriceStub>(priceStub())) {
    expect(stub.onAction, isNull, reason: '"${stub.action}" is live');
  }
  for (final element
      in find
          .descendant(of: priceStub(), matching: find.byType(FilledButton))
          .evaluate()) {
    if (_reachable(element)) {
      expect((element.widget as FilledButton).onPressed, isNull);
    }
  }
  expect(
    find.semantics.byPredicate((node) {
      final data = node.getSemanticsData();
      return data.flagsCollection.isButton &&
          data.flagsCollection.isEnabled == ui.Tristate.isTrue &&
          data.label.startsWith('Pay');
    }),
    findsNothing,
    reason: 'an enabled Pay button is in the semantics tree',
  );
}

void main() {
  group('decision 129 (13): while a payment is checked the price details '
      'sheet shows "Checking payment" and offers no live Pay', () {
    for (final device in devices) {
      for (final scale in _scales(device)) {
        for (final reduce in [false, true]) {
          testWidgets('${device.name} ${_pct(scale)}'
              '${reduce ? ' reduced motion' : ''}: opened from the busy '
              'stub', (tester) async {
            final semantics = tester.ensureSemantics();
            final held = Completer<Map<String, dynamic>>();
            await _pumpDock(
              tester,
              device,
              reader: Reader(textScale: scale, reduceMotion: reduce),
              held: held,
            );
            await _consent(tester);
            await _tapPay(tester, 'Pay USD 486.00');
            await settle(tester);
            final page = tester.widget<PriceStub>(priceStub().first);
            expect(page.action, 'Checking payment');
            expect(page.busy, isTrue);
            _expectNoLivePay(tester);

            // The facts still open the sheet (the chevron never leaves the
            // processing stub, so nothing on it moves), and the sheet's
            // stub is the same busy "Checking payment".
            final facts = find.descendant(
              of: priceStub().first,
              matching: find.text('The Harbourfront'),
            );
            await tester.ensureVisible(facts);
            await tester.pump();
            await tester.tap(facts);
            await settle(tester);
            expect(find.byType(PriceDetailsSheet), findsOneWidget);
            final sheet = tester.widget<PriceStub>(_sheetStub());
            expect(sheet.action, 'Checking payment');
            expect(sheet.busy, isTrue);
            expect(sheet.onAction, isNull);
            expect(
              find.descendant(
                of: find.byType(PriceDetailsSheet),
                matching: find.text('Pay USD 486.00'),
              ),
              findsNothing,
            );
            _expectNoLivePay(tester);
            // The pill keeps its one width through its states.
            if (scale == 1.0) {
              expect(
                tester.getSize(_stubPill(_sheetStub())).width,
                tester.getSize(_stubPill()).width,
              );
            }
            held.complete(trip().toJson());
            await tester.pumpWidget(const SizedBox());
            semantics.dispose();
          });
        }
      }
      for (final reduce in [false, true]) {
        testWidgets('${device.name}${reduce ? ' reduced motion' : ''}: Pay '
            'from the sheet turns its stub to "Checking payment" as it '
            'closes', (tester) async {
          final semantics = tester.ensureSemantics();
          final held = Completer<Map<String, dynamic>>();
          await _pumpDock(
            tester,
            device,
            reader: Reader(reduceMotion: reduce),
            held: held,
          );
          await _consent(tester);
          await tester.tap(
            find.descendant(
              of: priceStub().first,
              matching: find.text('The Harbourfront'),
            ),
          );
          await settle(tester);
          final pay = find.descendant(
            of: find.byType(PriceDetailsSheet),
            matching: find.text('Pay USD 486.00'),
          );
          expect(pay, findsOneWidget);
          await tester.tap(pay);
          await tester.pump();
          // The sheet is on its way out and already shows the check.
          expect(find.byType(PriceDetailsSheet), findsOneWidget);
          final sheet = tester.widget<PriceStub>(_sheetStub());
          expect(sheet.action, 'Checking payment');
          expect(sheet.busy, isTrue);
          expect(sheet.onAction, isNull);
          _expectNoLivePay(tester);
          await settle(tester);
          expect(find.byType(PriceDetailsSheet), findsNothing);
          _expectNoLivePay(tester);
          held.complete(trip().toJson());
          await tester.pumpWidget(const SizedBox());
          semantics.dispose();
        });
      }
    }
  });

  group('decision 129 (13): QUOTE_EXPIRED and PRICE_CHANGED answered to Pay '
      'are announced on iOS with the warning haptic', () {
    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      for (final code in ['QUOTE_EXPIRED', 'PRICE_CHANGED']) {
        for (final scale in [1.0, 2.0]) {
          testWidgets('${platform.name} ${_pct(scale)}: $code', (tester) async {
            final semantics = tester.ensureSemantics();
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = const Size(420, 2400);
            addTearDown(tester.view.reset);
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            final transport = FakeTransport();
            final session = await testSession(
              transport: transport,
              signedInAs: 'traveler_A',
            );
            final refusal = TravelFailure.fromResponse(409, {
              'error': {'code': code, 'message': 'x'},
            });
            transport.on('POST', '/v1/bookings', (_) => throw refusal);
            final calls = <MethodCall>[];
            final announcements = <String>[];
            final messenger = TestDefaultBinaryMessengerBinding
                .instance
                .defaultBinaryMessenger;
            messenger.setMockMethodCallHandler(SystemChannels.platform, (
              call,
            ) async {
              calls.add(call);
              return null;
            });
            messenger.setMockDecodedMessageHandler(
              SystemChannels.accessibility,
              (message) async {
                if (message is Map && message['type'] == 'announce') {
                  announcements.add(
                    (message['data'] as Map)['message'] as String,
                  );
                }
                return null;
              },
            );
            addTearDown(() {
              messenger.setMockMethodCallHandler(SystemChannels.platform, null);
              messenger.setMockDecodedMessageHandler(
                SystemChannels.accessibility,
                null,
              );
            });
            final services = testServices(
              session,
              checkout: FakeCheckoutRepository(),
            );
            await tester.pumpWidget(
              TestApp(
                services: services,
                platform: platform,
                home: CheckoutPage(
                  session: session,
                  repository: services.checkout,
                  offer: hotelOffer,
                  showDemoProfiles: true,
                ),
              ),
            );
            await tester.pumpAndSettle();
            final box = find.byKey(const ValueKey('checkout-consent'));
            await tester.ensureVisible(box);
            await tester.pumpAndSettle();
            await tester.tap(box);
            await tester.pumpAndSettle();
            calls.clear();
            final pay = find.descendant(
              of: priceStub().first,
              matching: find.text('Pay USD 316.00'),
            );
            await tester.ensureVisible(pay);
            await tester.pumpAndSettle();
            await tester.tap(pay);
            await tester.pumpAndSettle();

            final message = refusal.message;
            expect(find.text(message), findsOneWidget);
            expect(
              tester.widget<PriceStub>(priceStub().first).action,
              'Request fresh quote',
            );
            // The warning haptic on both platforms (mobile.md 4.7).
            expect([
              for (final call in calls)
                if (call.method == 'HapticFeedback.vibrate')
                  call.arguments as String,
            ], contains('HapticFeedbackType.heavyImpact'));
            // The alert sits in a live region: Android reads it there; iOS,
            // which does not read live regions, is told the message once.
            expect(
              find.ancestor(
                of: find.text(message),
                matching: find.byWidgetPredicate(
                  (w) => w is Semantics && w.properties.liveRegion == true,
                ),
              ),
              findsWidgets,
            );
            expect(
              announcements,
              platform == TargetPlatform.iOS ? [message] : isEmpty,
            );
            semantics.dispose();
          });
        }
      }
    }
  });

  // Round R8 review: a title the dock cuts shows at least
  // PriceStub.minTitleCharacters before the ellipsis, as the engine draws
  // it; otherwise the stub stacks with the title whole (R8a drew "The
  // Harbo…", 9 characters, side by side at 360 wide).
  group('decision 129 (13): the dock never cuts its title to a stub', () {
    for (final device in devices) {
      for (final (name, offer, quote) in [
        ('stay', compStay(), compStayQuote()),
        ('fare', compFare, compFareQuote),
      ]) {
        testWidgets('${device.name} 100% $name: at every phone width the '
            'title shows whole or at least '
            '${PriceStub.minTitleCharacters} characters', (tester) async {
          await _pumpDock(tester, device, offer: offer, quote: quote);
          final lead = tester.widget<PriceStub>(priceStub().first).lead;
          for (final width in const [
            320.0,
            340.0,
            360.0,
            375.0,
            384.0,
            390.0,
            402.0,
            412.0,
          ]) {
            tester.view.physicalSize = Size(
              width * device.ratio,
              device.physical.height,
            );
            await settle(tester);
            final title = tester.renderObject<RenderParagraph>(
              find.descendant(of: priceStub().first, matching: find.text(lead)),
            );
            // The characters the engine draws before its ellipsis.
            var drawn = 0;
            while (drawn < lead.length) {
              final boxes = title.getBoxesForSelection(
                TextSelection(baseOffset: drawn, extentOffset: drawn + 1),
              );
              if (boxes.isEmpty || boxes.first.right - boxes.first.left < .01) {
                break;
              }
              drawn++;
            }
            if (title.didExceedMaxLines) {
              expect(
                lead.substring(0, drawn).trimRight().length,
                greaterThanOrEqualTo(PriceStub.minTitleCharacters),
                reason:
                    '${width.round()} wide: "$lead" cut to '
                    '"${lead.substring(0, drawn)}…"',
              );
            } else {
              expect(drawn, lead.length, reason: '${width.round()} wide');
            }
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('decision 129 (13): a price details sheet opened during the check '
      'closes when Pay is answered with a stale quote', () {
    for (final device in devices) {
      for (final code in ['QUOTE_EXPIRED', 'PRICE_CHANGED']) {
        testWidgets('${device.name}: $code', (tester) async {
          final held = Completer<Map<String, dynamic>>();
          await _pumpDock(tester, device, held: held);
          await _consent(tester);
          await _tapPay(tester, 'Pay USD 486.00');
          await settle(tester);
          final facts = find.descendant(
            of: priceStub().first,
            matching: find.text('The Harbourfront'),
          );
          await tester.ensureVisible(facts);
          await tester.pump();
          await tester.tap(facts);
          await settle(tester);
          expect(find.byType(PriceDetailsSheet), findsOneWidget);
          held.completeError(
            TravelFailure.fromResponse(409, {
              'error': {'code': code, 'message': 'x'},
            }),
          );
          await settle(tester);
          // Denied: the dead quote's total and Pay left open over the page.
          expect(find.byType(PriceDetailsSheet), findsNothing);
          expect(
            tester.widget<PriceStub>(priceStub().first).action,
            'Request fresh quote',
          );
          expect(find.text('Pay USD 486.00'), findsNothing);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('decision 129 (13): the dock measures its caption at its real width '
      'and sizes Pay to its label on iOS and Android', () {
    for (final device in devices) {
      testWidgets('${device.name} 100%: "Maple Air · Economy" over "Sat, '
          'Jan 9 · 1 passenger" takes two whole lines, split between '
          'words', (tester) async {
        await _pumpDock(tester, device, offer: compFare, quote: compFareQuote);
        final stub = tester.widget<PriceStub>(priceStub().first);
        expect(stub.caption, 'Sat, Jan 9 · 1 passenger');
        const title = 'Maple Air · Economy';
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: priceStub().first, matching: find.text(title)),
        );
        expect(paragraph.didExceedMaxLines, isFalse);
        final lines = _lineTops(tester, title);
        // The compact type scale may now fit the title on one line; when it
        // does wrap, it wraps whole, never inside a word.
        expect(lines.length, inInclusiveRange(1, 2));
        if (lines.length == 2) {
          final boxes = paragraph.getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: title.length),
          );
          final second = [
            for (var i = 0; i < title.length; i++)
              if (paragraph
                      .getBoxesForSelection(
                        TextSelection(baseOffset: i, extentOffset: i + 1),
                      )
                      .first
                      .top >
                  boxes.first.top)
                i,
          ].first;
          expect(title[second - 1], ' ');
        }
        // The caption is whole on one line under it.
        final caption = _caption(tester, 'Sat, Jan 9 · 1 passenger');
        expect(caption.didExceedMaxLines, isFalse);
        expect(
          caption
              .getBoxesForSelection(
                TextSelection(
                  baseOffset: 0,
                  extentOffset: caption.text.toPlainText().length,
                ),
              )
              .map((box) => box.top)
              .toSet(),
          hasLength(1),
        );
        // Side by side: the vertical perforation.
        expect(
          find.descendant(
            of: priceStub().first,
            matching: find.byWidgetPredicate(
              (w) => w is Perforation && w.vertical,
            ),
          ),
          findsOneWidget,
        );
      });

      for (final reduce in [false, true]) {
        testWidgets('${device.name} 100%${reduce ? ' reduced motion' : ''}: '
            '"The Harbourfront" whole beside a Pay sized to its labels, one '
            'width at rest, enabled and checking', (tester) async {
          final held = Completer<Map<String, dynamic>>();
          await _pumpDock(
            tester,
            device,
            reader: Reader(reduceMotion: reduce),
            held: held,
          );
          final widest = [
            _labelWidth(tester, 'Pay USD 486.00'),
            _labelWidth(tester, 'Checking payment'),
          ].reduce((a, b) => a > b ? a : b);
          final width = (widest + 20).ceilToDouble() + 1;
          final rest = tester.getRect(_stubPill());
          expect(rest.width, moreOrLessEquals(width, epsilon: .01));
          Text title() => tester.widget<Text>(
            find.descendant(
              of: priceStub().first,
              matching: find.text('The Harbourfront'),
            ),
          );
          // Whole on one line, as the comp draws it.
          expect(title().data, 'The Harbourfront');
          expect(_lineTops(tester, 'The Harbourfront'), hasLength(1));
          expect(
            tester
                .renderObject<RenderParagraph>(
                  find.descendant(
                    of: priceStub().first,
                    matching: find.text('The Harbourfront'),
                  ),
                )
                .didExceedMaxLines,
            isFalse,
          );
          await _consent(tester);
          expect(tester.getRect(_stubPill()), rest);
          await _tapPay(tester, 'Pay USD 486.00');
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(tester.getRect(_stubPill()), rest);
          // "Checking payment" draws its progress under the label, no ring
          // (PM decision 126 (4)).
          expect(
            find.descendant(
              of: priceStub().first,
              matching: find.byType(BusyLine),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: priceStub().first,
              matching: find.byType(CircularProgressIndicator),
            ),
            findsNothing,
          );
          held.complete(trip().toJson());
          await tester.pumpWidget(const SizedBox());
        });
      }

      for (final scale in _scales(device).skip(1)) {
        testWidgets('${device.name} ${_pct(scale)}: the dock stacks and the '
            'titles read whole', (tester) async {
          for (final (offer, quote) in [
            (compStay(), compStayQuote()),
            (compFare, compFareQuote),
          ]) {
            await _pumpDock(
              tester,
              device,
              reader: Reader(textScale: scale),
              offer: offer,
              quote: quote,
            );
            expect(
              find.descendant(
                of: priceStub().first,
                matching: find.byWidgetPredicate(
                  (w) => w is Perforation && w.vertical,
                ),
              ),
              findsNothing,
            );
            final fit = find.descendant(
              of: priceStub().first,
              matching: find.text(offer.title),
            );
            expect(fit, findsOneWidget);
            expect(
              tester.renderObject<RenderParagraph>(fit).didExceedMaxLines,
              isFalse,
            );
            await tester.pumpWidget(const SizedBox());
          }
        });
      }
    }

    for (final device in devices) {
      testWidgets('${device.name} 100%: a title too long for one line takes '
          'two before an ellipsis, never split inside a word', (tester) async {
        await tester.runAsync(loadBrandFonts);
        applyDevice(tester, device, const Reader());
        tester.view.physicalSize = device.physical;
        const lead = 'The Harbourfront Residences and Marina Suites';
        await tester.pumpWidget(
          themed(
            device,
            const Align(
              alignment: Alignment.bottomCenter,
              child: PriceStub(
                lead: lead,
                caption: 'Jan 8 – 10 · 2 nights',
                action: 'Pay USD 486.00',
                leadIsAmount: false,
                reserveLabels: ['Pay USD 486.00', 'Checking payment'],
                onOpen: _noop,
                onAction: _noop,
              ),
            ),
          ),
        );
        await settle(tester);
        expect(_lineTops(tester, lead), hasLength(2));
        final paragraph = tester.renderObject<RenderParagraph>(find.text(lead));
        expect(paragraph.didExceedMaxLines, isTrue);
        final ring = TravelIcons.glyphSize(tester.element(priceStub()), 16) + 8;
        final widest = [
          _labelWidth(tester, 'Pay USD 486.00'),
          _labelWidth(tester, 'Checking payment'),
        ].reduce((a, b) => a > b ? a : b);
        // Sized to its labels: no ring's room on either platform.
        expect(
          tester.getSize(_stubPill()).width,
          moreOrLessEquals((widest + 20).ceilToDouble() + 1, epsilon: .01),
        );
        expect(
          tester.getSize(_stubPill()).width,
          lessThan((widest + 20 + ring).ceilToDouble() + 1),
        );
      });
    }

    testWidgets('a stub that shows an amount keeps the ring\'s room on '
        'Android', (tester) async {
      await tester.runAsync(loadBrandFonts);
      applyDevice(tester, androidPhone, const Reader());
      tester.view.physicalSize = androidPhone.physical;
      await tester.pumpWidget(
        themed(
          androidPhone,
          const Align(
            alignment: Alignment.bottomCenter,
            child: PriceStub(
              lead: 'USD 486.00',
              caption: 'Total · 2 nights',
              action: 'Reserve',
              onOpen: _noop,
              onAction: _noop,
            ),
          ),
        ),
      );
      await settle(tester);
      final ring = TravelIcons.glyphSize(tester.element(priceStub()), 16) + 8;
      final width =
          (_labelWidth(tester, 'Reserve') + 20 + ring).ceilToDouble() + 1;
      expect(
        tester.getSize(_stubPill()).width,
        moreOrLessEquals(width < 120 ? 120 : width, epsilon: .01),
      );
    });
  });

  group('decision 129 (18): the money split accepts a leading minus', () {
    test('split', () {
      expect(Amount.split('USD 486.00'), ('USD', '486.00'));
      expect(Amount.split('486.00'), (null, '486.00'));
      expect(Amount.split('-USD 5.00'), ('USD', '-5.00'));
      expect(Amount.split('-USD 1,754.00'), ('USD', '-1,754.00'));
      expect(Amount.split('-JPY 175,400'), ('JPY', '-175,400'));
      expect(Amount.split('-486.00'), (null, '-486.00'));
      // Not an amount with a code: all figure.
      expect(Amount.split('--USD 5.00'), (null, '--USD 5.00'));
      expect(Amount.split('-usd 5.00'), (null, '-usd 5.00'));
    });

    for (final device in devices) {
      for (final scale in [1.0, 2.0, if (device.ios) 3.1]) {
        testWidgets('${device.name} ${_pct(scale)}: "-USD 5.00" draws its '
            'minus with the figure, the code secondary, and reads the exact '
            'words', (tester) async {
          final semantics = tester.ensureSemantics();
          await tester.runAsync(loadBrandFonts);
          applyDevice(tester, device, Reader(textScale: scale));
          tester.view.physicalSize = device.physical;
          await tester.pumpWidget(
            themed(
              device,
              const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Amount('-USD 5.00'),
                    Amount('-USD 1,754.00', onInk: true),
                  ],
                ),
              ),
            ),
          );
          for (final (text, onInk) in [
            ('-USD 5.00', false),
            ('-USD 1,754.00', true),
          ]) {
            final widget = tester.widget<Text>(find.text(text));
            expect(widget.textSpan!.toPlainText(), text);
            final spans = (widget.textSpan! as TextSpan).children!
                .cast<TextSpan>();
            expect(
              [for (final s in spans) s.text],
              ['-', 'USD ', text.substring(5)],
            );
            final t = DjlType.of(tester.element(find.text(text)));
            final figure = t.figM;
            // The minus is set as the figure, not as the code.
            expect(spans[0].style!.fontSize, figure.fontSize);
            expect(spans[0].style, spans[2].style);
            expect(spans[1].style!.fontSize, lessThan(figure.fontSize!));
            expect(
              spans[1].style!.color,
              onInk ? DjlColor.onInkQuiet : t.secondary,
            );
            expect(
              spans[2].style!.color,
              onInk ? DjlColor.onInk : DjlColor.ink,
            );
            expect(find.bySemanticsLabel(text), findsOneWidget);
          }
          semantics.dispose();
        });
      }
    }
  });
}

void _noop() {}

// R10 lane M (PM decision 134): money, receipt and checkout.
//
// (1) FIOS-M1 and (3): an amount inside a sentence never splits its code
//     from its figure ("New quote. The previous total was USD 360.00."),
//     and no plain Text interpolates a money string (a source scan).
// (1) FIOS-M2: the receipt's section headings never render smaller than
//     the labels they introduce.
// (1) FAM-2 / MA-2: HoldRoom re-measures when the text size changes.
// (1) FAM-1: while a booking is cancellation_pending the refund tracker's
//     first step reads "Cancellation requested" and is the current step.
// (4) A stored pending purchase belongs to the traveler who made it.
//
// These tests use only APIs the shipped build already has, so each fails on
// it and passes after the fix (r10_m_api_test.dart covers the new APIs).
import 'dart:io';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/core/travel_theme.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_kind_view.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart' show keptText;
import '../support/fixtures.dart';
import 'r10_m_money_scan.dart';
import 'trips/trip_fixtures.dart';

/// The phones the reviews used: iOS 402 pt, Android 411 dp.
const _phones = [(TargetPlatform.iOS, 402.0), (TargetPlatform.android, 411.43)];

/// The reader sizes each platform offers at the top: iOS AX5 (312%),
/// Android 200%; and 100%, 150%, 200% on both.
List<double> _scales(TargetPlatform platform) => [
  1.0,
  1.5,
  2.0,
  if (platform == TargetPlatform.iOS) 3.12,
];

String _name(TargetPlatform platform) =>
    platform == TargetPlatform.iOS ? 'iOS' : 'Android';

/// An amount in drawn text: a three-letter code, a space (plain or
/// no-break), a figure.
final _amount = RegExp('(?<![A-Za-z])([A-Z]{3})[  ](?=-?\\d)');

/// Every amount drawn inside a sentence on screen whose code and figure
/// sit on different lines, one entry per sentence; empty when every amount
/// is whole. An amount drawn alone ([Amount], which stacks its code above
/// its figure by design where they do not fit side by side, PM decision
/// 132 (2)) is not a sentence.
List<String> _splitAmounts(WidgetTester tester) {
  final split = <String>[];
  for (final paragraph
      in tester.allRenderObjects.whereType<RenderParagraph>()) {
    if (!paragraph.hasSize) continue;
    final plain = paragraph.text.toPlainText();
    final words = plain
        .replaceAll(RegExp('-?[A-Z]{3}[ \u00A0]-?[\\d,.]+'), '')
        .trim();
    if (words.isEmpty) continue;
    for (final match in _amount.allMatches(plain)) {
      final code = paragraph.getBoxesForSelection(
        TextSelection(
          baseOffset: match.start + 2,
          extentOffset: match.start + 3,
        ),
      );
      final figure = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: match.end, extentOffset: match.end + 1),
      );
      if (code.isEmpty || figure.isEmpty) continue;
      if (figure.first.top > code.first.top + .5) {
        split.add(plain.replaceAll(' ', ' '));
      }
    }
  }
  return split;
}

/// [child] on a phone page of [width] at [scale], in the app's theme for
/// [platform], with the brand fonts the devices draw.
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

void _tall(WidgetTester tester, {double width = 1200, double height = 9000}) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Opens the receipt for [initial] over a plain screen, as My Trips does.
Future<void> _openReceipt(
  WidgetTester tester,
  Trip initial, {
  required TargetPlatform platform,
  FakeTripsRepository? trips,
  bool reduce = false,
}) async {
  final repository = trips ?? FakeTripsRepository(onGet: (_) async => initial);
  final session = await testSession(signedInAs: 'traveler_A');
  await tester.pumpWidget(
    TestApp(
      services: testServices(session, trips: repository),
      platform: platform,
      disableAnimations: reduce,
      home: const Scaffold(body: Center(child: Text('Under the receipt'))),
    ),
  );
  AppNavigator.push(
    tester.element(find.text('Under the receipt')),
    ReceiptRoute(initial),
  );
  await tester.pumpAndSettle();
}

/// The drawn font size of the paragraph showing exactly [text].
double _drawnSize(WidgetTester tester, String text) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.text(text, findRichText: true).first,
  );
  final size =
      paragraph.text.style?.fontSize ??
      (paragraph.text as TextSpan).children!.first.style!.fontSize!;
  return paragraph.textScaler.scale(size);
}

/// The receipt's Ink refund tracker.
Finder get _tracker => find.byType(RefundTracker);

/// The spoken label of the tracker's status.
String _spoken(WidgetTester tester) {
  final node = tester.getSemantics(
    find
        .descendant(
          of: _tracker,
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.liveRegion == true,
          ),
        )
        .first,
  );
  return node.label;
}

/// The colour a tracker step's words are drawn in.
Color? _stepColor(WidgetTester tester, String step) => tester
    .widget<Text>(
      find.descendant(
        of: _tracker,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Text &&
              w.data == step &&
              w.style?.fontSize == DjlType.compactSize(15.5),
        ),
      ),
    )
    .style
    ?.color;

void main() {
  group('FIOS-M1 / decision 134 (3): an amount in a sentence stays whole', () {
    const sentences = [
      // CU03 on the iPhone: "USD" ended the first line at 100%.
      'New quote. The previous total was USD 360.00.',
      // A six-digit previous total.
      'New quote. The previous total was USD 360,000.00.',
    ];
    for (final (platform, phone) in _phones) {
      for (final scale in _scales(platform)) {
        testWidgets('${_name(platform)} ${(scale * 100).round()}%: the '
            'repriced notice never ends a line with the currency code', (
          tester,
        ) async {
          await tester.runAsync(loadBrandFonts);
          _tall(tester);
          for (final sentence in sentences) {
            // Every phone width from the narrowest (320 pt) to the
            // review phone's own.
            for (var width = 320.0; width <= phone; width += 2) {
              await tester.pumpWidget(
                _page(
                  QuoteDocument(
                    title: 'The Palms',
                    state: QuoteState.repriced,
                    total: 'USD 372.00',
                    message: sentence,
                  ),
                  platform: platform,
                  width: width,
                  scale: scale,
                ),
              );
              expect(
                _splitAmounts(tester),
                isEmpty,
                reason: '$sentence at $width pt',
              );
            }
            // Read as the exact sentence.
            expect(find.bySemanticsLabel(sentence), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
        });
      }
    }

    for (final (platform, phone) in _phones) {
      testWidgets('${_name(platform)}: a car checklist fee line keeps its '
          'amount whole at every size', (tester) async {
        await tester.runAsync(loadBrandFonts);
        _tall(tester);
        for (final scale in _scales(platform)) {
          for (var width = 320.0; width <= phone; width += 2) {
            await tester.pumpWidget(
              _page(
                const CarChecklist(
                  included: [
                    CarChecklistItem('Young driver fee USD 25.00'),
                    CarChecklistItem('One-way fee USD 1,250.00'),
                  ],
                  excluded: [],
                ),
                platform: platform,
                width: width,
                scale: scale,
              ),
            );
            expect(
              _splitAmounts(tester),
              isEmpty,
              reason: '$width pt at ${scale * 100}%',
            );
          }
        }
        expect(keptText('Young driver fee USD 25.00'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    test('no plain Text, Text.rich or TextSpan draws a money string', () {
      final found = moneyInPlainText(Directory('lib'));
      expect(
        found,
        isEmpty,
        reason:
            'A sentence that puts an amount inside text is drawn through '
            'KeptText with the money binding (PM decision 134 (3)).',
      );
    });

    test('the scan finds a plain Text fed a money sentence', () {
      // The scan itself, on the two shapes the shipped build had: a
      // sentence passed through a field and drawn by a private widget,
      // and a fee line in a list item.
      final dir = Directory.systemTemp.createTempSync('r10m_scan');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/a.dart').writeAsStringSync(r'''
String money(int minor, String currency) => '';
class Page {
  Widget build() => _document(
    message: repriced
        ? 'New quote. The previous total was ${money(1, 'USD')}.'
        : null,
  );
  Widget _document({String? message}) =>
      QuoteDoc(title: 'x', message: message);
}
class QuoteDoc extends StatelessWidget {
  const QuoteDoc({required this.title, this.message});
  final String title;
  final String? message;
  Widget build(BuildContext context) => _Note(message!);
}
class _Note extends StatelessWidget {
  const _Note(this.message);
  final String message;
  Widget build(BuildContext context) => Row(children: [Text(message)]);
}
''');
      File('${dir.path}/b.dart').writeAsStringSync(r'''
class Item {
  const Item(this.label);
  final String label;
}
List<Item> items(int fee) => [Item('One-way fee ${money(fee, 'USD')}')];
class Items extends StatelessWidget {
  Widget build(BuildContext context) {
    Widget line(Item item) => Text(item.label);
    final total = money(4, 'USD');
    return Column(children: [line(items(1).first), Text('Pay $total')]);
  }
}
''');
      final found = moneyInPlainText(dir);
      expect(found, hasLength(3), reason: found.join('\n'));
      expect(found.where((f) => f.contains('Text(message)')), hasLength(1));
      expect(found.where((f) => f.contains('Text(item.label)')), hasLength(1));
      expect(
        found.where((f) => f.contains("Text('Pay \$total')")),
        hasLength(1),
      );
    });
  });

  group('FIOS-M2: a receipt heading is never smaller than its labels', () {
    for (final (platform, _) in _phones) {
      for (final scale in [2.0, if (platform == TargetPlatform.iOS) 3.12]) {
        testWidgets('${_name(platform)} ${(scale * 100).round()}%: "Booking '
            'details" and "Cancellation" against the labels under them', (
          tester,
        ) async {
          _tall(tester, width: 402, height: 9000);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await _openReceipt(tester, stayTrip(), platform: platform);
          final details = _drawnSize(tester, 'Booking details');
          final cancellation = _drawnSize(tester, 'Cancellation');
          for (final label in ['Check-in', 'Traveler', 'Cancelling now']) {
            final size = _drawnSize(tester, label);
            for (final (heading, drawn) in [
              ('Booking details', details),
              ('Cancellation', cancellation),
            ]) {
              expect(
                drawn,
                greaterThanOrEqualTo(size - .01),
                reason: '"$heading" is drawn smaller than "$label"',
              );
            }
          }
          // The heading reads as a header.
          expect(
            tester.getSemantics(find.text('Booking details')),
            containsSemantics(isHeader: true),
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('FAM-2 / MA-2: HoldRoom re-measures when the text size changes', () {
    for (final (platform, _) in _phones) {
      for (final reduce in [false, true]) {
        testWidgets('${_name(platform)}${reduce ? ', reduced motion' : ''}: '
            'a receipt opened at 200% and read at 100% puts its title at '
            'the 100% place', (tester) async {
          _tall(tester, width: 402, height: 3000);
          // Pending when opened; the refresh confirms it, so the header
          // holds its room (PM decisions 106 and 120).
          final pending = stayTrip(
            status: 'pending',
            paymentStatus: 'authorized',
          );
          Future<double> titleY(double scale, {double? then}) async {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            await _openReceipt(
              tester,
              pending,
              platform: platform,
              reduce: reduce,
              trips: FakeTripsRepository(onGet: (_) async => stayTrip()),
            );
            expect(find.text('Booking confirmed'), findsWidgets);
            if (then != null) {
              tester.platformDispatcher.textScaleFactorTestValue = then;
              await tester.pumpAndSettle();
            }
            return tester.getTopLeft(find.text('The Harbourfront')).dy;
          }

          final fresh = await titleY(1);
          await tester.pumpWidget(const SizedBox());
          final changed = await titleY(2, then: 1);
          expect(changed, closeTo(fresh, .5));
          expect(tester.takeException(), isNull);
        });
      }
    }

    for (final (platform, _) in _phones) {
      testWidgets('${_name(platform)}: a detail page\'s Cancellation keeps '
          'no 200% room at 100%', (tester) async {
        _tall(tester, width: 402, height: 6000);
        const deadline = '2027-02-05T15:00:00.000Z';
        final tenBefore = DateTime.parse(
          deadline,
        ).subtract(const Duration(minutes: 10)).toLocal();
        final offer = carOfferWith(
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
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        await tester.pumpWidget(
          TestApp(
            platform: platform,
            services: testServices(await testSession(), today: tenBefore),
            home: OfferDetails(offer: offer),
          ),
        );
        await tester.pump();
        // The deadline passes while the page is open: the room is held.
        await tester.pump(const Duration(minutes: 10));
        await tester.pump();
        final hold = find.byType(HoldRoom).first;
        final box = tester.renderObject<RenderHoldRoom>(hold);
        expect(box.hold, isTrue);
        tester.platformDispatcher.textScaleFactorTestValue = 1;
        await tester.pump();
        expect(box.size.height, closeTo(box.child!.size.height, .01));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a held room is measured again at the new size, and still '
        'holds from there', (tester) async {
      _tall(tester);
      Widget host(double scale, {required bool hold, required bool long}) =>
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 200,
                  child: HoldRoom(
                    hold: hold,
                    child: Text(
                      long ? 'one two three four five six seven' : 'one',
                      style: const TextStyle(fontSize: 10),
                    ),
                  ),
                ),
              ),
            ),
          );
      double height() =>
          tester.renderObject<RenderBox>(find.byType(HoldRoom)).size.height;
      await tester.pumpWidget(host(2, hold: false, long: true));
      final tall = height();
      await tester.pumpWidget(host(2, hold: true, long: false));
      expect(height(), tall, reason: 'held at 200%');
      await tester.pumpWidget(host(1, hold: true, long: true));
      final at100 = height();
      expect(at100, lessThan(tall), reason: 'measured again at 100%');
      await tester.pumpWidget(host(1, hold: true, long: false));
      expect(height(), at100, reason: 'held from the new measure');
    });
  });

  group('FAM-1: "Booking cancelled" only once the booking is cancelled', () {
    for (final (platform, _) in _phones) {
      testWidgets('${_name(platform)}: cancellation_pending with the refund '
          'pending', (tester) async {
        _tall(tester, width: 402, height: 4000);
        await _openReceipt(
          tester,
          stayTrip(status: 'cancellation_pending', refundStatus: 'pending'),
          platform: platform,
        );
        final steps = find.descendant(
          of: _tracker,
          matching: find.byType(Text),
        );
        expect(
          find.descendant(
            of: _tracker,
            matching: find.text('Booking cancelled'),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: _tracker,
            matching: find.text('Cancellation requested'),
          ),
          findsOneWidget,
        );
        expect(steps, findsWidgets);
        // The first step is the current one: reached words, later ones
        // quiet.
        expect(_stepColor(tester, 'Cancellation requested'), DjlColor.onInk);
        expect(_stepColor(tester, 'Refund pending'), DjlColor.onInkQuiet);
        expect(_stepColor(tester, 'Refund settled'), DjlColor.onInkQuiet);
        expect(_spoken(tester), 'Cancellation requested, Refunded USD 0.00');
        expect(tester.takeException(), isNull);
      });

      testWidgets('${_name(platform)}: cancelled with the refund pending, '
          'then settled', (tester) async {
        _tall(tester, width: 402, height: 4000);
        await _openReceipt(
          tester,
          stayTrip(status: 'cancelled', refundStatus: 'pending'),
          platform: platform,
        );
        expect(_stepColor(tester, 'Booking cancelled'), DjlColor.onInk);
        expect(_stepColor(tester, 'Refund pending'), DjlColor.onInk);
        expect(_stepColor(tester, 'Refund settled'), DjlColor.onInkQuiet);
        expect(find.text('Cancellation requested'), findsNothing);
        expect(
          _spoken(tester),
          'Booking cancelled, Refund pending, Refunded USD 0.00',
        );
        await tester.pumpWidget(const SizedBox());
        await _openReceipt(
          tester,
          stayTrip(
            status: 'cancelled',
            refundStatus: 'settled',
            refundedMinor: 46100,
          ),
          platform: platform,
        );
        expect(_stepColor(tester, 'Refund settled'), DjlColor.onInk);
        expect(
          _spoken(tester),
          'Booking cancelled, Refund pending, Refund settled, Refunded USD '
          '461.00',
        );
        expect(tester.takeException(), isNull);
      });

      for (final reduce in [false, true]) {
        for (final scale in _scales(platform)) {
          testWidgets('${_name(platform)} ${(scale * 100).round()}%'
              '${reduce ? ', reduced motion' : ''}: from Confirm the tracker '
              'keeps its height while the words and glyphs change', (
            tester,
          ) async {
            _tall(tester, width: 402, height: 6000);
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            // Confirm leaves the booking cancellation_pending with the
            // refund reserved; the worker later cancels it, then the refund
            // settles. Each refresh reads the next state.
            final states = [
              stayTrip(status: 'cancellation_pending', refundStatus: 'pending'),
              stayTrip(status: 'cancelled', refundStatus: 'pending'),
              stayTrip(
                status: 'cancelled',
                refundStatus: 'settled',
                refundedMinor: 46100,
              ),
            ];
            var read = 0;
            await _openReceipt(
              tester,
              states.first,
              platform: platform,
              reduce: reduce,
              trips: FakeTripsRepository(
                onGet: (_) async => states[read.clamp(0, states.length - 1)],
              ),
            );
            double height() => tester.getSize(_tracker).height;
            double top() => tester.getTopLeft(_tracker).dy;
            final first = height();
            final at = top();
            expect(find.text('Cancellation requested'), findsOneWidget);
            for (final next in ['Booking cancelled', 'Refund settled']) {
              read++;
              await tester.ensureVisible(find.text('Refresh status'));
              await tester.pumpAndSettle();
              final y = top();
              await tester.tap(find.text('Refresh status'));
              await tester.pumpAndSettle();
              expect(
                find.descendant(of: _tracker, matching: find.text(next)),
                findsWidgets,
              );
              expect(height(), closeTo(first, .01), reason: next);
              expect(top(), closeTo(y, .01), reason: next);
            }
            expect(at, isNonZero);
            expect(find.text('Cancellation requested'), findsNothing);
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });

  group('decision 134 (4): a pending purchase belongs to its traveler', () {
    const origin = 'http://127.0.0.1:4300';
    String keyOf(String alias) => 'djl.purchase.$origin.$alias';
    const storage = FlutterSecureStorage();

    test('an explicit sign-out clears it, and signing in again finds '
        'nothing', () async {
      final transport = FakeTransport();
      final session = await sessionWithPendingPurchase(transport: transport);
      expect(session.pendingPurchase, isNotNull);
      expect(await storage.read(key: keyOf('traveler_A')), isNotNull);
      await session.signOut();
      expect(session.pendingPurchase, isNull);
      expect(await storage.read(key: keyOf('traveler_A')), isNull);
      expect(await session.signIn('traveler_A'), isTrue);
      expect(session.pendingPurchase, isNull);
    });

    test('a different traveler signing in never sees it', () async {
      final transport = FakeTransport();
      final session = await sessionWithPendingPurchase(transport: transport);
      final key = session.pendingPurchase!.key;
      // The server ends A's session; B signs in on the same device.
      session.api.onUnauthorized!();
      await Future<void>.delayed(Duration.zero);
      expect(session.alias, isNull);
      transport.on('POST', '/v1/session', (_) => sessionJson('traveler_B'));
      expect(await session.signIn('traveler_B'), isTrue);
      expect(session.pendingPurchase, isNull);
      // B's own checkout is not refused for A's purchase.
      transport.on(
        'POST',
        '/v1/bookings',
        (_) => throw const TravelFailure('payment_declined'),
      );
      await expectLater(
        session.submit(
          SubmittedPurchase.start(
            const Purchase(
              quoteId: 'b-quote',
              paymentToken: 'tok_mock_decline',
              acceptedTotalMinor: 100,
            ),
          ),
        ),
        throwsA(
          isA<TravelFailure>().having(
            (f) => f.code,
            'code',
            'payment_declined',
          ),
        ),
      );
      // A's record is still A's.
      expect(await storage.read(key: keyOf('traveler_A')), contains(key));
      // B signing out clears B's state only.
      await session.signOut();
      expect(await storage.read(key: keyOf('traveler_A')), contains(key));
    });

    test('a session the server ended keeps it for the same traveler', () async {
      final transport = FakeTransport();
      final session = await sessionWithPendingPurchase(transport: transport);
      final key = session.pendingPurchase!.key;
      session.api.onUnauthorized!();
      await Future<void>.delayed(Duration.zero);
      expect(session.ended, isTrue);
      expect(session.pendingPurchase, isNull);
      transport.on('POST', '/v1/session', (_) => sessionJson('traveler_A'));
      expect(await session.signIn('traveler_A'), isTrue);
      expect(session.pendingPurchase?.key, key);
      // And after a restart too.
      transport.on('GET', '/v1/session', (_) => sessionJson('traveler_A'));
      final restarted = TravelerSession(session.api);
      await restarted.restore();
      expect(restarted.pendingPurchase?.key, key);
    });
  });
}

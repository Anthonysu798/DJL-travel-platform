// F1c design-system follow-ups: document titles never break inside a word
// from 130% text (PM decision 75), the refund tracker's settled pill waits
// for the fill and its rails join marker to marker, the golden harness draws
// the device chrome above the navigator, and a checkout stub that reserves
// only the pay phase's labels keeps one seam (PM decision 74).
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/core/travel_theme.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart';
import '../support/finders.dart' show keptText;
import '../support/icons.dart';

void _noop() {}

const _stayPhoto = AssetImage('assets/images/stays/harbourfront.webp');

/// The phone widths the titles are checked at.
const _phones = [
  ('iOS', TargetPlatform.iOS, 402.0),
  ('Android', TargetPlatform.android, 411.43),
];

/// A synthetic hotel name made of one word wider than any phone column at
/// large text.
const _longWord = 'Kingfisherpromenade';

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
          // The component sheets' 20 pt gutters: the narrowest column a
          // document sits in.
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
  tester.view.physicalSize = const Size(1200, 9000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The words of [paragraph] whose letters do not all sit on one line.
List<String> brokenWords(RenderParagraph paragraph) {
  final text = paragraph.text.toPlainText();
  final broken = <String>[];
  for (final match in RegExp(r'\S+').allMatches(text)) {
    double? line;
    for (var i = match.start; i < match.end; i++) {
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: i, extentOffset: i + 1),
      );
      if (boxes.isEmpty) continue;
      final top = boxes.first.top;
      line ??= top;
      if ((top - line).abs() > 1) {
        broken.add(match.group(0)!);
        break;
      }
    }
  }
  return broken;
}

/// How many lines [paragraph] sets.
int lines(RenderParagraph paragraph) {
  final text = paragraph.text.toPlainText();
  final tops = <int>{};
  for (var i = 0; i < text.length; i++) {
    if (text[i].trim().isEmpty) continue;
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + 1),
    );
    if (boxes.isNotEmpty) tops.add(boxes.first.top.round());
  }
  return tops.length;
}

RenderParagraph _paragraph(WidgetTester tester, String text) =>
    tester.renderObject<RenderParagraph>(find.text(text));

DateGutter _gutter() =>
    const DateGutter(weekday: 'Fri', day: '8', month: 'Jan', next: true);

/// The four document titles of decision 75 (and the stay card's name), with
/// [title] in each.
List<Widget> _documents(String title) => [
  QuoteDocument(
    key: const Key('quote'),
    title: title,
    subtitle: 'Lake View King · 1 guest',
    photo: _stayPhoto,
    state: QuoteState.quoted,
    total: 'USD 486.00',
  ),
  const SizedBox(height: 12),
  TripStubCard(
    key: const Key('trip'),
    gutter: _gutter(),
    datedLine: 'Fri, Jan 8',
    icon: TravelIcons.hotel,
    title: title,
    route: const TripRoute(from: 'Jan 8', to: 'Jan 10', span: '2 nights'),
    status: const StatusPill('Booking confirmed', tone: DjlTone.success),
    meta: 'Toronto · Lake View King',
    total: 'USD 486.00',
    semanticLabel: 'View trip: $title',
    onTap: _noop,
  ),
  const SizedBox(height: 12),
  StayStubCard(
    key: const Key('stay'),
    name: title,
    place: 'Toronto',
    roomLine: 'Lake View King · Fri, Jan 8 – Sun, Jan 10',
    stubLabel: 'Stay total · 2 nights',
    total: 'USD 486.00',
    semanticLabel: 'View room: $title',
  ),
];

Finder _titleIn(String key, String title) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.text(title));

void main() {
  group('word fit', () {
    // The test font sets every glyph one em wide.
    const style = TextStyle(fontSize: 10);

    test('words are the runs between whitespace; a no-break space joins', () {
      expect(WordFit.words('  The   Harbourfront \n'), ['The', 'Harbourfront']);
      expect(WordFit.words('Rive Gauche Inn'), ['Rive Gauche', 'Inn']);
      expect(WordFit.words(''), isEmpty);
    });

    test('the widest word decides whether a title fits', () {
      expect(WordFit.widestWord('The Harbourfront', style), 120);
      expect(
        WordFit.widestWord(
          'The Harbourfront',
          style,
          scaler: const TextScaler.linear(2),
        ),
        240,
      );
      expect(WordFit.fits('The Harbourfront', style, 120), isTrue);
      expect(WordFit.fits('The Harbourfront', style, 119), isFalse);
    });

    test('the reader\'s own scaler is kept whenever every word fits', () {
      const reader = TextScaler.linear(2);
      expect(
        identical(
          WordFit.scalerFor('The Harbourfront', style, 240, scaler: reader),
          reader,
        ),
        isTrue,
      );
      // An empty or zero-width column is left alone.
      expect(
        identical(WordFit.scalerFor('Inn', style, 0, scaler: reader), reader),
        isTrue,
      );
    });

    test('a word wider than the column is set just small enough to fit', () {
      const reader = TextScaler.linear(2);
      // A column the word fits at above the body size (decision 82 floors
      // the fitted size at 16 pt; 200 pt needs 16.7 pt here).
      final fitted = WordFit.scalerFor(
        'The Harbourfront',
        style,
        200,
        scaler: reader,
      );
      expect(identical(fitted, reader), isFalse);
      final width = WordFit.widestWord(
        'The Harbourfront',
        style,
        scaler: fitted,
      );
      expect(width, lessThanOrEqualTo(200));
      // Just enough: within 3% of the column, never far below it.
      expect(width, greaterThan(200 * .97));
      expect(fitted.scale(10), lessThan(reader.scale(10)));
    });

    test('decision 82: never set below the body size at 100% text', () {
      const reader = TextScaler.linear(2);
      // 180 pt would need 15 pt: the title stops at 16 pt instead.
      final fitted = WordFit.scalerFor(
        'The Harbourfront',
        style,
        180,
        scaler: reader,
      );
      expect(fitted.scale(10), WordFit.floorSize);
      expect(fitted.scale(10), lessThan(reader.scale(10)));
    });

    testWidgets('DocumentTitle is one Text that follows the reader until a '
        'word cannot fit', (tester) async {
      Future<RenderParagraph> pump(double width, double scale) async {
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, page) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: page!,
            ),
            home: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: const DocumentTitle('The Harbourfront', style: style),
              ),
            ),
          ),
        );
        return _paragraph(tester, 'The Harbourfront');
      }

      // Room for the long word: the reader's size, two lines, no break.
      var title = await pump(300, 2);
      expect(
        tester.widget<Text>(find.text('The Harbourfront')).textScaler,
        isNull,
      );
      expect(lines(title), 2);
      expect(brokenWords(title), isEmpty);
      // A column narrower than the word: smaller, still whole.
      title = await pump(200, 2);
      final scaler = tester
          .widget<Text>(find.text('The Harbourfront'))
          .textScaler!;
      expect(scaler.scale(10), lessThan(20));
      expect(brokenWords(title), isEmpty);
      expect(find.text('The Harbourfront'), findsOneWidget);
      // A plain Text in the same column splits the word: what the title
      // prevents.
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 200,
                child: const Text('The Harbourfront', style: style),
              ),
            ),
          ),
        ),
      );
      expect(brokenWords(_paragraph(tester, 'The Harbourfront')), [
        'Harbourfront',
      ]);
    });
  });

  group('document titles never break inside a word (decision 75)', () {
    for (final (name, platform, width) in _phones) {
      for (final scale in const [1.3, 1.5, 2.0]) {
        for (final title in const ['The Harbourfront', _longWord]) {
          testWidgets('$name at ${(scale * 100).round()}%: "$title"', (
            tester,
          ) async {
            await tester.runAsync(loadBrandFonts);
            _tall(tester);
            await tester.pumpWidget(
              _page(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _documents(title),
                ),
                platform: platform,
                width: width,
                scale: scale,
              ),
            );
            await tester.pump();
            for (final key in const ['quote', 'trip', 'stay']) {
              final paragraph = tester.renderObject<RenderParagraph>(
                _titleIn(key, title),
              );
              expect(
                brokenWords(paragraph),
                isEmpty,
                reason: '$key title "$title" broke inside a word',
              );
              expect(tester.takeException(), isNull);
            }
            // From 130% the quote's photo sits under the title block, never
            // beside it.
            final photo = tester.getRect(
              find.descendant(
                of: find.byKey(const Key('quote')),
                matching: find.byType(PhotoFrame),
              ),
            );
            expect(photo.size, const Size.square(QuoteDocument.thumbnail));
            expect(
              photo.top,
              greaterThanOrEqualTo(
                tester
                    .getRect(
                      find.descendant(
                        of: find.byKey(const Key('quote')),
                        matching: keptText('Lake View King · 1 guest'),
                      ),
                    )
                    .bottom,
              ),
            );
          });
        }
      }
    }

    testWidgets('at 100% "The Harbourfront" keeps the photo beside it and '
        'the glyph before it', (tester) async {
      await tester.runAsync(loadBrandFonts);
      _tall(tester);
      await tester.pumpWidget(
        _page(
          Column(children: _documents('The Harbourfront')),
          platform: TargetPlatform.iOS,
          width: 402,
        ),
      );
      final title = tester.getRect(_titleIn('quote', 'The Harbourfront'));
      final photo = tester.getRect(
        find.descendant(
          of: find.byKey(const Key('quote')),
          matching: find.byType(PhotoFrame),
        ),
      );
      expect(photo.top, title.top);
      expect(photo.left, greaterThan(title.right));
      final glyph = tester.getRect(
        find.descendant(
          of: find.byKey(const Key('trip')),
          matching: find.byType(LineGlyph),
        ),
      );
      final tripTitle = tester.getRect(_titleIn('trip', 'The Harbourfront'));
      expect(glyph.right, lessThan(tripTitle.left));
      expect(glyph.top, tripTitle.top);
      // Every title follows the reader's size: none is scaled down.
      for (final key in const ['quote', 'trip', 'stay']) {
        expect(
          tester.widget<Text>(_titleIn(key, 'The Harbourfront')).textScaler,
          isNull,
        );
      }
    });

    testWidgets('a word that cannot fit beside the photo or the glyph moves '
        'them, even at 100%', (tester) async {
      await tester.runAsync(loadBrandFonts);
      _tall(tester);
      // A narrow column (a 320 pt phone).
      const title = 'Kingfisherpromenadehaus';
      await tester.pumpWidget(
        _page(
          Column(children: _documents(title)),
          platform: TargetPlatform.android,
          width: 320,
        ),
      );
      final quoteTitle = tester.getRect(_titleIn('quote', title));
      final photo = tester.getRect(
        find.descendant(
          of: find.byKey(const Key('quote')),
          matching: find.byType(PhotoFrame),
        ),
      );
      expect(photo.top, greaterThan(quoteTitle.bottom));
      // The trip stub's kind glyph moves above its title, which then takes
      // the full width.
      expect(
        find.descendant(
          of: find.byKey(const Key('trip')),
          matching: find.byType(LineGlyph),
        ),
        findsNothing,
      );
      final glyph = tester.getRect(
        find.descendant(
          of: find.byKey(const Key('trip')),
          matching: findTravelIcon(TravelIcons.hotel),
        ),
      );
      final tripTitle = tester.getRect(_titleIn('trip', title));
      expect(glyph.bottom, lessThanOrEqualTo(tripTitle.top));
      expect(glyph.left, tripTitle.left);
      for (final key in const ['quote', 'stay']) {
        expect(
          brokenWords(tester.renderObject(_titleIn(key, title))),
          isEmpty,
          reason: key,
        );
      }
      // The trip stub's 17 pt title would need less than the body size to
      // fit this column: decision 82 stops it at 16 pt (and lets the word
      // break there) rather than set it any smaller.
      final trip = tester.renderObject<RenderParagraph>(
        _titleIn('trip', title),
      );
      expect(
        trip.textScaler.scale(DjlType.compactSize(17)),
        closeTo(WordFit.floorSize, .01),
      );
    });

    testWidgets('a long title still wraps between words at the reader\'s '
        'size', (tester) async {
      await tester.runAsync(loadBrandFonts);
      _tall(tester);
      const title = 'The Harbourfront Hotel and Conference Centre';
      await tester.pumpWidget(
        _page(
          Column(children: _documents(title)),
          platform: TargetPlatform.android,
          width: 411.43,
          scale: 2,
        ),
      );
      for (final key in const ['quote', 'trip', 'stay']) {
        final paragraph = tester.renderObject<RenderParagraph>(
          _titleIn(key, title),
        );
        expect(lines(paragraph), greaterThan(2), reason: key);
        expect(brokenWords(paragraph), isEmpty, reason: key);
      }
      // The trip stub's title keeps the reader's size.
      expect(tester.widget<Text>(_titleIn('trip', title)).textScaler, isNull);
    });
  });

  group('the refund tracker', () {
    Widget tracker(
      RefundStage stage, {
      bool reduce = false,
      double scale = 1,
    }) => _page(
      RefundTracker(stage: stage, refundedMinor: 48600, refunded: 'USD 486.00'),
      platform: TargetPlatform.iOS,
      width: 402,
      scale: scale,
      reduce: reduce,
    );

    Finder pill() => find.byType(StatusPill);

    double pillOpacity(WidgetTester tester) => tester
        .widget<Opacity>(
          find.ancestor(of: pill(), matching: find.byType(Opacity)).first,
        )
        .opacity;

    testWidgets('the settled pill waits for the fill, then fades and opens '
        'in', (tester) async {
      _tall(tester);
      await tester.pumpWidget(tracker(RefundStage.pending));
      final steps = tester.getTopLeft(find.text('Booking cancelled')).dy;
      await tester.pumpWidget(tracker(RefundStage.settled));
      // The fill has not arrived: no pill, nothing moved.
      expect(pill(), findsNothing);
      await tester.pump(const Duration(milliseconds: 120));
      expect(pill(), findsNothing);
      expect(tester.getTopLeft(find.text('Booking cancelled')).dy, steps);
      // The fill arrives at 240 ms: the pill enters from nothing.
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump();
      expect(pill(), findsOneWidget);
      expect(pillOpacity(tester), lessThan(.5));
      await tester.pump(const Duration(milliseconds: 100));
      final opening = pillOpacity(tester);
      expect(opening, greaterThan(0));
      expect(opening, lessThan(1));
      await tester.pump(const Duration(milliseconds: 200));
      expect(pillOpacity(tester), 1);
      // Its row was reserved before it came (PM decision 103): the steps
      // sit under it and have not moved.
      expect(
        tester.getBottomLeft(pill()).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.text('Booking cancelled')).dy),
      );
      expect(tester.getTopLeft(find.text('Booking cancelled')).dy, steps);
    });

    testWidgets('on first render the settled pill is already there', (
      tester,
    ) async {
      _tall(tester);
      await tester.pumpWidget(tracker(RefundStage.settled));
      expect(pill(), findsOneWidget);
      expect(pillOpacity(tester), 1);
      expect(tester.widget<StatusPill>(pill()).label, 'Refund settled');
      expect(tester.widget<StatusPill>(pill()).tone, DjlTone.success);
    });

    testWidgets('under reduced motion the pill lands with the fill', (
      tester,
    ) async {
      _tall(tester);
      await tester.pumpWidget(tracker(RefundStage.pending, reduce: true));
      await tester.pumpWidget(tracker(RefundStage.settled, reduce: true));
      await tester.pump();
      expect(pill(), findsOneWidget);
      expect(pillOpacity(tester), 1);
      // A step back takes it away at once.
      await tester.pumpWidget(tracker(RefundStage.pending, reduce: true));
      await tester.pump();
      expect(pill(), findsNothing);
    });

    for (final scale in const [1.0, 1.3, 2.0]) {
      testWidgets('rails join marker to marker at ${(scale * 100).round()}%', (
        tester,
      ) async {
        _tall(tester);
        for (final stage in RefundStage.values) {
          await tester.pumpWidget(tracker(stage, scale: scale));
          await tester.pump();
          final markers = [
            for (final step in RefundTracker.defaultSteps)
              _markerBeside(tester, step),
          ];
          final rails = tester
              .widgetList<CustomPaint>(
                find.descendant(
                  of: find.byType(RefundTracker),
                  matching: find.byType(CustomPaint),
                ),
              )
              .where((p) => p.painter.runtimeType.toString() == '_RailPainter')
              .toList();
          expect(rails, hasLength(2));
          for (var i = 0; i < rails.length; i++) {
            final box = tester.getRect(find.byWidget(rails[i]));
            final painter = rails[i].painter! as dynamic;
            // The drawn line, round caps included.
            final top = box.top - (painter.above as double);
            final bottom = box.bottom + (painter.below as double);
            expect(
              top - markers[i].bottom,
              moreOrLessEquals(RefundTracker.railGap, epsilon: .01),
              reason: '$stage rail $i top',
            );
            expect(
              markers[i + 1].top - bottom,
              moreOrLessEquals(RefundTracker.railGap, epsilon: .01),
              reason: '$stage rail $i bottom',
            );
            // A one-line step's rail reads as a line, not a tick.
            expect(bottom - top, greaterThan(18), reason: '$stage rail $i');
          }
        }
      });
    }
  });

  group('size changes under reduced motion land at once', () {
    Widget host(Widget child) => _page(
      Center(child: child),
      platform: TargetPlatform.iOS,
      width: 402,
      reduce: true,
    );

    testWidgets('a chip takes its check', (tester) async {
      Widget chip(bool selected) => host(
        DjlChip(label: 'Nonstop', selected: selected, onSelected: (_) {}),
      );
      await tester.pumpWidget(chip(false));
      final rest = tester.getSize(find.byType(FilterChip)).width;
      await tester.pumpWidget(chip(true));
      await tester.pump();
      expect(tester.takeException(), isNull);
      // The check lands at once, in the slot the chip always reserves, so
      // the chip keeps its width (F1d item 6, decision 46).
      expect(findTravelIcon(TravelIcons.check), findsOneWidget);
      expect(tester.getSize(find.byType(FilterChip)).width, rest);
    });

    testWidgets('a search ticket shows its error', (tester) async {
      Widget ticket(String? error) => host(
        SearchTicket(
          landmark: 'Find a stay',
          face: const [Text('Destination')],
          stubLead: const Text('1 guest'),
          action: const Text('Search hotels'),
          error: error,
        ),
      );
      await tester.pumpWidget(ticket(null));
      final rest = tester.getSize(find.byType(SearchTicket)).height;
      await tester.pumpWidget(ticket('Enter a destination.'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Enter a destination.'), findsOneWidget);
      expect(
        tester.getSize(find.byType(SearchTicket)).height,
        greaterThan(rest),
      );
    });

    testWidgets('with motion the slot eases to its new size', (tester) async {
      Widget slot(double height) => _page(
        SizeMotion(child: SizedBox(height: height, width: 10)),
        platform: TargetPlatform.android,
        width: 402,
      );
      await tester.pumpWidget(slot(10));
      await tester.pumpWidget(slot(110));
      await tester.pump(const Duration(milliseconds: 60));
      final midway = tester.getSize(find.byType(SizeMotion)).height;
      expect(midway, greaterThan(10));
      expect(midway, lessThan(110));
      await tester.pump(DjlMotion.status);
      expect(tester.getSize(find.byType(SizeMotion)).height, 110);
    });
  });

  group('the golden harness', () {
    testWidgets('draws the status bar and home indicator above the '
        'navigator, so pushed routes and sheets keep them', (tester) async {
      await tester.runAsync(loadBrandFonts);
      applyDevice(tester, iPhone17Pro, const Reader());
      tester.view.physicalSize = iPhone17Pro.physical;
      await tester.pumpWidget(
        themed(
          iPhone17Pro,
          const DeviceChrome(device: iPhone17Pro, child: Text('Root page')),
        ),
      );
      Finder clock() => find.text('9:41');
      expect(clock(), findsOneWidget);
      expect(
        find.ancestor(of: clock(), matching: find.byType(Navigator)),
        findsNothing,
      );
      // The page is the navigator's home, under the chrome.
      expect(
        find.ancestor(
          of: find.text('Root page'),
          matching: find.byType(Navigator),
        ),
        findsOneWidget,
      );
      Navigator.of(tester.element(find.text('Root page'))).push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Pushed page')),
        ),
      );
      await tester.pumpAndSettle();
      showModalBottomSheet<void>(
        context: tester.element(find.text('Pushed page')),
        builder: (_) => const SizedBox(height: 300, child: Text('Sheet')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sheet'), findsOneWidget);
      // Still one clock, painted after (above) every route.
      expect(clock(), findsOneWidget);
      final sheet = tester.renderObject(find.text('Sheet'));
      final chrome = tester.renderObject(clock());
      expect(_paintsAfter(chrome, sheet), isTrue);
      // The chrome takes no taps and says nothing.
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel('9:41'), findsNothing);
      semantics.dispose();
    });

    testWidgets('a home that is not device chrome is left where it is', (
      tester,
    ) async {
      await tester.pumpWidget(themed(androidPhone, const Text('Plain')));
      expect(
        find.ancestor(of: find.text('Plain'), matching: find.byType(Navigator)),
        findsOneWidget,
      );
      expect(find.text('9:41'), findsNothing);
    });
  });

  group('the checkout stub in the pay phase (decision 74)', () {
    for (final (name, platform, width) in _phones) {
      testWidgets('$name ${width.round()} pt with "The Harbourfront": side by '
          'side, one seam for "Pay USD 486.00" and "Checking payment"', (
        tester,
      ) async {
        await tester.runAsync(loadBrandFonts);
        _tall(tester);
        Future<TicketBorder> stub(
          String action,
          List<String> reserve, {
          bool busy = false,
        }) async {
          await tester.pumpWidget(
            MaterialApp(
              theme: TravelTheme.light(platform: platform),
              home: Scaffold(
                body: Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: width,
                    // The capsule sits 10 pt from each edge of the phone.
                    child: Padding(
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
                        reserveLabels: reserve,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          return _ticket(tester);
        }

        // The caller passes only the current phase's other label.
        final pay = await stub('Pay USD 486.00', const ['Checking payment']);
        final pill = tester.getSize(_pill()).width;
        final shown = _shownCharacters(tester, 'The Harbourfront');
        final checking = await stub('Checking payment', const [
          'Pay USD 486.00',
        ], busy: true);
        // Side by side on both phones: the vertical perforation's notches.
        expect(pay.notchX, isNotNull);
        expect(pay.notchY, isNull);
        // One seam and one pill width across the phase.
        expect(checking.notchX, pay.notchX);
        expect(checking.notchY, isNull);
        expect(tester.getSize(_pill()).width, pill);
        // At least ten characters of the title show beside the pill (in
        // Geist: 12 of its 16 on iOS, 14 on Android, before the ellipsis).
        expect(shown, greaterThanOrEqualTo(PriceStub.minTitleCharacters));
        // The same phase passed the other way round (both labels reserved
        // in both states) gives the same seam.
        final both = await stub('Pay USD 486.00', const [
          'Pay USD 486.00',
          'Checking payment',
        ]);
        expect(both.notchX, pay.notchX);
      });
    }
  });
}

/// The marker drawn beside [step]: the coloured or outlined circle in the
/// marker column on the step's row.
Rect _markerBeside(WidgetTester tester, String step) {
  final text = tester.getRect(find.text(step).last);
  final circles = find.descendant(
    of: find.byType(RefundTracker),
    matching: find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration! as BoxDecoration).shape == BoxShape.circle,
    ),
  );
  Rect? best;
  for (final element in circles.evaluate()) {
    final rect = tester.getRect(find.byElementPredicate((e) => e == element));
    if (rect.right > text.left) continue;
    if (best == null ||
        (rect.center.dy - text.center.dy).abs() <
            (best.center.dy - text.center.dy).abs()) {
      best = rect;
    }
  }
  return best!;
}

/// Whether [later] is painted after [earlier] (nearer the viewer): it comes
/// later in a depth-first walk of the render tree.
bool _paintsAfter(RenderObject later, RenderObject earlier) {
  final order = <RenderObject>[];
  void walk(RenderObject node) {
    order.add(node);
    node.visitChildren(walk);
  }

  var root = later;
  while (root.parent != null) {
    root = root.parent!;
  }
  walk(root);
  return order.indexOf(later) > order.indexOf(earlier);
}

Finder _pill() => find.byWidgetPredicate((w) => w is ButtonStyleButton);

TicketBorder _ticket(WidgetTester tester) {
  final widget = tester.widget<Widget>(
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
  final decoration = widget is DecoratedBox
      ? widget.decoration
      : (widget as Container).decoration;
  return (decoration! as ShapeDecoration).shape as TicketBorder;
}

/// The characters of [text] that show before its ellipsis, all of them when
/// it fits.
int _shownCharacters(WidgetTester tester, String text) {
  final title = tester.renderObject<RenderParagraph>(find.text(text));
  if (!title.didExceedMaxLines) return text.length;
  // The characters the engine draws before its ellipsis (round R8 review:
  // an estimate from the paragraph's width counted one more than it drew).
  var shown = 0;
  while (shown < text.length) {
    final boxes = title.getBoxesForSelection(
      TextSelection(baseOffset: shown, extentOffset: shown + 1),
    );
    if (boxes.isEmpty || boxes.first.right - boxes.first.left < .01) break;
    shown++;
  }
  return text.substring(0, shown).trimRight().length;
}

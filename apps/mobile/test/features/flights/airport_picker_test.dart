// The airport picker (docs/design/mobile.md 6.8, PM decision 61): the
// titles stay the landmarks, the prompts ask "Where from?" / "Where to?",
// rows are code first with the matched text bold, the other end is listed
// but cannot be chosen, and the no-match sentence takes the first row.
// Presented as a sheet it wears sheet chrome (PM decision 89): the iOS
// grabber with Cancel, the Android Close.
import 'package:djl_travel/features/account/presentation/widgets/form_sheet_route.dart';
import 'package:djl_travel/features/flights/data/flights_repository.dart';
import 'package:djl_travel/features/flights/presentation/pages/airport_picker_page.dart';
import 'package:djl_travel/ui/fields.dart';
import 'package:djl_travel/ui/shell/shell.dart'
    show DjlBarLeading, DjlGrabber, DjlNavBar;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/finders.dart' as finders;

void main() {
  Future<void> pumpPicker(
    WidgetTester tester, {
    String title = AirportPickerPage.departureTitle,
    ({String code, String reason})? unavailable,
    String? prompt,
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1200);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      TestApp(
        services: testServices(await testSession()),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  await Navigator.of(context).push<String>(
                    MaterialPageRoute(
                      builder: (context) => MediaQuery(
                        data: MediaQuery.of(
                          context,
                        ).copyWith(textScaler: TextScaler.linear(textScale)),
                        child: AirportPickerPage(
                          title: title,
                          airports: syntheticAirports,
                          unavailable: unavailable,
                          prompt: prompt,
                        ),
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('the title is the landmark, the prompt asks where from, and '
      'the field has focus', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPicker(tester);
    expect(find.text('Departure airport'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Departure airport')),
      containsSemantics(isHeader: true, namesRoute: true),
    );
    final field = tester.widget<BrandField>(find.byType(BrandField));
    expect(field.label, 'Where from?');
    expect(field.placeholder, 'Search city or airport code');
    expect(field.focusNode!.hasFocus, isTrue);
    semantics.dispose();
  });

  testWidgets('the arrival asks where to', (tester) async {
    await pumpPicker(tester, title: AirportPickerPage.arrivalTitle);
    expect(
      tester.widget<BrandField>(find.byType(BrandField)).label,
      'Where to?',
    );
  });

  testWidgets('a prompt the route gives wins', (tester) async {
    await pumpPicker(tester, prompt: 'Flying from');
    expect(
      tester.widget<BrandField>(find.byType(BrandField)).label,
      'Flying from',
    );
  });

  testWidgets('every airport is listed code first before typing', (
    tester,
  ) async {
    await pumpPicker(tester);
    for (final airport in syntheticAirports) {
      expect(find.text(airport.code), findsOneWidget);
      expect(find.text(airport.name), findsOneWidget);
    }
    expect(
      tester.getTopLeft(find.text('YYZ')).dy,
      lessThan(tester.getTopLeft(find.text('Toronto Pearson')).dy),
    );
  });

  testWidgets('typing narrows the list and sets the matched text bold', (
    tester,
  ) async {
    await pumpPicker(tester);
    await tester.enterText(find.byType(TextField), 'york');
    await tester.pump();
    expect(find.text('New York Kennedy'), findsOneWidget);
    expect(find.text('New York LaGuardia'), findsOneWidget);
    expect(find.text('Toronto Pearson'), findsNothing);
    final name = tester.widget<Text>(find.text('New York Kennedy'));
    final spans = (name.textSpan! as TextSpan).children!.cast<TextSpan>();
    expect(spans.map((span) => span.text), ['New ', 'York', ' Kennedy']);
    expect(
      spans[1].style!.fontWeight!.value,
      greaterThan(spans[0].style!.fontWeight!.value),
    );
  });

  testWidgets('the clear button empties the field and keeps focus', (
    tester,
  ) async {
    await pumpPicker(tester);
    expect(find.byTooltip('Clear search'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Atlantis');
    await tester.pump();
    expect(
      find.text('No matching airports. Try a city or airport code.'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();
    expect(find.text('Toronto Pearson'), findsOneWidget);
    expect(
      tester.widget<BrandField>(find.byType(BrandField)).focusNode!.hasFocus,
      isTrue,
    );
  });

  testWidgets('the no-match sentence is a polite live region', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPicker(tester);
    await tester.enterText(find.byType(TextField), 'Atlantis');
    await tester.pump();
    expect(
      tester.getSemantics(
        find.text('No matching airports. Try a city or airport code.'),
      ),
      containsSemantics(isLiveRegion: true),
    );
    semantics.dispose();
  });

  testWidgets('choosing a row closes the picker with its code', (tester) async {
    String? chosen;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1200);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      TestApp(
        services: testServices(await testSession()),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async =>
                  chosen = await Navigator.of(context).push<String>(
                    MaterialPageRoute(
                      builder: (_) => const AirportPickerPage(
                        title: AirportPickerPage.departureTitle,
                        airports: syntheticAirports,
                      ),
                    ),
                  ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Miami'));
    await tester.pumpAndSettle();
    expect(chosen, 'MIA');
    expect(find.text('Departure airport'), findsNothing);
  });

  testWidgets('denied: the other end is listed, dimmed, and cannot be chosen', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpPicker(
      tester,
      title: AirportPickerPage.arrivalTitle,
      unavailable: (code: 'YYZ', reason: 'Your departure'),
    );
    expect(find.text('Your departure'), findsOneWidget);
    final row = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.label ==
              'YYZ, Toronto Pearson, Your departure, unavailable',
    );
    expect(row, findsOneWidget);
    expect(tester.widget<Semantics>(row).properties.enabled, isFalse);
    await tester.tap(find.text('Toronto Pearson'), warnIfMissed: false);
    await tester.pumpAndSettle();
    // Still open: the row does nothing.
    expect(find.text('Arrival airport'), findsOneWidget);
    // Every other row is a button read as its code and name.
    expect(
      tester.getSemantics(find.text('Belize City')),
      containsSemantics(label: 'BZE, Belize City', isButton: true),
    );
    semantics.dispose();
  });

  testWidgets('at 200% text the reason sits under the airport, not beside '
      'it', (tester) async {
    await pumpPicker(
      tester,
      title: AirportPickerPage.arrivalTitle,
      unavailable: (code: 'YYZ', reason: 'Your departure'),
      textScale: 2,
    );
    final name = tester.getRect(find.text('Toronto Pearson'));
    final reason = tester.getRect(find.text('Your departure'));
    expect(reason.top, greaterThanOrEqualTo(name.bottom));
    expect(reason.left, name.left);
    expect(tester.takeException(), isNull);
  });

  testWidgets('at 100% text the reason sits at the row\'s end', (tester) async {
    await pumpPicker(
      tester,
      title: AirportPickerPage.arrivalTitle,
      unavailable: (code: 'YYZ', reason: 'Your departure'),
    );
    final name = tester.getRect(find.text('Toronto Pearson'));
    final reason = tester.getRect(find.text('Your departure'));
    expect(reason.left, greaterThan(name.right));
  });

  group('sheet chrome (PM decision 89)', () {
    /// Opens the departure picker the way the router presents it on
    /// [platform] ([DjlFormSheetRoute]), or pushed as a page when [sheet] is
    /// false, and returns what it closed with.
    Future<List<String?>> openPicker(
      WidgetTester tester,
      TargetPlatform platform, {
      bool sheet = true,
    }) async {
      final closed = <String?>[];
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 1200);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      Widget picker(BuildContext _) => const AirportPickerPage(
        title: AirportPickerPage.departureTitle,
        airports: syntheticAirports,
      );
      await tester.pumpWidget(
        TestApp(
          platform: platform,
          services: testServices(await testSession()),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async => closed.add(
                  await Navigator.of(context).push<String>(
                    sheet
                        ? DjlFormSheetRoute<String>(builder: picker)
                        : MaterialPageRoute<String>(builder: picker),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      return closed;
    }

    DjlNavBar bar(WidgetTester tester) =>
        tester.widget<DjlNavBar>(find.byType(DjlNavBar));

    testWidgets('iOS: the grabber and Cancel, which closes it with nothing '
        'chosen', (tester) async {
      final closed = await openPicker(tester, TargetPlatform.iOS);
      expect(bar(tester).leading, DjlBarLeading.cancel);
      expect(find.byType(DjlGrabber), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Cancel'), findsOneWidget);
      expect(find.byTooltip('Back'), findsNothing);
      await tester.tap(finders.sheetDismissControl());
      await tester.pumpAndSettle();
      expect(find.byType(AirportPickerPage), findsNothing);
      expect(closed, [null]);
    });

    testWidgets('Android: the full-screen dialog\'s Close, with no grabber', (
      tester,
    ) async {
      final closed = await openPicker(tester, TargetPlatform.android);
      expect(bar(tester).leading, DjlBarLeading.cancel);
      expect(find.byType(DjlGrabber), findsNothing);
      expect(find.byTooltip('Close'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      await tester.tap(finders.sheetDismissControl());
      await tester.pumpAndSettle();
      expect(find.byType(AirportPickerPage), findsNothing);
      expect(closed, [null]);
    });

    for (final platform in const [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets('denied (${platform.name}): pushed as a page it keeps the '
          'page\'s Back, with no sheet chrome', (tester) async {
        await openPicker(tester, platform, sheet: false);
        expect(bar(tester).leading, DjlBarLeading.back);
        expect(find.byType(DjlGrabber), findsNothing);
        expect(finders.sheetDismissControl(), findsNothing);
        expect(finders.backControl(), findsOneWidget);
      });
    }
  });
}

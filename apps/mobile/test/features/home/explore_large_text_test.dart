// Home product targets keep one semantic label at larger text sizes.
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../goldens/harness.dart' show loadBrandFonts;
import '../../support/fakes.dart';
import '../../support/finders.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadBrandFonts();
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('the vertical tabs at large text', () {
    Future<void> pumpAt(WidgetTester tester, double scale) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 4000);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final services = testServices(await testSession());
      await tester.pumpWidget(
        TestApp(
          services: services,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: HomeShell(services: services),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final scale in const [1.5, 1.75, 2.0]) {
      testWidgets(
        'at ${(scale * 100).round()}% a product is one accessible control, '
        'the labels stay whole and Flights still selects',
        (tester) async {
          await pumpAt(tester, scale);
          for (final label in ['Hotels', 'Flights', 'Cars']) {
            final control = vertical(label);
            expect(control, findsOneWidget);
            final node = tester.getSemantics(control);
            expect(
              node,
              containsSemantics(
                label: label,
                isSelected: label == 'Hotels',
                isButton: true,
              ),
            );
          }
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(vertical('Flights'));
          await tester.pumpAndSettle();
          await tester.tap(vertical('Flights'));
          await tester.pumpAndSettle();
          expect(find.text('Search flights'), findsOneWidget);
          expect(
            tester.getSemantics(vertical('Flights')),
            containsSemantics(isSelected: true),
          );
          expect(find.byType(CompactSearch), findsOneWidget);
        },
      );
    }
  });
}

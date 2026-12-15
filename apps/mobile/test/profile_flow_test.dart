import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/account/presentation/pages/account_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/icons.dart';
import 'support/fakes.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('Edit, validate and persist profile at $width', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width == 320 ? 568 : 640);
      addTearDown(t.view.reset);
      final session = await testSession(signedInAs: 'traveler_A');
      final services = testServices(session);
      await t.pumpWidget(
        TestApp(
          services: services,
          disableAnimations: width == 320,
          home: Scaffold(
            body: AccountPage(session: session, repository: services.account),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(String label) async {
        final item = find.text(label).first;
        await t.ensureVisible(item);
        await t.pumpAndSettle();
        await t.tap(item);
        await t.pumpAndSettle();
      }

      await tap('Edit');
      await t.tap(findTravelIcon(TravelIcons.camera));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('avatar-boarding.png')));
      await t.pumpAndSettle();
      expect(find.text('Profile photo'), findsOneWidget);
      await tap('Use avatar');
      await t.enterText(find.byType(TextField).first, '');
      await tap('Save changes');
      expect(find.text('Enter your full name.'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'Jamie Lee');
      await tap('+1');
      t.view.viewInsets = const FakeViewPadding(bottom: 265);
      await t.pumpAndSettle();
      expect(find.text('Country or region'), findsNothing);
      await t.enterText(find.byType(TextField).last, '+44');
      await t.pumpAndSettle();
      await t.tap(
        find
            .descendant(of: find.byType(ListTile), matching: find.text('+44'))
            .first,
      );
      await t.pumpAndSettle();
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, '12');
      await tap('Save changes');
      expect(find.text('Check the phone number.'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, '7700 900123');
      await tap('Save changes');
      expect(findTravelIcon(TravelIcons.check), findsNothing);
      final art = find.byKey(const ValueKey('flight-art'));
      expect(
        t.widget<GestureDetector>(art).onTap,
        width == 320 ? isNull : isNotNull,
      );
      if (width != 320) {
        await t.tap(art);
        await t.pump(const Duration(milliseconds: 100));
        expect(t.binding.hasScheduledFrame, isTrue);
      }
      await t.pumpAndSettle();
      await tap('Done');
      expect(find.text('Jamie Lee'), findsOneWidget);
      await tap('Edit');
      expect(find.text('Jamie Lee'), findsOneWidget);
      expect(find.text('+44'), findsOneWidget);
      expect(find.text('7700 900123'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}

// Opt in with --dart-define=DJL_PROVIDER_SANDBOX=true --dart-define=DJL_TEST_FIXTURES=true. Real Android app and
// loopback API, Duffel test location, no local booking fixtures or live keys.
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_config.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/checkout/data/stripe_card_payments.dart';
import 'package:flutter/material.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:flutter_stripe/flutter_stripe.dart' show CardField;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Duffel search, quote, reserve, recover from My Trips and cancel',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final api = TravelApi();
      final payment = await api.client.paymentConfig();
      expect(payment.provider, 'stripe');
      expect(payment.publishableKey?.startsWith('pk_test_'), true);
      final session = TravelerSession(api);
      await session.restore();
      expect(await session.signIn('traveler_B'), true);
      final services = AppServices.live(
        session,
        showDemoProfiles: true,
        showEnvironmentBadge: true,
        cardPayments: StripeCardPayments(api),
      );
      await tester.pumpWidget(TravelApp(services: services));
      Future<void> wait(Finder finder) async {
        for (var i = 0; i < 150 && finder.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 150));
        }
        expect(finder, findsWidgets);
      }

      Future<void> hit(Finder finder) async {
        await wait(finder);
        // Centre the target so a pinned bar or the floating tab capsule
        // never sits over it.
        await Scrollable.ensureVisible(
          finder.first.evaluate().first,
          alignment: .5,
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(finder.first);
        await tester.pump(const Duration(milliseconds: 600));
      }

      Future<void> tap(String name) => hit(find.text(name));
      await tester.pump(const Duration(seconds: 1));
      await tap('Explore');
      await tap('Cars');
      await tap('Try Duffel Test Drive');
      await wait(find.text('Successful Postpaid Booking'));
      debugPrint('QA_RATE_OK');
      await tap('Check final price');
      await wait(find.text('Given name'));
      final controls = find.byType(TextField);
      for (final (i, value) in [
        'Taylor',
        'Example',
        '1996-07-24',
        'taylor@example.com',
        '+14165550100',
      ].indexed) {
        await tester.ensureVisible(controls.at(i));
        await tester.pump(const Duration(milliseconds: 250));
        await tester.enterText(controls.at(i), value);
        await tester.pump();
      }
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump(const Duration(milliseconds: 750));
      await hit(find.byType(Checkbox));
      await tap('Reserve car');
      await wait(find.textContaining('Confirmation ·'));
      debugPrint('QA_CONFIRMED');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap('My Trips');
      await tap('My car reservations');
      await hit(find.textContaining('· confirmed'));
      await tap('Cancel reservation');
      await hit(find.widgetWithText(TextButton, 'Cancel reservation'));
      await wait(find.textContaining('· cancelled'));
      debugPrint('QA_CANCELLED');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap('Explore');
      await tap('Flights');
      await tap('Search flights');
      await hit(find.byType(FlightResult));
      await wait(find.text('Fare details'));
      debugPrint('QA_FLIGHT_DETAIL');
      await tap('Review final quote');
      await wait(find.byType(CardField));
      debugPrint('QA_STRIPE_FIELD');
      await session.signOut();
    },
    skip: !providerSandbox || !testFixtures,
    timeout: const Timeout(Duration(minutes: 4)),
  );
}

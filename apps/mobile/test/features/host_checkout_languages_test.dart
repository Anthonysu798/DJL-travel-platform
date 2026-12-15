import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/i18n.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/travel_routes.dart';
import 'package:djl_travel/features/checkout/data/internal_payments.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/ui/documents.dart';
import 'package:djl_travel/ui/price_stub.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/booking_journey.dart';
import '../support/fakes.dart';
import '../support/fixtures.dart';

void main() {
  for (final language in languageNames.keys) {
    testWidgets(
      'compact host checkout in ${language.toLanguageTag()} at double text size',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.runAsync(() => delegates.first.load(language));
        final locale = ValueNotifier<Locale?>(language);
        addTearDown(locale.dispose);
        final api = syntheticBackend()
          ..on('GET', '/v1/payment-config', (_) => {'provider': 'mock'})
          ..on(
            'GET',
            '/v1/session',
            (_) => throw const TravelFailure('offline'),
          );
        final session = await testSession(
          transport: api,
          signedInAs: 'traveler_A',
          requiredProfile: TravelProfile.mock,
        );
        final services = AppServices.live(
          session,
          showDemoProfiles: true,
          showEnvironmentBadge: true,
          clock: () => DateTime.utc(2027, 1, 7, 9),
          cardPayments: InternalMockPayments(session.api),
        );
        addTearDown(session.dispose);
        addTearDown(services.recentSearches!.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              appBar: AppBar(toolbarHeight: 44, title: const Text('Shop')),
              body: TravelApp.embedded(
                services: services,
                routes: TravelRoutes(),
                language: locale,
                initial: TravelDestination.home,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final shell = tester.element(find.byType(HomeShell));
        final copy = Localizations.of<TravelCopy>(shell, TravelCopy)!;
        expect(copy.locale, language);
        const label = 'Internal test · Mock bookings · No charges';
        expect(find.text(copy.text(label)), findsOneWidget);
        unawaited(
          Navigator.of(shell).pushNamed<void>(
            CheckoutRoute.pathName,
            arguments: const CheckoutRoute(flightOffer),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final stub = find.byKey(const ValueKey('stub-pay'));
        expect(tester.widget<PriceStub>(stub).onAction, isNull);
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pumpAndSettle();
        expect(stub, findsNothing);
        expect(find.text(copy.text('Continue as guest')), findsOneWidget);
        expect(find.text(copy.text(label)), findsOneWidget);
        api.on('GET', '/v1/session', (_) => sessionJson('traveler_A'));
        Future<void> activate(Finder control) async {
          await tester.ensureVisible(control);
          await tester.pumpAndSettle();
          expect(control.hitTestable(), findsOneWidget);
          await tester.tap(control);
          await tester.pumpAndSettle();
        }

        await activate(find.text(copy.text('Try again')));
        expect(tester.widget<PriceStub>(stub).onAction, isNull);
        await activate(find.byKey(const ValueKey('checkout-consent')));
        expect(tester.widget<PriceStub>(stub).onAction, isNotNull);
        final price = copy.text('Pay USD 445.00');
        expect(price, contains('USD'));
        // The actual label adds nonbreaking spaces and joiners when it
        // wraps. Locate its translated source and tap the rendered label.
        final pay = find.descendant(
          of: stub,
          matching: find.byWidgetPredicate(
            (widget) => widget is KeptText && widget.text == price,
          ),
        );
        expect(
          pay,
          findsOneWidget,
          reason: 'The pay label must name the displayed total.',
        );
        await activate(pay);
        expect(find.byType(ReceiptPage), findsOneWidget);
        expect(find.text(copy.text(label)), findsOneWidget);
        expect(
          api.requests.where(
            (r) => r.method == 'POST' && r.uri.path == '/v1/bookings',
          ),
          hasLength(1),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );
  }
}

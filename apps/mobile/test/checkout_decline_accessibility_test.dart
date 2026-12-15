import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/checkout/data/checkout_repository.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/finders.dart';

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '$platform keeps the form during payment and exposes the decline',
      (tester) async {
        FlutterSecureStorage.setMockInitialValues({});
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(420, 1100);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        const offer = Offer(
          id: 'mock-hotel',
          kind: 'hotel',
          title: 'Synthetic hotel',
          subtitle: 'Belize City',
          currency: 'USD',
          totalMinor: 31600,
          baseMinor: 28000,
          taxMinor: 3600,
          propertyFeeMinor: 0,
          unitMinor: 15800,
          terms: 'Synthetic terms.',
          capabilities: ['book'],
          details: {'startDate': '2027-02-06', 'endDate': '2027-02-07'},
        );
        final sale = Completer<Map<String, dynamic>>();
        var requests = 0;
        final session = TravelerSession(
          TravelApi(
            transport: (method, path, body, headers) async {
              switch (path) {
                case '/v1/session':
                  return {
                    'token': 'synthetic',
                    'alias': 'traveler_A',
                    'role': 'traveler',
                    'audience': 'traveler',
                  };
                case '/v1/quotes':
                  return const Quote(
                    id: 'synthetic-quote',
                    offerId: 'mock-hotel',
                    currency: 'USD',
                    totalMinor: 31600,
                    expiresAt: '2027-01-01T00:00:00Z',
                    terms: 'Synthetic terms.',
                  ).toJson();
                case '/v1/account':
                  return {'saved': false};
                case '/v1/bookings':
                  requests++;
                  return sale.future;
                default:
                  fail('Unexpected mock transport');
              }
            },
          ),
        );
        await session.restore();
        expect(await session.signIn('traveler_A'), isTrue);

        final announcements = <String>[];
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockDecodedMessageHandler(SystemChannels.accessibility, (
          message,
        ) async {
          if (message is Map && message['type'] == 'announce') {
            announcements.add((message['data'] as Map)['message'] as String);
          }
          return null;
        });
        addTearDown(
          () => messenger.setMockDecodedMessageHandler(
            SystemChannels.accessibility,
            null,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(platform: platform),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(supportsAnnounce: true),
              child: child!,
            ),
            home: CheckoutPage(
              session: session,
              repository: ApiCheckoutRepository(session.api),
              offer: offer,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final field = find.byType(TextField).first;
        final originalField = tester.element(field);
        final pay = action('Pay USD 316.00', kind: ActionKind.primary);
        expect(tester.widget<FilledButton>(pay).onPressed, isNull);
        // The consent row sits below the first screen of the quote document.
        await tester.ensureVisible(
          find.byKey(const ValueKey('checkout-consent')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('checkout-consent')));
        await tester.pump();
        expect(tester.widget<FilledButton>(pay).onPressed, isNotNull);
        await tester.tap(pay);
        await tester.pump();
        await tester.pump();
        expect(requests, 1);
        expect(tester.element(field), same(originalField));
        expect(
          find.textContaining('Payment confirmation is pending'),
          findsNothing,
        );
        expect(find.text('Retry same purchase'), findsNothing);
        await tester.tap(find.text('Checking payment'));
        expect(requests, 1);

        const declined = TravelFailure('payment_declined', status: 402);
        sale.completeError(declined);
        await tester.pumpAndSettle();
        expect(find.text(declined.message), findsOneWidget);
        expect(find.text('Retry same purchase'), findsNothing);
        expect(
          announcements,
          platform == TargetPlatform.iOS ? [declined.message] : isEmpty,
        );
      },
    );
  }
}

// Checkout goldens (P4, docs/design/mobile.md 6.10, 6.3 and 6.15): every
// checkout state on iOS and Android at 100% text, the quoted state at 130%,
// 150% and 200%, and the pending and Retry-After states at 200%, rendered
// through the shared harness with Geist, real shadows and the device
// chrome. Update with:
//   flutter test test/goldens/p4_goldens_test.dart --update-goldens
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/ui/price_stub.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/checkout/checkout_fixtures.dart';
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';
import 'harness.dart';

const _stayPhoto = AssetImage('assets/images/stays/harbourfront.webp');

/// What a golden needs from the page under test.
typedef _Scene = ({
  WidgetTester tester,
  TravelerSession session,
  FakeTransport transport,
});

/// The comp's quote repository: the stay quoted at USD 486.00 with its fee
/// tier, and saved details on the account.
FakeCheckoutRepository _stayCheckout({
  Future<Quote> Function(Offer offer)? onQuote,
  Map<String, dynamic>? tier = compFeeTier,
}) => FakeCheckoutRepository(
  onQuote: onQuote ?? (_) async => compStayQuote(),
  cancellation: tier == null ? null : CancellationStatus.fromJson(tier),
  onSaved: () async => const Account(
    saved: true,
    name: 'Sample Traveler',
    email: 'traveler@example.com',
  ),
);

ScrollPosition _scroll(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(CheckoutPage),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

Future<void> _consent(WidgetTester tester) async {
  final consent = find.byKey(const ValueKey('checkout-consent'));
  // A field that took focus scrolls itself into view first; the page takes
  // no taps until that scroll ends.
  await settle(tester);
  await tester.ensureVisible(consent);
  await settle(tester);
  await tester.tap(consent);
  await tester.pump();
}

Future<void> _pay(WidgetTester tester) async {
  await tester.tap(find.textContaining(RegExp(r'^Pay USD')).last);
  await tester.pump();
  await tester.pump();
}

/// Renders checkout for [offer] on [device], pushed over a blank page so the
/// platform back control shows, lets [act] move it to the state under test,
/// and compares it with `p4/<device>/<name>.png`. [fullHeight] grows the
/// view to the whole page (the spec's full renders).
Future<void> _shoot(
  WidgetTester tester, {
  required String name,
  required Device device,
  Reader reader = const Reader(),
  Offer? offer,
  FakeCheckoutRepository? checkout,
  bool signedIn = true,
  Future<void> Function(_Scene scene)? act,
  bool fullHeight = false,
}) async {
  await tester.runAsync(loadBrandFonts);
  applyDevice(tester, device, reader);
  tester.view.physicalSize = device.physical;
  final transport = FakeTransport();
  final session = await testSession(
    transport: transport,
    signedInAs: signedIn ? 'traveler_A' : null,
  );
  final repository = checkout ?? _stayCheckout();
  final services = testServices(
    session,
    checkout: repository,
    today: compNow,
    showDemoProfiles: false,
  );
  debugDisableShadows = false;
  try {
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: themed(
          device,
          DeviceChrome(
            device: device,
            child: Navigator(
              onGenerateInitialRoutes: (_, _) => [
                MaterialPageRoute<void>(builder: (_) => const SizedBox()),
                MaterialPageRoute<void>(
                  builder: (_) => CheckoutPage(
                    session: session,
                    repository: repository,
                    offer: offer ?? compStay(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await precache(tester, const [_stayPhoto]);
    await settle(tester);
    if (act != null) {
      await act((tester: tester, session: session, transport: transport));
      await settle(tester);
    }
    if (fullHeight) {
      final extent = _scroll(tester).maxScrollExtent;
      tester.view.physicalSize = Size(
        device.physical.width,
        (device.logical.height + extent).ceilToDouble() * device.ratio,
      );
      await settle(tester);
      _scroll(tester).jumpTo(0);
      await settle(tester);
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('p4/${device.name}/$name.png'),
    );
  } finally {
    debugDisableShadows = true;
    // Ends the deadline watch, the Retry-After countdown and any held
    // request before the test does.
    await tester.pumpWidget(const SizedBox());
  }
}

/// The quote as the traveler fills it in: a name, consent, Pay enabled, the
/// page back at its top (the comps).
Future<void> _filledIn(_Scene scene) async {
  final tester = scene.tester;
  await tester.enterText(field('Traveler name (optional)'), 'Sample Traveler');
  await tester.testTextInput.receiveAction(TextInputAction.done);
  FocusManager.instance.primaryFocus?.unfocus();
  await _consent(tester);
  _scroll(tester).jumpTo(0);
}

void main() {
  for (final device in devices) {
    group(device.name, () {
      testWidgets('quoted', (tester) async {
        await _shoot(
          tester,
          name: 'quoted_100',
          device: device,
          act: _filledIn,
        );
      });

      for (final scale in const [1.3, 1.5, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('quoted at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            name: 'quoted_${reader.tag}',
            device: device,
            reader: reader,
            act: _filledIn,
            // The stub moves into the page from 150%: the whole page shows
            // where it lands (checkout_ios_text150.png).
            fullHeight: scale >= 1.5,
          );
        });
      }

      testWidgets('quoted with Bold Text', (tester) async {
        await _shoot(
          tester,
          name: 'quoted_bold',
          device: device,
          reader: const Reader(boldText: true),
          act: _filledIn,
        );
      });

      testWidgets('requesting the final quote', (tester) async {
        await _shoot(
          tester,
          name: 'requesting_100',
          device: device,
          checkout: _stayCheckout(onQuote: (_) => pending<Quote>()),
        );
      });

      testWidgets('repriced', (tester) async {
        await _shoot(
          tester,
          name: 'repriced_100',
          device: device,
          checkout: _stayCheckout(
            onQuote: (_) async => compStayQuote(totalMinor: 49800),
          ),
        );
      });

      testWidgets('a stay paid partly at the property', (tester) async {
        await _shoot(
          tester,
          name: 'property_fee_100',
          device: device,
          offer: compStay(totalMinor: 47100, propertyFeeMinor: 1500),
          checkout: _stayCheckout(
            onQuote: (_) async => compStayQuote(totalMinor: 47100),
          ),
        );
      });

      testWidgets('field errors', (tester) async {
        await _shoot(
          tester,
          name: 'field_errors_100',
          device: device,
          act: (scene) async {
            final tester = scene.tester;
            await tester.enterText(
              field('Traveler name (optional)'),
              'Sample Traveler',
            );
            await tester.enterText(
              field('Contact email (optional)'),
              'traveler@example',
            );
            await _consent(tester);
            await _pay(tester);
          },
          fullHeight: device.ios,
        );
      });

      testWidgets('processing', (tester) async {
        await _shoot(
          tester,
          name: 'processing_100',
          device: device,
          act: (scene) async {
            scene.transport.on(
              'POST',
              '/v1/bookings',
              (_) => pending<Map<String, dynamic>>(),
            );
            await _consent(scene.tester);
            await _pay(scene.tester);
          },
        );
      });

      testWidgets('step-up', (tester) async {
        await _shoot(
          tester,
          name: 'step_up_100',
          device: device,
          act: (scene) async {
            scene.transport.on(
              'POST',
              '/v1/bookings',
              (_) => throw const TravelFailure(
                'payment_step_up_required',
                status: 402,
              ),
            );
            await _consent(scene.tester);
            await _pay(scene.tester);
          },
        );
      });

      testWidgets('declined', (tester) async {
        await _shoot(
          tester,
          name: 'declined_100',
          device: device,
          act: (scene) async {
            scene.transport.on(
              'POST',
              '/v1/bookings',
              (_) => throw const TravelFailure('payment_declined', status: 402),
            );
            await scene.tester.enterText(
              field('Traveler name (optional)'),
              'Sample Traveler',
            );
            await _consent(scene.tester);
            await _pay(scene.tester);
          },
        );
      });

      testWidgets('price changed', (tester) async {
        await _shoot(
          tester,
          name: 'price_changed_100',
          device: device,
          act: (scene) async {
            scene.transport.on(
              'POST',
              '/v1/bookings',
              (_) => throw refusal(409, 'PRICE_CHANGED'),
            );
            await _consent(scene.tester);
            await _pay(scene.tester);
          },
        );
      });

      testWidgets('quote expired in place', (tester) async {
        await _shoot(
          tester,
          name: 'expired_100',
          device: device,
          // The server bounds the expiry at the free deadline: both pass.
          offer: compStay(
            extra: const {
              'cancellationDeadline': '2026-12-09T08:59:00',
              'cancellationDeadlineAt': compExpiry,
            },
          ),
          checkout: _stayCheckout(
            tier: const {
              'tier': 'free',
              'feeMinor': 0,
              'deadlineAt': compExpiry,
            },
          ),
          act: (scene) async {
            await scene.tester.pump(const Duration(minutes: 30));
          },
        );
      });

      testWidgets('pending, the purchase key kept', (tester) async {
        await _shoot(
          tester,
          name: 'pending_100',
          device: device,
          act: (scene) async {
            scene.transport.on(
              'POST',
              '/v1/bookings',
              (_) => throw const TravelFailure('offline', uncertain: true),
            );
            await _consent(scene.tester);
            await _pay(scene.tester);
            _scroll(scene.tester).jumpTo(0);
          },
        );
      });

      testWidgets('pending, a traveler field to correct', (tester) async {
        await _shoot(
          tester,
          name: 'pending_correct_100',
          device: device,
          act: (scene) async {
            final tester = scene.tester;
            var calls = 0;
            scene.transport.on('POST', '/v1/bookings', (_) {
              if (calls++ == 0) {
                throw const TravelFailure('offline', uncertain: true);
              }
              throw refusal(
                400,
                'INVALID_TRAVELER',
                field: 'contactEmail',
                message: 'Enter a valid contact email.',
              );
            });
            await tester.enterText(
              field('Contact email (optional)'),
              'traveler@example.test',
            );
            await _consent(tester);
            await _pay(tester);
            await settle(tester);
            await tester.tap(find.text('Retry same purchase'));
            await tester.pump();
            await tester.pump();
            FocusManager.instance.primaryFocus?.unfocus();
          },
        );
      });

      testWidgets('purchase conflict, terminal', (tester) async {
        await _shoot(
          tester,
          name: 'conflict_100',
          device: device,
          act: (scene) async {
            scene.transport.on(
              'POST',
              '/v1/bookings',
              (_) => throw refusal(409, 'QUOTE_USED'),
            );
            await _consent(scene.tester);
            await _pay(scene.tester);
          },
        );
      });

      testWidgets('offer unavailable', (tester) async {
        await _shoot(
          tester,
          name: 'unavailable_100',
          device: device,
          checkout: _stayCheckout(
            onQuote: (_) async =>
                throw const TravelFailure('sold_out', status: 409),
          ),
        );
      });

      testWidgets('Retry-After on the quote', (tester) async {
        await _shoot(
          tester,
          name: 'retry_after_100',
          device: device,
          checkout: _stayCheckout(
            onQuote: (_) async =>
                throw refusal(429, 'RATE_LIMITED', retryAfter: '30'),
          ),
        );
      });

      testWidgets('Retry-After on the quote at 200%', (tester) async {
        await _shoot(
          tester,
          name: 'retry_after_200',
          device: device,
          reader: const Reader(textScale: 2),
          checkout: _stayCheckout(
            onQuote: (_) async =>
                throw refusal(429, 'RATE_LIMITED', retryAfter: '30'),
          ),
          fullHeight: true,
        );
      });

      testWidgets('pending, the same purchase held by Retry-After', (
        tester,
      ) async {
        await _shoot(
          tester,
          name: 'pending_retry_after_100',
          device: device,
          act: (scene) async {
            final tester = scene.tester;
            var calls = 0;
            scene.transport.on('POST', '/v1/bookings', (_) {
              if (calls++ == 0) {
                throw const TravelFailure('offline', uncertain: true);
              }
              throw refusal(503, 'SERVICE_BUSY', retryAfter: '30');
            });
            await _consent(tester);
            await _pay(tester);
            await settle(tester);
            await tester.tap(find.text('Retry same purchase'));
            await tester.pump();
            await tester.pump();
            _scroll(tester).jumpTo(0);
          },
        );
      });

      testWidgets('the quote request lost its connection', (tester) async {
        await _shoot(
          tester,
          name: 'quote_offline_100',
          device: device,
          checkout: _stayCheckout(
            onQuote: (_) async =>
                throw const TravelFailure('offline', uncertain: true),
          ),
        );
      });

      testWidgets('pending at 200%', (tester) async {
        await _shoot(
          tester,
          name: 'pending_200',
          device: device,
          reader: const Reader(textScale: 2),
          act: (scene) async {
            scene.transport.on(
              'POST',
              '/v1/bookings',
              (_) => throw const TravelFailure('offline', uncertain: true),
            );
            await _consent(scene.tester);
            await _pay(scene.tester);
            _scroll(scene.tester).jumpTo(0);
          },
          fullHeight: true,
        );
      });

      testWidgets('session ended: the sign-in sheet over the page', (
        tester,
      ) async {
        await _shoot(
          tester,
          name: 'session_ended_100',
          device: device,
          act: (scene) async {
            scene.session.api.onUnauthorized!();
            await scene.tester.pump();
          },
        );
      });

      testWidgets('signed out on arrival', (tester) async {
        await _shoot(
          tester,
          name: 'signed_out_100',
          device: device,
          signedIn: false,
        );
      });

      testWidgets('car: lead driver and the counter', (tester) async {
        await _shoot(
          tester,
          name: 'car_100',
          device: device,
          offer: carOffer,
          checkout: FakeCheckoutRepository(
            onQuote: (_) async => carQuote,
            cancellation: const CancellationStatus(
              tier: 'free',
              feeMinor: 0,
              deadlineAt: '2027-02-05T15:00:00.000Z',
              lateFeeMinor: 1500,
            ),
          ),
        );
      });

      testWidgets('flight', (tester) async {
        await _shoot(
          tester,
          name: 'flight_100',
          device: device,
          offer: compFare,
          checkout: FakeCheckoutRepository(onQuote: (_) async => compFareQuote),
        );
      });

      testWidgets('a kind this build cannot show', (tester) async {
        await _shoot(
          tester,
          name: 'unsupported_100',
          device: device,
          offer: unknownKindOffer,
        );
      });

      testWidgets('price details from the stub', (tester) async {
        await _shoot(
          tester,
          name: 'price_details_100',
          device: device,
          act: (scene) async {
            await scene.tester.tap(
              find.descendant(
                of: find.byType(PriceStub),
                matching: find.text('The Harbourfront'),
              ),
            );
          },
        );
      });
    });
  }
}

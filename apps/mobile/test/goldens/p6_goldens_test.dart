// Account, sign-in, session and system-state goldens (P6): every screen
// state of docs/design/mobile.md 6.1 to 6.3, 6.14 and 6.16 on iOS and
// Android at 100%, and each screen's primary state at 200% (the sign-in
// sheet also at 150%, where sheets open at the large detent; the busy Sign
// out row and the saved-details error notice, whose ring and Retry follow
// the text size, also at 200%). Rendered
// through the harness (Geist, real shadows, device chrome) with the app's
// own router, so sheets, dialogs and pushed pages sit where the app puts
// them. Update with:
//   flutter test test/goldens/p6_goldens_test.dart --update-goldens
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart' show HomeShell, travelAppTheme;
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/account/presentation/pages/configuration_error_app.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/theme.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/account/account_driver.dart';
import '../support/drivers/sign_in_driver.dart';
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import 'harness.dart';
import 'reference_mask.dart';

const _email = 'traveler@example.com';
const _password = 'harbour lantern pebble';
const _saved = Account(
  saved: true,
  name: 'Sample Traveler',
  email: 'sample.traveler@example.com',
);

/// The app's services for a golden: fakes, the development badge on (so
/// Account's About group shows "Local demo"), synthetic travelers listed.
AppServices _services(
  TravelerSession session, {
  FakeAccountRepository? account,
}) => AppServices(
  session: session,
  hotels: FakeHotelsRepository(),
  flights: FakeFlightsRepository(),
  cars: FakeCarsRepository(),
  checkout: FakeCheckoutRepository(),
  trips: FakeTripsRepository(),
  account: account ?? FakeAccountRepository(onLoad: () async => _saved),
  clock: () => DateTime(2027, 1, 7, 9),
  showDemoProfiles: true,
  showEnvironmentBadge: true,
);

/// Renders [home] in the app's router on [device] with [reader], lets
/// [prepare] move it to the state under test, and compares the screen with
/// `p6/<device>/<name>_<reader>.png`.
Future<void> _shoot(
  WidgetTester tester, {
  required String name,
  required Device device,
  required AppServices services,
  Reader reader = const Reader(),
  Widget? home,
  Future<void> Function(WidgetTester tester)? prepare,
}) async {
  await tester.runAsync(loadBrandFonts);
  applyDevice(tester, device, reader);
  tester.view.physicalSize = device.physical;
  debugDisableShadows = false;
  try {
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: travelAppTheme(platform: device.platform),
          builder: (context, child) => DjlReaderSettings(
            child: Material(
              type: MaterialType.transparency,
              child: DeviceChrome(device: device, child: child!),
            ),
          ),
          onGenerateRoute: AppRouter.onGenerateRoute,
          onUnknownRoute: AppRouter.onUnknownRoute,
          home:
              home ??
              HomeShell(
                services: services,
                tabBarStyle: DjlTabBarStyle.floating,
              ),
        ),
      ),
    );
    await settle(tester);
    if (prepare != null) {
      await prepare(tester);
      await settle(tester);
    }
    await maskBookingReferences(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('p6/${device.name}/${name}_${reader.tag}.png'),
    );
  } finally {
    debugDisableShadows = true;
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      250,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .hitTestable()
          .first,
    );
  }
  if (finder.hitTestable().evaluate().isEmpty) {
    await Scrollable.ensureVisible(tester.element(finder), alignment: .4);
  }
  await tester.pump();
  await tester.tap(finder);
  await settle(tester);
}

Future<void> _account(WidgetTester tester) => _tap(tester, tab('Profile'));

Future<void> _details(WidgetTester tester) async {
  await _account(tester);
  await _tap(tester, find.text('Traveler details'));
}

Future<void> _signInSheet(WidgetTester tester) async {
  await _account(tester);
  await openSignIn(tester);
  await settle(tester);
}

const _fullScales = [1.0, 2.0];

void main() {
  for (final device in devices) {
    group(device.name, () {
      // Account (6.14).
      for (final scale in _fullScales) {
        final reader = Reader(textScale: scale);
        testWidgets('Account signed in at ${reader.tag}%', (tester) async {
          final session = await testSession(signedInAs: 'traveler_K3J9QX');
          await _shoot(
            tester,
            name: 'account_signed_in',
            device: device,
            reader: reader,
            services: _services(session),
            prepare: _account,
          );
        });
        testWidgets('Account signed out at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            name: 'account_signed_out',
            device: device,
            reader: reader,
            services: _services(await testSession()),
            prepare: _account,
          );
        });
      }
      testWidgets('Sign out asks for a native confirmation', (tester) async {
        final session = await testSession(signedInAs: 'traveler_K3J9QX');
        await _shoot(
          tester,
          name: 'account_sign_out_confirm',
          device: device,
          services: _services(session),
          prepare: (tester) async {
            await _account(tester);
            await _tap(tester, find.text('Sign out'));
          },
        );
      });

      // The busy Sign out row: a disabled button with the busy ring, which
      // grows with the text (PM decision 66).
      for (final scale in _fullScales) {
        final reader = Reader(textScale: scale);
        testWidgets('signing out at ${reader.tag}%', (tester) async {
          final transport = FakeTransport();
          final session = await testSession(
            transport: transport,
            signedInAs: 'traveler_K3J9QX',
          );
          transport.on(
            'DELETE',
            '/v1/session',
            (_) => pending<Map<String, dynamic>>(),
          );
          await _shoot(
            tester,
            name: 'account_signing_out',
            device: device,
            reader: reader,
            services: _services(session),
            prepare: (tester) async {
              await _account(tester);
              await _tap(tester, find.text('Sign out'));
              await _tap(
                tester,
                find.descendant(
                  of: find.byWidgetPredicate(
                    (widget) =>
                        widget is AlertDialog || widget is CupertinoActionSheet,
                  ),
                  matching: find.text('Sign out'),
                ),
              );
            },
          );
        });
      }

      // Sign in and create account (6.2).
      for (final scale in const [1.0, 1.5, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('sign-in sheet at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            name: 'sign_in',
            device: device,
            reader: reader,
            services: _services(await testSession()),
            prepare: _signInSheet,
          );
        });
      }
      testWidgets('sign-in field errors', (tester) async {
        await _shoot(
          tester,
          name: 'sign_in_field_errors',
          device: device,
          services: _services(await testSession()),
          prepare: (tester) async {
            await _signInSheet(tester);
            await _tap(tester, signInPrimary());
          },
        );
      });
      testWidgets('sign-in form error above the primary', (tester) async {
        final transport = FakeTransport()
          ..on('POST', '/v1/session/password', (_) {
            throw TravelFailure.fromResponse(401, {
              'error': {
                'code': 'SESSION_UNAVAILABLE',
                'message': 'Check your email and password, then try again.',
              },
            });
          });
        await _shoot(
          tester,
          name: 'sign_in_form_error',
          device: device,
          services: _services(await testSession(transport: transport)),
          prepare: (tester) async {
            await _signInSheet(tester);
            await tester.enterText(field('Email'), _email);
            await tester.enterText(field('Password'), 'not the right one');
            await _tap(tester, signInPrimary());
            FocusManager.instance.primaryFocus?.unfocus();
          },
        );
      });
      testWidgets('create account with the length meter', (tester) async {
        await _shoot(
          tester,
          name: 'sign_in_create',
          device: device,
          services: _services(await testSession()),
          prepare: (tester) async {
            await _account(tester);
            await openSignIn(tester, createAccount: true);
            await tester.enterText(field('Email'), _email);
            await tester.enterText(field('Password'), 'harbour lan');
            FocusManager.instance.primaryFocus?.unfocus();
          },
        );
      });
      testWidgets('Retry-After holds sign-in with a countdown', (tester) async {
        final transport = FakeTransport()
          ..on('POST', '/v1/session/password', (_) {
            throw TravelFailure.fromResponse(429, {
              'error': {
                'code': 'TOO_MANY_ATTEMPTS',
                'message':
                    'Too many attempts. Wait 15 minutes, then try again.',
              },
            }, retryAfter: '45');
          });
        await _shoot(
          tester,
          name: 'sign_in_retry_after',
          device: device,
          services: _services(await testSession(transport: transport)),
          prepare: (tester) async {
            await _signInSheet(tester);
            await tester.enterText(field('Email'), _email);
            await tester.enterText(field('Password'), _password);
            await _tap(tester, signInPrimary());
            FocusManager.instance.primaryFocus?.unfocus();
            await tester.pump(const Duration(seconds: 15));
          },
        );
      });
      testWidgets('signing in shows progress inside the primary', (
        tester,
      ) async {
        final transport = FakeTransport()
          ..on(
            'POST',
            '/v1/session/password',
            (_) => pending<Map<String, dynamic>>(),
          );
        await _shoot(
          tester,
          name: 'sign_in_busy',
          device: device,
          services: _services(await testSession(transport: transport)),
          prepare: (tester) async {
            await _signInSheet(tester);
            await tester.enterText(field('Email'), _email);
            await tester.enterText(field('Password'), _password);
            FocusManager.instance.primaryFocus?.unfocus();
            await settle(tester);
            await tester.tap(signInPrimary());
          },
        );
      });

      // Session ended (6.3): the sheet rises with the reason.
      testWidgets('session ended outside checkout', (tester) async {
        final transport = FakeTransport();
        final session = await testSession(
          transport: transport,
          signedInAs: 'traveler_K3J9QX',
        );
        await _shoot(
          tester,
          name: 'session_ended',
          device: device,
          services: _services(session),
          prepare: (tester) async {
            transport.on(
              'GET',
              '/v1/trips',
              (_) => throw const TravelFailure('unauthorized', status: 401),
            );
            await tester.runAsync(() async {
              try {
                await session.api.client.trips();
              } on TravelFailure {
                // The 401 ends the session.
              }
            });
            await settle(tester);
            final context = tester.element(find.byType(HomeShell));
            AppNavigator.push(context, const SignInRoute());
          },
        );
      });

      // Saved traveler details (6.14).
      testWidgets('saved details loading', (tester) async {
        final session = await testSession(signedInAs: 'traveler_K3J9QX');
        var loads = 0;
        await _shoot(
          tester,
          name: 'saved_loading',
          device: device,
          services: _services(
            session,
            account: FakeAccountRepository(
              onLoad: () => loads++ == 0 ? Future.value(_saved) : pending(),
            ),
          ),
          prepare: _details,
        );
      });
      testWidgets('saved details failed to load', (tester) async {
        final session = await testSession(signedInAs: 'traveler_K3J9QX');
        var loads = 0;
        await _shoot(
          tester,
          name: 'saved_error',
          device: device,
          services: _services(
            session,
            account: FakeAccountRepository(
              onLoad: () async {
                if (loads++ == 0) return _saved;
                throw const TravelFailure('offline', uncertain: true);
              },
            ),
          ),
          prepare: _details,
        );
      });
      testWidgets('saved details failed to load at 200%', (tester) async {
        final session = await testSession(signedInAs: 'traveler_K3J9QX');
        var loads = 0;
        await _shoot(
          tester,
          name: 'saved_error',
          device: device,
          reader: const Reader(textScale: 2),
          services: _services(
            session,
            account: FakeAccountRepository(
              onLoad: () async {
                if (loads++ == 0) return _saved;
                throw const TravelFailure('offline', uncertain: true);
              },
            ),
          ),
          prepare: _details,
        );
      });
      testWidgets('saved details load held by a Retry-After wait', (
        tester,
      ) async {
        final session = await testSession(signedInAs: 'traveler_K3J9QX');
        var loads = 0;
        await _shoot(
          tester,
          name: 'saved_wait',
          device: device,
          services: _services(
            session,
            account: FakeAccountRepository(
              onLoad: () async {
                if (loads++ == 0) return _saved;
                throw TravelFailure.fromResponse(429, {
                  'error': {'code': 'RATE_LIMITED', 'message': 'x'},
                }, retryAfter: '20');
              },
            ),
          ),
          prepare: _details,
        );
      });
      testWidgets('saved details not saved', (tester) async {
        final session = await testSession(signedInAs: 'traveler_K3J9QX');
        await _shoot(
          tester,
          name: 'saved_not_saved',
          device: device,
          services: _services(session, account: FakeAccountRepository()),
          prepare: _details,
        );
      });
      for (final scale in _fullScales) {
        final reader = Reader(textScale: scale);
        testWidgets('saved details masked at ${reader.tag}%', (tester) async {
          final session = await testSession(signedInAs: 'traveler_K3J9QX');
          await _shoot(
            tester,
            name: 'saved_masked',
            device: device,
            reader: reader,
            services: _services(session),
            prepare: _details,
          );
        });
        testWidgets('saved details editor at ${reader.tag}%', (tester) async {
          final session = await testSession(signedInAs: 'traveler_K3J9QX');
          await _shoot(
            tester,
            name: 'saved_editor',
            device: device,
            reader: reader,
            services: _services(session),
            prepare: (tester) async {
              await _details(tester);
              await openDetailsEditor(tester);
            },
          );
        });
      }
      testWidgets('saved details shown in full', (tester) async {
        final session = await testSession(signedInAs: 'traveler_K3J9QX');
        await _shoot(
          tester,
          name: 'saved_revealed',
          device: device,
          services: _services(session),
          prepare: (tester) async {
            await _details(tester);
            await _tap(tester, find.text('Show'));
          },
        );
      });
      testWidgets('removing saved details asks first', (tester) async {
        final session = await testSession(signedInAs: 'traveler_K3J9QX');
        await _shoot(
          tester,
          name: 'saved_remove_confirm',
          device: device,
          services: _services(session),
          prepare: (tester) async {
            await _details(tester);
            await _tap(tester, find.text('Remove saved details'));
          },
        );
      });
      testWidgets('saved details saved, with the transient success', (
        tester,
      ) async {
        final session = await testSession(signedInAs: 'traveler_K3J9QX');
        await _shoot(
          tester,
          name: 'saved_toast',
          device: device,
          services: _services(session),
          prepare: (tester) async {
            await _details(tester);
            await openDetailsEditor(tester);
            // No settle here: the harness settles once, inside the toast's
            // four seconds.
            await tester.tap(find.text('Save traveler details'));
          },
        );
      });

      // Travel support (6.14) and the system pages (6.16, 6.1).
      for (final scale in _fullScales) {
        final reader = Reader(textScale: scale);
        testWidgets('Travel support at ${reader.tag}%', (tester) async {
          final session = await testSession(signedInAs: 'traveler_K3J9QX');
          await _shoot(
            tester,
            name: 'travel_support',
            device: device,
            reader: reader,
            services: _services(session),
            prepare: (tester) async {
              await _account(tester);
              await _tap(tester, find.text('Help with a booking'));
            },
          );
        });
        testWidgets('Unavailable page at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            name: 'unavailable',
            device: device,
            reader: reader,
            services: _services(await testSession()),
            prepare: (tester) async {
              Navigator.of(
                tester.element(find.byType(HomeShell)),
              ).pushNamed('/no-such-screen');
            },
          );
        });
        testWidgets('configuration error at ${reader.tag}%', (tester) async {
          await tester.runAsync(loadBrandFonts);
          applyDevice(tester, device, reader);
          tester.view.physicalSize = device.physical;
          debugDefaultTargetPlatformOverride = device.platform;
          debugDisableShadows = false;
          try {
            await tester.pumpWidget(
              Directionality(
                textDirection: TextDirection.ltr,
                child: MediaQuery(
                  data: MediaQueryData.fromView(tester.view),
                  child: Material(
                    type: MaterialType.transparency,
                    child: DeviceChrome(
                      device: device,
                      child: const ConfigurationErrorApp(
                        message:
                            'This build has no secure service address. Install an official build of DJL Travel.',
                      ),
                    ),
                  ),
                ),
              ),
            );
            await settle(tester);
            await expectLater(
              find.byType(DeviceChrome),
              matchesGoldenFile(
                'p6/${device.name}/config_error_${reader.tag}.png',
              ),
            );
          } finally {
            debugDisableShadows = true;
            debugDefaultTargetPlatformOverride = null;
          }
        });
      }
    });
  }
}

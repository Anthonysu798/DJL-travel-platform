// The Account tab (P6, docs/design/mobile.md 6.14): the identity row, the
// inset rows and where they lead, About, and Sign out behind a native
// confirmation with the tab flipping in place to signed out.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/account/presentation/pages/account_page.dart';
import 'package:djl_travel/features/account/presentation/pages/saved_details_page.dart';
import 'package:djl_travel/features/account/presentation/pages/travel_support_page.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/drivers/sign_in_driver.dart';
import '../../support/fake_transport.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart';
import 'account_driver.dart';

void main() {
  late FakeTransport transport;
  late TravelerSession session;

  Future<FakeAccountRepository> pump(
    WidgetTester tester, {
    String? signedInAs = 'traveler_K3J9QX',
    FakeAccountRepository? account,
    String version = '',
    bool badge = false,
    TargetPlatform? platform,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1200);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    transport = FakeTransport();
    session = await testSession(transport: transport, signedInAs: signedInAs);
    final repository = account ?? FakeAccountRepository();
    final base = testServices(session, account: repository);
    final services = AppServices(
      session: base.session,
      hotels: base.hotels,
      flights: base.flights,
      cars: base.cars,
      checkout: base.checkout,
      trips: base.trips,
      account: base.account,
      clock: base.clock,
      showDemoProfiles: true,
      showEnvironmentBadge: badge,
    );
    await tester.pumpWidget(
      TestApp(
        services: services,
        platform: platform,
        home: Scaffold(
          body: ListenableBuilder(
            listenable: session,
            builder: (context, _) => AccountPage(
              key: ValueKey(session.generation),
              session: session,
              repository: repository,
              showDemoProfiles: true,
              version: version,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repository;
  }

  testWidgets('signed in: the account label exactly, then Traveler details '
      'with its saved state and Help with a booking', (tester) async {
    await pump(
      tester,
      account: FakeAccountRepository(
        onLoad: () async =>
            const Account(saved: true, name: 'A', email: 'a@b.co'),
      ),
    );
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Signed in with email'), findsOneWidget);
    expect(find.text('Traveler details'), findsOneWidget);
    expect(find.text('Saved'), findsOneWidget);
    expect(find.text('Help with a booking'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
    // Rows with nothing behind them do not ship (PM decision 61).
    expect(find.text('Security'), findsOneWidget);
    expect(find.text('Terms'), findsNothing);
    expect(find.text('Privacy'), findsNothing);
    expect(find.text('Forgot password?'), findsNothing);
    // A release build without a version and without the badge has no About.
    expect(find.text('About'), findsNothing);
    expect(find.text('Local demo'), findsNothing);
  });

  testWidgets('a test traveler is named by the session label', (tester) async {
    await pump(tester, signedInAs: 'traveler_A');
    expect(find.text('Traveler A'), findsOneWidget);
    expect(find.text('Not saved'), findsOneWidget);
  });

  testWidgets('when the details cannot be read the row has no value', (
    tester,
  ) async {
    await pump(
      tester,
      account: FakeAccountRepository(
        onLoad: () async => throw const TravelFailure('offline'),
      ),
    );
    expect(find.text('Traveler details'), findsOneWidget);
    expect(find.text('Saved'), findsNothing);
    expect(find.text('Not saved'), findsNothing);
  });

  testWidgets('About shows the build version when one was passed and Local '
      'demo in development builds', (tester) async {
    await pump(tester, version: '1.4.0 (52)', badge: true);
    expect(find.text('About'), findsOneWidget);
    expect(find.text('Version'), findsOneWidget);
    expect(find.text('1.4.0 (52)'), findsOneWidget);
    expect(find.text('Local demo'), findsOneWidget);
  });

  testWidgets('Traveler details opens the saved details page, and the row '
      'reads the details again on return', (tester) async {
    var loads = 0;
    final account = await pump(
      tester,
      account: FakeAccountRepository(
        onLoad: () async {
          loads++;
          return const Account(saved: false);
        },
      ),
    );
    expect(find.text('Not saved'), findsOneWidget);
    await tester.tap(find.text('Traveler details'));
    await tester.pumpAndSettle();
    expect(find.byType(SavedDetailsPage), findsOneWidget);
    expect(find.text('Saved traveler details'), findsOneWidget);
    await openDetailsEditor(tester);
    await tester.enterText(field('Traveler name'), 'Example Traveler');
    await tester.enterText(field('Contact email'), 'traveler@example.com');
    await tester.tap(find.text('Save these details for future checkouts'));
    await tester.pump();
    account.onLoad = () async {
      loads++;
      return const Account(
        saved: true,
        name: 'Example Traveler',
        email: 'traveler@example.com',
      );
    };
    await tester.tap(find.text('Save traveler details'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(SavedDetailsPage), findsNothing);
    expect(find.text('Saved'), findsOneWidget);
    expect(loads, 3);
  });

  testWidgets('Help with a booking opens Travel support', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Help with a booking'));
    await tester.pumpAndSettle();
    expect(find.byType(TravelSupportPage), findsOneWidget);
    expect(find.text('Travel support'), findsOneWidget);
  });

  testWidgets('signed out: the invitation, then Help and About, which still '
      'work', (tester) async {
    await pump(tester, signedInAs: null, badge: true);
    expect(find.text('Profile'), findsOneWidget);
    expect(find.byKey(signInOpenKey), findsOneWidget);
    expect(find.text('Sign out'), findsNothing);
    expect(find.text('Traveler details'), findsNothing);
    expect(find.text('Local demo'), findsOneWidget);
    await tester.tap(find.text('Help with a booking'));
    await tester.pumpAndSettle();
    expect(find.byType(TravelSupportPage), findsOneWidget);
  });

  group('sign out', () {
    testWidgets('Android: a Material dialog; Cancel keeps the session', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Sign out?'), findsOneWidget);
      await cancelNative(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(session.alias, 'traveler_K3J9QX');
      expect(transport.requests.where((r) => r.method == 'DELETE'), isEmpty);
    });

    testWidgets('confirming signs out, busy while the session changes, and '
        'the tab flips in place with focus on its title', (tester) async {
      await pump(tester);
      final ended = Completer<Map<String, dynamic>>();
      transport.on('DELETE', '/v1/session', (_) => ended.future);
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      // The busy ring never settles, so the dialog's exit is pumped by time.
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Sign out'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(session.changing, isTrue);
      expect(session.alias, isNull);
      expect(find.text('Traveler A'), findsNothing);
      final busy = find.descendant(
        of: find.ancestor(
          of: find.text('Sign out'),
          matching: find.byType(MergeSemantics),
        ),
        matching: find.byType(CircularProgressIndicator),
      );
      expect(busy, findsOneWidget);
      ended.complete(<String, dynamic>{});
      await tester.pumpAndSettle();
      expect(session.alias, isNull);
      expect(find.text('Sign out'), findsNothing);
      expect(find.byKey(signInOpenKey), findsOneWidget);
      final focused = FocusManager.instance.primaryFocus;
      expect(focused?.debugLabel, 'Account title');
      // A sign-in sheet does not rise after signing out.
      expect(find.text('Sign in with email'), findsNothing);
    });

    testWidgets('iOS: an action sheet with the destructive action and '
        'Cancel', (tester) async {
      await pump(tester, platform: TargetPlatform.iOS);
      transport.on('DELETE', '/v1/session', (_) => <String, dynamic>{});
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoActionSheet), findsOneWidget);
      await cancelNative(tester);
      expect(find.byType(CupertinoActionSheet), findsNothing);
      expect(session.alias, 'traveler_K3J9QX');
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      await confirmNative(tester, 'Sign out');
      expect(session.alias, isNull);
    });

    testWidgets('a session that ends on its own does not move focus', (
      tester,
    ) async {
      await pump(tester);
      transport.on(
        'GET',
        '/v1/trips',
        (_) => throw const TravelFailure('unauthorized', status: 401),
      );
      await expectLater(
        session.api.client.trips(),
        throwsA(isA<TravelFailure>()),
      );
      await tester.pumpAndSettle();
      expect(session.alias, isNull);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        isNot('Account title'),
      );
      expect(find.text(TravelerSession.endedMessage), findsOneWidget);
    });
  });
}

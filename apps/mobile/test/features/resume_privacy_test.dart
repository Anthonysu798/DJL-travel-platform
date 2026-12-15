import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/i18n.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/fixtures.dart';

void main() {
  const a = 'traveler_A', b = 'traveler_B';
  const cover = ValueKey('session-reentry');
  late FakeTransport fake;
  late TravelerSession session;
  late FakeAccountRepository account;
  late FakeTripsRepository trips;
  Future<void> launch(WidgetTester tester, {bool guest = false}) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    fake = FakeTransport();
    account = FakeAccountRepository();
    trips = FakeTripsRepository();
    session = await testSession(transport: fake, signedInAs: guest ? null : a);
    fake.on('DELETE', '/v1/session', (_) => <String, dynamic>{});
    await tester.pumpWidget(
      TravelApp(
        services: testServices(session, account: account, trips: trips),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsWidgets);
  }

  Future<void> switchApps(WidgetTester tester) async {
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
    await tester.pump();
    await tester.pump();
  }

  Future<void> showReceipt(WidgetTester tester, Trip item) async {
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    unawaited(
      nav.pushNamed<void>(ReceiptRoute.pathName, arguments: ReceiptRoute(item)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Trip receipt'), findsOneWidget);
  }

  for (final locale in languageNames.keys) {
    testWidgets('${locale.toLanguageTag()} idle prompt is announced and '
        'operable at 200 percent type', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final old = languagePreference.value;
      addTearDown(() => languagePreference.value = old);
      languagePreference.value = locale;
      final copy =
          await tester.runAsync(() => delegates.first.load(locale))
              as TravelCopy;
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      fake = FakeTransport();
      session = await testSession(transport: fake, signedInAs: a);
      fake.on('GET', '/v1/session', (_) => sessionJson(a));
      await tester.pumpWidget(TravelApp(services: testServices(session)));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 15));
      await tester.pumpAndSettle();
      final title = find.bySemanticsLabel(copy.text('Resume this session?'));
      expect(title, findsOneWidget);
      expect(
        tester
            .getSemantics(title)
            .getSemanticsData()
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );
      for (final name in ['Continue as guest', 'Continue']) {
        final button = find.bySemanticsLabel(copy.text(name));
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        expect(button.hitTestable(), findsOneWidget);
        expect(tester.getSize(button).height, greaterThanOrEqualTo(44));
      }
      await tester.tap(find.bySemanticsLabel(copy.text('Continue')));
      await tester.pumpAndSettle();
      expect(find.byKey(cover), findsNothing);
      expect(session.alias, a);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an unattended receipt hides before any foreground recheck', (
    tester,
  ) async {
    await launch(tester);
    final result = Completer<Map<String, dynamic>>();
    fake.on('GET', '/v1/session', (_) => result.future);
    await showReceipt(tester, trip());
    await tester.pump(const Duration(minutes: 14));
    expect(find.byKey(cover), findsNothing);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text('Trip receipt'), findsNothing);
    expect(find.bySemanticsLabel('Synthetic Harbour Stay'), findsNothing);
    expect(find.text('Resume this session?'), findsOneWidget);
    expect(session.resumeRequired, isTrue);
    expect(
      fake.requests.where(
        (r) => r.method == 'GET' && r.uri.path == '/v1/session',
      ),
      isEmpty,
    );
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Trip receipt'), findsNothing);
    result.completeError(const TravelFailure('unauthorized', status: 401));
    for (var frame = 0; frame < 45; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text('Trip receipt'), findsNothing);
    }
    await tester.pumpAndSettle();
    expect(session.alias, isNull);
    expect(find.text(TravelerSession.endedMessage), findsOneWidget);
  });

  testWidgets('guest browsing never locks and foreground input renews only '
      'the local cover deadline', (tester) async {
    await launch(tester, guest: true);
    await tester.pump(const Duration(minutes: 16));
    expect(find.byKey(cover), findsNothing);
    await session.signInAfterTestSetup(fake, a);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 14));
    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(minutes: 2));
    expect(find.byKey(cover), findsNothing);
    await tester.pump(const Duration(minutes: 13));
    await tester.pumpAndSettle();
    expect(find.text('Resume this session?'), findsOneWidget);
    expect(
      fake.requests.where(
        (r) => r.method == 'GET' && r.uri.path == '/v1/session',
      ),
      isEmpty,
    );
    await tester.tap(find.text('Continue as guest'));
    await tester.pumpAndSettle();
    expect(session.alias, isNull);
    await tester.pump(const Duration(minutes: 16));
    expect(find.byKey(cover), findsNothing);
  });

  testWidgets('pending polling stops behind the idle cover and resumes '
      'only after a same-owner retry', (tester) async {
    await launch(tester);
    final pending = trip(status: 'pending', paymentStatus: 'authorized');
    trips.onGet = (_) async => pending;
    await showReceipt(tester, pending);
    await tester.pump(const Duration(minutes: 15));
    await tester.pumpAndSettle();
    expect(find.byKey(cover), findsOneWidget);
    final atCover = trips.gets.length;
    await tester.pump(const Duration(seconds: 8));
    expect(trips.gets, hasLength(atCover));
    fake.on('GET', '/v1/session', (_) => throw const TravelFailure('offline'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 8));
    expect(trips.gets, hasLength(atCover));
    expect(find.text('Trip receipt'), findsNothing);
    fake.on('GET', '/v1/session', (_) => sessionJson(a));
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Trip receipt'), findsOneWidget);
    expect(trips.gets, hasLength(atCover + 1));
    await tester.pump(const Duration(seconds: 4));
    expect(trips.gets, hasLength(atCover + 2));
  });

  testWidgets('a verified idle return hides previously revealed details '
      'and the guard can lock again', (tester) async {
    await launch(tester);
    account.onLoad = () async => const Account(
      saved: true,
      name: 'Synthetic Example',
      email: 'sample@example.invalid',
    );
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    const route = SavedDetailsRoute();
    unawaited(nav.pushNamed<void>(route.path, arguments: route));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Show'));
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    expect(find.text('Synthetic Example'), findsOneWidget);
    fake.on('GET', '/v1/session', (_) => sessionJson(a));
    await tester.pump(const Duration(minutes: 15));
    await tester.pumpAndSettle();
    expect(find.text('Synthetic Example'), findsNothing);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Show'), findsOneWidget);
    expect(find.text('Synthetic Example'), findsNothing);
    await tester.pump(const Duration(minutes: 15));
    await tester.pumpAndSettle();
    expect(find.text('Resume this session?'), findsOneWidget);
  });

  testWidgets(
    'guest entry and short inactive prompts keep navigation available',
    (tester) async {
      await launch(tester, guest: true);
      await switchApps(tester);
      expect(find.byKey(cover), findsNothing);
      expect(fake.requests.where((r) => r.uri.path == '/v1/session'), isEmpty);
      await session.signInAfterTestSetup(fake, a);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(session.alias, a);
      expect(find.byKey(cover), findsNothing);
    },
  );

  testWidgets('a signed-in tab stays hidden until its owner is verified', (
    tester,
  ) async {
    await launch(tester);
    final check = Completer<Map<String, dynamic>>();
    fake.on('GET', '/v1/session', (_) => check.future);
    await switchApps(tester);
    expect(find.byKey(cover), findsOneWidget);
    expect(find.text('Profile').hitTestable(), findsNothing);
    check.complete(sessionJson(a));
    await tester.pumpAndSettle();
    expect(find.byKey(cover), findsNothing);
    expect(find.text('Profile').hitTestable(), findsWidgets);
    expect(session.alias, a);
    expect(
      fake.requests.where(
        (r) => r.method == 'GET' && r.uri.path == '/v1/session',
      ),
      hasLength(1),
    );
  });

  for (final mode in ['revoked', 'wrong owner', 'staff']) {
    testWidgets('resume clears the unverified identity for $mode', (
      tester,
    ) async {
      await launch(tester);
      fake.on('GET', '/v1/session', (_) {
        if (mode == 'revoked') {
          throw const TravelFailure('unauthorized', status: 401);
        }
        if (mode == 'staff') {
          return {...sessionJson(a), 'audience': 'staff', 'role': 'support'};
        }
        return sessionJson(b);
      });
      await switchApps(tester);
      await tester.pumpAndSettle();
      expect(session.alias, isNull);
      expect(session.api.token, isNull);
      expect(session.ended, isTrue);
      expect(find.byKey(cover), findsNothing);
    });
  }

  for (final guest in [false, true]) {
    testWidgets(
      'the receipt never reappears during ${guest ? "guest fallback" : "expiry"}',
      (tester) async {
        await launch(tester);
        final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
        unawaited(
          nav.pushNamed<void>(
            ReceiptRoute.pathName,
            arguments: ReceiptRoute(trip()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Trip receipt'), findsOneWidget);
        final result = Completer<Map<String, dynamic>>();
        fake.on('GET', '/v1/session', (_) => result.future);
        await switchApps(tester);
        expect(find.text('Trip receipt'), findsNothing);
        result.completeError(
          guest
              ? const TravelFailure('offline')
              : const TravelFailure('unauthorized', status: 401),
        );
        if (guest) {
          await tester.pumpAndSettle();
          await tester.tap(find.text('Continue as guest'));
        }
        for (var frame = 0; frame < 45; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(
            find.text('Trip receipt'),
            findsNothing,
            reason: 'exposed frame $frame',
          );
        }
        await tester.pumpAndSettle();
        expect(session.alias, isNull);
        expect(find.byKey(cover), findsNothing);
        expect(
          find.text(TravelerSession.endedMessage),
          guest ? findsNothing : findsOneWidget,
        );
      },
    );
  }

  testWidgets('a late first resume cannot unlock a later offline return', (
    tester,
  ) async {
    await launch(tester);
    final first = Completer<Map<String, dynamic>>();
    fake.on('GET', '/v1/session', (_) => first.future);
    await switchApps(tester);
    fake.on('GET', '/v1/session', (_) => throw const TravelFailure('offline'));
    await switchApps(tester);
    first.complete(sessionJson(a));
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Profile'), findsNothing);
    expect(session.resumeRequired, isTrue);
  });

  testWidgets('a login completed while hidden is checked before display', (
    tester,
  ) async {
    await launch(tester, guest: true);
    final login = Completer<Map<String, dynamic>>();
    final result = Completer<Map<String, dynamic>>();
    fake.on('POST', '/v1/session', (_) => login.future);
    fake.on('GET', '/v1/session', (_) => result.future);
    final opening = session.signIn(a);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    login.complete(sessionJson(a));
    expect(await opening, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.byKey(cover), findsOneWidget);
    expect(find.text('Profile'), findsNothing);
    result.completeError(const TravelFailure('unauthorized', status: 401));
    await tester.pumpAndSettle();
    expect(session.alias, isNull);
    expect(find.text(TravelerSession.endedMessage), findsOneWidget);
  });

  testWidgets('remounting a retained session requires verification', (
    tester,
  ) async {
    await launch(tester);
    await tester.pumpWidget(const SizedBox());
    final result = Completer<Map<String, dynamic>>();
    fake.on('GET', '/v1/session', (_) => result.future);
    await tester.pumpWidget(TravelApp(services: testServices(session)));
    await tester.pump();
    expect(find.byKey(cover), findsOneWidget);
    expect(find.text('Profile'), findsNothing);
    result.complete(sessionJson(a));
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsWidgets);
    expect(find.byKey(cover), findsNothing);
  });

  for (final receipt in [false, true]) {
    testWidgets(
      '${receipt ? "receipt" : "profile"} reload waits for a verified retry',
      (tester) async {
        await launch(tester);
        var reads = 0;
        account.onLoad = () async {
          reads++;
          return const Account(saved: false);
        };
        trips.onGet = (id) async {
          reads++;
          return trip(id: id);
        };
        final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
        final AppRoute<void> route = receipt
            ? ReceiptRoute(trip())
            : const SavedDetailsRoute();
        unawaited(nav.pushNamed<void>(route.path, arguments: route));
        await tester.pumpAndSettle();
        expect(reads, 1);
        fake.on(
          'GET',
          '/v1/session',
          (_) => throw const TravelFailure('offline'),
        );
        await switchApps(tester);
        await tester.pumpAndSettle();
        expect(reads, 1, reason: 'no private refresh while unverified');
        fake.on('GET', '/v1/session', (_) => sessionJson(a));
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(
          reads,
          2,
          reason: 'one successful retry refreshes the original view',
        );
        expect(find.byKey(cover), findsNothing);
        fake.on('GET', '/v1/session', (_) => sessionJson(b));
        await switchApps(tester);
        await tester.pumpAndSettle();
        expect(reads, 2, reason: 'no old account refresh after mismatch');
        expect(session.alias, isNull);
      },
    );
  }

  testWidgets('a stale verification cannot sign out the next owner', (
    tester,
  ) async {
    await launch(tester);
    final check = Completer<Map<String, dynamic>>();
    fake.on('GET', '/v1/session', (_) => check.future);
    await switchApps(tester);
    expect(find.byKey(cover), findsOneWidget);
    await session.signOut();
    await session.signInAfterTestSetup(fake, b);
    check.complete(sessionJson(a));
    await tester.pumpAndSettle();
    expect(session.alias, b);
    expect(session.ended, isFalse);
    expect(find.byKey(cover), findsNothing);
  });

  testWidgets('returning to a verified profile masks revealed details again', (
    tester,
  ) async {
    await launch(tester);
    account.onLoad = () async => const Account(
      saved: true,
      name: 'Synthetic Example',
      email: 'sample@example.invalid',
    );
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    const route = SavedDetailsRoute();
    unawaited(nav.pushNamed<void>(route.path, arguments: route));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Show'));
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    expect(find.text('Synthetic Example'), findsOneWidget);
    fake.on('GET', '/v1/session', (_) => sessionJson(a));
    await switchApps(tester);
    await tester.pumpAndSettle();
    expect(session.alias, a);
    expect(find.text('Show'), findsOneWidget);
    expect(find.text('Synthetic Example'), findsNothing);
    expect(find.text('sample@example.invalid'), findsNothing);
  });

  testWidgets('offline return allows a retry at 200 percent type', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await launch(tester);
    fake.on('GET', '/v1/session', (_) => throw const TravelFailure('offline'));
    await switchApps(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(cover), findsOneWidget);
    expect(find.text('Profile').hitTestable(), findsNothing);
    fake.on('GET', '/v1/session', (_) => sessionJson(a));
    await tester.ensureVisible(find.text('Try again'));
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byKey(cover), findsNothing);
    expect(session.alias, a);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offline guest fallback protects the unresolved purchase key', (
    tester,
  ) async {
    await launch(tester);
    fake.on('GET', '/v1/session', (_) => throw const TravelFailure('offline'));
    fake.on(
      'POST',
      '/v1/bookings',
      (_) => throw const TravelFailure('offline', uncertain: true),
    );
    final submission = SubmittedPurchase.start(
      const Purchase(
        quoteId: 'synthetic',
        paymentToken: 'tok_mock_success',
        acceptedTotalMinor: 15200,
      ),
    );
    await expectLater(
      session.submit(submission),
      throwsA(isA<TravelFailure>()),
    );
    await switchApps(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue as guest'));
    await tester.pumpAndSettle();
    expect(session.alias, isNull);
    expect(session.pendingPurchase, isNull);
    await session.signInAfterTestSetup(fake, b);
    expect(session.pendingPurchase, isNull);
    await session.signOut();
    await session.signInAfterTestSetup(fake, a);
    expect(session.pendingPurchase?.key, submission.key);
    await tester.pumpAndSettle();
  });
}

extension on TravelerSession {
  Future<void> signInAfterTestSetup(FakeTransport fake, String user) async {
    fake.on('POST', '/v1/session', (_) => sessionJson(user));
    expect(await signIn(user), isTrue);
  }
}

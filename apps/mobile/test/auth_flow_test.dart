import 'dart:convert';

import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/account/presentation/pages/account_page.dart';
import 'package:djl_travel/features/account/presentation/pages/sign_in_page.dart';
import 'package:djl_travel/ui/fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drivers/sign_in_driver.dart';
import 'support/fake_transport.dart';
import 'support/fakes.dart';
import 'support/finders.dart' as finders;
import 'support/fixtures.dart';

const _email = 'traveler@example.com';
const _password = 'harbour lantern pebble';

void main() {
  late FakeTransport transport;
  late TravelerSession session;
  late FakeAccountRepository account;

  Future<void> pumpAccount(
    WidgetTester tester, {
    bool showDemoProfiles = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    transport = FakeTransport();
    session = await testSession(transport: transport);
    account = FakeAccountRepository();
    final services = testServices(
      session,
      account: account,
      showDemoProfiles: showDemoProfiles,
    );
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: Scaffold(
          body: ListenableBuilder(
            listenable: session,
            builder: (context, _) => AccountPage(
              key: ValueKey(session.generation),
              session: session,
              repository: account,
              showDemoProfiles: showDemoProfiles,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await openSignIn(tester);
  }

  Finder field(String label) => finders.field(label);

  testWidgets(
    'authenticator challenge does not open a session until verification',
    (tester) async {
      await pumpAccount(tester);
      transport.on('POST', '/v1/session/password', (request) {
        if (request.body?['code'] == null) {
          throw const TravelFailure(
            'invalid_details',
            status: 400,
            field: 'code',
          );
        }
        expect(request.body?['code'], '123456');
        return sessionJson('traveler_K3J9QX');
      });
      await tester.enterText(field('Email'), _email);
      await tester.enterText(field('Password'), _password);
      await tester.tap(find.text('Sign in with email'));
      await tester.pumpAndSettle();
      expect(session.alias, isNull);
      await tester.enterText(find.byType(TextField).last, '123456');
      await tester.tap(find.text('Sign in with email'));
      await tester.pumpAndSettle();
      expect(session.alias, 'traveler_K3J9QX');
    },
  );

  testWidgets('password sign-in opens a session kept only in secure storage', (
    tester,
  ) async {
    await pumpAccount(tester);
    transport.on('POST', '/v1/session/password', (request) {
      expect(request.body, {'email': _email, 'password': _password});
      return sessionJson('traveler_K3J9QX');
    });

    await tester.enterText(field('Email'), '  $_email ');
    await tester.enterText(field('Password'), _password);
    await tester.tap(find.text('Sign in with email'));
    await tester.pumpAndSettle();

    expect(session.alias, 'traveler_K3J9QX');
    expect(find.text('Signed in with email'), findsOneWidget);
    final stored = await const FlutterSecureStorage().readAll();
    expect(stored.values.join(), isNot(contains(_password)));
    final saved = jsonDecode(stored['djl.session.${session.api.origin}']!);
    expect(saved['token'], 'synthetic-session-traveler_K3J9QX');
    // The password field never keeps the secret after submission.
    expect(find.text(_password), findsNothing);
  });

  testWidgets(
    'a wrong password shows the server message and stays signed out',
    (tester) async {
      await pumpAccount(tester);
      transport.on('POST', '/v1/session/password', (_) {
        throw TravelFailure.fromResponse(401, {
          'error': {
            'code': 'SESSION_UNAVAILABLE',
            'message': 'Check your email and password, then try again.',
          },
        });
      });
      await tester.enterText(field('Email'), _email);
      await tester.enterText(field('Password'), 'not the right one');
      await tester.tap(find.text('Sign in with email'));
      await tester.pumpAndSettle();

      expect(session.alias, isNull);
      expect(
        find.text('Check your email and password, then try again.'),
        findsOneWidget,
      );
      expect(find.text('not the right one'), findsNothing);
    },
  );

  testWidgets('too many attempts holds sign-in for the Retry-After wait', (
    tester,
  ) async {
    await pumpAccount(tester);
    var attempts = 0;
    transport.on('POST', '/v1/session/password', (_) {
      if (attempts++ == 0) {
        throw TravelFailure.fromResponse(429, {
          'error': {
            'code': 'TOO_MANY_ATTEMPTS',
            'message': 'Too many attempts. Wait 15 minutes, then try again.',
          },
        }, retryAfter: '900');
      }
      return sessionJson('traveler_K3J9QX');
    });
    await tester.enterText(field('Email'), _email);
    await tester.enterText(field('Password'), _password);
    await tester.tap(find.text('Sign in with email'));
    await tester.pumpAndSettle();
    // PM decision 53: beside the countdown the notice says only "Too many
    // attempts."; the countdown alone gives the time.
    expect(find.text('Too many attempts.'), findsOneWidget);
    expect(find.textContaining('Wait 15 minutes'), findsNothing);
    expect(find.text('Try again in 15 minutes.'), findsOneWidget);
    final submit = finders.action(
      'Sign in with email',
      kind: finders.ActionKind.primary,
    );
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);

    await tester.pump(const Duration(seconds: 900));
    expect(find.textContaining('Try again in'), findsNothing);
    await tester.enterText(field('Password'), _password);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(session.alias, 'traveler_K3J9QX');
  });

  testWidgets(
    'a lock with minutes left never says "Wait 15 minutes" beside a shorter countdown',
    (tester) async {
      // Independent review (wave 2l, PM decision 53): a lock started earlier
      // (another device, or before the app restarted) answers with the seconds
      // left; the API's message still says 15 minutes.
      await pumpAccount(tester);
      transport.on('POST', '/v1/session/password', (_) {
        throw TravelFailure.fromResponse(429, {
          'error': {
            'code': 'TOO_MANY_ATTEMPTS',
            'message': 'Too many attempts. Wait 15 minutes, then try again.',
          },
        }, retryAfter: '120');
      });
      await tester.enterText(field('Email'), _email);
      await tester.enterText(field('Password'), _password);
      await tester.tap(find.text('Sign in with email'));
      await tester.pumpAndSettle();
      expect(find.text('Too many attempts.'), findsOneWidget);
      expect(find.text('Try again in 2 minutes.'), findsOneWidget);
      expect(find.textContaining('15 minutes'), findsNothing);
      await tester.pump(const Duration(seconds: 120));
    },
  );

  testWidgets('a refused email is shown under the email input', (tester) async {
    await pumpAccount(tester);
    transport.on('POST', '/v1/session/password', (_) {
      throw TravelFailure.fromResponse(400, {
        'error': {
          'code': 'INVALID_DETAILS',
          'message': 'Enter a valid email address.',
          'field': 'email',
        },
      });
    });
    await tester.enterText(field('Email'), _email);
    await tester.enterText(field('Password'), _password);
    await tester.tap(find.text('Sign in with email'));
    await tester.pumpAndSettle();
    final email = tester.widget<BrandField>(finders.fieldBlock('Email'));
    expect(email.error, 'Enter a valid email address.');
    // Under the input only, not repeated as a page notice.
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(session.error, isNull);
    expect(
      tester.widget<TextField>(field('Email')).focusNode!.hasFocus,
      isTrue,
    );
  });

  testWidgets('empty sign-in fields show inline errors and focus email', (
    tester,
  ) async {
    await pumpAccount(tester);
    await tester.tap(find.text('Sign in with email'));
    await tester.pumpAndSettle();
    expect(
      find.text('Enter the email address you signed up with.'),
      findsOneWidget,
    );
    expect(find.text('Enter your password.'), findsOneWidget);
    expect(
      tester.widget<TextField>(field('Email')).focusNode!.hasFocus,
      isTrue,
    );
    expect(transport.requests, isEmpty);
  });

  testWidgets('a short new password is caught before any request', (
    tester,
  ) async {
    await pumpAccount(tester);
    await tester.tap(find.text('Create account').first);
    await tester.pumpAndSettle();
    await tester.enterText(field('Email'), _email);
    await tester.enterText(field('Password'), 'a' * 14);
    await tester.tap(
      finders.action('Create account', kind: finders.ActionKind.primary),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Use at least 15 characters: 1 more to go.'),
      findsOneWidget,
    );
    expect(transport.requests, isEmpty);
    expect(
      tester.widget<TextField>(field('Password')).focusNode!.hasFocus,
      isTrue,
    );

    await tester.enterText(field('Password'), 'a' * 15);
    await tester.pumpAndSettle();
    expect(
      find.text('Use at least 15 characters: 1 more to go.'),
      findsNothing,
    );
  });

  testWidgets('creating an account signs the traveler in', (tester) async {
    await pumpAccount(tester);
    transport.on('POST', '/v1/travelers', (request) {
      expect(request.body, {'email': _email, 'password': _password});
      return sessionJson('traveler_NEW123');
    });
    await tester.tap(find.text('Create account').first);
    await tester.pumpAndSettle();
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('Sign in as Traveler A'), findsNothing);
    await tester.enterText(field('Email'), _email);
    await tester.enterText(field('Password'), _password);
    await tester.tap(
      finders.action('Create account', kind: finders.ActionKind.primary),
    );
    await tester.pumpAndSettle();
    expect(session.alias, 'traveler_NEW123');
  });

  testWidgets('an email already in use shows the server guidance', (
    tester,
  ) async {
    await pumpAccount(tester);
    transport.on('POST', '/v1/travelers', (_) {
      throw TravelFailure.fromResponse(409, {
        'error': {
          'code': 'EMAIL_UNAVAILABLE',
          'message': 'An account already uses this email. Sign in instead.',
        },
      });
    });
    await tester.tap(find.text('Create account').first);
    await tester.pumpAndSettle();
    await tester.enterText(field('Email'), _email);
    await tester.enterText(field('Password'), _password);
    await tester.tap(
      finders.action('Create account', kind: finders.ActionKind.primary),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('An account already uses this email. Sign in instead.'),
      findsOneWidget,
    );
  });

  testWidgets('session expiry returns to sign-in with an explanation', (
    tester,
  ) async {
    await pumpAccount(tester);
    transport.on('POST', '/v1/session', (_) => sessionJson('traveler_A'));
    await tester.tap(find.text('Sign in as Traveler A'));
    await tester.pumpAndSettle();
    expect(find.text('Traveler A'), findsOneWidget);

    // Any authenticated call answered with 401 for this token ends it.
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
    expect(find.text('Your session ended. Sign in again.'), findsOneWidget);
    await openSignIn(tester);
    expect(find.text('Sign in with email'), findsOneWidget);
  });

  testWidgets('demo profiles are absent when the build hides them', (
    tester,
  ) async {
    await pumpAccount(tester, showDemoProfiles: false);
    expect(find.text('Sign in as Traveler A'), findsNothing);
    expect(find.text('Sign in as Traveler B'), findsNothing);
    expect(find.text('Sign in with email'), findsOneWidget);
  });

  group('password manager save', () {
    // The sheet closes after a success, and its autofill group commits the
    // context exactly once; closing it any other way cancels instead.
    Future<void> pumpForm(WidgetTester tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 1400);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      transport = FakeTransport();
      session = await testSession(transport: transport);
      await tester.pumpWidget(
        TestApp(
          services: testServices(session),
          home: Scaffold(body: TravelerSignIn(session: session)),
        ),
      );
      await tester.pumpAndSettle();
      await openSignIn(tester);
    }

    List<Object?> autofillCommits(WidgetTester tester) => [
      for (final call in tester.testTextInput.log)
        if (call.method == 'TextInput.finishAutofillContext') call.arguments,
    ];

    testWidgets('a successful sign-in commits the autofill context once', (
      tester,
    ) async {
      await pumpForm(tester);
      transport.on(
        'POST',
        '/v1/session/password',
        (_) => sessionJson('traveler_K3J9QX'),
      );
      await tester.enterText(field('Email'), _email);
      await tester.enterText(field('Password'), _password);
      tester.testTextInput.log.clear();
      await tester.tap(find.text('Sign in with email'));
      await tester.pumpAndSettle();

      expect(session.alias, 'traveler_K3J9QX');
      // shouldSave: true, so the platform may offer to save or update.
      expect(autofillCommits(tester), [true]);
      expect(find.text(_password), findsNothing);
    });

    testWidgets('a new account commits the autofill context once', (
      tester,
    ) async {
      await pumpForm(tester);
      transport.on(
        'POST',
        '/v1/travelers',
        (_) => sessionJson('traveler_NEW123'),
      );
      await tester.tap(find.text('Create account').first);
      await tester.pumpAndSettle();
      await tester.enterText(field('Email'), _email);
      await tester.enterText(field('Password'), _password);
      tester.testTextInput.log.clear();
      await tester.tap(
        finders.action('Create account', kind: finders.ActionKind.primary),
      );
      await tester.pumpAndSettle();

      expect(session.alias, 'traveler_NEW123');
      expect(autofillCommits(tester), [true]);
    });

    testWidgets('a rejected or invalid attempt never commits', (tester) async {
      await pumpForm(tester);
      transport.on('POST', '/v1/session/password', (_) {
        throw TravelFailure.fromResponse(401, {
          'error': {
            'code': 'SESSION_UNAVAILABLE',
            'message': 'Check your email and password, then try again.',
          },
        });
      });
      tester.testTextInput.log.clear();
      // Invalid locally: nothing is sent and nothing is committed.
      await tester.tap(find.text('Sign in with email'));
      await tester.pumpAndSettle();
      expect(transport.requests, isEmpty);

      await tester.enterText(field('Email'), _email);
      await tester.enterText(field('Password'), 'not the right one');
      await tester.tap(find.text('Sign in with email'));
      await tester.pumpAndSettle();

      expect(session.alias, isNull);
      expect(transport.requests, isNotEmpty);
      expect(autofillCommits(tester), isEmpty);
    });
  });
}

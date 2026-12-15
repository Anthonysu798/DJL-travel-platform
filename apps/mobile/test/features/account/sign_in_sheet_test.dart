// The sign-in sheet and the invitation block (P6, docs/design/mobile.md 6.2
// and 6.3): how the sheet rises on each platform, the mode it opens in, the
// mode switch, the length meter, the held primary during a Retry-After wait,
// the session-ended notice, and the invitation's own states.
import 'dart:async';

import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/account/presentation/pages/sign_in_page.dart';
import 'package:djl_travel/features/account/presentation/widgets/account_controls.dart';
import 'package:djl_travel/features/account/presentation/widgets/form_sheet_route.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/drivers/sign_in_driver.dart';
import '../../support/fake_transport.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart';
import '../../support/fixtures.dart';

const _email = 'traveler@example.com';
const _password = 'harbour lantern pebble';

/// The outline pill under the primary that switches the mode.
Finder _switchPill(String label) => find.descendant(
  of: find.byType(SignInPage),
  matching: find.widgetWithText(OutlinedButton, label),
);

void main() {
  late FakeTransport transport;
  late TravelerSession session;

  Future<void> pumpInvitation(
    WidgetTester tester, {
    TargetPlatform? platform,
    bool disableAnimations = false,
    VoidCallback? onSignedIn,
    TravelerSession? existing,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    transport = FakeTransport();
    session = existing ?? await testSession(transport: transport);
    await tester.pumpWidget(
      TestApp(
        services: testServices(session),
        platform: platform,
        disableAnimations: disableAnimations,
        home: Scaffold(
          body: ListView(
            children: [
              TravelerSignIn(session: session, onSignedIn: onSignedIn),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  DjlFormSheetRoute<dynamic> sheetRoute(WidgetTester tester) =>
      ModalRoute.of(tester.element(find.byType(SignInPage)))!
          as DjlFormSheetRoute<dynamic>;

  group('presentation', () {
    testWidgets('Android: a full-screen dialog with Close that hides the '
        'screen under it', (tester) async {
      await pumpInvitation(tester);
      await openSignIn(tester);
      final route = sheetRoute(tester);
      expect(route.presentsSheet, isFalse);
      expect(route.fullscreenDialog, isTrue);
      expect(route.opaque, isTrue);
      expect(route.delegatedTransition, isNull);
      expect(route.barrierColor, isNull);
      expect(route.settings.name, '/sign-in');
      expect(find.byKey(signInOpenKey), findsNothing);
      expect(find.byTooltip('Close'), findsOneWidget);
      await closeSignIn(tester);
      expect(find.byType(SignInPage), findsNothing);
      expect(find.byKey(signInOpenKey), findsOneWidget);
    });

    testWidgets('iOS: a large-detent sheet with a grabber and the glass '
        'Close, the screen under it kept', (tester) async {
      await pumpInvitation(tester, platform: TargetPlatform.iOS);
      await openSignIn(tester);
      final route = sheetRoute(tester);
      expect(route.presentsSheet, isTrue);
      expect(route.fullscreenDialog, isFalse);
      expect(route.opaque, isFalse);
      expect(route.delegatedTransition, isNotNull);
      // The invitation stays on stage under the sheet; the driver sees the
      // sheet is up and does nothing.
      expect(find.byKey(signInOpenKey), findsOneWidget);
      await openSignIn(tester);
      expect(find.byType(SignInPage), findsOneWidget);
      expect(find.byType(FrostedCircle), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.constraints ==
                  const BoxConstraints.tightFor(width: 36, height: 5),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(SignInPage), findsNothing);
    });

    testWidgets('iOS: a downward drag on the sheet dismisses it', (
      tester,
    ) async {
      await pumpInvitation(tester, platform: TargetPlatform.iOS);
      await openSignIn(tester);
      final grabber = find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.constraints ==
                const BoxConstraints.tightFor(width: 36, height: 5),
      );
      await tester.timedDrag(
        grabber,
        const Offset(0, 900),
        const Duration(milliseconds: 300),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SignInPage), findsNothing);
    });

    testWidgets('the route opens in the mode it is given', (tester) async {
      await pumpInvitation(tester);
      AppNavigator.push(
        tester.element(find.byType(TravelerSignIn)),
        const SignInRoute(mode: AuthMode.create),
      );
      await tester.pumpAndSettle();
      expect(find.text('Create your account'), findsOneWidget);
      expect(
        find.text('Keep your bookings, receipts and cancellations together.'),
        findsOneWidget,
      );
      expect(
        action('Create account', kind: ActionKind.primary),
        findsOneWidget,
      );
    });

    testWidgets('Android Back closes the sheet with no session', (
      tester,
    ) async {
      await pumpInvitation(tester);
      await openSignIn(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SignInPage), findsNothing);
      expect(session.alias, isNull);
    });
  });

  group('invitation block', () {
    testWidgets('"Create account" opens the sheet in create mode, and a '
        'session opened there runs onSignedIn', (tester) async {
      var signedIn = 0;
      await pumpInvitation(tester, onSignedIn: () => signedIn++);
      await openSignIn(tester, createAccount: true);
      expect(find.text('Create your account'), findsOneWidget);
      expect(find.text('Sign in as Traveler A'), findsNothing);
      transport.on(
        'POST',
        '/v1/travelers',
        (_) => sessionJson('traveler_NEW123'),
      );
      await tester.enterText(field('Email'), _email);
      await tester.enterText(field('Password'), _password);
      await tester.tap(action('Create account', kind: ActionKind.primary));
      await tester.pumpAndSettle();
      expect(session.alias, 'traveler_NEW123');
      expect(signedIn, 1);
      expect(find.byType(SignInPage), findsNothing);
    });

    testWidgets('closing the sheet does not run onSignedIn', (tester) async {
      var signedIn = 0;
      await pumpInvitation(tester, onSignedIn: () => signedIn++);
      await openSignIn(tester);
      await closeSignIn(tester);
      expect(signedIn, 0);
    });

    testWidgets('while the stored session is read it is a skeleton with the '
        'hidden "Restoring session" status', (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final restoring = TravelerSession(
        TravelApi(
          origin: Uri.parse('http://127.0.0.1:4300'),
          transport: FakeTransport().call,
        ),
      );
      await pumpInvitation(tester, existing: restoring);
      expect(find.bySemanticsLabel('Restoring session'), findsOneWidget);
      expect(find.byKey(signInOpenKey), findsNothing);
      await tester.runAsync(restoring.restore);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Restoring session'), findsNothing);
      expect(find.byKey(signInOpenKey), findsOneWidget);
    });

    testWidgets('a secure-storage problem shows as the system card above the '
        'invitation, with no Retry', (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final broken = TravelerSession(
        TravelApi(
          origin: Uri.parse('http://127.0.0.1:4300'),
          transport: FakeTransport().call,
        ),
        storage: const _BrokenStorage(),
      );
      await broken.restore();
      expect(broken.error, 'Secure account storage is unavailable.');
      await pumpInvitation(tester, existing: broken);
      expect(find.byType(SystemErrorCard), findsOneWidget);
      expect(
        find.text('Secure account storage is unavailable.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsNothing);
      expect(find.byKey(signInOpenKey), findsOneWidget);
      expect(TravelerSignIn.standingError(broken), broken.error);
    });

    testWidgets('a failed sign-in is the sheet\'s error, never a standing '
        'notice on the screen under it', (tester) async {
      await pumpInvitation(tester, platform: TargetPlatform.iOS);
      transport.on('POST', '/v1/session/password', (_) {
        throw TravelFailure.fromResponse(401, {
          'error': {
            'code': 'SESSION_UNAVAILABLE',
            'message': 'Check your email and password, then try again.',
          },
        });
      });
      await openSignIn(tester);
      await tester.enterText(field('Email'), _email);
      await tester.enterText(field('Password'), 'not the right one');
      await tester.tap(signInPrimary());
      await tester.pumpAndSettle();
      expect(
        find.text('Check your email and password, then try again.'),
        findsOneWidget,
      );
      expect(TravelerSignIn.standingError(session), isNull);
      expect(find.byType(SystemErrorCard), findsNothing);
    });
  });

  group('the form', () {
    testWidgets('the switch pill under the primary changes the mode; '
        'switching clears the errors shown', (tester) async {
      await pumpInvitation(tester);
      await openSignIn(tester);
      await tester.tap(signInPrimary());
      await tester.pumpAndSettle();
      expect(find.text('Enter your password.'), findsOneWidget);
      expect(find.byType(SegmentSwitch), findsNothing);
      await tester.ensureVisible(_switchPill('Create account'));
      await tester.tap(_switchPill('Create account'));
      await tester.pumpAndSettle();
      expect(find.text('Enter your password.'), findsNothing);
      expect(find.text('Create your account'), findsOneWidget);
      expect(_switchPill('Create account'), findsNothing);
      await tester.ensureVisible(_switchPill('Sign in'));
      await tester.tap(_switchPill('Sign in'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(SignInPage),
          matching: find.text('Create your account'),
        ),
        findsNothing,
      );
      expect(signInPrimary(), findsOneWidget);
    });

    testWidgets('the password visibility button shows and hides the '
        'password', (tester) async {
      await pumpInvitation(tester);
      await openSignIn(tester);
      TextField password() => tester.widget<TextField>(field('Password'));
      expect(password().obscureText, isTrue);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(password().obscureText, isFalse);
      await tester.tap(find.byTooltip('Hide password'));
      await tester.pump();
      expect(password().obscureText, isTrue);
    });

    testWidgets('the autofill hints follow the mode', (tester) async {
      await pumpInvitation(tester);
      await openSignIn(tester);
      List<String>? hints(String label) =>
          tester.widget<TextField>(field(label)).autofillHints?.toList();
      expect(hints('Email'), [AutofillHints.username]);
      expect(hints('Password'), [AutofillHints.password]);
      await tester.tap(find.text('Create account').first);
      await tester.pumpAndSettle();
      expect(hints('Email'), [AutofillHints.email]);
      expect(hints('Password'), [AutofillHints.newPassword]);
    });

    testWidgets('create mode adds a 15-segment meter that fills as the '
        'password grows and says nothing', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpInvitation(tester);
      await openSignIn(tester, createAccount: true);
      final meter = find.byType(PasswordLengthMeter);
      expect(meter, findsOneWidget);
      expect(tester.widget<PasswordLengthMeter>(meter).segments, 15);
      expect(tester.widget<PasswordLengthMeter>(meter).length, 0);
      await tester.enterText(field('Password'), 'pebble');
      await tester.pump();
      expect(tester.widget<PasswordLengthMeter>(meter).length, 6);
      expect(
        find.descendant(of: meter, matching: find.byType(ExcludeSemantics)),
        findsWidgets,
      );
      expect(find.bySemanticsLabel(RegExp('meter')), findsNothing);
      Color colorOf(int index) =>
          (tester
                      .widget<AnimatedContainer>(
                        find.byKey(ValueKey('meter-$index')),
                      )
                      .decoration!
                  as BoxDecoration)
              .color!;
      expect(colorOf(5), DjlColor.ink);
      expect(colorOf(6), isNot(DjlColor.ink));
      // Sign-in mode has no meter.
      await tester.ensureVisible(_switchPill('Sign in'));
      await tester.tap(_switchPill('Sign in'));
      await tester.pumpAndSettle();
      expect(meter, findsNothing);
      semantics.dispose();
    });

    testWidgets('under reduced motion the meter is static', (tester) async {
      await pumpInvitation(tester, disableAnimations: true);
      await openSignIn(tester, createAccount: true);
      final segment = tester.widget<AnimatedContainer>(
        find.byKey(const ValueKey('meter-0')),
      );
      expect(segment.duration, Duration.zero);
    });

    testWidgets('a Retry-After wait drains inside the held primary, which '
        'comes back when the wait ends', (tester) async {
      await pumpInvitation(tester);
      transport.on('POST', '/v1/session/password', (_) {
        throw TravelFailure.fromResponse(429, {
          'error': {'code': 'RATE_LIMITED', 'message': 'x'},
        }, retryAfter: '10');
      });
      await openSignIn(tester);
      await tester.enterText(field('Email'), _email);
      await tester.enterText(field('Password'), _password);
      await tester.tap(signInPrimary());
      await tester.pumpAndSettle();
      expect(find.text('Too many attempts.'), findsOneWidget);
      expect(find.text('Try again in 10 seconds.'), findsOneWidget);
      final drain = find.byKey(const ValueKey('retry-drain'));
      expect(drain, findsOneWidget);
      expect(tester.widget<AnimatedFractionallySizedBox>(drain).widthFactor, 1);
      await tester.pump(const Duration(seconds: 5));
      expect(
        tester.widget<AnimatedFractionallySizedBox>(drain).widthFactor,
        closeTo(.5, .01),
      );
      expect(tester.widget<FilledButton>(signInPrimary()).onPressed, isNull);
      await tester.pump(const Duration(seconds: 5));
      expect(drain, findsNothing);
      expect(tester.widget<FilledButton>(signInPrimary()).onPressed, isNotNull);
    });

    testWidgets('while signing in the primary keeps its place with progress '
        'inside, and the fields and the switch pill are held', (tester) async {
      await pumpInvitation(tester);
      transport.on(
        'POST',
        '/v1/session/password',
        (_) => pending<Map<String, dynamic>>(),
      );
      await openSignIn(tester);
      await tester.enterText(field('Email'), _email);
      await tester.enterText(field('Password'), _password);
      await tester.tap(signInPrimary());
      await tester.pump();
      expect(find.text('Signing in'), findsOneWidget);
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('Signing in'),
            matching: find.byType(FilledButton),
          ),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(field('Email')).enabled, isFalse);
      final pills = tester.widgetList<DjlPill>(
        find.ancestor(
          of: find.textContaining('Sign in as Traveler'),
          matching: find.byType(DjlPill),
        ),
      );
      expect(pills.every((pill) => pill.onPressed == null), isTrue);
      expect(
        tester.widget<OutlinedButton>(_switchPill('Create account')).onPressed,
        isNull,
      );
      expect(session.changing, isTrue);
    });

    testWidgets('a test traveler opens a session and closes the sheet', (
      tester,
    ) async {
      var signedIn = 0;
      await pumpInvitation(tester, onSignedIn: () => signedIn++);
      transport.on('POST', '/v1/session', (_) => sessionJson('traveler_B'));
      await openSignIn(tester);
      await tester.ensureVisible(find.text('Sign in as Traveler B'));
      await tester.tap(find.text('Sign in as Traveler B'));
      await tester.pumpAndSettle();
      expect(session.alias, 'traveler_B');
      expect(signedIn, 1);
      expect(find.byType(SignInPage), findsNothing);
    });
  });

  group('review: the wait outlives the sheet (mobile.md 8.14)', () {
    void refuseWith(String retryAfter) => transport.on(
      'POST',
      '/v1/session/password',
      (_) => throw TravelFailure.fromResponse(429, {
        'error': {
          'code': 'TOO_MANY_ATTEMPTS',
          'message': 'Too many attempts. Wait 15 minutes, then try again.',
        },
      }, retryAfter: retryAfter),
    );

    Future<void> submit(WidgetTester tester) async {
      await tester.enterText(field('Email'), _email);
      await tester.enterText(field('Password'), _password);
      await tester.tap(signInPrimary());
      await tester.pumpAndSettle();
    }

    testWidgets('closed and opened again during a Retry-After wait, the '
        'primary is still held with the countdown, then comes back', (
      tester,
    ) async {
      await pumpInvitation(tester);
      refuseWith('30');
      await openSignIn(tester);
      await submit(tester);
      expect(find.text('Try again in 30 seconds.'), findsOneWidget);
      await closeSignIn(tester);
      expect(find.byType(SignInPage), findsNothing);

      await openSignIn(tester);
      expect(tester.widget<FilledButton>(signInPrimary()).onPressed, isNull);
      expect(find.textContaining('Try again in'), findsOneWidget);
      expect(find.byKey(const ValueKey('retry-drain')), findsOneWidget);
      final requests = transport.requests.length;
      await tester.enterText(field('Email'), _email);
      await tester.enterText(field('Password'), _password);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      // Return in the password field is held too: nothing is sent.
      expect(transport.requests, hasLength(requests));

      await tester.pump(const Duration(seconds: 31));
      expect(find.textContaining('Try again in'), findsNothing);
      expect(tester.widget<FilledButton>(signInPrimary()).onPressed, isNotNull);
    });

    testWidgets('a wait that has passed while the sheet was closed holds '
        'nothing', (tester) async {
      await pumpInvitation(tester);
      refuseWith('1');
      await openSignIn(tester);
      await submit(tester);
      expect(find.text('Try again in 1 second.'), findsOneWidget);
      await closeSignIn(tester);
      // The wall clock moves on while no sheet is up.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1100)),
      );
      await openSignIn(tester);
      expect(find.textContaining('Try again in'), findsNothing);
      expect(tester.widget<FilledButton>(signInPrimary()).onPressed, isNotNull);
    });

    testWidgets('a Retry-After that answers after the sheet was closed '
        'still holds the next sheet', (tester) async {
      await pumpInvitation(tester);
      final answer = Completer<Map<String, dynamic>>();
      transport.on('POST', '/v1/session/password', (_) => answer.future);
      await openSignIn(tester);
      await tester.enterText(field('Email'), _email);
      await tester.enterText(field('Password'), _password);
      await tester.tap(signInPrimary());
      await tester.pump();
      await closeSignIn(tester);
      answer.completeError(
        TravelFailure.fromResponse(429, {
          'error': {'code': 'RATE_LIMITED', 'message': 'x'},
        }, retryAfter: '20'),
      );
      await tester.pumpAndSettle();
      expect(session.alias, isNull);

      await openSignIn(tester);
      expect(tester.widget<FilledButton>(signInPrimary()).onPressed, isNull);
      expect(find.textContaining('Try again in'), findsOneWidget);
      await tester.pump(const Duration(seconds: 21));
      expect(tester.widget<FilledButton>(signInPrimary()).onPressed, isNotNull);
    });
  });

  group('review: autofill and reduced motion', () {
    testWidgets('closing the sheet after a rejected attempt cancels the '
        'autofill context: a refused password is never offered for saving', (
      tester,
    ) async {
      await pumpInvitation(tester);
      transport.on('POST', '/v1/session/password', (_) {
        throw TravelFailure.fromResponse(401, {
          'error': {
            'code': 'SESSION_UNAVAILABLE',
            'message': 'Check your email and password, then try again.',
          },
        });
      });
      await openSignIn(tester);
      await tester.enterText(field('Email'), _email);
      await tester.enterText(field('Password'), 'not the right one');
      await tester.tap(signInPrimary());
      await tester.pumpAndSettle();
      expect(session.alias, isNull);
      tester.testTextInput.log.clear();
      await closeSignIn(tester);
      expect(
        [
          for (final call in tester.testTextInput.log)
            if (call.method == 'TextInput.finishAutofillContext')
              call.arguments,
        ],
        [false],
      );
    });

    testWidgets('under reduced motion the Retry-After drain steps without '
        'easing', (tester) async {
      await pumpInvitation(tester, disableAnimations: true);
      transport.on('POST', '/v1/session/password', (_) {
        throw TravelFailure.fromResponse(429, {
          'error': {'code': 'RATE_LIMITED', 'message': 'x'},
        }, retryAfter: '10');
      });
      await openSignIn(tester);
      await tester.enterText(field('Email'), _email);
      await tester.enterText(field('Password'), _password);
      await tester.tap(signInPrimary());
      await tester.pumpAndSettle();
      final drain = find.byKey(const ValueKey('retry-drain'));
      expect(
        tester.widget<AnimatedFractionallySizedBox>(drain).duration,
        Duration.zero,
      );
      await tester.pump(const Duration(seconds: 10));
    });
  });

  group('review: semantics', () {
    testWidgets('the sheet\'s route name is its title alone, in each mode '
        '(mobile.md 3.5)', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpInvitation(tester);
      await openSignIn(tester);
      final title = find.descendant(
        of: find.byType(SignInPage),
        matching: find.text('Sign in'),
      );
      expect(
        tester.getSemantics(title.first),
        matchesSemantics(label: 'Sign in', isHeader: true, namesRoute: true),
      );
      // A node of its own, not the heading of the whole form.
      expect(tester.getSemantics(title.first).childrenCount, 0);
      // The lead and the test travelers' lines are read as themselves, not
      // as part of the heading.
      expect(
        tester.getSemantics(find.text(signInLead)),
        matchesSemantics(label: signInLead),
      );
      expect(
        tester.getSemantics(find.text('or use a test traveler')),
        matchesSemantics(label: 'or use a test traveler'),
      );
      await tester.tap(find.text('Create account').first);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.text('Create your account')),
        matchesSemantics(
          label: 'Create your account',
          isHeader: true,
          namesRoute: true,
        ),
      );
      expect(
        tester.getSemantics(find.text('Create your account')).childrenCount,
        0,
      );
      // The create-mode helper stays with the password, not the heading.
      final helper = find.textContaining('A short phrase of unrelated words');
      expect(tester.getSemantics(helper), containsSemantics(isHeader: false));
      semantics.dispose();
    });

    testWidgets('a screen reader reaches the password visibility button '
        'as its own button after the field, and it toggles', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpInvitation(tester);
      await openSignIn(tester);
      TextField password() => tester.widget<TextField>(field('Password'));
      SemanticsNode toggle(String label) =>
          tester.getSemantics(find.byTooltip(label));

      // The field is a text field only, not also a button.
      expect(
        tester.getSemantics(field('Password')),
        containsSemantics(
          label: 'Password',
          isTextField: true,
          isButton: false,
        ),
      );
      final show = toggle('Show password');
      expect(show.isMergedIntoParent, isFalse);
      expect(show, containsSemantics(tooltip: 'Show password', isButton: true));
      // Inside the field's box, at its trailing end.
      final fieldBox = tester.getRect(field('Password'));
      final buttonBox = tester.getRect(
        find.ancestor(
          of: find.byTooltip('Show password'),
          matching: find.byType(IconButton),
        ),
      );
      expect(fieldBox.contains(buttonBox.center), isTrue);
      expect(buttonBox.right, lessThanOrEqualTo(fieldBox.right));

      show.owner!.performAction(show.id, SemanticsAction.tap);
      await tester.pump();
      expect(password().obscureText, isFalse);
      final hide = toggle('Hide password');
      hide.owner!.performAction(hide.id, SemanticsAction.tap);
      await tester.pump();
      expect(password().obscureText, isTrue);
      semantics.dispose();
    });

    for (final (platform, side) in [
      (TargetPlatform.android, 48.0),
      (TargetPlatform.iOS, 44.0),
    ]) {
      testWidgets('$platform: the password visibility button is at least a '
          '$side point target', (tester) async {
        await pumpInvitation(tester, platform: platform);
        await openSignIn(tester);
        final button = find.ancestor(
          of: find.byTooltip('Show password'),
          matching: find.byType(IconButton),
        );
        final size = tester.getSize(button);
        expect(size.width, greaterThanOrEqualTo(side));
        expect(size.height, greaterThanOrEqualTo(side));
      });
    }
  });

  group('keyboard, contrast and stacking', () {
    testWidgets('Return moves from email to password and submits from '
        'password', (tester) async {
      await pumpInvitation(tester);
      transport.on(
        'POST',
        '/v1/session/password',
        (_) => sessionJson('traveler_K3J9QX'),
      );
      await openSignIn(tester);
      await tester.enterText(field('Email'), _email);
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pump();
      expect(
        tester.widget<TextField>(field('Password')).focusNode!.hasFocus,
        isTrue,
      );
      await tester.enterText(field('Password'), _password);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(session.alias, 'traveler_K3J9QX');
      expect(find.byType(SignInPage), findsNothing);
    });

    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      testWidgets('$platform: a screen opened over the sheet stacks above it '
          'and Back returns to the sheet', (tester) async {
        await pumpInvitation(tester, platform: platform);
        await openSignIn(tester);
        final sheet = sheetRoute(tester);
        Navigator.of(tester.element(find.byType(SignInPage))).push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Above the sheet')),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Above the sheet'), findsOneWidget);
        // Android's full-screen dialog animates out under a page as a page
        // does; the iOS sheet steps back only under another sheet.
        expect(
          sheet.canTransitionTo(
            MaterialPageRoute<void>(builder: (_) => const SizedBox()),
          ),
          platform == TargetPlatform.android,
        );
        expect(
          sheet.canTransitionTo(
            MaterialPageRoute<void>(
              builder: (_) => const SizedBox(),
              fullscreenDialog: true,
            ),
          ),
          isFalse,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Above the sheet'), findsNothing);
        expect(find.byType(SignInPage), findsOneWidget);
      });
    }
  });

  group('R13 sign in B: join below', () {
    double gap(WidgetTester tester, Finder above, Finder below) =>
        tester.getRect(below).top - tester.getRect(above).bottom;

    Finder inSheet(Finder finder) =>
        find.descendant(of: find.byType(SignInPage), matching: finder);

    // The form's one scrolling column holds it: nothing is pinned under it.
    Finder scrolling(Finder finder) =>
        find.ancestor(of: finder, matching: find.byType(ListView));

    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      testWidgets('$platform sign-in mode: the primary sits under the '
          'password in the one scrolling column, then the outline '
          '"Create account" and the test travelers', (tester) async {
        await pumpInvitation(tester, platform: platform);
        await openSignIn(tester);
        expect(find.byType(SegmentSwitch), findsNothing);
        final primary = signInPrimary();
        // Scrolls with the form: nothing is pinned under the column.
        expect(scrolling(primary), findsOneWidget);
        expect(scrolling(_switchPill('Create account')), findsOneWidget);
        expect(gap(tester, field('Password'), primary), DjlSpace.lg);
        expect(inSheet(find.byType(Hairline)), findsNothing);
        expect(
          gap(tester, primary, _switchPill('Create account')),
          DjlSpace.sm,
        );
        // The test travelers sit in a quiet Desk block, no dashed outline.
        final travelers = find.ancestor(
          of: find.text('or use a test traveler'),
          matching: find.byType(DecoratedBox),
        );
        expect(
          gap(tester, _switchPill('Create account'), travelers.first),
          DjlSpace.xl,
        );
        // The switch is the app's outline pill at the primary's height.
        final pill = tester.widget<DjlPill>(
          find.ancestor(
            of: _switchPill('Create account'),
            matching: find.byType(DjlPill),
          ),
        );
        expect(pill.tone, PillTone.outline);
        expect(pill.large, isFalse);
        expect(pill.expand, isTrue);
        expect(
          tester.getSize(_switchPill('Create account')).width,
          tester.getSize(primary).width,
        );
      });
    }

    testWidgets('create mode: the primary sits under the meter, then a '
        'outline "Sign in"; no test travelers', (tester) async {
      await pumpInvitation(tester);
      await openSignIn(tester, createAccount: true);
      final primary = signInPrimary(createAccount: true);
      expect(primary, findsOneWidget);
      expect(scrolling(primary), findsOneWidget);
      expect(
        gap(tester, find.byType(PasswordLengthMeter), primary),
        DjlSpace.lg,
      );
      expect(gap(tester, primary, _switchPill('Sign in')), DjlSpace.sm);
      expect(find.text('or use a test traveler'), findsNothing);
      expect(_switchPill('Create account'), findsNothing);
    });

    testWidgets('a screen reader reads title, lead, fields, primary, switch, '
        'then the test travelers, in each mode', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpInvitation(tester);
      await openSignIn(tester);
      List<String> order() {
        final labels = <String>[];
        void visit(SemanticsNode node) {
          for (final child in node.debugListChildrenInOrder(
            DebugSemanticsDumpOrder.traversalOrder,
          )) {
            labels.add(child.label);
            visit(child);
          }
        }

        var root = tester.getSemantics(find.byType(SignInPage));
        while (root.parent != null) {
          root = root.parent!;
        }
        visit(root);
        return labels;
      }

      var read = order();
      int at(String label) => read.indexWhere((l) => l == label);
      final signIn = [
        'Sign in',
        signInLead,
        'Email',
        'Password',
        'Sign in with email',
        'Create account',
        'or use a test traveler',
        'Sign in as Traveler A',
      ];
      for (final label in signIn) {
        expect(at(label), isNonNegative, reason: label);
      }
      for (var i = 1; i < signIn.length; i++) {
        expect(
          at(signIn[i]),
          greaterThan(at(signIn[i - 1])),
          reason: '${signIn[i - 1]} before ${signIn[i]}',
        );
      }
      await tester.ensureVisible(_switchPill('Create account'));
      await tester.tap(_switchPill('Create account'));
      await tester.pumpAndSettle();
      read = order();
      final create = [
        'Create your account',
        createAccountLead,
        'Email',
        'Password',
        'Create account',
        'Sign in',
      ];
      // "Sign in" is the switch pill's label now, after the primary.
      final title = read.indexOf('Create your account');
      var last = title;
      for (final label in create.skip(1)) {
        final index = read.indexOf(label, last + 1);
        expect(index, greaterThan(last), reason: label);
        last = index;
      }
      expect(read.contains('or use a test traveler'), isFalse);
      semantics.dispose();
    });

    testWidgets('the switch pill keeps keyboard focus when it changes the '
        'mode', (tester) async {
      await pumpInvitation(tester);
      await openSignIn(tester);
      await tester.ensureVisible(_switchPill('Create account'));
      Focus.of(
        tester.element(
          find.descendant(
            of: _switchPill('Create account'),
            matching: find.text('Create account'),
          ),
        ),
      ).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Create your account'), findsOneWidget);
      final node = Focus.of(
        tester.element(
          find.descendant(
            of: _switchPill('Sign in'),
            matching: find.text('Sign in'),
          ),
        ),
      );
      expect(node.hasPrimaryFocus, isTrue);
    });

    for (final (name, scale) in [('200%', 2.0), ('AX5', 3.12)]) {
      testWidgets('iOS $name with the keyboard up, a form error and a '
          'Retry-After wait: nothing overflows and the primary is reached by '
          'scrolling the one column', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        transport = FakeTransport();
        session = await testSession(transport: transport);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(402, 874);
        tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
        tester.view.viewPadding = const FakeViewPadding(top: 62, bottom: 34);
        addTearDown(tester.view.reset);
        transport.on('POST', '/v1/session/password', (_) {
          throw TravelFailure.fromResponse(429, {
            'error': {
              'code': 'TOO_MANY_ATTEMPTS',
              'message': 'Too many attempts. Wait 15 minutes, then try again.',
            },
          }, retryAfter: '30');
        });
        await tester.pumpWidget(
          TestApp(
            services: testServices(session),
            platform: TargetPlatform.iOS,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => showSignIn(context),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.enterText(field('Email'), _email);
        await tester.enterText(field('Password'), _password);
        // The keyboard rises.
        tester.view.viewInsets = const FakeViewPadding(bottom: 336);
        await tester.pumpAndSettle();
        await tester.ensureVisible(signInPrimary());
        await tester.pumpAndSettle();
        await tester.tap(signInPrimary());
        // Not settled: the drain inside the held primary runs for the whole
        // wait.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Try again in'), findsOneWidget);
        // Still reachable with the error and the wait above and under it.
        await tester.ensureVisible(signInPrimary());
        await tester.pump(const Duration(milliseconds: 500));
        final visible = tester.getRect(signInPrimary());
        expect(visible.bottom, lessThanOrEqualTo(874 - 336));
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 31));
      });
    }
  });

  group('session ended (PM decision 15)', () {
    Future<void> endSession(WidgetTester tester) async {
      transport
        ..on('POST', '/v1/session', (_) => sessionJson('traveler_A'))
        ..on(
          'GET',
          '/v1/trips',
          (_) => throw const TravelFailure('unauthorized', status: 401),
        );
      await session.signIn('traveler_A');
      await expectLater(
        session.api.client.trips(),
        throwsA(isA<TravelFailure>()),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the invitation and the sheet both give the reason, the '
        'sheet as a neutral card, not as the form\'s error', (tester) async {
      await pumpInvitation(tester);
      await endSession(tester);
      expect(session.ended, isTrue);
      expect(find.text(TravelerSession.endedMessage), findsOneWidget);
      await openSignIn(tester);
      expect(find.text(TravelerSession.endedMessage), findsOneWidget);
      expect(
        find.ancestor(
          of: find.text(TravelerSession.endedMessage),
          matching: find.byType(StatusCard),
        ),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.text(TravelerSession.endedMessage),
          matching: find.byType(InlineNotice),
        ),
        findsNothing,
      );
    });

    testWidgets('on iOS the reason is announced when the sheet rises', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await pumpInvitation(tester, platform: TargetPlatform.iOS);
        await endSession(tester);
        tester.takeAnnouncements();
        await openSignIn(tester);
        expect(
          tester.takeAnnouncements().map((a) => a.message),
          contains(TravelerSession.endedMessage),
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}

/// Secure storage that refuses every read, as a locked keychain does.
class _BrokenStorage extends FlutterSecureStorage {
  const _BrokenStorage();

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => throw PlatformException(code: 'unavailable');
}

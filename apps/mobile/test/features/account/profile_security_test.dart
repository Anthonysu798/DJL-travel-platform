// Profile > Security: the biometric lock row and two-factor authentication
// with an authenticator app (begin, confirm, disable), the demo-traveler
// explanation, and the failure sentences.
import 'dart:async';

import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/account/presentation/pages/profile_editor.dart';
import 'package:djl_travel/features/account/presentation/pages/profile_security.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../support/fake_transport.dart';
import '../../support/fakes.dart';

const _authChannel = MethodChannel('plugins.flutter.io/local_auth');
const _path = '/v1/account/authenticator';

void main() {
  late FakeTransport transport;
  late TravelerSession session;
  late LocalProfile profile;

  /// Answers the device's biometric prompt with [answer], or throws a
  /// PlatformException when [answer] is null (no biometrics set up).
  void biometrics(bool? answer) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_authChannel, (call) async {
          if (call.method != 'authenticate') return null;
          if (answer == null) throw PlatformException(code: 'NotEnrolled');
          return answer;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_authChannel, null),
    );
  }

  Future<void> pump(
    WidgetTester tester, {
    String signedInAs = 'traveler_K3J9QX',
    Object? Function()? status,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    transport = FakeTransport();
    session = await testSession(transport: transport, signedInAs: signedInAs);
    if (status != null) transport.on('GET', _path, (_) => status());
    profile = LocalProfile(session);
    await tester.pumpWidget(
      TestApp(services: testServices(session), home: ProfileSecurity(profile)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapButton(WidgetTester tester, String label) async {
    final button = find.widgetWithText(FilledButton, label);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  group('two-factor authentication', () {
    testWidgets('off: asks for the current password and begins setup '
        'without a code', (tester) async {
      await pump(tester, status: () => {'enabled': false});
      expect(
        find.textContaining('Use an authenticator app to protect email'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextField, 'Current password'), findsOne);
      expect(find.widgetWithText(TextField, '6-digit code'), findsNothing);

      transport.on(
        'POST',
        _path,
        (_) => {'enabled': false, 'secret': 'JBSWY3DPEHPK3PXP'},
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Current password'),
        'synthetic-password',
      );
      await tapButton(tester, 'Set up authenticator');

      final begin = transport.requests.last;
      expect(begin.body, {'action': 'begin', 'password': 'synthetic-password'});
      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.text('JBSWY3DPEHPK3PXP'), findsOneWidget);
      expect(
        find.textContaining('Scan this QR code or enter the key'),
        findsOneWidget,
      );
      // The password field gives way to the code once the key is shown.
      expect(find.widgetWithText(TextField, 'Current password'), findsNothing);
      expect(find.widgetWithText(TextField, '6-digit code'), findsOne);
    });

    testWidgets('confirm sends only the code, keeps six digits, and says '
        'it is enabled', (tester) async {
      await pump(
        tester,
        status: () => {'enabled': false, 'secret': 'JBSWY3DPEHPK3PXP'},
      );
      final code = find.widgetWithText(TextField, '6-digit code');
      await tester.enterText(code, '12a34567');
      expect(tester.widget<TextField>(code).controller!.text, '123456');

      transport.on('POST', _path, (_) => {'enabled': true});
      await tapButton(tester, 'Verify and turn on');

      expect(transport.requests.last.body, {
        'action': 'confirm',
        'code': '123456',
      });
      expect(
        find.text('Enabled. Use a fresh code at your next sign-in.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('On. Enter your password and a fresh'),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'Turn off'), findsOneWidget);
    });

    testWidgets('on: Turn off sends the password and the code and says it '
        'is off', (tester) async {
      await pump(tester, status: () => {'enabled': true});
      await tester.enterText(
        find.widgetWithText(TextField, 'Current password'),
        'synthetic-password',
      );
      await tester.enterText(
        find.widgetWithText(TextField, '6-digit code'),
        '654321',
      );
      transport.on('POST', _path, (_) => {'enabled': false});
      await tapButton(tester, 'Turn off');

      expect(transport.requests.last.body, {
        'action': 'disable',
        'password': 'synthetic-password',
        'code': '654321',
      });
      expect(find.text('Two-factor authentication is off.'), findsOneWidget);
      // The fields are cleared after the change.
      final password = find.widgetWithText(TextField, 'Current password');
      expect(tester.widget<TextField>(password).controller!.text, isEmpty);
    });

    testWidgets('a refused change keeps the step and says what to check', (
      tester,
    ) async {
      await pump(tester, status: () => {'enabled': true});
      transport.on('POST', _path, (_) => throw StateError('refused'));
      await tapButton(tester, 'Turn off');

      final sentence =
          'Check your password and use a new code. If setup expired, '
          'reopen this screen.';
      expect(find.text(sentence), findsOneWidget);
      final style = tester.widget<Text>(find.text(sentence)).style!;
      final context = tester.element(find.text(sentence));
      expect(style.color, Theme.of(context).colorScheme.error);
      expect(find.widgetWithText(FilledButton, 'Turn off'), findsOneWidget);
    });

    testWidgets('a status that does not load offers Retry, and Retry loads '
        'it', (tester) async {
      var fail = true;
      await pump(
        tester,
        status: () => fail ? throw StateError('down') : {'enabled': false},
      );
      expect(find.text('Could not load security settings.'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);

      fail = false;
      await tapButton(tester, 'Retry');
      expect(find.text('Could not load security settings.'), findsNothing);
      expect(
        find.widgetWithText(FilledButton, 'Set up authenticator'),
        findsOneWidget,
      );
    });

    testWidgets('while a request is in flight the button reads Checking… '
        'and ignores taps', (tester) async {
      final pending = Completer<Map<String, dynamic>>();
      await pump(tester, status: () => {'enabled': true});
      var posts = 0;
      transport.on('POST', _path, (_) {
        posts++;
        return pending.future;
      });
      final button = find.widgetWithText(FilledButton, 'Turn off');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();

      final checking = find.widgetWithText(FilledButton, 'Checking…');
      expect(checking, findsOneWidget);
      expect(tester.widget<FilledButton>(checking).onPressed, isNull);
      expect(posts, 1);

      pending.complete({'enabled': false});
      await tester.pumpAndSettle();
      expect(find.text('Two-factor authentication is off.'), findsOneWidget);
    });

    testWidgets('a test traveler is told to use an email account, and no '
        'status is requested', (tester) async {
      await pump(tester, signedInAs: 'traveler_A');
      expect(
        find.textContaining('Test travelers use passwordless demo access.'),
        findsOneWidget,
      );
      expect(find.byType(FilledButton), findsNothing);
      expect(transport.requests.where((r) => r.uri.path == _path), isEmpty);
    });
  });

  group('biometric lock', () {
    testWidgets('verified biometrics turn the lock on, then off, and save '
        'it on the device', (tester) async {
      biometrics(true);
      await pump(tester, status: () => {'enabled': false});
      expect(find.text('Off'), findsOneWidget);

      await tester.tap(find.text('Biometric lock'));
      await tester.pumpAndSettle();
      expect(find.text('On'), findsOneWidget);
      expect(profile.locked, isTrue);
      final stored = await session.storage.read(key: profile.key);
      expect(stored, contains('"lock":"yes"'));

      await tester.tap(find.text('Biometric lock'));
      await tester.pumpAndSettle();
      expect(find.text('Off'), findsOneWidget);
      expect(profile.locked, isFalse);
    });

    testWidgets('a declined prompt changes nothing', (tester) async {
      biometrics(false);
      await pump(tester, status: () => {'enabled': false});
      await tester.tap(find.text('Biometric lock'));
      await tester.pumpAndSettle();
      expect(find.text('Off'), findsOneWidget);
      expect(profile.locked, isFalse);
    });

    testWidgets('without biometrics set up the device settings are named', (
      tester,
    ) async {
      biometrics(null);
      await pump(tester, status: () => {'enabled': false});
      await tester.tap(find.text('Biometric lock'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Set up Face ID or fingerprint unlock in device settings first.',
        ),
        findsOneWidget,
      );
      expect(profile.locked, isFalse);
    });

    testWidgets('a save that fails after a new sign-in says so', (
      tester,
    ) async {
      biometrics(true);
      await pump(tester, status: () => {'enabled': false});
      // Another sign-in replaces the session generation, so the profile no
      // longer belongs to the current traveler and refuses the write.
      transport.on('DELETE', '/v1/session', (_) => <String, dynamic>{});
      await session.signOut();
      await tester.tap(find.text('Biometric lock'));
      await tester.pumpAndSettle();
      expect(find.text('Could not save biometric settings.'), findsOneWidget);
    });
  });
}

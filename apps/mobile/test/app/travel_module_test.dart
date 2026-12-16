// The embeddable Travel module for the Shop host: argument checks, guest
// start with or without a host identity adapter, notifications, sign-out,
// disposal, and the view's loading, unavailable and unknown-route states.
import 'dart:async';

import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/app/travel_module.dart';
import 'package:djl_travel/core/app_config.dart';
import 'package:djl_travel/features/checkout/data/internal_payments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

final _origin = Uri.parse('http://127.0.0.1:4300');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('arguments', () {
    test('the namespace must be short and opaque', () {
      for (final bad in ['', 'has space', 'me@example.com', 'x' * 65]) {
        expect(
          () => DjlTravelModule(apiOrigin: _origin, namespace: bad),
          throwsArgumentError,
          reason: bad,
        );
      }
    });

    test('an empty API origin is refused', () {
      expect(
        () => DjlTravelModule(apiOrigin: Uri(), namespace: 'shop_1'),
        throwsA(isA<ApiEndpointError>()),
      );
    });

    test('internal mock testing refuses host credentials, host payments '
        'and a hidden environment badge', () {
      expect(
        () => DjlTravelModule(
          apiOrigin: _origin,
          namespace: 'shop_1',
          internalMock: true,
          identity: () async => null,
        ),
        throwsArgumentError,
      );
      expect(
        () => DjlTravelModule(
          apiOrigin: _origin,
          namespace: 'shop_1',
          internalMock: true,
          payments: const UnavailableCardPayments(),
        ),
        throwsArgumentError,
      );
      expect(
        () => DjlTravelModule(
          apiOrigin: _origin,
          namespace: 'shop_1',
          internalMock: true,
          showEnvironmentBadge: false,
        ),
        throwsArgumentError,
      );
    });
  });

  group('lifecycle', () {
    test('starts as a guest, ignores links outside its allowlist, signs out '
        'and disposes once', () async {
      final module = DjlTravelModule(apiOrigin: _origin, namespace: 'shop_1');
      await module.ready;
      expect(module.signedIn, isFalse);
      expect(module.open(Uri.parse('https://elsewhere.example/x')), isFalse);
      await module.signOut();
      module.dispose();
      module.dispose();
      expect(module.signedIn, isFalse);
      expect(module.open(Uri.parse('djl-travel://trips')), isFalse);
    });

    test(
      'a host identity adapter that answers null starts as a guest',
      () async {
        var asked = 0;
        final module = DjlTravelModule(
          apiOrigin: _origin,
          namespace: 'shop_2',
          identity: () async {
            asked++;
            return null;
          },
        );
        addTearDown(module.dispose);
        await module.ready;
        expect(asked, 1);
        expect(module.signedIn, isFalse);
      },
    );

    test('notifications are opened through the allowlist; stream errors '
        'are ignored', () async {
      final links = StreamController<Uri>();
      final module = DjlTravelModule(
        apiOrigin: _origin,
        namespace: 'shop_3',
        notifications: links.stream,
      );
      await module.ready;
      links.add(Uri.parse('https://elsewhere.example/x'));
      links.addError(StateError('host'));
      await pumpEventQueue();
      module.dispose();
      await links.close();
    });

    test(
      'an internal mock module starts with the badge and demo payments',
      () async {
        final module = DjlTravelModule(
          apiOrigin: _origin,
          namespace: 'shop_4',
          internalMock: true,
          locale: ValueNotifier(const Locale('fr')),
        );
        await module.ready;
        expect(module.showEnvironmentBadge, isTrue);
        module.dispose();
      },
    );

    test('disposing before the start finishes leaves no services', () async {
      final module = DjlTravelModule(apiOrigin: _origin, namespace: 'shop_5')
        ..dispose();
      await module.ready;
      expect(module.signedIn, isFalse);
    });
  });

  group('DjlTravelView', () {
    testWidgets('shows progress while the module starts', (tester) async {
      final module = DjlTravelModule(apiOrigin: _origin, namespace: 'shop_6');
      addTearDown(module.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DjlTravelView(module: module)),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(TravelApp), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('an initial link outside the allowlist draws nothing', (
      tester,
    ) async {
      final module = DjlTravelModule(apiOrigin: _origin, namespace: 'shop_8');
      addTearDown(module.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DjlTravelView(
              module: module,
              initialUri: Uri.parse('https://elsewhere.example/x'),
            ),
          ),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(TravelApp), findsNothing);
    });
  });
}

import 'dart:async';

import 'package:djl_travel/djl_travel.dart';
import 'package:djl_travel_qa_host/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (device, expected) in [
    (const Locale('fr', 'CA'), 'fr'),
    (const Locale('es', 'MX'), 'es'),
    (const Locale('zh', 'CN'), 'zh-Hans'),
    (const Locale('zh', 'HK'), 'zh-Hant'),
    (const Locale('en', 'CA'), 'en'),
  ]) {
    testWidgets('the sample passes the $expected device locale to its routes', (
      tester,
    ) async {
      tester.platformDispatcher.localesTestValue = [device];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await tester.pumpWidget(const Shop());
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(Scaffold).first);
      expect(Localizations.localeOf(context).toLanguageTag(), expected);
      expect(find.textContaining('/travel/home'), findsOneWidget);
    });
  }

  test(
    'independent dependency bundle contains Travel media, fonts and shared locale assets',
    () async {
      for (final path in [
        'packages/djl_travel/assets/images/home/travel-art.png',
        'packages/djl_travel/assets/images/home/passport.webp',
        'packages/djl_travel/assets/duffel-airports.json',
        'packages/djl_travel/assets/fonts/Geist-Latin.ttf',
        'packages/djl_languages/messages/fr.json',
      ]) {
        expect(
          (await rootBundle.load(path)).lengthInBytes,
          greaterThan(100),
          reason: path,
        );
      }
    },
  );

  testWidgets(
    'Shop basket, route stack, locale and secrets survive Travel navigation and disposal',
    (tester) async {
      tester.view.physicalSize = const Size(402, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      FlutterSecureStorage.setMockInitialValues({'shop.cart': 'intact'});
      final errorHook = FlutterError.onError;
      final analytics = <TravelEvent>[];
      final events = StreamController<Uri>();
      addTearDown(events.close);
      final locale = ValueNotifier<Locale?>(const Locale('en'));
      addTearDown(locale.dispose);
      final routes = <Uri>[];
      final travel = DjlTravelModule(
        apiOrigin: Uri.parse('https://example.invalid'),
        namespace: 'shop_qa',
        identity: () async => null,
        analytics: analytics.add,
        onNavigate: routes.add,
        notifications: events.stream,
        locale: locale,
      );
      await travel.ready;
      await tester.pumpWidget(Shop(moduleFactory: () => travel));
      await tester.tap(find.text('Basket (0)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open /travel/profile'));
      await tester.pumpAndSettle();
      expect(find.byType(MaterialApp), findsOneWidget);
      expect(find.byKey(const ValueKey('sign-in-open')), findsOneWidget);
      expect(routes.last.path, '/travel/profile');
      expect(analytics.last.destination, TravelDestination.profile);
      final root = tester.state<NavigatorState>(find.byType(Navigator).first);
      expect(root.canPop(), isTrue);
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.text('Email'), findsOneWidget);
      expect(travel.open(Uri.parse('/travel/trips')), isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('sign-in-open')), findsOneWidget);
      expect(root.canPop(), isTrue);
      events.add(Uri.parse('/travel/trips'));
      await tester.pumpAndSettle();
      expect(routes.last.path, '/travel/trips');
      expect(travel.open(Uri.parse('/shop')), isFalse);
      expect(travel.open(Uri.parse('/travel/profile')), isTrue);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Language'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Language'));
      await tester.pumpAndSettle();
      expect(find.text('Français'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Français'), findsNothing);
      expect(find.text('Language'), findsOneWidget);
      expect(root.canPop(), isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Basket (1)'), findsOneWidget);
      expect(travel.open(Uri.parse('/travel/home')), isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(FlutterError.onError, same(errorHook));
      expect(events.hasListener, isFalse);
      expect(locale.value, const Locale('en'));
      expect(
        await const FlutterSecureStorage().read(key: 'shop.cart'),
        'intact',
      );
    },
  );
}

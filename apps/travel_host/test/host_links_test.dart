import 'dart:async';

import 'package:djl_travel/djl_travel.dart';
import 'package:djl_travel_qa_host/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('only the sample scheme and fixed public destinations enter Travel', () {
    for (final path in [
      '/travel',
      for (final tab in TravelDestination.values) tab.path,
    ]) {
      expect(
        shopDestination(Uri.parse('djltravelqa://shop$path')),
        TravelDestination.parse(Uri.parse(path)),
      );
    }
    for (final text in [
      'djltravelqa://other/travel/profile',
      'djltravelqa://shop/travel/profile#owner',
      'djltravelqa://shop/travel?owner=example',
      'djltravelqa://shop:80/travel',
      'djltravelqa://person@shop/travel',
      'https://shop/travel/home',
      'djltravelqa://shop/travel/trips/receipt',
      'djltravelqa://shop/checkout',
      '/travel/cancel',
      '/travel/trips?booking=example',
      '//shop/travel/profile',
    ]) {
      expect(shopDestination(Uri.parse(text)), isNull, reason: text);
    }
  });

  testWidgets('iOS keeps one public link while the Shop view starts', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final inbox = StreamController<Object?>();
    addTearDown(inbox.close);
    final selection = <TravelDestination>[];
    final module = DjlTravelModule(
      apiOrigin: Uri.parse('https://example.invalid'),
      namespace: 'test_scene',
      identity: () async => null,
      analytics: (event) => selection.add(event.destination),
    );
    await module.ready;
    inbox.add('/travel/trips');
    await tester.pumpWidget(
      Shop(moduleFactory: () => module, publicLinks: inbox.stream),
    );
    await tester.pumpAndSettle();
    expect(selection, [TravelDestination.trips]);
    for (final invalid in [
      null,
      42,
      '/travel/profile?account=other',
      'djltravelqa://other/travel/explore',
      '/travel/trips/receipt',
      '/travel/home#ref',
    ]) {
      inbox.add(invalid);
    }
    await tester.pumpAndSettle();
    expect(selection, [TravelDestination.trips]);
    inbox.add('/travel/profile');
    await tester.pumpAndSettle();
    expect(selection.last, TravelDestination.profile);
    expect(find.byType(DjlTravelView, skipOffstage: false), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(inbox.hasListener, isFalse);
  });

  for (final cold in [false, true]) {
    testWidgets(
      'cold=$cold link does not stack Travel or replace a pending task',
      (tester) async {
        tester.view.physicalSize = const Size(375, 667);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        FlutterSecureStorage.setMockInitialValues({'shop.cart': 'preserved'});
        final dispatcher = tester.binding.platformDispatcher;
        const profile = 'djltravelqa://shop/travel/profile';
        if (cold) {
          dispatcher.defaultRouteNameTestValue = profile;
          addTearDown(dispatcher.clearDefaultRouteNameTestValue);
        }
        final selection = <TravelDestination>[];
        final module = DjlTravelModule(
          apiOrigin: Uri.parse('https://example.invalid'),
          namespace: 'test_links',
          identity: () async => null,
          analytics: (event) => selection.add(event.destination),
        );
        await module.ready;
        Future<void> incoming(String url) async {
          expect(await tester.binding.handlePushRoute(url), isTrue);
          await tester.pumpAndSettle();
        }

        await tester.pumpWidget(Shop(moduleFactory: () => module));
        await tester.pumpAndSettle();
        if (!cold) {
          await tester.tap(find.text('Basket (0)'));
          await tester.pumpAndSettle();
          await incoming(profile);
        }
        expect(selection.last, TravelDestination.profile);
        await incoming('djltravelqa://shop/travel/profile?owner=untrusted');
        expect(find.byType(DjlTravelView, skipOffstage: false), findsOneWidget);
        await incoming('djltravelqa://shop/travel/trips');
        expect(selection.last, TravelDestination.trips);
        await incoming(profile);
        await tester.tap(find.byKey(const ValueKey('sign-in-open')));
        await tester.pumpAndSettle();
        expect(find.text('Email'), findsOneWidget);
        await incoming('djltravelqa://shop/travel/trips');
        expect(find.text('Email'), findsOneWidget);
        expect(selection.last, TravelDestination.profile);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(DjlTravelView), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(DjlTravelView, skipOffstage: false), findsNothing);
        expect(find.text(cold ? 'Basket (0)' : 'Basket (1)'), findsOneWidget);
        await tester.tap(find.text('Continue to /travel/trips'));
        await tester.pumpAndSettle();
        expect(selection.last, TravelDestination.trips);
        expect(find.byType(MaterialApp), findsOneWidget);
        expect(
          await const FlutterSecureStorage().read(key: 'shop.cart'),
          'preserved',
        );
      },
    );
  }
}

import 'dart:ui' as ui;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/features/hotels/presentation/widgets/hotel_kind_view.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/fixtures.dart';

/// PM decision 16. The Wave 2e iOS run showed hotel cards with the
/// placeholder icon. Cause: PropertyPhoto mapped only the fixture id
/// "hotel-nonrefundable" to a bundled photo and ignored details.photoPath,
/// which the API sends for every photographed stay
/// ("/images/stays/harbourfront.webp"); no stay photo was bundled. It was not
/// a host (127.0.0.1 vs 10.0.2.2) or App Transport Security problem: the app
/// never fetched photos over the network, and still does not. The stay
/// photos are now bundled and chosen by photoPath, on iOS and Android alike.

Offer _stay(String id, {Object? photoPath}) => Offer.fromJson({
  ...hotelOffer.toJson(),
  'id': id,
  'title': 'Synthetic Stay $id',
  'details': {...hotelOffer.details, 'photoPath': ?photoPath},
});

Finder _assetImage(String name) => find.byWidgetPredicate(
  (widget) =>
      widget is Image &&
      widget.image is AssetImage &&
      (widget.image as AssetImage).assetName == name,
);

/// An asset bundle in which every asset is missing.
class _EmptyBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      throw FlutterError('Unable to load asset: $key');
}

void main() {
  group('propertyPhotoAsset', () {
    test('a known stay photo path maps to its bundled asset', () {
      expect(
        propertyPhotoAsset(
          _stay('h1', photoPath: '/images/stays/harbourfront.webp'),
        ),
        'assets/images/stays/harbourfront.webp',
      );
      for (final name in bundledStayPhotos) {
        expect(
          propertyPhotoAsset(
            _stay(name, photoPath: '/images/stays/$name.webp'),
          ),
          'assets/images/stays/$name.webp',
        );
      }
    });

    test('the Harbour House fixture keeps its own photo', () {
      expect(
        propertyPhotoAsset(_stay('hotel-nonrefundable')),
        'assets/images/harbour-house.webp',
      );
    });

    test('no photo, an unknown one or a remote URL is the placeholder', () {
      expect(propertyPhotoAsset(_stay('h1')), isNull);
      expect(
        propertyPhotoAsset(
          _stay('h1', photoPath: '/images/stays/unknown.webp'),
        ),
        isNull,
      );
      expect(
        propertyPhotoAsset(
          _stay(
            'h1',
            photoPath: 'http://127.0.0.1:3000/images/stays/harbourfront.webp',
          ),
        ),
        isNull,
      );
      expect(
        propertyPhotoAsset(
          _stay('h1', photoPath: '/images/stays/../harbourfront.webp'),
        ),
        isNull,
      );
      expect(propertyPhotoAsset(_stay('h1', photoPath: 42)), isNull);
    });
  });

  testWidgets('every bundled stay photo is in the app bundle and decodes', (
    tester,
  ) async {
    final names = [
      for (final name in bundledStayPhotos) 'assets/images/stays/$name.webp',
      'assets/images/harbour-house.webp',
    ];
    for (final name in names) {
      final data = await rootBundle.load(name);
      expect(data.lengthInBytes, greaterThan(1000), reason: name);
      final size = await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        final frame = await codec.getNextFrame();
        return Size(
          frame.image.width.toDouble(),
          frame.image.height.toDouble(),
        );
      });
      expect(size!.width, greaterThanOrEqualTo(480), reason: name);
    }
  });

  testWidgets('a hotel card and its details show the real photo', (
    tester,
  ) async {
    final offer = _stay(
      'hotel-toronto-harbourfront',
      photoPath: '/images/stays/harbourfront.webp',
    );
    await tester.pumpWidget(
      TestApp(
        services: testServices(await testSession()),
        home: Scaffold(
          body: SingleChildScrollView(
            child: HotelResult(offer: offer, onTap: () {}),
          ),
        ),
      ),
    );
    expect(
      _assetImage('assets/images/stays/harbourfront.webp'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Property photo unavailable'), findsNothing);

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 2400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      TestApp(
        services: testServices(await testSession()),
        home: OfferDetails(offer: offer),
      ),
    );
    expect(
      _assetImage('assets/images/stays/harbourfront.webp'),
      findsOneWidget,
    );
  });

  testWidgets('a stay without a photo keeps the placeholder', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      TestApp(
        services: testServices(await testSession()),
        home: Scaffold(body: PropertyPhoto(offer: _stay('h1'), height: 136)),
      ),
    );
    expect(find.byType(Image), findsNothing);
    expect(find.bySemanticsLabel('Property photo unavailable'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a photo missing from the bundle falls back to the placeholder', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      TestApp(
        services: testServices(await testSession()),
        home: DefaultAssetBundle(
          bundle: _EmptyBundle(),
          child: Scaffold(
            body: PropertyPhoto(
              offer: _stay('h1', photoPath: '/images/stays/harbourfront.webp'),
              height: 136,
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    expect(find.bySemanticsLabel('Property photo unavailable'), findsOneWidget);
    semantics.dispose();
  });
}

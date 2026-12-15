import 'dart:io';

import 'package:djl_travel/core/offer_kind.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/shared/offer_kinds/offer_kind_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';

void main() {
  group('product icons', () {
    test('every kind has its own icon, shared by Explore and its view', () {
      final products = {
        for (final product in searchProducts()) product.kind: product,
      };
      final seen = <TravelIconData>{};
      for (final kind in OfferKind.values) {
        final view = offerKindView(kind.wire)!;
        expect(products[kind]?.icon, same(view.icon), reason: kind.wire);
        expect(seen.add(view.icon), isTrue, reason: '${kind.wire} reuses');
      }
      expect(seen, contains(TravelIcons.car));
      expect(products.keys, OfferKind.values);
      expect(searchProducts().map((product) => product.label), [
        'Hotels',
        'Flights',
        'Cars',
      ]);
    });

    test('tabs use Search01, Luggage01 and User', () {
      // Search lives on Explore, so its tab carries the search glass
      // (mobile.md 3.1), not the old compass.
      expect(TravelIcons.explore, same(HugeIcons.strokeRoundedSearch01));
      expect(TravelIcons.trips, same(HugeIcons.strokeRoundedLuggage01));
      expect(TravelIcons.account, same(HugeIcons.strokeRoundedUser));
      expect(
        TravelIcons.explore,
        isNot(same(HugeIcons.strokeRoundedCompass01)),
      );
      // Stroke 1.6 at rest, 2.1 selected (mobile.md 4.8).
      expect(TravelIcons.restStroke, 1.6);
      expect(TravelIcons.selectedStroke, 2.1);
    });

    test('the redesign glyphs resolve to stroke-rounded Hugeicons', () {
      expect(TravelIcons.edit, same(HugeIcons.strokeRoundedPencilEdit02));
      expect(TravelIcons.fee, same(HugeIcons.strokeRoundedCoins01));
      expect(TravelIcons.chevronUp, same(HugeIcons.strokeRoundedArrowUp01));
      expect(TravelIcons.chevronDown, same(HugeIcons.strokeRoundedArrowDown01));
      expect(TravelIcons.back, same(HugeIcons.strokeRoundedArrowLeft01));
      expect(TravelIcons.check, same(HugeIcons.strokeRoundedTick02));
    });

    test('kinds use the same glyphs as the web traveler site', () {
      expect(offerKindView('hotel')!.icon, same(TravelIcons.hotel));
      expect(offerKindView('flight')!.icon, same(TravelIcons.flight));
      expect(offerKindView('car')!.icon, same(TravelIcons.car));
      expect(TravelIcons.hotel, same(HugeIcons.strokeRoundedBedDouble));
      expect(TravelIcons.flight, same(HugeIcons.strokeRoundedAirplane01));
      expect(TravelIcons.car, same(HugeIcons.strokeRoundedCar01));
    });
  });

  group('icon set boundary', () {
    final sources = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .toList();

    test('no screen draws a Material icon', () {
      expect(sources, isNotEmpty);
      final offenders = [
        for (final file in sources)
          if (RegExp(r'\bIcons\.[a-z]').hasMatch(file.readAsStringSync()))
            file.path,
      ];
      expect(offenders, isEmpty);
    });

    test('only travel_icons.dart imports the Hugeicons package', () {
      final importers = [
        for (final file in sources)
          if (file.readAsStringSync().contains('package:hugeicons/'))
            file.uri.pathSegments.last,
      ];
      expect(importers, ['travel_icons.dart']);
    });
  });

  group('TravelIcon', () {
    Widget host(Widget child) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: IconTheme(
            data: const IconThemeData(color: Color(0xff123456), size: 30),
            child: child,
          ),
        ),
      ),
    );

    testWidgets('takes size and color from the ambient IconTheme', (
      tester,
    ) async {
      await tester.pumpWidget(host(const TravelIcon(TravelIcons.search)));
      expect(tester.getSize(find.byType(HugeIcon)), const Size(30, 30));
      final glyph = tester.widget<HugeIcon>(find.byType(HugeIcon));
      expect(glyph.icon, same(TravelIcons.search));
      expect(glyph.color, isNull);
      expect(glyph.size, isNull);

      await tester.pumpWidget(
        host(
          const TravelIcon(
            TravelIcons.search,
            size: 18,
            color: Color(0xffbe1e3a),
            strokeWidth: TravelIcons.selectedStroke,
          ),
        ),
      );
      expect(tester.getSize(find.byType(HugeIcon)), const Size(18, 18));
      final custom = tester.widget<HugeIcon>(find.byType(HugeIcon));
      expect(custom.color, const Color(0xffbe1e3a));
      expect(custom.strokeWidth, TravelIcons.selectedStroke);
    });

    testWidgets('is decorative unless given a label', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(host(const TravelIcon(TravelIcons.refresh)));
      expect(
        find.descendant(
          of: find.byType(TravelIcon),
          matching: find.byWidgetPredicate(
            (widget) => widget is ExcludeSemantics && widget.excluding,
          ),
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(
        host(
          const TravelIcon(TravelIcons.refresh, semanticLabel: 'Up to date'),
        ),
      );
      expect(find.bySemanticsLabel('Up to date'), findsOneWidget);
      semantics.dispose();
    });
  });
}

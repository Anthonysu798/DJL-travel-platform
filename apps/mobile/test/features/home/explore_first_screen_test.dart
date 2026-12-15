// Search now lives on Home. Check each product's first frame above
// navigation, followed by the separate Explore guide and a round trip back.
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart';
import 'package:djl_travel/features/flights/presentation/pages/flights_page.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../goldens/harness.dart' show loadBrandFonts;
import '../../support/fakes.dart';
import '../../support/finders.dart';

/// A reference phone: logical size, safe areas and platform.
class _Phone {
  const _Phone(
    this.name,
    this.size, {
    required this.top,
    required this.bottom,
    required this.platform,
  });

  final String name;
  final Size size;
  final double top;
  final double bottom;
  final TargetPlatform platform;
}

const _phones = [
  _Phone(
    'iPhone SE',
    Size(375, 667),
    top: 20,
    bottom: 0,
    platform: TargetPlatform.iOS,
  ),
  _Phone(
    'Android compact',
    Size(360, 720),
    top: 24,
    bottom: 24,
    platform: TargetPlatform.android,
  ),
  // Pixel 9 Pro with gesture navigation: the 24 dp handle inset.
  _Phone(
    'Android 427 x 952 dp',
    Size(427, 952),
    top: 44,
    bottom: 24,
    platform: TargetPlatform.android,
  ),
  // iPhone 17 Pro: the Dynamic Island and the 34 pt home indicator.
  _Phone(
    'iPhone 402 x 874 pt',
    Size(402, 874),
    top: 62,
    bottom: 34,
    platform: TargetPlatform.iOS,
  ),
];

/// Each vertical's tab, landmark and search button.
const _verticals = [
  ('Hotels', hotelLandmark, hotelSearchLabel),
  ('Flights', flightLandmark, flightSearchLabel),
  ('Cars', carLandmark, carSearchLabel),
];

Finder _button(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(Pressable)).first;

Future<void> _onPhone(
  WidgetTester tester,
  _Phone phone,
  Future<void> Function() body,
) async {
  await tester.runAsync(loadBrandFonts);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = phone.size;
  final padding = FakeViewPadding(top: phone.top, bottom: phone.bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
  debugDefaultTargetPlatformOverride = phone.platform;
  try {
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final phone in _phones) {
    testWidgets('${phone.name}: complete booking actions clear the tab bar', (
      tester,
    ) async {
      await _onPhone(tester, phone, () async {
        final services = testServices(await testSession());
        await tester.pumpWidget(TravelApp(services: services));
        await tester.pumpAndSettle();
        final nav = tester.getRect(find.byType(DjlTabBar));
        final cover = find.byKey(const ValueKey('home-waterfront'));
        expect(cover, findsOneWidget);
        final ticket = find.byKey(const ValueKey('home-ticket'));
        for (final (product, _, action) in [..._verticals, _verticals.first]) {
          await tester.tap(vertical(product));
          await tester.pumpAndSettle();
          final button = _button(action);
          final rect = tester.getRect(button);
          expect(rect.bottom, lessThanOrEqualTo(nav.top - 8), reason: product);
          expect(rect.top, greaterThan(phone.top));
          expect(rect.height, greaterThanOrEqualTo(48));
          expect(button.hitTestable(), findsOneWidget);
          expect(tester.getRect(ticket).contains(rect.center), isTrue);
          expect(
            tester.getRect(vertical(product)).top,
            greaterThanOrEqualTo(phone.top),
          );
          final form = tester.widget<CompactSearch>(find.byType(CompactSearch));
          expect(form.label, action);
          expect(form.onSubmit, isNotNull);
          expect(
            tester.getRect(find.byWidget(form.party)).bottom,
            lessThanOrEqualTo(rect.top),
          );
          expect(
            tester.getRect(find.byType(CompactSearch)).width,
            closeTo(rect.width, .1),
          );
        }
        await tester.tap(tab('Explore'));
        await tester.pumpAndSettle();
        expect(find.byType(ExplorePage), findsOneWidget);
        expect(ticket, findsNothing);
        expect(
          find.byKey(const ValueKey('guide-search')).hitTestable(),
          findsOneWidget,
        );
        expect(
          tester.getRect(find.byKey(const ValueKey('guide-search'))).top,
          greaterThanOrEqualTo(phone.top),
        );
        await tester.tap(tab('Home'));
        await tester.pumpAndSettle();
        expect(_button(hotelSearchLabel).hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  }
}

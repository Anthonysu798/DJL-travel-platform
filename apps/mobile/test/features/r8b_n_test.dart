// Round R8b, lane N (shell, transitions and native), PM decision 129:
// (15) the iOS detail push holds one Back circle in one place for the whole
// Hero flight (Android unchanged); (18) "Choose another room" through the
// app's real navigation.
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/checkout/data/checkout_repository.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_results_page.dart';
import 'package:djl_travel/shared/widgets/offer_details.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart'
    show Device, Reader, applyDevice, iPhone17Pro, androidPhone;
import '../support/drivers/section_results.dart';
import '../support/fakes.dart';
import '../support/finders.dart' as finders;
import '../support/fixtures.dart';

bool get _ios => debugDefaultTargetPlatformOverride == TargetPlatform.iOS;

Device get _device => _ios ? iPhone17Pro : androidPhone;

Future<AppServices> _launch(
  WidgetTester tester, {
  double textScale = 1,
  bool reduceMotion = false,
  String? signedInAs,
  CheckoutRepository? checkout,
}) async {
  applyDevice(tester, _device, Reader(textScale: textScale));
  tester.view.physicalSize = _device.physical;
  if (reduceMotion) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  final services = testServices(
    await testSession(signedInAs: signedInAs),
    checkout: checkout,
  );
  await tester.pumpWidget(TravelApp(services: services));
  await tester.pumpAndSettle();
  return services;
}

/// How opaque [element] is painted: every opacity above it multiplied.
double _paintedOpacity(Element element) {
  var opacity = 1.0;
  element.visitAncestorElements((ancestor) {
    final box = ancestor.renderObject;
    if (ancestor is RenderObjectElement) {
      if (box is RenderOpacity) opacity *= box.opacity;
      if (box is RenderAnimatedOpacity) opacity *= box.opacity.value;
    }
    return true;
  });
  return opacity;
}

/// Drawn in the navigator's overlay by a Hero flight, outside every route.
bool _inFlight(Element element) => ModalRoute.of(element) == null;

Future<Finder> _toHotelCard(WidgetTester tester) async {
  await openSectionStays(tester);
  expect(find.byType(HotelResultsPage), findsOneWidget);
  final card = find.text(hotelOffer.title).first;
  await tester.ensureVisible(card);
  await tester.pumpAndSettle();
  return card;
}

ModalRoute<dynamic> _detailRoute(WidgetTester tester) => ModalRoute.of(
  tester.element(find.text('Hotel details', skipOffstage: false)),
)!;

/// The Back controls of the detail push: the page's own and any a flight
/// draws, with how opaque each is painted and where.
List<({Element back, bool flying, double opacity, Rect rect})> _backs(
  WidgetTester tester,
  ModalRoute<dynamic> route,
) => [
  for (final back in find.byTooltip('Back').evaluate())
    if (_inFlight(back) || ModalRoute.of(back) == route)
      (
        back: back,
        flying: _inFlight(back),
        opacity: _paintedOpacity(back),
        rect: tester.getRect(find.byWidget(back.widget)),
      ),
];

bool _sameRect(Rect a, Rect b) =>
    (a.left - b.left).abs() < .01 &&
    (a.top - b.top).abs() < .01 &&
    (a.width - b.width).abs() < .01 &&
    (a.height - b.height).abs() < .01;

void main() {
  // -------------------------------------------------------------------------
  group('129 (15): the iOS detail push holds one Back circle in one place', () {
    for (final reduced in [false, true]) {
      for (final scale in const [1.0, 2.0, 3.1]) {
        testWidgets('at ${(scale * 100).round()}%'
            '${reduced ? ' under reduced motion' : ''}: one Back circle on '
            'every frame of the flight, at one global rect, where the page '
            'then draws its own', (tester) async {
          await _launch(tester, textScale: scale, reduceMotion: reduced);
          final card = await _toHotelCard(tester);
          await tester.tap(card);
          await tester.pump();
          final route = _detailRoute(tester);
          Rect? held;
          var frames = 0;
          for (var frame = 0; frame < 120; frame++) {
            if (!route.animation!.status.isAnimating) break;
            final progress = route.animation!.value;
            final shown = _backs(
              tester,
              route,
            ).where((back) => back.opacity > .001).toList();
            if (progress > 0) {
              frames++;
              expect(
                shown,
                hasLength(1),
                reason: 'frame $frame (progress $progress): one Back circle',
              );
              final back = shown.single;
              expect(
                back.flying,
                isTrue,
                reason: 'the flight draws it above the photograph',
              );
              held ??= back.rect;
              expect(
                _sameRect(back.rect, held),
                isTrue,
                reason:
                    'frame $frame: ${back.rect} moved from $held '
                    '(progress $progress)',
              );
            } else {
              expect(shown, hasLength(lessThanOrEqualTo(1)));
            }
            await tester.pump(const Duration(milliseconds: 16));
          }
          expect(frames, greaterThan(5), reason: 'the flight was watched');
          await tester.pumpAndSettle();
          // Landed: the page's own Back, fully shown, exactly there.
          final landed = _backs(tester, route);
          expect(landed, hasLength(1));
          expect(landed.single.flying, isFalse);
          expect(landed.single.opacity, 1);
          expect(_sameRect(landed.single.rect, held!), isTrue);
          expect(DetailHeroChrome.shownOn(route).value, 1);
        }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
      }
    }

    testWidgets('Android is unchanged: the carried Back rides on the '
        'photograph and hands over to the page\'s own', (tester) async {
      await _launch(tester);
      final card = await _toHotelCard(tester);
      await tester.tap(card);
      await tester.pump();
      final route = _detailRoute(tester);
      final carriedRects = <Rect>[];
      for (var frame = 0; frame < 120; frame++) {
        if (!route.animation!.status.isAnimating) break;
        if (route.animation!.value > 0) {
          final backs = _backs(tester, route);
          final carried = backs.where((back) => back.flying).toList();
          final own = backs.where((back) => !back.flying).toList();
          expect(carried, hasLength(1), reason: 'frame $frame');
          expect(own, hasLength(1), reason: 'frame $frame');
          carriedRects.add(carried.single.rect);
          final carriedFade = tester
              .widget<FadeTransition>(
                find
                    .ancestor(
                      of: find.byWidget(carried.single.back.widget),
                      matching: find.byType(FadeTransition),
                    )
                    .first,
              )
              .opacity
              .value;
          expect(
            carriedFade + DetailHeroChrome.shownOn(route).value,
            closeTo(1, .001),
            reason: 'frame $frame',
          );
        }
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(carriedRects.length, greaterThan(2));
      expect(
        carriedRects.any((rect) => !_sameRect(rect, carriedRects.first)),
        isTrue,
        reason: 'on Android the carried Back rides with the photograph',
      );
      await tester.pumpAndSettle();
      expect(DetailHeroChrome.shownOn(route).value, 1);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });

  // -------------------------------------------------------------------------
  group('129 (18): "Choose another room" through the app\'s navigation', () {
    for (final scale in const [1.0, 2.0]) {
      testWidgets(
        'at ${(scale * 100).round()}%: a sold-out quote offers it, and it '
        'lands on the hotel results inside Explore\'s navigator, under the '
        'section bar, with the filters kept',
        (tester) async {
          final fatal = WidgetController.hitTestWarningShouldBeFatal;
          WidgetController.hitTestWarningShouldBeFatal = true;
          addTearDown(
            () => WidgetController.hitTestWarningShouldBeFatal = fatal,
          );
          final checkout = FakeCheckoutRepository(
            onQuote: (_) async =>
                throw const TravelFailure('sold_out', status: 409),
          );
          await _launch(
            tester,
            textScale: scale,
            signedInAs: 'traveler_A',
            checkout: checkout,
          );
          await openSectionStays(tester);
          final sort = finders.chip('Lowest total');
          await tester.ensureVisible(sort);
          await tester.pumpAndSettle();
          await tester.tap(sort);
          await tester.pumpAndSettle();
          expect(tester.widget<FilterChip>(sort).selected, isTrue);

          final card = finders.resultCard(hotelOffer.title);
          await tester.ensureVisible(card);
          await tester.pumpAndSettle();
          await tester.tap(card);
          await tester.pumpAndSettle();
          expect(find.byType(OfferDetails), findsOneWidget);

          final review = find.text(OfferDetails.reviewFinalQuoteLabel);
          await tester.scrollUntilVisible(
            review,
            300,
            scrollable: find
                .byWidgetPredicate(
                  (widget) =>
                      widget is Scrollable &&
                      widget.axisDirection == AxisDirection.down,
                )
                .hitTestable()
                .first,
          );
          await tester.pumpAndSettle();
          await tester.tap(review.last);
          await tester.pumpAndSettle();
          expect(find.byType(CheckoutPage), findsOneWidget);
          expect(checkout.quoted, [hotelOffer]);
          expect(
            find.text('This offer is unavailable. Go back to choose another.'),
            findsOneWidget,
          );

          final another = find.text('Choose another room');
          expect(another, findsOneWidget);
          await tester.ensureVisible(another);
          await tester.pumpAndSettle();
          await tester.tap(another);
          await tester.pumpAndSettle();

          expect(find.byType(CheckoutPage), findsNothing);
          expect(find.byType(OfferDetails), findsNothing);
          final results = find.byType(HotelResultsPage);
          expect(results, findsOneWidget);
          // Inside Explore's own navigator, not on the app's root one.
          final root = tester.state<NavigatorState>(
            find.byType(Navigator).first,
          );
          final holder = Navigator.of(tester.element(results));
          expect(identical(holder, root), isFalse);
          expect(
            ModalRoute.of(tester.element(results))!.isCurrent,
            isTrue,
            reason: 'the results are on top of Explore',
          );
          // The section bar shows, Explore selected.
          // The floating capsule on both platforms.
          expect(find.byType(DjlTabBar), findsOneWidget);
          expect(find.byType(NavigationBar), findsNothing);
          expect(finders.tab('Explore').hitTestable(), findsOneWidget);
          expect(find.text(hotelOffer.title), findsWidgets);
          // The filters kept, at the top of the list.
          await tester.drag(
            find
                .descendant(of: results, matching: find.byType(Scrollable))
                .first,
            const Offset(0, 4000),
          );
          await tester.pumpAndSettle();
          expect(tester.widget<FilterChip>(sort).selected, isTrue);
        },
        variant: TargetPlatformVariant(const {
          TargetPlatform.iOS,
          TargetPlatform.android,
        }),
      );
    }
  });
}

// Navigation contracts for the current four-section bar. The opaque safe
// area belongs to navigation, while tab pages can scroll behind it.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/account/presentation/pages/account_page.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/trips_page.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/tokens.dart';
import 'package:djl_travel/features/home/presentation/pages/travel_home.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';

/// A phone the shell runs on: logical size, safe areas and platform.
class _Phone {
  const _Phone(
    this.name,
    this.size, {
    required this.top,
    required this.bottom,
    this.platform = TargetPlatform.android,
  });

  final String name;
  final Size size;
  final double top;
  final double bottom;
  final TargetPlatform platform;

  bool get ios => platform == TargetPlatform.iOS;
}

/// Pixel 9 Pro (427 x 952 dp) with gesture navigation: a 24 dp handle inset.
const _pixel = _Phone(
  'Android 427 gesture',
  Size(427, 952),
  top: 44,
  bottom: 24,
);

/// The same phone with 3-button navigation: a 48 dp button bar.
const _pixelButtons = _Phone(
  'Android 427 3-button',
  Size(427, 952),
  top: 44,
  bottom: 48,
);

/// A compact Android phone, 360 dp wide.
const _compact = _Phone('Android 360', Size(360, 780), top: 24, bottom: 24);

/// iPhone 17 Pro (402 x 874 pt): Dynamic Island and home indicator.
const _iPhone = _Phone(
  'iOS 402',
  Size(402, 874),
  top: 62,
  bottom: 34,
  platform: TargetPlatform.iOS,
);

/// Runs [body] on [phone] at [textScale], resetting everything it overrides.
Future<void> _on(
  WidgetTester tester,
  _Phone phone,
  Future<void> Function() body, {
  double textScale = 1,
  FakeAccessibilityFeatures? features,
}) async {
  await tester.runAsync(loadBrandFonts);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = phone.size;
  final padding = FakeViewPadding(top: phone.top, bottom: phone.bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  if (features != null) {
    tester.platformDispatcher.accessibilityFeaturesTestValue = features;
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  debugDefaultTargetPlatformOverride = phone.platform;
  try {
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

/// The traveler app with a signed-in traveler and a list long enough to
/// scroll on My Trips.
Future<void> _launch(WidgetTester tester, {bool signedIn = true}) async {
  final trips = FakeTripsRepository(
    onList: (_) async => TripPage(
      items: [for (var i = 0; i < 8; i++) trip(id: 'synthetic-trip-$i')],
      nextCursor: null,
    ),
  );
  final services = testServices(
    await testSession(signedInAs: signedIn ? 'traveler_A' : null),
    trips: trips,
  );
  await tester.pumpWidget(TravelApp(services: services));
  await tester.pumpAndSettle();
}

const _se = _Phone(
  'iOS SE',
  Size(375, 667),
  top: 20,
  bottom: 0,
  platform: TargetPlatform.iOS,
);
const _narrow = _Phone('Android 320', Size(320, 568), top: 24, bottom: 24);
const _labels = ['Home', 'Explore', 'My Trips', 'Profile'];
Finder _bar() => find.byType(DjlTabBar);
Finder _marker() => find.descendant(
  of: _bar(),
  matching: find.byType(AnimatedPositionedDirectional),
);
Finder _label(String label) =>
    find.descendant(of: _bar(), matching: find.text(label));

void _checkGeometry(WidgetTester tester, _Phone phone) {
  final bar = tester.getRect(_bar());
  expect(bar.left, 0);
  expect(bar.width, phone.size.width);
  expect(bar.bottom, phone.size.height);
  expect(tabs(), findsNWidgets(4));
  final cells = [for (final label in _labels) tester.getRect(tab(label))];
  for (final (i, rect) in cells.indexed) {
    expect(rect.left, closeTo(bar.width * i / 4, .01));
    expect(rect.width, closeTo(bar.width / 4, .01));
    expect(rect.height, greaterThanOrEqualTo(phone.ios ? 44 : 48));
    expect(rect.bottom, lessThanOrEqualTo(bar.bottom - phone.bottom));
    expect(tab(_labels[i]).hitTestable(), findsOneWidget);
    final labelBox = tester.getRect(_label(_labels[i]));
    expect(labelBox.left, greaterThanOrEqualTo(rect.left - .1));
    expect(labelBox.right, lessThanOrEqualTo(rect.right + .1));
    expect(labelBox.bottom, lessThanOrEqualTo(rect.bottom));
    final glyph = find.descendant(
      of: tab(_labels[i]),
      matching: find.byType(TravelIcon),
    );
    expect(tester.getRect(glyph).bottom, lessThanOrEqualTo(labelBox.top));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  for (final phone in [
    _pixel,
    _pixelButtons,
    _compact,
    _iPhone,
    _se,
    _narrow,
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        '${phone.name} ×$scale four equal targets clear system controls',
        (tester) async {
          await _on(tester, phone, textScale: scale, () async {
            await _launch(tester);
            _checkGeometry(tester, phone);
            expect(
              tester.getRect(_marker()).center.dx,
              closeTo(tester.getRect(tab('Home')).center.dx, .1),
            );
            expect(
              MediaQuery.textScalerOf(
                tester.element(_label('Profile')),
              ).scale(10),
              scale == 1 ? 10 : 15,
            );
          });
        },
      );
    }
  }

  for (final phone in [_iPhone, _compact]) {
    testWidgets(
      '${phone.name} announces selection and the right position on every tab',
      (tester) async {
        await _on(tester, phone, () async {
          final semantics = tester.ensureSemantics();
          try {
            await _launch(tester);
            for (final active in DjlSection.values) {
              await tester.tap(tab(active.label));
              await tester.pumpAndSettle();
              expect(tester.widget<DjlTabBar>(_bar()).selected, active);
              for (final s in DjlSection.values) {
                final item = tab(s.label);
                final node = tester.getSemantics(item);
                expect(node.role, SemanticsRole.tab);
                expect(
                  node,
                  containsSemantics(
                    label: s.label,
                    hint: 'Tab ${s.index + 1} of 4',
                    isSelected: s == active,
                    isButton: true,
                  ),
                );
                final icon = tester.widget<TravelIcon>(
                  find.descendant(of: item, matching: find.byType(TravelIcon)),
                );
                expect(
                  icon.icon,
                  equals(s == active ? s.selectedIcon : s.icon),
                );
                expect(
                  icon.strokeWidth,
                  s != active
                      ? 1.75
                      : s == DjlSection.home
                      ? 1.0
                      : 2.0,
                );
              }
              expect(
                tester.getRect(_marker()).center.dx,
                closeTo(tester.getRect(tab(active.label)).center.dx, .1),
              );
            }
          } finally {
            semantics.dispose();
          }
        });
      },
    );
  }

  testWidgets(
    'high contrast uses an opaque surface, a strong divider and no blur',
    (tester) async {
      await _on(
        tester,
        _pixel,
        features: const FakeAccessibilityFeatures(highContrast: true),
        () async {
          await _launch(tester);
          expect(
            find.descendant(of: _bar(), matching: find.byType(BackdropFilter)),
            findsNothing,
          );
          final surface = tester.widget<DecoratedBox>(
            find
                .descendant(of: _bar(), matching: find.byType(DecoratedBox))
                .first,
          );
          final style = surface.decoration as BoxDecoration;
          expect(style.color, DjlColor.paper);
          expect((style.border as Border).top.color, DjlColor.control);
        },
      );
    },
  );
  for (final reduced in [true, false]) {
    testWidgets(
      'selection indicator follows motion preference reduced=$reduced',
      (tester) async {
        await _on(
          tester,
          _pixel,
          features: FakeAccessibilityFeatures(reduceMotion: reduced),
          () async {
            await _launch(tester);
            final from = tester.getCenter(tab('Home')).dx;
            final to = tester.getCenter(tab('My Trips')).dx;
            expect(
              tester.widget<AnimatedPositionedDirectional>(_marker()).duration,
              reduced ? Duration.zero : DjlMotion.state,
            );
            await tester.tap(tab('My Trips'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 40));
            expect(
              tester.getCenter(_marker()).dx,
              reduced
                  ? closeTo(to, .02)
                  : allOf(greaterThan(from), lessThan(to)),
            );
            await tester.pumpAndSettle();
            expect(tester.getCenter(_marker()).dx, closeTo(to, .02));
          },
        );
      },
    );
  }
  for (final width in [599.0, 600.0, 800.0]) {
    testWidgets('Android navigation breakpoint at $width', (tester) async {
      await _on(
        tester,
        _Phone('Android', Size(width, 900), top: 24, bottom: 24),
        () async {
          await _launch(tester);
          expect(
            find.byType(NavigationRail),
            width >= 600 ? findsOneWidget : findsNothing,
          );
          expect(_bar(), width < 600 ? findsOneWidget : findsNothing);
          for (final label in _labels) {
            expect(tab(label), findsOneWidget);
          }
          await tester.tap(tab('My Trips'));
          await tester.pumpAndSettle();
          expect(find.byType(TripsPage), findsOneWidget);
        },
      );
    });
  }
  group('every tab page scrolls its last content clear of the bar', () {
    const sections = {
      DjlSection.home: TravelHome,
      DjlSection.explore: ExplorePage,
      DjlSection.trips: TripsPage,
      DjlSection.account: AccountPage,
    };
    for (final (phone, scale) in const [
      (_pixel, 1.0),
      (_pixel, 2.0),
      (_pixelButtons, 1.0),
      (_se, 2.0),
      (_narrow, 2.0),
      (_compact, 1.0),
      (_compact, 2.0),
      (_iPhone, 1.0),
      (_iPhone, 2.0),
    ]) {
      for (final signedIn in const [true, false]) {
        final who = signedIn ? 'signed in' : 'signed out';
        testWidgets('${phone.name} at ${(scale * 100).round()}%, $who', (
          tester,
        ) async {
          await _on(tester, phone, textScale: scale, () async {
            await _launch(tester, signedIn: signedIn);
            for (final MapEntry(key: section, value: type)
                in sections.entries) {
              await tester.tap(tab(section.label));
              await tester.pumpAndSettle();
              final page = find.byType(type);
              final scrollable = find
                  .descendant(of: page, matching: find.byType(Scrollable))
                  .first;
              final position = tester
                  .state<ScrollableState>(scrollable)
                  .position;
              expect(position.axis, Axis.vertical);
              // A lazy list learns its full extent as it builds: jump to
              // the end until the end stays put.
              for (var i = 0; i < 20; i++) {
                final end = position.maxScrollExtent;
                position.jumpTo(end);
                await tester.pumpAndSettle();
                if (position.maxScrollExtent == end) break;
              }
              final barTop = tester.getRect(_bar()).top;
              var lowest = 0.0;
              for (final element
                  in find
                      .descendant(of: page, matching: find.byType(RichText))
                      .evaluate()) {
                final box = element.renderObject! as RenderBox;
                if (!box.hasSize || !box.attached) continue;
                final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
                if (bottom > lowest) lowest = bottom;
              }
              expect(lowest, greaterThan(0));
              expect(
                lowest,
                lessThanOrEqualTo(barTop),
                reason:
                    '${section.label}: the last line ends at $lowest, '
                    'the bar starts at $barTop',
              );
              expect(tester.takeException(), isNull);
            }
          });
        });
      }
    }
  });

  // R13 on-device defect (Android emulator, debug build): the shell's first
  // frame is laid out before Android reports the window, at no width and
  // no insets. The bar's tab width went negative there
  // (BoxConstraints w=-3.3 in the LayoutBuilder), the build threw, and the
  // bar kept that first frame's layout: drawn 10 dp from the bottom, over
  // the gesture handle, after the 24 dp inset arrived.
  testWidgets('the bar survives a zero-width first frame and settles '
      'above the gesture inset once the window is known', (tester) async {
    await _on(tester, _pixel, () async {
      final services = testServices(await testSession());
      Widget shell(double width, double bottom) => TestApp(
        services: services,
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 952),
            padding: EdgeInsets.only(bottom: bottom),
            viewPadding: EdgeInsets.only(bottom: bottom),
          ),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: width,
              height: 952,
              child: Scaffold(
                extendBody: true,
                bottomNavigationBar: DjlTabBar(
                  selected: DjlSection.explore,
                  onSelected: (_) {},
                ),
              ),
            ),
          ),
        ),
      );

      // The first frame: no width, no inset.
      await tester.pumpWidget(shell(0, 0));
      expect(tester.takeException(), isNull);

      // The window arrives: 427 dp wide with the 24 dp gesture inset.
      await tester.pumpWidget(shell(427, 24));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final bar = tester.getRect(_bar());
      expect(bar.bottom, 952);
      expect(tester.getRect(tab('Home')).bottom, lessThanOrEqualTo(952 - 24));
      expect(bar.width, greaterThan(0));
    });
  });

  testWidgets('a bare DjlTabBar measures its labels in the reader\'s weight '
      'so the width holds as the selection moves', (tester) async {
    await _on(tester, _pixel, () async {
      var selected = DjlSection.explore;
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession()),
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              extendBody: true,
              bottomNavigationBar: DjlTabBar(
                selected: selected,
                onSelected: (section) => setState(() => selected = section),
              ),
            ),
          ),
        ),
      );
      final before = tester.getRect(_bar());
      await tester.tap(tab('Profile'));
      await tester.pumpAndSettle();
      expect(selected, DjlSection.account);
      expect(tester.getRect(_bar()), before);
    });
  });
}

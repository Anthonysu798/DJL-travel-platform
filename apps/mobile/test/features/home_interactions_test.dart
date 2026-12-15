import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/core/offer_kind.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/account/presentation/pages/account_page.dart';
import 'package:djl_travel/features/home/presentation/pages/travel_home.dart';
import 'package:djl_travel/features/home/presentation/widgets/home_stay_form.dart';
import 'package:djl_travel/features/home/presentation/widgets/home_collection_sheet.dart';
import 'package:djl_travel/features/home/presentation/widgets/home_discovery.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/icons.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fakes.dart';
import '../support/finders.dart' show tab, routeText;
import 'home/fake_home_browse.dart';

Future<ScrollController> _openHome(
  WidgetTester tester, {
  FakeHomeBrowse? browse,
}) async {
  await tester.runAsync(loadBrandFonts);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(375, 667);
  const insets = FakeViewPadding(top: 24, bottom: 24);
  tester.view.padding = insets;
  tester.view.viewPadding = insets;
  addTearDown(tester.view.reset);
  final session = await testSession();
  final services = browse == null
      ? testServices(session)
      : AppServices.live(
          session,
          clock: () => DateTime(2027, 1, 7),
          homeBrowse: browse,
        );
  if (services.recentSearches case final searches?) {
    addTearDown(searches.dispose);
  }
  await tester.pumpWidget(TravelApp(services: services));
  await tester.pumpAndSettle();
  return tester.widget<TravelHome>(find.byType(TravelHome)).scroll;
}

Finder _sheetText(String text) =>
    find.descendant(of: find.byType(BottomSheet), matching: find.text(text));

void main() {
  testWidgets(
    'Home scrolls over the fixed waterfront without pinning the header',
    (tester) async {
      final scroll = await _openHome(tester);
      final bell = find.byTooltip('Notifications');
      final field = find.byType(HomeStayForm);
      final scene = find.descendant(
        of: find.byType(TravelHome),
        matching: find.byWidgetPredicate(
          (w) => w.key == const ValueKey('home-waterfront'),
        ),
      );
      double coverage() => tester
          .widget<Opacity>(find.byKey(const ValueKey('home-scroll-surface')))
          .opacity;
      expect(coverage(), 0);
      scroll.jumpTo(36);
      await tester.pump();
      expect(coverage(), .5);
      scroll.jumpTo(0);
      await tester.pump();
      final background = tester.getRect(scene);
      final headerY = tester.getTopLeft(bell).dy;
      final cardY = tester.getTopLeft(field).dy;
      await tester.dragFrom(const Offset(180, 380), const Offset(0, -180));
      await tester.pumpAndSettle();
      expect(scroll.offset, greaterThan(100));
      expect(coverage(), 1);
      final surface = tester.getRect(
        find.byKey(const ValueKey('home-scroll-surface')),
      );
      expect(surface.top, 0, reason: 'Cover the status area with the page');
      expect(surface.bottom, greaterThan(background.bottom));
      expect(tester.getRect(scene), background);
      expect(tester.getTopLeft(bell).dy, closeTo(headerY - scroll.offset, .1));
      expect(tester.getTopLeft(field).dy, closeTo(cardY - scroll.offset, .1));
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(coverage(), 0);
    },
  );

  testWidgets(
    'The Home avatar opens Profile and the bell opens Notifications',
    (tester) async {
      await _openHome(tester);
      final avatar = find.descendant(
        of: find.byType(TravelHome),
        matching: find.bySemanticsLabel('Profile'),
      );
      await tester.tap(avatar);
      await tester.pumpAndSettle();
      expect(find.byType(AccountPage), findsOneWidget);
      await tester.tap(tab('Home'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Notifications'), findsOneWidget);
      await tester.tap(find.text('Unread'));
      await tester.pumpAndSettle();
      expect(find.text('You’re all caught up'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(TravelHome), findsOneWidget);
    },
  );

  testWidgets(
    'Continue planning still opens a sheet and restores the chosen stay',
    (tester) async {
      final scroll = await _openHome(tester);
      await tester.drag(find.byType(TravelHome), const Offset(0, -320));
      await tester.pumpAndSettle();
      expect(scroll.offset, greaterThan(0));
      final seeAll = find.descendant(
        of: find.widgetWithText(Row, 'Continue planning').first,
        matching: find.text('See all'),
      );
      await Scrollable.ensureVisible(tester.element(seeAll), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(seeAll);
      await tester.pumpAndSettle();
      expect(_sheetText('Continue planning'), findsOneWidget);
      final choice = _sheetText('Québec City, QC');
      await tester.ensureVisible(choice);
      await tester.pumpAndSettle();
      await tester.tap(choice);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(scroll.offset, closeTo(0, .1));
      expect(
        find
            .descendant(
              of: find.byType(HomeStayForm),
              matching: find.text('Québec City, QC'),
            )
            .hitTestable(),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Popular destinations scrolls horizontally and filters saved places inline',
    (tester) async {
      final scroll = await _openHome(tester);
      final heading = find.text('Popular destinations');
      await Scrollable.ensureVisible(tester.element(heading), alignment: .3);
      await tester.pumpAndSettle();
      expect(heading.hitTestable(), findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(Row, 'Popular destinations').first,
          matching: find.text('See all'),
        ),
        findsNothing,
      );

      final save = find.byTooltip('Save Toronto');
      final remove = find.byTooltip('Remove from saved Toronto');
      final rail = Scrollable.of(tester.element(save), axis: Axis.horizontal);
      await tester.drag(save, const Offset(-150, 0));
      await tester.pumpAndSettle();
      expect(rail.position.pixels, greaterThan(0));
      await Scrollable.ensureVisible(tester.element(save), alignment: .5);
      await tester.pumpAndSettle();

      Future<void> tapInline(Finder target) async {
        await tester.tap(target.hitTestable());
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.byType(TravelHome), findsOneWidget);
      }

      await tapInline(save);
      expect(remove.hitTestable(), findsOneWidget);
      final heart = find.descendant(
        of: remove,
        matching: findTravelIcon(TravelIcons.saved),
      );
      expect(tester.widget<TravelIcon>(heart).color, const Color(0xffe62446));
      final filter = find.byTooltip('Saved destinations');
      await tapInline(filter);
      expect(find.byTooltip('Save Banff'), findsNothing);
      expect(remove.hitTestable(), findsOneWidget);
      await tapInline(find.text('Toronto'));
      expect(scroll.offset, closeTo(0, .1));
      expect(
        find
            .descendant(
              of: find.byType(HomeStayForm),
              matching: find.text('Toronto'),
            )
            .hitTestable(),
        findsOneWidget,
      );

      await Scrollable.ensureVisible(tester.element(remove), alignment: .5);
      await tester.pumpAndSettle();
      await tapInline(remove);
      expect(remove, findsNothing);
    },
  );

  testWidgets(
    'Filtering plans returns the original index, not the filtered index',
    (tester) async {
      await _openHome(tester);
      final result = showHomeCollection(
        tester.element(find.byType(TravelHome)),
        items: [
          for (final (name, flight) in [
            ('YYZ → YVR', true),
            ('Banff', false),
            ('YUL → CDG', true),
          ])
            (
              name: name,
              kind: flight ? OfferKind.flight : OfferKind.hotel,
              image: const SizedBox(),
              detail: 'January',
            ),
        ],
      );
      await tester.pumpAndSettle();
      expect(routeText('YYZ → YVR'), findsOneWidget);
      await tester.tap(_sheetText('Hotels'));
      await tester.pumpAndSettle();
      expect(routeText('YYZ → YVR'), findsNothing);
      await tester.tap(_sheetText('Banff'));
      await tester.pumpAndSettle();
      expect(await result, 1);
    },
  );

  testWidgets('A different weekend updates both dates for the selected drive', (
    tester,
  ) async {
    (String, DateTime, DateTime)? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeekendDrives(
            today: DateTime(2026, 12, 14),
            onChoose: (code, start, end) => selected = (code, start, end),
          ),
        ),
      ),
    );
    await tester.tap(find.text('25 – 27'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Whistler'));
    await tester.pumpAndSettle();
    expect(selected, ('YVR', DateTime(2026, 12, 25), DateTime(2026, 12, 27)));
  });

  testWidgets('Pulling down on Home requests fresh fares', (tester) async {
    final browse = FakeHomeBrowse();
    final scroll = await _openHome(tester, browse: browse);
    final previous = browse.fareCalls;
    await tester.timedDragFrom(
      const Offset(180, 145),
      const Offset(0, 440),
      const Duration(milliseconds: 500),
    );
    await tester.pumpAndSettle();
    expect(browse.fareCalls, previous + 1);
    expect(scroll.offset, closeTo(0, .1));
  });
}

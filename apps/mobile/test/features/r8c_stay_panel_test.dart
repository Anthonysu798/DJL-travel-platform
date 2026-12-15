// Round R8b merge, PM decision 130 (4): the hotel detail's stay panel row
// (the room, and the party on its baseline) wraps the party under the room
// instead of overflowing, at 310% on a 402 pt iPhone. Read with the test
// font (each glyph a square as wide as the text is tall), with which lane N
// found the 44 px overflow; lane N's AX5 Back circle tests no longer let it
// through. Synthetic data only.
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/features/hotels/presentation/widgets/hotel_kind_view.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show Reader, applyDevice, iPhone17Pro;
import '../support/drivers/hotel_search_driver.dart';
import '../support/fakes.dart';
import '../support/fixtures.dart';

const _platforms = [TargetPlatform.iOS, TargetPlatform.android];

String _name(TargetPlatform platform) =>
    platform == TargetPlatform.iOS ? 'iOS' : 'Android';

String _pct(double scale) => '${(scale * 100).round()}%';

void _view(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

Widget _app(
  Widget home, {
  double scale = 1,
  TargetPlatform platform = TargetPlatform.iOS,
}) => MaterialApp(
  theme: travelAppTheme(platform: platform),
  builder: (context, page) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: page!,
  ),
  home: home,
);

void main() {
  // -------------------------------------------------------------------------
  group('130 (4): the stay panel\'s room and party row never overflows', () {
    for (final platform in _platforms) {
      final scales = platform == TargetPlatform.iOS
          ? const [1.0, 1.5, 2.0, 3.1]
          : const [1.0, 1.5, 2.0];
      for (final scale in scales) {
        testWidgets('${_name(platform)} at ${_pct(scale)}: from 320 to 430 '
            'wide, the room and "2 guests" stay inside the panel', (
          tester,
        ) async {
          for (var width = 320.0; width <= 430; width += 22) {
            _view(tester, Size(width, 1200));
            await tester.pumpWidget(
              _app(
                const Scaffold(
                  body: SingleChildScrollView(
                    padding: EdgeInsets.all(DjlSpace.gutter),
                    child: HotelStayPanel(
                      details: {
                        'room': 'Synthetic garden room',
                        'guests': 2,
                        'checkIn': '2027-02-06',
                        'checkOut': '2027-02-08',
                      },
                    ),
                  ),
                ),
                platform: platform,
                scale: scale,
              ),
            );
            await tester.pump();
            expect(
              tester.takeException(),
              isNull,
              reason: '${width.round()} wide at ${_pct(scale)}',
            );
            final panel = tester.getRect(find.byType(HotelStayPanel));
            for (final words in ['Synthetic garden room', '2 guests']) {
              final rect = tester.getRect(find.text(words));
              expect(rect.left, greaterThanOrEqualTo(panel.left));
              expect(
                rect.right,
                lessThanOrEqualTo(panel.right + .01),
                reason: '"$words" at ${width.round()} wide',
              );
            }
          }
        });
      }
    }

    for (final scale in const [2.0, 3.1]) {
      testWidgets('iOS at ${_pct(scale)} on the 402 pt iPhone: the hotel '
          'detail reached through the app lays out its stay panel with no '
          'overflow', (tester) async {
        applyDevice(tester, iPhone17Pro, Reader(textScale: scale));
        tester.view.physicalSize = iPhone17Pro.physical;
        final services = testServices(await testSession());
        await tester.pumpWidget(TravelApp(services: services));
        await tester.pumpAndSettle();
        await hotelSearch.enterDestination(tester, 'Belize');
        await hotelSearch.search(tester);
        final card = find.text(hotelOffer.title).first;
        await tester.ensureVisible(card);
        await tester.pumpAndSettle();
        await tester.tap(card);
        await tester.pumpAndSettle();
        final panel = find.byType(HotelStayPanel);
        expect(panel, findsOneWidget);
        await tester.ensureVisible(panel);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final party = tester.getRect(
          find.descendant(of: panel, matching: find.text('2 guests')),
        );
        expect(party.right, lessThanOrEqualTo(tester.getRect(panel).right));
      }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
    }

    testWidgets('at 100% the party still sits beside the room, on its '
        'baseline', (tester) async {
      _view(tester, const Size(402, 1200));
      await tester.pumpWidget(
        _app(
          const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(DjlSpace.gutter),
              child: HotelStayPanel(
                details: {'room': 'Synthetic garden room', 'guests': 2},
              ),
            ),
          ),
        ),
      );
      final room = tester.getRect(find.text('Synthetic garden room'));
      final party = tester.getRect(find.text('2 guests'));
      expect(party.left, greaterThan(room.right));
      expect(party.top, lessThan(room.bottom));
    });
  });
}

// Round 10, lane P: pickers, calendar and places (PM decision 134 (1)).
//
// FB-IOS-2 and FAB-4: no partial glyph of a calendar (a month heading's
//   descender, the tops or bottoms of digits) ever shows under a dates
//   sheet's header or between the sheet's title and its fields, at open and
//   while the months scroll, and every dates sheet opens on a row boundary.
// FAB-1 (part): a day tap never changes the scroll offset, and the tapped
//   day stays where it was, in view.
// FIOS-M2 (part, decision 132 (19) as extended by 134 (1)): the guests,
//   passengers and driver-age titles are never drawn smaller than the row
//   labels under them.
// FAB-5: when the places read has failed, the destination picker shows one
//   quiet line instead of "Places we cover" and reads the places again as
//   it opens; typing still works.
//
// iOS and Android, at 100%, 150%, 175% and 200%, and AX5 (312%) on iOS,
// with animations on and with disableAnimations where motion is involved.
// Synthetic data only.
import 'dart:async';
import 'dart:math' as math;

import 'package:djl_contracts/djl_contracts.dart' show DriverAgeBand;

import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_format.dart';
import 'package:djl_travel/features/cars/presentation/pages/car_search_controller.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_labels.dart';
import 'package:djl_travel/features/cars/presentation/widgets/car_sheets.dart';
import 'package:djl_travel/features/flights/presentation/pages/flight_search_controller.dart';
import 'package:djl_travel/features/flights/presentation/widgets/flight_sheets.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_pickers.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotel_search_controller.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart';
import '../support/fakes.dart';
import 'home/fake_home_browse.dart';

/// The app's clock: the morning of Dec 10, 2026, so the dates sheets open
/// on January 2027 with December above it.
DateTime _now() => DateTime(2026, 12, 10, 9);

String _pct(double scale) => '${(scale * 100).round()}%';

/// The text sizes each rule is checked at: 100%, 150%, 175%, 200% and, on
/// iOS, AX5 (312%).
List<double> _scales(Device device) => [1, 1.5, 1.75, 2, if (device.ios) 3.12];

/// The three dates sheets.
enum _Sheet { hotel, flight, car }

/// Opens [sheet] on [device] at [scale], its search set to a stay, trip or
/// rental of Jan 10 to Jan 12, 2027 (the car's from its default dates), on
/// the end each sheet opens on from its first cell. Returns the day a tap
/// sets that shortens the fields (the end they show is cleared, or the
/// rental length goes).
Future<DateTime> _openDates(
  WidgetTester tester,
  Device device,
  double scale,
  _Sheet sheet, {
  bool reduced = false,
}) async {
  applyDevice(tester, device, Reader(textScale: scale, reduceMotion: reduced));
  tester.view.physicalSize = device.physical;
  late void Function(BuildContext) open;
  late DateTime shortening;
  switch (sheet) {
    case _Sheet.hotel:
      final search =
          HotelSearchController(repository: FakeHotelsRepository(), clock: _now)
            ..chooseRange(
              checkIn: DateTime(2027, 1, 10),
              checkOut: DateTime(2027, 1, 12),
            );
      addTearDown(search.dispose);
      open = (context) => showStayDatesPicker(context, search, checkOut: false);
      // A check-in after the check-out clears it.
      shortening = DateTime(2027, 1, 14);
    case _Sheet.flight:
      final search =
          FlightSearchController(
            repository: FakeFlightsRepository(),
            clock: _now,
          )..chooseDates(
            depart: DateTime(2027, 1, 10),
            returnDate: DateTime(2027, 1, 12),
          );
      addTearDown(search.dispose);
      open = (context) => showFlightDatesSheet(context, search);
      // A departure after the return clears it.
      shortening = DateTime(2027, 1, 14);
    case _Sheet.car:
      final search = CarSearchController(
        repository: FakeCarsRepository(),
        clock: _now,
      );
      addTearDown(search.dispose);
      open = (context) => showRentalDatesSheet(context, search, pickup: false);
      // A drop-off on the pick-up day: no rental length to show.
      shortening = search.pickupDate;
  }
  await tester.pumpWidget(
    themed(
      device,
      Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => open(context),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  return shortening;
}

/// The scroll that holds the months.
Finder get _months => find
    .ancestor(
      of: find.byType(RangeCalendar).first,
      matching: find.byType(Scrollable),
    )
    .first;

ScrollPosition _position(WidgetTester tester) =>
    tester.state<ScrollableState>(_months).position;

/// The global rect [box] is drawn in.
Rect _globalRect(RenderBox box) => Rect.fromPoints(
  box.localToGlobal(Offset.zero),
  box.localToGlobal(box.size.bottomRight(Offset.zero)),
);

/// What covers the top of the months: the pinned header or the floating
/// fields, as drawn (null where nothing does).
Rect? _cover(WidgetTester tester) {
  final pinned = find.descendant(
    of: _months,
    matching: find.byType(OpaqueEdge),
  );
  if (pinned.evaluate().isNotEmpty) return tester.getRect(pinned.first);
  final floating = find.descendant(
    of: _months,
    matching: find.byType(FloatingSheetFields),
  );
  if (floating.evaluate().isEmpty) return null;
  final sliver = tester.renderObject<RenderFloatingSheetFields>(floating.first);
  if (!(sliver.geometry?.visible ?? false)) return null;
  return _globalRect(sliver.child!);
}

/// The edge under which the months show: the bottom of what covers them,
/// or the top of the scroll.
double _edge(WidgetTester tester) {
  final top = tester.getRect(_months).top;
  final cover = _cover(tester);
  return cover == null ? top : math.max(top, cover.bottom);
}

/// Every paragraph of the calendars on screen, with its global rect.
List<Rect> _calendarText(WidgetTester tester) => [
  for (final paragraph in tester.renderObjectList<RenderParagraph>(
    find.descendant(
      of: find.byType(RangeCalendar),
      matching: find.byType(RichText),
    ),
  ))
    if (paragraph.attached && paragraph.hasSize) _globalRect(paragraph),
];

/// Whether [rect] is cut by the horizontal line at [y].
bool _cutAt(Rect rect, double y) => rect.top < y - .01 && rect.bottom > y + .01;

/// Checks the screen as drawn: inside each calendar paragraph cut by the
/// edge under the header, the part below the edge is all Paper (nothing of
/// it is drawn), and the band between the top of the scroll and a header
/// drawn below it is Paper too.
Future<void> _expectNoCutGlyph(
  WidgetTester tester,
  Device device,
  String when,
) async {
  final viewport = tester.getRect(_months);
  final edge = _edge(tester);
  final cover = _cover(tester);
  final image = await tester.runAsync(
    () => captureImage(find.byType(MaterialApp).evaluate().single),
  );
  final bytes = (await tester.runAsync(() => image!.toByteData()))!;
  final width = image!.width;
  final ratio = device.ratio;
  int ink(Rect rect) {
    var count = 0;
    final top = (rect.top * ratio).ceil();
    final bottom = (rect.bottom * ratio).floor();
    final left = math.max(0, (rect.left * ratio).floor());
    final right = math.min(width, (rect.right * ratio).ceil());
    for (var y = top; y < bottom; y++) {
      for (var x = left; x < right; x++) {
        final i = (y * width + x) * 4;
        final sum =
            bytes.getUint8(i) + bytes.getUint8(i + 1) + bytes.getUint8(i + 2);
        if (sum < 690) count++;
      }
    }
    return count;
  }

  for (final rect in _calendarText(tester)) {
    if (!_cutAt(rect, edge)) continue;
    final shown = Rect.fromLTRB(
      rect.left,
      edge,
      rect.right,
      math.min(rect.bottom, viewport.bottom),
    );
    expect(
      ink(shown),
      0,
      reason:
          '$when: a calendar paragraph at $rect is cut by the edge at '
          '$edge and drawn under it',
    );
  }
  if (cover != null && cover.top > viewport.top + 1 / ratio) {
    expect(
      ink(Rect.fromLTRB(24, viewport.top, viewport.width - 24, cover.top)),
      0,
      reason: '$when: something shows between the title and the fields',
    );
  }
  image.dispose();
}

void main() {
  setUpAll(loadBrandFonts);

  // -----------------------------------------------------------------------
  // FB-IOS-2 and FAB-4: no partial glyph under the header; open on a row
  // boundary.
  // -----------------------------------------------------------------------
  group('134 (1) FB-IOS-2 / FAB-4: no cut calendar row under the header', () {
    for (final device in devices) {
      for (final scale in _scales(device)) {
        for (final sheet in _Sheet.values) {
          testWidgets('${device.name} ${sheet.name} at ${_pct(scale)}: opens '
              'on a row boundary', (tester) async {
            await _openDates(tester, device, scale, sheet);
            final edge = _edge(tester);
            for (final rect in _calendarText(tester)) {
              expect(
                _cutAt(rect, edge),
                isFalse,
                reason: 'the edge at $edge cuts a calendar paragraph at $rect',
              );
            }
            await _expectNoCutGlyph(tester, device, 'at open');
          });

          testWidgets('${device.name} ${sheet.name} at ${_pct(scale)}: no '
              'partial glyph while the months scroll', (tester) async {
            await _openDates(tester, device, scale, sheet);
            // Odd amounts, so rows stop across the edge.
            await tester.drag(_months, const Offset(0, -173.7));
            await tester.pumpAndSettle();
            await _expectNoCutGlyph(tester, device, 'after scrolling on');
            await tester.drag(_months, const Offset(0, 91.3));
            await tester.pumpAndSettle();
            await _expectNoCutGlyph(tester, device, 'after scrolling back');
            await tester.fling(_months, const Offset(0, -260), 900);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 48));
            await _expectNoCutGlyph(tester, device, 'mid-fling');
            await tester.pumpAndSettle();
            await tester.drag(_months, const Offset(0, 57.9));
            await tester.pump(const Duration(milliseconds: 16));
            await _expectNoCutGlyph(tester, device, 'while scrolling back');
            await tester.pumpAndSettle();
          });
        }
      }
    }
  });

  group('134 (1) FB-IOS-2: the band under the header takes no touches', () {
    for (final device in devices) {
      testWidgets('${device.name}: a day left out under the header is not '
          'tapped through the band', (tester) async {
        await _openDates(tester, device, 1, _Sheet.hotel);
        final position = _position(tester);
        // Scroll so the header's edge cuts a week row.
        final edge = _edge(tester);
        final week = tester.getRect(
          find.bySemanticsLabel(RegExp('^${spokenDay(DateTime(2027, 1, 17))}')),
        );
        position.jumpTo(position.pixels + (week.top - edge) + week.height / 2);
        await tester.pumpAndSettle();
        final cut = tester.getRect(
          find.bySemanticsLabel(RegExp('^${spokenDay(DateTime(2027, 1, 17))}')),
        );
        expect(_cutAt(cut, _edge(tester)), isTrue);
        await tester.tapAt(
          Offset(cut.center.dx, (_edge(tester) + cut.bottom) / 2),
        );
        await tester.pumpAndSettle();
        // The check-in is still Jan 10: the hidden day took no tap.
        expect(
          find.bySemanticsLabel(
            RegExp('^${spokenDay(DateTime(2027, 1, 17))}.*check-in'),
          ),
          findsNothing,
        );
      });
    }
  });

  // -----------------------------------------------------------------------
  // FAB-1 (part): a day tap never moves the scroll or the tapped day.
  // -----------------------------------------------------------------------
  group('134 (1) FAB-1: a day tap never changes the scroll offset', () {
    for (final device in devices) {
      for (final scale in _scales(device)) {
        for (final reduced in [false, true]) {
          for (final sheet in _Sheet.values) {
            testWidgets('${device.name} ${sheet.name} at ${_pct(scale)}'
                '${reduced ? ' (reduced motion)' : ''}: the tapped day stays '
                'where it was', (tester) async {
              final day = await _openDates(
                tester,
                device,
                scale,
                sheet,
                reduced: reduced,
              );
              final cell = find.bySemanticsLabel(
                RegExp('^${RegExp.escape(spokenDay(day))}'),
              );
              final viewport = tester.getRect(_months);
              final position = _position(tester);
              // Bring the day whole under the header, if the sheet did not
              // open on it.
              var before = tester.getRect(cell.first);
              final edge = _edge(tester);
              if (before.top < edge || before.bottom > viewport.bottom) {
                position.jumpTo(position.pixels + before.top - edge - 8);
                await tester.pumpAndSettle();
                before = tester.getRect(cell.first);
              }
              final pixels = position.pixels;
              await tester.tap(cell.first);
              await tester.pump();
              expect(position.pixels, pixels);
              await tester.pumpAndSettle();
              expect(position.pixels, pixels);
              final after = tester.getRect(cell.first);
              expect(after.top, moreOrLessEquals(before.top, epsilon: .01));
              expect(after.top, greaterThanOrEqualTo(_edge(tester) - .01));
              expect(after.bottom, lessThanOrEqualTo(viewport.bottom + .01));
            });
          }
        }
      }
    }
  });

  // -----------------------------------------------------------------------
  // FIOS-M2 (part): picker titles never smaller than their row labels.
  // -----------------------------------------------------------------------
  group('134 (1) FIOS-M2: picker titles never smaller than their labels', () {
    double drawnSize(RenderParagraph paragraph) {
      double? size;
      paragraph.text.visitChildren((span) {
        if (span is TextSpan && span.style?.fontSize != null) {
          size = span.style!.fontSize;
          return false;
        }
        return true;
      });
      size ??= paragraph.text.style?.fontSize ?? 14;
      return paragraph.textScaler.scale(size!);
    }

    final sheets = <String, (void Function(BuildContext), List<String>)>{
      'guests': (
        (context) => showGuestsPicker(
          context,
          HotelSearchController(
            repository: FakeHotelsRepository(),
            clock: _now,
          ),
        ),
        ['Guests'],
      ),
      'passengers': (
        (context) => showFlightPartySheet(
          context,
          FlightSearchController(
            repository: FakeFlightsRepository(),
            clock: _now,
          ),
        ),
        ['Passengers', ...cabins],
      ),
      'driver age': (
        (context) => showDriverAgeSheet(
          context,
          CarSearchController(repository: FakeCarsRepository(), clock: _now),
        ),
        [for (final band in DriverAgeBand.values) CarLabels.driverAge(band)],
      ),
    };
    for (final device in devices) {
      for (final scale in [1.0, 1.5, 2.0, if (device.ios) 3.12]) {
        for (final MapEntry(key: name, value: (open, labels))
            in sheets.entries) {
          testWidgets('${device.name} $name at ${_pct(scale)}', (tester) async {
            applyDevice(tester, device, Reader(textScale: scale));
            tester.view.physicalSize = device.physical;
            await tester.pumpWidget(
              themed(
                device,
                Builder(
                  builder: (context) => Center(
                    child: TextButton(
                      onPressed: () => open(context),
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            );
            await tester.tap(find.text('Open'));
            await tester.pumpAndSettle();
            final title = tester
                .renderObjectList<RenderParagraph>(
                  find.descendant(
                    of: find.byType(BottomSheet),
                    matching: find.byType(RichText),
                  ),
                )
                .first;
            final titleSize = drawnSize(title);
            for (final label in labels) {
              final paragraph = tester.renderObject<RenderParagraph>(
                find
                    .descendant(
                      of: find.byType(BottomSheet),
                      matching: find.text(label),
                    )
                    .first,
              );
              expect(
                titleSize,
                greaterThanOrEqualTo(drawnSize(paragraph) - .01),
                reason:
                    'the title is drawn at $titleSize, "$label" at '
                    '${drawnSize(paragraph)}',
              );
            }
          });
        }
      }
    }
  });

  // -----------------------------------------------------------------------
  // FAB-5: the places read failed.
  // -----------------------------------------------------------------------
  group('134 (1) FAB-5: the destination picker after a failed places read', () {
    Future<HotelSearchController> openPicker(
      WidgetTester tester,
      Device device,
      double scale,
    ) async {
      applyDevice(tester, device, Reader(textScale: scale));
      tester.view.physicalSize = device.physical;
      final search = HotelSearchController(
        repository: FakeHotelsRepository(),
        clock: _now,
      );
      addTearDown(search.dispose);
      return search;
    }

    Future<void> show(
      WidgetTester tester,
      Device device,
      HotelSearchController search,
    ) async {
      await tester.pumpWidget(
        themed(
          device,
          Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showDestinationPicker(context, search),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    const toronto = DestinationSuggestion(
      city: 'Toronto',
      region: 'Canada',
      stays: 2,
    );

    for (final device in devices) {
      for (final scale in [1.0, 2.0, if (device.ios) 3.12]) {
        testWidgets('${device.name} at ${_pct(scale)}: one quiet line, the '
            'places read again on open, typing still works', (tester) async {
          final search = await openPicker(tester, device, scale);
          var reads = 0;
          final answer = Completer<void>();
          Future<void> reread() async {
            reads++;
            search.reportPlaces(const [], reading: true);
            await answer.future;
            search.reportPlaces(const [toronto]);
          }

          search.reportPlaces(const [], failed: true, reread: reread);
          await show(tester, device, search);
          expect(find.text(placesFailedLine), findsOneWidget);
          expect(find.text('Places we cover'), findsNothing);
          expect(reads, 1);
          // Typing still works while the places are read again.
          await tester.enterText(find.byType(EditableText), 'Lisbon');
          await tester.pump();
          expect(find.text('Lisbon'), findsOneWidget);
          expect(find.text(placesFailedLine), findsOneWidget);
          // The read answers: the places replace the line.
          await tester.enterText(find.byType(EditableText), '');
          answer.complete();
          await tester.pumpAndSettle();
          expect(find.text(placesFailedLine), findsNothing);
          expect(find.text('Places we cover'), findsOneWidget);
          expect(find.text('Toronto'), findsOneWidget);
        });

        testWidgets('${device.name} at ${_pct(scale)}: a read that fails '
            'again keeps the line', (tester) async {
          final search = await openPicker(tester, device, scale);
          var reads = 0;
          Future<void> reread() async {
            reads++;
            search.reportPlaces(const [], reading: true);
            await Future<void>.delayed(Duration.zero);
            search.reportPlaces(const [], failed: true);
          }

          search.reportPlaces(const [], failed: true, reread: reread);
          await show(tester, device, search);
          await tester.pumpAndSettle();
          expect(reads, 1);
          expect(find.text(placesFailedLine), findsOneWidget);
          expect(find.text('Places we cover'), findsNothing);
        });
      }

      testWidgets('${device.name}: places that loaded are not read again', (
        tester,
      ) async {
        final search = await openPicker(tester, device, 1);
        var reads = 0;
        search.reportPlaces(const [toronto], reread: () async => reads++);
        await show(tester, device, search);
        expect(reads, 0);
        expect(find.text(placesFailedLine), findsNothing);
        expect(find.text('Places we cover'), findsOneWidget);
      });
    }
  });

  // The picker over a screen that listens to the boards (Explore): the
  // re-read never notifies that screen while the picker is being built.
  group('134 (1) FAB-5: the re-read under a screen that shows the boards', () {
    for (final device in devices) {
      for (final reduced in [false, true]) {
        testWidgets('${device.name}${reduced ? ' (reduced motion)' : ''}: '
            'opening the picker reads the places again, and they replace the '
            'line', (tester) async {
          applyDevice(tester, device, Reader(reduceMotion: reduced));
          tester.view.physicalSize = device.physical;
          var failing = true;
          final answer = Completer<void>();
          final browse = FakeHomeBrowse(
            stays: () async {
              if (failing) throw StateError('offline (synthetic)');
              await answer.future;
              return sampleCatalog();
            },
          );
          final base = testServices(await testSession());
          final searches = ExploreSearches(
            AppServices(
              session: base.session,
              hotels: base.hotels,
              flights: base.flights,
              cars: base.cars,
              checkout: base.checkout,
              trips: base.trips,
              account: base.account,
              clock: base.clock,
              homeBrowse: browse,
            ),
          );
          addTearDown(searches.dispose);
          await tester.pumpWidget(
            themed(
              device,
              ListenableBuilder(
                listenable: searches.boards,
                builder: (context, _) => Center(
                  child: TextButton(
                    onPressed: () =>
                        showDestinationPicker(context, searches.hotels),
                    child: Text('Open ${searches.boards.phase.name}'),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(searches.hotels.placesFailed, isTrue);
          failing = false;
          await tester.tap(find.textContaining('Open'));
          await tester.pump();
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(browse.stayCalls, 2);
          expect(find.text(placesFailedLine), findsOneWidget);
          answer.complete();
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text(placesFailedLine), findsNothing);
          expect(find.text('Places we cover'), findsOneWidget);
        });
      }
    }
  });

  // Explore wires its boards read to the picker: a failed board read is
  // reported as failed, and the picker's re-read is the board read.
  group('134 (1) FAB-5: Explore reports its places read', () {
    test('a failed read, then a read again that answers', () async {
      var failing = true;
      final browse = FakeHomeBrowse(
        stays: () async {
          if (failing) throw StateError('offline (synthetic)');
          return sampleCatalog();
        },
      );
      final base = testServices(await testSession());
      final searches = ExploreSearches(
        AppServices(
          session: base.session,
          hotels: base.hotels,
          flights: base.flights,
          cars: base.cars,
          checkout: base.checkout,
          trips: base.trips,
          account: base.account,
          clock: base.clock,
          homeBrowse: browse,
        ),
      );
      addTearDown(searches.dispose);
      await pumpEventQueue();
      expect(browse.stayCalls, 1);
      expect(searches.hotels.placesFailed, isTrue);
      expect(searches.hotels.places, isEmpty);
      failing = false;
      final read = searches.hotels.rereadPlaces!();
      // While it runs, the failure stays said.
      expect(searches.hotels.placesFailed, isTrue);
      await read;
      expect(browse.stayCalls, 2);
      expect(searches.hotels.placesFailed, isFalse);
      expect(searches.hotels.places, isNotEmpty);
    });
  });
}

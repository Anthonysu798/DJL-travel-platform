// P1 screen goldens: Explore, the hotel pickers, hotel results and hotel
// detail (docs/design/mobile.md 6.4 to 6.7) and the receipt's hotel
// booking details (6.11, 6.13) on iOS and Android, each
// screen's primary state at 100% and 200% text (Explore at 150% and hotel
// detail at 130% as the spec names them), and every listed state at 100%.
// Real widgets, synthetic data, Geist loaded through the harness. Update
// with:
//   flutter test test/goldens/p1_goldens_test.dart --update-goldens
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/features/home/presentation/widgets/home_stay_form.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/recent_searches.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/hotels/presentation/widgets/hotel_kind_view.dart';
import 'package:djl_travel/shared/offer_kinds/offer_kind_view.dart'
    show TripSectionsState;
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/home/fake_home_browse.dart';
import '../support/drivers/hotel_search_driver.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';
import 'harness.dart';

/// The photographs the screens show, precached so they are in the PNGs.
const _images = <ImageProvider>[
  AssetImage('assets/images/home/hero-cove.webp'),
  AssetImage('assets/images/destinations/toronto-160.webp'),
  AssetImage('assets/images/destinations/vancouver-160.webp'),
  AssetImage('assets/images/destinations/banff-160.webp'),
  AssetImage('assets/images/destinations/quebec-city-160.webp'),
  AssetImage('assets/images/destinations/london-160.webp'),
  AssetImage('assets/images/stays/harbourfront.webp'),
  AssetImage('assets/images/stays/yorkville-court.webp'),
  AssetImage('assets/images/stays/coal-harbour.webp'),
  AssetImage('assets/images/stays/banff-pines.webp'),
  AssetImage('assets/images/stays/maison-rempart.webp'),
  AssetImage('assets/images/stays/southbank-house.webp'),
];

/// A cancellation tier with its Toronto deadline.
Map<String, dynamic> _tier(String tier, {int fee = 2500}) => {
  'tier': tier,
  'feeMinor': tier == 'free' ? 0 : fee,
  'deadlineAt': tier == 'none' ? null : '2027-02-05T20:00:00.000Z',
};

/// A Toronto stay as the API sends it for Feb 6 to Feb 8, 2027.
Offer _toronto({
  String id = 'hotel-toronto-harbourfront',
  String title = 'The Harbourfront',
  String photo = 'harbourfront',
  String room = 'Lake View King',
  int total = 48600,
  int fee = 0,
  Map<String, dynamic>? cancellation,
  List<String> capabilities = const ['book', 'cancel'],
}) => Offer.fromJson({
  ...hotelOffer.toJson(),
  'id': id,
  'title': title,
  'subtitle': 'Toronto, Ontario, Canada',
  'totalMinor': total,
  'baseMinor': total - 5600,
  'taxMinor': 5600,
  'unitMinor': total ~/ 2,
  'propertyFeeMinor': fee,
  'capabilities': capabilities,
  'terms': 'Cancel before the deadline for a refund less a USD 25.00 fee.',
  'details': {
    ...hotelOffer.details,
    'guests': 1,
    'room': room,
    'photoPath': '/images/stays/$photo.webp',
    'category': 'waterfront',
    'amenities': ['Wi-Fi', 'Air conditioning', 'Pool'],
    'timeZone': 'America/Toronto',
    'localCheckInTime': '15:00',
    'localCheckOutTime': '11:00',
    'cancellationDeadline': '2027-02-05T15:00:00',
    'cancellationTimeZone': 'America/Toronto',
    'cancellationDeadlineAt': '2027-02-05T20:00:00.000Z',
    'cancellation': ?cancellation,
  },
});

final _stays = [
  _toronto(cancellation: _tier('fee')),
  _toronto(
    id: 'hotel-toronto-yorkville',
    title: 'Yorkville Court',
    photo: 'yorkville-court',
    room: 'Studio King',
    total: 42700,
    fee: 1500,
    cancellation: _tier('free'),
  ),
];

/// The board catalog: photographed stays across the web's places.
List<Offer> _catalog() => [
  ...sampleCatalog().take(3),
  sampleStay(
    id: 'stay-coal-harbour',
    title: 'Coal Harbour House',
    subtitle: 'Vancouver, British Columbia, Canada',
    photo: 'coal-harbour',
    totalMinor: 54200,
  ),
  sampleStay(
    id: 'stay-rempart',
    title: 'Maison du Rempart',
    subtitle: 'Québec City, Quebec, Canada',
    photo: 'maison-rempart',
    totalMinor: 39600,
  ),
  sampleCatalog()[3],
];

Future<AppServices> _services({
  FakeHotelsRepository? hotels,
  HomeBrowse? browse,
  RecentSearches? recents,
  DateTime? today,
}) async {
  final base = testServices(
    await testSession(),
    hotels: hotels ?? FakeHotelsRepository((_) async => _stays),
    today: today,
  );
  return AppServices(
    session: base.session,
    hotels: base.hotels,
    flights: base.flights,
    cars: base.cars,
    checkout: base.checkout,
    trips: base.trips,
    account: base.account,
    clock: base.clock,
    homeBrowse: browse,
    recentSearches: recents,
  );
}

/// Renders [screen] (the home shell by default) on [device] with [reader],
/// lets [prepare] drive it to the state under test, and compares the frame
/// with `p1/<device>/<name>.png`. The harness's fonts, shadows, device
/// chrome and fixed settle are used as in `shootScreen`; the screen runs
/// with [AppScope], so the home shell's router pushes the results.
Future<void> _shoot(
  WidgetTester tester, {
  required String name,
  required Device device,
  Reader reader = const Reader(),
  AppServices? services,
  Widget Function(AppServices services)? screen,
  Future<void> Function(WidgetTester tester)? prepare,
  double? heightPt,
  bool light = false,
}) async {
  await tester.runAsync(loadBrandFonts);
  applyDevice(tester, device, reader);
  final height = heightPt ?? device.logical.height;
  tester.view.physicalSize = Size(device.physical.width, height * device.ratio);
  final scope = services ?? await _services();
  debugDisableShadows = false;
  try {
    await tester.pumpWidget(
      AppScope(
        services: scope,
        child: themed(
          device,
          DeviceChrome(
            device: device,
            light: light,
            child: screen?.call(scope) ?? HomeShell(services: scope),
          ),
          ground: DjlColor.paper,
        ),
      ),
    );
    await precache(tester, _images);
    await settle(tester);
    if (prepare != null) {
      await prepare(tester);
      await settle(tester);
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('p1/${device.name}/$name.png'),
    );
  } finally {
    debugDisableShadows = true;
  }
}

/// Fills the destination and brings Home back to the top.
Future<void> _fill(WidgetTester tester) async {
  await hotelSearch.enterDestination(tester, 'Toronto');
  final scroll = Scrollable.of(
    tester.element(find.byKey(const ValueKey('home-ticket'))),
    axis: Axis.vertical,
  );
  scroll.position.jumpTo(0);
  await tester.pumpAndSettle();
}

Future<void> _results(WidgetTester tester) async {
  await _fill(tester);
  await hotelSearch.search(tester);
}

Future<void> _clearStay(WidgetTester tester) async {
  tester
      .widget<HomeStayForm>(find.byType(HomeStayForm))
      .searches
      .hotels
      .setDestination('');
  await tester.pump();
}

/// Taps "Refundable only" and holds the re-search on [answer].
Future<void> Function(WidgetTester) _refine(
  FakeHotelsRepository hotels,
  Future<List<Offer>> Function() answer,
) => (tester) async {
  await _results(tester);
  hotels.handler = (_) => answer();
  await tester.tap(chip('Refundable only'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
};

/// The hotel detail as the app opens it: pushed over the results, so its
/// glass back (iOS) or back arrow (Android) shows over the photo.
Widget _detail(Offer offer) => Navigator(
  onGenerateInitialRoutes: (_, _) => [
    MaterialPageRoute<void>(
      builder: (_) => const ColoredBox(color: DjlColor.desk),
    ),
    MaterialPageRoute<void>(builder: (_) => hotelOfferDetails(offer)),
  ],
);

/// The receipt's hotel booking details (mobile.md 6.11, 6.13): a live stay,
/// a cancelled one (struck dates, muted route) and one without local times,
/// each on a white document on the Desk.
Widget _tripSections(AppServices services) {
  Trip stay({required String status, bool timed = true}) => Trip(
    id: 'SYN-7Q4K-28MX',
    kind: 'hotel',
    title: 'The Harbourfront',
    status: status,
    supplierStatus: 'accepted',
    paymentStatus: 'captured',
    riskStatus: 'allow',
    currency: 'USD',
    totalMinor: 48600,
    refundedMinor: 0,
    version: 1,
    terms: 'Synthetic terms.',
    details: {
      'checkIn': '2027-02-06',
      'checkOut': '2027-02-08',
      'nights': 2,
      'guests': 1,
      'room': 'Lake View King',
      'timeZone': 'America/Toronto',
      if (timed) ...{'localCheckInTime': '15:00', 'localCheckOutTime': '11:00'},
    },
  );
  const view = HotelKindView();
  return Scaffold(
    backgroundColor: DjlColor.desk,
    body: SafeArea(
      child: Builder(
        builder: (context) => ListView(
          padding: const EdgeInsets.all(DjlSpace.lg),
          children: [
            for (final (trip, state) in [
              (stay(status: 'confirmed'), TripSectionsState.live),
              (
                stay(status: 'cancelled'),
                const TripSectionsState(cancelled: true),
              ),
              (stay(status: 'confirmed', timed: false), TripSectionsState.live),
            ]) ...[
              DjlDocument(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: view.tripSectionsFor(context, trip, state),
                ),
              ),
              const SizedBox(height: DjlSpace.lg),
            ],
          ],
        ),
      ),
    ),
  );
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final device in devices) {
    group(device.name, () {
      // Explore: the filled hotel ticket over the cove, boards loaded.
      for (final scale in [1.0, 2.0, if (device.ios) 1.5]) {
        final reader = Reader(textScale: scale);
        testWidgets('explore at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            name: 'explore_${reader.tag}',
            device: device,
            reader: reader,
            services: await _services(
              browse: FakeHomeBrowse(stays: () async => _catalog()),
            ),
            prepare: _fill,
          );
        });
      }

      testWidgets('explore, empty ticket, boards loading', (tester) async {
        await _shoot(
          tester,
          name: 'explore_empty_100',
          device: device,
          services: await _services(browse: FakeHomeBrowse(stays: never)),
          prepare: _clearStay,
        );
      });

      testWidgets('explore, invalid ticket', (tester) async {
        await _shoot(
          tester,
          name: 'explore_invalid_100',
          device: device,
          prepare: (tester) async {
            await _clearStay(tester);
            await tester.tap(find.text('Search hotels'));
            await tester.pump();
          },
        );
      });

      testWidgets('hotel destination picker', (tester) async {
        final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
        final services = await _services(
          browse: FakeHomeBrowse(stays: () async => _catalog()),
          recents: recents,
        );
        await recents.add(
          RecentSearch(
            vertical: 'hotel',
            place: 'Halifax',
            start: DateTime(2027, 3, 12),
            end: DateTime(2027, 3, 14),
            party: 2,
          ),
        );
        await _shoot(
          tester,
          name: 'destination_picker_100',
          device: device,
          services: services,
          prepare: hotelSearch.openDestination,
        );
      });

      testWidgets('hotel dates picker', (tester) async {
        await _shoot(
          tester,
          name: 'dates_picker_100',
          device: device,
          prepare: (tester) async {
            await tester.tap(cell('Check-out'));
            await tester.pumpAndSettle();
          },
        );
      });

      testWidgets('hotel guests picker', (tester) async {
        await _shoot(
          tester,
          name: 'guests_picker_100',
          device: device,
          prepare: (tester) async {
            await tester.tap(cell('Guests'));
            await tester.pumpAndSettle();
          },
        );
      });

      // Hotel results: two Toronto stays, fee and free tiers.
      for (final scale in const [1.0, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('hotel results at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            name: 'hotel_results_${reader.tag}',
            device: device,
            reader: reader,
            prepare: _results,
          );
        });
      }

      testWidgets('hotel results updating', (tester) async {
        final hotels = FakeHotelsRepository((_) async => _stays);
        await _shoot(
          tester,
          name: 'hotel_results_updating_100',
          device: device,
          services: await _services(hotels: hotels),
          prepare: _refine(hotels, never),
        );
      });

      testWidgets('hotel results, a failed re-search under Retry-After', (
        tester,
      ) async {
        final hotels = FakeHotelsRepository((_) async => _stays);
        await _shoot(
          tester,
          name: 'hotel_results_failure_100',
          device: device,
          services: await _services(hotels: hotels),
          prepare: _refine(
            hotels,
            () async => throw TravelFailure.fromResponse(429, {
              'error': {'code': 'RATE_LIMITED', 'message': 'x'},
            }, retryAfter: '14'),
          ),
        );
      });

      testWidgets('hotel results, empty with the filter on', (tester) async {
        final hotels = FakeHotelsRepository((_) async => _stays);
        await _shoot(
          tester,
          name: 'hotel_results_empty_100',
          device: device,
          services: await _services(hotels: hotels),
          prepare: _refine(hotels, () async => const []),
        );
      });

      // Hotel detail with the price stub.
      for (final scale in [1.0, 2.0, if (device.ios) 1.3]) {
        final reader = Reader(textScale: scale);
        testWidgets('hotel detail at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            name: 'hotel_detail_${reader.tag}',
            device: device,
            reader: reader,
            screen: (_) => _detail(_stays.first),
          );
        });
      }

      for (final scale in const [1.0, 2.0]) {
        final reader = Reader(textScale: scale);
        testWidgets('hotel receipt sections at ${reader.tag}%', (tester) async {
          await _shoot(
            tester,
            name: 'hotel_trip_sections_${reader.tag}',
            device: device,
            reader: reader,
            screen: _tripSections,
          );
        });
      }

      testWidgets('price details sheet', (tester) async {
        await _shoot(
          tester,
          name: 'price_details_sheet_100',
          device: device,
          screen: (_) => _detail(_stays.first),
          prepare: (tester) async {
            await tester.tap(keptText('2 nights · Feb 6 – 8'));
            await tester.pump();
          },
        );
      });
    });
  }

  // iOS-only states.
  testWidgets('explore, the whole page', (tester) async {
    final recents = RecentSearches(clock: () => DateTime(2027, 1, 7, 9));
    final services = await _services(
      browse: FakeHomeBrowse(stays: () async => _catalog()),
      recents: recents,
    );
    // A hotel search, which the Hotels vertical lists (PM decision 102).
    await recents.add(
      RecentSearch(
        vertical: 'hotel',
        place: 'Halifax',
        start: DateTime(2027, 3, 12),
        end: DateTime(2027, 3, 14),
        party: 2,
      ),
    );
    await _shoot(
      tester,
      name: 'explore_full_100',
      device: iPhone17Pro,
      services: services,
      heightPt: 2300,
      prepare: _fill,
    );
  });

  testWidgets('explore, live prices unavailable', (tester) async {
    await _shoot(
      tester,
      name: 'explore_boards_failed_100',
      device: iPhone17Pro,
      services: await _services(
        browse: FakeHomeBrowse(
          stays: () async => throw const TravelFailure('offline'),
        ),
      ),
      // Missing catalog suggestions are explained inside the picker.
      prepare: hotelSearch.openDestination,
    );
  });

  testWidgets('explore, a search held by Retry-After', (tester) async {
    await _shoot(
      tester,
      name: 'explore_retry_after_100',
      device: iPhone17Pro,
      services: await _services(
        hotels: FakeHotelsRepository(
          (_) async => throw TravelFailure.fromResponse(429, {
            'error': {'code': 'RATE_LIMITED', 'message': 'x'},
          }, retryAfter: '14'),
        ),
      ),
      prepare: (tester) async {
        await _fill(tester);
        await hotelSearch.search(tester);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Try again in ', findRichText: true),
          findsWidgets,
        );
      },
    );
  });

  testWidgets('dates over 30 nights', (tester) async {
    await _shoot(
      tester,
      name: 'dates_picker_over30_100',
      device: iPhone17Pro,
      prepare: (tester) async {
        await tester.tap(cell('Check-out'));
        await tester.pumpAndSettle();
        await hotelSearch.tapDay(tester, DateTime(2027, 3, 12));
      },
    );
  });

  testWidgets('hotel results, a new search running', (tester) async {
    final hotels = FakeHotelsRepository((_) async => _stays);
    await _shoot(
      tester,
      name: 'hotel_results_searching_100',
      device: iPhone17Pro,
      services: await _services(hotels: hotels),
      prepare: (tester) async {
        await _results(tester);
        hotels.handler = (_) => never();
        await hotelSearch.openTicket(tester);
        await tester.tap(find.text('Search hotels'));
        await tester.pump();
        await hotelSearch.closeTicket(tester, settle: false);
      },
    );
  });

  testWidgets('hotel results, a lost connection on the re-search', (
    tester,
  ) async {
    final hotels = FakeHotelsRepository((_) async => _stays);
    await _shoot(
      tester,
      name: 'hotel_results_offline_100',
      device: iPhone17Pro,
      services: await _services(hotels: hotels),
      prepare: _refine(
        hotels,
        () async => throw const TravelFailure('offline', uncertain: true),
      ),
    );
  });

  testWidgets('hotel results, the filter refused (4xx, no Retry)', (
    tester,
  ) async {
    final hotels = FakeHotelsRepository((_) async => _stays);
    await _shoot(
      tester,
      name: 'hotel_results_refused_100',
      device: iPhone17Pro,
      services: await _services(hotels: hotels),
      prepare: _refine(
        hotels,
        () async => throw TravelFailure.fromResponse(400, {
          'error': {
            'code': 'INVALID_REQUEST',
            'message': 'x',
            'field': 'refundable',
          },
        }),
      ),
    );
  });

  testWidgets('hotel detail, the whole page', (tester) async {
    await _shoot(
      tester,
      name: 'hotel_detail_full_100',
      device: iPhone17Pro,
      heightPt: 1900,
      screen: (_) => _detail(_stays.first),
    );
  });

  for (final (name, offer, today) in [
    ('free', _toronto(cancellation: _tier('free')), null),
    ('late', _toronto(cancellation: _tier('late')), null),
    (
      'none',
      _toronto(cancellation: _tier('none'), capabilities: const ['book']),
      null,
    ),
    (
      'ended',
      _toronto(cancellation: _tier('free')),
      DateTime.utc(2027, 2, 5, 21),
    ),
    ('unavailable', _toronto(capabilities: const ['cancel']), null),
  ]) {
    testWidgets('hotel detail, tier $name', (tester) async {
      await _shoot(
        tester,
        name: 'hotel_detail_${name}_100',
        device: iPhone17Pro,
        heightPt: 1900,
        services: await _services(today: today),
        screen: (_) => _detail(offer),
      );
    });
  }

  testWidgets('the hotel ticket in the results sheet', (tester) async {
    await _shoot(
      tester,
      name: 'ticket_sheet_100',
      device: androidPhone,
      prepare: (tester) async {
        await _results(tester);
        await hotelSearch.openTicket(tester);
      },
    );
  });
}

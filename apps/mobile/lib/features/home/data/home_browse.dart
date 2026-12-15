import 'package:djl_contracts/djl_contracts.dart';
import '../../../core/app_config.dart';
import 'discovery.dart';

import '../../../core/app_services.dart';
import '../../../core/clock.dart';
import '../../../core/travel_api.dart';
import '../../../core/travel_format.dart';
import '../../cars/domain/rental_counters.dart';
import '../../flights/data/flights_repository.dart' show fetchFares;

/// The web home's fixed sample searches (apps/web/src/features/home/
/// home-data.ts), so Explore's boards show the same numbers as the web for
/// the same named dates and party (PM decision 61, DESIGN.md Live Numbers
/// Rule). Both clients call the existing GET /v1/hotels and /v1/flights; no
/// dateless endpoint is involved.
abstract final class HomeSamples {
  /// The stays sample: check-in Feb 6, check-out Feb 8, 2027, two guests.
  static final stayCheckIn = DateTime(2027, 2, 6);
  static final stayCheckOut = DateTime(2027, 2, 8);
  static const stayGuests = 2;

  /// The nights of the stays sample, which "a night" prices divide by.
  static const stayNights = 2;

  /// The fares sample: one way, economy, one traveler on Feb 6, 2027.
  static final fareDate = providerSandbox
      ? DateTime.now().toUtc().add(const Duration(days: 35))
      : DateTime(2027, 2, 6);

  /// The web's six sample routes, in its order.
  static const routes = [
    ('YYZ', 'YVR'),
    ('YYZ', 'LHR'),
    ('YUL', 'CDG'),
    ('YVR', 'HND'),
    ('YYZ', 'JFK'),
    ('YVR', 'YYC'),
  ];

  /// The hotels query, word for word as the web sends it (no destination:
  /// the board lists the whole sample catalog).
  static Map<String, String> stayQuery() => {
    'startDate': calendarDate(stayCheckIn),
    'endDate': calendarDate(stayCheckOut),
    'guests': '$stayGuests',
    'limit': '50',
  };

  /// The flights query for one sample route, as the web sends it.
  static Map<String, String> fareQuery(String origin, String destination) => {
    'origin': origin,
    'destination': destination,
    'startDate': calendarDate(fareDate),
    'journey': 'one-way',
    'guests': '1',
    'cabin': 'economy',
  };

  /// Whether the stays sample can no longer be booked at [now]: its check-in
  /// day is behind today, so its board hides.
  static bool staysPassed(DateTime now) =>
      calendarDay(now).isAfter(calendarDay(stayCheckIn));

  /// Whether the fares sample's departure day is behind today.
  static bool faresPassed(DateTime now) =>
      calendarDay(now).isAfter(calendarDay(fareDate));

  /// "Feb 6, 2027": a sample date as the web's lines print it (its
  /// `dateOnly`, en-CA short month).
  static String webDate(DateTime date) =>
      humanDay(date).split(', ').skip(1).join(', ');

  /// The stays board's basis line, the web's own words: "Totals for Feb 6,
  /// 2027 to Feb 8, 2027, two guests, taxes included."
  static String get staysLine =>
      'Totals for ${webDate(stayCheckIn)} to ${webDate(stayCheckOut)}, '
      '${_partyWords[stayGuests]}, taxes included.';

  /// The fares board's basis line, the web's own words.
  static String get faresLine => faresLineOn(fareDate);

  /// The fares board's basis line for fares leaving on [day], as the web
  /// words it from its first loaded fare: "One-way economy fares on Feb 6,
  /// 2027 for one traveler, taxes included."
  static String faresLineOn(DateTime day) =>
      'One-way economy fares on ${webDate(day)} for one traveler, '
      'taxes included.';

  /// The cars board's intro, the web's own words with the counts taken
  /// from [counters]: "Eight airport counters in four countries. One
  /// driver, the whole rental priced up front, and the deposit held at the
  /// counter, never charged online."
  static String countersIntro(List<RentalLocation> counters) {
    final count = counters.length;
    final countries = {for (final counter in counters) counter.country}.length;
    final lead = _countWords(count);
    return '${lead[0].toUpperCase()}${lead.substring(1)} airport '
        '${count == 1 ? 'counter' : 'counters'} in ${_countWords(countries)} '
        '${countries == 1 ? 'country' : 'countries'}. One driver, the whole '
        'rental priced up front, and the deposit held at the counter, never '
        'charged online.';
  }

  /// A count as the web's lines spell it ("eight"), or in figures past
  /// twelve.
  static String _countWords(int count) => switch (count) {
    1 => 'one',
    2 => 'two',
    3 => 'three',
    4 => 'four',
    5 => 'five',
    6 => 'six',
    7 => 'seven',
    8 => 'eight',
    9 => 'nine',
    10 => 'ten',
    11 => 'eleven',
    12 => 'twelve',
    _ => '$count',
  };

  static const _partyWords = {
    1: 'one guest',
    2: 'two guests',
    3: 'three guests',
    4: 'four guests',
  };
}

/// [HomeBrowse] on the API: the web's sample searches through the
/// traveler's [TravelApi], the same transport as every other search.
class ApiHomeBrowse implements HomeBrowse {
  const ApiHomeBrowse(this._api, {this.discovery});
  final DiscoveryController? discovery;

  final TravelApi _api;

  @override
  Future<List<Offer>> sampleStays() async {
    if (providerSandbox && !supplierStays) return const [];
    if (discovery case final platform?) {
      await platform.loadCatalog();
      final d = platform.home?.defaults;
      if (d == null) throw const TravelFailure('unavailable');
      return (await _api.client.hotels({
        'startDate': d.stayStart,
        'endDate': d.stayEnd,
        'guests': '${d.guests}',
        'limit': '50',
      })).items;
    }
    return (await _api.client.hotels(HomeSamples.stayQuery())).items;
  }

  /// The lowest bookable fare of each sample route that answered, in the
  /// web's route order. A route that fails or has nothing bookable is left
  /// out, as on the web; when every route fails the first failure is
  /// rethrown, so the board hides.
  @override
  Future<List<Offer>> sampleFares() async {
    if (discovery != null) {
      final deals = await _api.client.flightDeals();
      return deals.items
          .where(
            (item) =>
                item.kind == 'flight' && item.capabilities.contains('book'),
          )
          .toList();
    }
    final answers = await Future.wait([
      for (final (origin, destination) in HomeSamples.routes)
        fetchFares(
          _api,
          HomeSamples.fareQuery(origin, destination),
        ).then<(List<Offer>?, Object?)>(
          (items) => (items, null),
          onError: (Object problem) => (null, problem),
        ),
    ]);
    if (answers.every((answer) => answer.$1 == null)) {
      throw answers.first.$2!;
    }
    return [
      for (final (items, _) in answers)
        if (lowestBookable(items ?? const []) case final Offer lowest) lowest,
    ];
  }
}

/// The lowest-priced offer of [offers] that can be booked, or null.
Offer? lowestBookable(List<Offer> offers) {
  Offer? lowest;
  for (final offer in offers) {
    if (!offer.capabilities.contains('book')) continue;
    if (lowest == null || offer.totalMinor < lowest.totalMinor) lowest = offer;
  }
  return lowest;
}

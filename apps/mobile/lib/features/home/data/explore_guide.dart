import 'dart:math';
import 'package:djl_contracts/djl_contracts.dart';
import '../../../core/clock.dart';

const moods = ['All', 'Mountains', 'Cities', 'Coast', 'Road trips'];
const gateways = {
  'YYZ': 'Toronto',
  'YVR': 'Vancouver',
  'YUL': 'Montréal',
  'YYC': 'Calgary',
};
const scopes = ['Anywhere', 'Canada', 'Abroad'];
const windows = ['Anytime', 'Next weekend', 'Next month'];

/// Suggested lengths are editorial. The airport is a gateway, not necessarily in town.
class GuidePlace {
  const GuidePlace(
    this.id,
    this.name,
    this.country,
    this.airport,
    this.nights,
    this.moods,
    this.idea,
    this.plan, {
    this.gateway = false,
    this.entry,
    this.url,
    this.thumb,
    this.region = '',
  });
  final String id, name, country, airport, idea, plan;
  final int nights;
  final List<String> moods;
  final bool gateway;
  final GuideEntry? entry;
  final String? url, thumb;
  final String region;
  String get photo => 'assets/images/destinations/$id.webp';
  String get localName => switch (id) {
    'vancouver' => 'Vancouver, BC',
    'quebec-city' => 'Québec City, QC',
    _ => name,
  };
}

extension GuideIndex on Iterable<GuidePlace> {
  GuidePlace byId(String id) => firstWhere((p) => p.id == id);
}

class GuideFare {
  const GuideFare(this.date, this.currency, this.minor);
  final DateTime date;
  final String currency;
  final int minor;
}

Map<String, GuideFare> guideFares(
  Iterable<Offer> offers,
  String origin,
  DateTime now,
) {
  final result = <String, GuideFare>{};
  for (final o in offers) {
    final d = o.details;
    final expiry = d['expiresAt'];
    final day = DateTime.tryParse('${d["startDate"]}');
    if (o.kind != 'flight' ||
        !o.capabilities.contains('book') ||
        d['origin'] != origin ||
        d['endDate'] != null ||
        day == null ||
        day.isBefore(calendarDay(now)) ||
        d['passengers'] != 1 ||
        '${d["cabin"]}'.toLowerCase() != 'economy' ||
        (expiry != null &&
            DateTime.tryParse('$expiry')?.isAfter(now) != true)) {
      continue;
    }
    final target = d['destination'];
    if (target is String) {
      result[target] = GuideFare(day, o.currency, o.totalMinor);
    }
  }
  return result;
}

class GuideFilter {
  String origin = 'YYZ',
      mood = 'All',
      region = '',
      scope = 'Anywhere',
      window = 'Anytime',
      currency = 'USD';
  int? nights, budget;
  bool savedOnly = false;
  GuideFilter copy() => GuideFilter()
    ..origin = origin
    ..mood = mood
    ..region = region
    ..scope = scope
    ..window = window
    ..nights = nights
    ..budget = budget
    ..currency = currency
    ..savedOnly = savedOnly;
  void reset() {
    mood = 'All';
    region = '';
    scope = 'Anywhere';
    window = 'Anytime';
    nights = null;
    budget = null;
    savedOnly = false;
  }

  bool matches(GuidePlace p) =>
      (p.gateway || p.airport != origin) &&
      (region.isEmpty || region == p.region) &&
      (scope == 'Anywhere' || (scope == 'Canada') == (p.country == 'Canada')) &&
      (mood == 'All' || p.moods.contains(mood)) &&
      (nights == null || p.nights <= nights!);
  List<GuidePlace> results(
    Map<String, GuideFare> fares,
    Set<String> saved,
    Iterable<GuidePlace> places,
  ) => [
    for (final p in places)
      if (matches(p) &&
          (!savedOnly || saved.contains(p.id)) &&
          (budget == null ||
              (!p.gateway &&
                  fares[p.airport]?.currency == currency &&
                  fares[p.airport]!.minor <= budget! * 100)))
        p,
  ];
  DateTime start(DateTime now, {GuideFare? fare}) {
    final today = calendarDay(now);
    return switch (window) {
      'Next weekend' => addDays(
        today,
        ((DateTime.friday - today.weekday + 6) % 7) + 1,
      ),
      'Next month' => DateTime(now.year, now.month + 1, 1),
      _ => fare?.date ?? addDays(today, 31),
    };
  }
}

class GuideDraw {
  GuideDraw([Random? random]) : random = random ?? Random();
  final Random random;
  final seen = <String>{};
  String? previous;
  GuidePlace next(List<GuidePlace> pool) {
    if (pool.every((p) => seen.contains(p.id))) seen.clear();
    final remaining = pool.where((p) => !seen.contains(p.id)).toList();
    if (remaining.length > 1) remaining.removeWhere((p) => p.id == previous);
    final pick = remaining[random.nextInt(remaining.length)];
    seen.add(pick.id);
    previous = pick.id;
    return pick;
  }
}

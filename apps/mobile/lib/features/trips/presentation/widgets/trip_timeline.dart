import 'package:flutter/material.dart';
import 'package:djl_contracts/djl_contracts.dart';
import '../../../../core/i18n.dart';
import '../../../../core/travel_icons.dart';
import '../../../../ui/ui.dart';
import '../view_models/trip_labels.dart';
import 'trip_scene.dart';

typedef Event = ({String local, String action, Trip trip});

List<Event> itinerary(Iterable<Trip> trips, {String? today}) {
  final events = <Event>[];
  for (final trip in trips) {
    if (!{'confirmed', 'ticketed'}.contains(trip.status)) continue;
    final d = trip.details;
    void add(Object? time, String action) {
      if (time is String &&
          time.length >= 10 &&
          DateTime.tryParse(time) != null) {
        events.add((local: time, action: action, trip: trip));
      }
    }

    if (trip.kind == 'flight' && d['segments'] is List) {
      for (final leg in (d['segments'] as List).whereType<Map>()) {
        add(leg['departureLocal'], 'Departure');
        add(leg['arrivalLocal'], 'Arrival');
      }
    } else if (trip.kind == 'hotel') {
      void stay(Object? date, Object? time, String action) {
        if (date is String &&
            date.length == 10 &&
            time is String &&
            RegExp(r'^\d{2}:\d{2}').hasMatch(time)) {
          add('${date}T$time', action);
        } else {
          add(date, action);
        }
      }

      stay(d['checkIn'] ?? d['startDate'], d['localCheckInTime'], 'Check-in');
      stay(d['checkOut'] ?? d['endDate'], d['localCheckOutTime'], 'Check-out');
    } else if (trip.kind == 'car') {
      add(d['pickupLocal'] ?? d['startDate'], 'Pick-up');
      add(d['dropoffLocal'] ?? d['endDate'], 'Return');
    }
  }
  // These are local calendar dates from the reservation. Preserve each
  // day's sequence, but put the most recent historical days first.
  events.sort((a, b) {
    if (today != null) {
      final left = a.local.substring(0, 10), right = b.local.substring(0, 10);
      final pastLeft = left.compareTo(today) < 0,
          pastRight = right.compareTo(today) < 0;
      if (pastLeft != pastRight) return pastLeft ? 1 : -1;
      if (pastLeft && left != right) return right.compareTo(left);
    }
    return a.local.compareTo(b.local);
  });
  return events;
}

class TripTimeline extends StatelessWidget {
  const TripTimeline(this.events, {required this.today, super.key});
  final String today;
  final List<Event> events;
  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    final history = events.indexWhere(
      (e) => e.local.substring(0, 10).compareTo(today) < 0,
    );
    Widget entry(BuildContext c, int i) {
      final e = events[i];
      final day = e.local.substring(0, 10);
      final clock = e.local.length >= 16
          ? TimeOfDay.fromDateTime(
              DateTime.parse(e.local.substring(0, 16)),
            ).format(c)
          : null;
      final icon = switch (e.trip.kind) {
        'flight' => 0,
        'car' => 2,
        _ => 1,
      };
      final heading = i == 0 || !events[i - 1].local.startsWith(day);
      final row = Stack(
        children: [
          if (i < events.length - 1 && i + 1 != history)
            const Positioned(
              left: 7,
              top: 21,
              bottom: 0,
              child: SizedBox(
                width: 1,
                child: ColoredBox(color: DjlColor.hairline),
              ),
            ),
          if (i > 0 && i != history)
            const Positioned(
              left: 7,
              top: 0,
              height: 22,
              child: SizedBox(
                width: 1,
                child: ColoredBox(color: DjlColor.hairline),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 23, bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (heading)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(1, 12, 0, 10),
                    child: Text(
                      MaterialLocalizations.of(
                        c,
                      ).formatFullDate(DateTime.parse(day)),
                      style: t.geist(16, 680),
                    ),
                  ),
                Pressable.card(
                  onTap: () => Navigator.pop(c, e.trip),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: DjlColor.desk,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(9, 13, 12, 13),
                      child: Row(
                        children: [
                          TripMiniature(icon, size: 50),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  [?clock, trCopy(c, e.action)].join(' · '),
                                  style: t.geist(16, 680),
                                ),
                                const SizedBox(height: 3),
                                Text(e.trip.title, style: t.geist(14, 490)),
                                const SizedBox(height: 4),
                                Text(
                                  trCopy(c, tripStatus(e.trip)),
                                  style: t.caption,
                                ),
                              ],
                            ),
                          ),
                          const TravelIcon(TravelIcons.next, size: 16),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (heading)
            Positioned(
              left: 0,
              top: 15,
              child: Container(
                width: 15,
                height: 15,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i == 0 && i != history
                      ? DjlColor.lemon
                      : DjlColor.paper,
                  border: Border.all(width: 2, color: DjlColor.ink),
                ),
              ),
            ),
        ],
      );
      if (i != history) return row;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: Semantics(
              header: true,
              child: Text(trCopy(c, 'Past'), style: t.title2),
            ),
          ),
          row,
        ],
      );
    }

    if (events.length <= 6) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  namesRoute: true,
                  child: Text(trCopy(c, 'Itinerary'), style: t.title1),
                ),
              ),
              IconButton(
                tooltip: MaterialLocalizations.of(c).closeButtonTooltip,
                onPressed: () => Navigator.pop(c),
                icon: const TravelIcon(TravelIcons.close, size: 19),
              ),
            ],
          ),
          for (int i = 0; i < events.length; i++) entry(c, i),
        ],
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 32),
      itemCount: events.length,
      itemBuilder: entry,
    );
  }
}

import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

// How a flight offer reads on its fare stub card and on fare detail
// (docs/design/mobile.md 6.8): the legs from the offer's segments, the stops
// sentence that carries the decorative stop dots, the card's one spoken
// sentence, and the vertical stop timeline per leg.
//
// Only contract fields render (mobile.md 8.11): carrier (the offer title),
// fare name (`cabin`), `baggage`, and per segment the codes and labels,
// local wall times, zones (as places), `dayOffset`, `durationMinutes`,
// `stops`, `layover` and `layoverMinutes`. No flight numbers, aircraft,
// terminals or seats.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/travel_format.dart';
import '../../../../core/travel_icons.dart';
import '../../../../shared/widgets/travel_widgets.dart' show money;
import '../../../../ui/ui.dart';
import 'flight_kind_view.dart' show offerSegments;

/// A segment's local wall time ("2027-02-07T08:10:00", with or without its
/// UTC offset) as its calendar day and its 24-hour clock ("08:10"). An
/// absolute instant (ending in Z) is read in the device zone. Null for text
/// that is not a timestamp.
({DateTime day, String clock})? wallTime(Object? input) {
  if (input is! String) return null;
  if (input.endsWith('Z') || input.endsWith('z')) {
    final parsed = DateTime.tryParse(input)?.toLocal();
    if (parsed == null) return null;
    return (day: parsed, clock: _clock(parsed.hour, parsed.minute));
  }
  final match = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})',
  ).firstMatch(input);
  if (match == null) return null;
  int part(int group) => int.parse(match.group(group)!);
  final month = part(2);
  final date = part(3);
  if (month < 1 || month > 12 || date < 1 || date > 31) return null;
  return (
    day: DateTime(part(1), month, date),
    clock: '${match.group(4)}:${match.group(5)}',
  );
}

String _clock(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

/// The stop airports of a segment, in flight order: the contract names one
/// (`layover`) for a leg with stops.
List<String> stopCodes(Map<String, dynamic> segment) {
  final stops = segment['stops'];
  final layover = _text(segment['layover']);
  if (stops is! int || stops < 1 || layover == null) return const [];
  return [layover];
}

/// "Nonstop", "1 stop · MIA", "2 stops": the sentence screen readers hear for
/// the route line's stop dots, which are decorative.
String stopsSentence(Map<String, dynamic> segment) {
  final stops = segment['stops'];
  if (stops is! int || stops < 1) return 'Nonstop';
  final count = stops == 1 ? '1 stop' : '$stops stops';
  final codes = stopCodes(segment);
  return codes.isEmpty ? count : '$count · ${codes.join(', ')}';
}

/// Whether the segment lands on the day after it leaves (the amber "Next
/// day" marker), as the API's `dayOffset` says.
bool arrivesNextDay(Map<String, dynamic> segment) => segment['dayOffset'] == 1;

/// One [FareLeg] per segment that carries its times. A segment without
/// local times is left out rather than drawn with invented ones.
List<FareLeg> fareLegs(Offer offer) => [
  for (final segment in offerSegments(offer.details)) ?_leg(segment),
];

FareLeg? _leg(Map<String, dynamic> segment) {
  final depart = wallTime(segment['departureLocal']);
  final arrive = wallTime(segment['arrivalLocal']);
  if (depart == null || arrive == null) return null;
  final minutes = segment['durationMinutes'];
  return FareLeg(
    departTime: depart.clock,
    departCode: '${segment['origin'] ?? ''}',
    departDate: shortDay(depart.day),
    arriveTime: arrive.clock,
    arriveCode: '${segment['destination'] ?? ''}',
    arriveDate: shortDay(arrive.day),
    duration: minutes is int ? durationText(minutes) : '',
    stops: stopsSentence(segment),
    nextDay: arrivesNextDay(segment),
    stopCodes: stopCodes(segment),
  );
}

/// "Outbound · YYZ to BZE", "Return · BZE to YYZ": a leg's label, word for
/// word as the fare detail has always shown it (mobile.md 3.5).
String legLabel(int index, Map<String, dynamic> segment) =>
    '${index == 0 ? 'Outbound' : 'Return'} · '
    '${segment['origin']} to ${segment['destination']}';

/// "Economy · Cabin bag": the fare name and baggage line of a card.
String fareLine(Offer offer) => [
  ?switch (_text(offer.details['cabin'])) {
    'economy' => 'Economy',
    'premium_economy' => 'Premium Economy',
    'business' => 'Business',
    'first' => 'First class',
    final other => other,
  },
  ?_text(offer.details['baggage']),
].join(' · ');

/// The fare card's one accessible name, every visible field in reading
/// order (mobile.md 6.8): each leg's times, airports, next-day arrival,
/// stops and duration; then the carrier, fare and baggage; then the trip
/// total.
String fareCardLabel(Offer offer) {
  final segments = offerSegments(offer.details).toList();
  final legs = <String>[];
  for (final (index, segment) in segments.indexed) {
    final depart = wallTime(segment['departureLocal']);
    final arrive = wallTime(segment['arrivalLocal']);
    if (depart == null || arrive == null) continue;
    final minutes = segment['durationMinutes'];
    legs.add(
      [
        if (segments.length > 1) index == 0 ? 'Outbound' : 'Return',
        '${depart.clock} ${shortDay(depart.day)} ${segment['origin']} to '
            '${arrive.clock} ${shortDay(arrive.day)} ${segment['destination']}',
        if (arrivesNextDay(segment)) 'Next day',
        stopsSentence(segment),
        if (minutes is int) durationText(minutes),
      ].join(', '),
    );
  }
  return [
    ...legs,
    offer.title,
    if (fareLine(offer).isNotEmpty) fareLine(offer),
    'trip total ${money(offer.totalMinor, offer.currency)}',
  ].join(', ');
}

/// Whether the offer is a round trip: it names a return date or carries a
/// second leg.
bool isRoundTrip(Offer offer) =>
    _text(offer.details['endDate']) != null ||
    offerSegments(offer.details).length > 1;

/// The price stub's caption on fare detail: "Round trip · 1 passenger".
String fareStubCaption(Offer offer) {
  final count = offer.details['passengers'];
  final passengers = count is int && count > 1
      ? '$count passengers'
      : '1 passenger';
  return '${isRoundTrip(offer) ? 'Round trip' : 'One way'} · $passengers';
}

/// The route head, read-only (fare detail): the two airport codes large,
/// each with its airport under it when the offer names it, joined by the
/// route line with the Lemon plane disc. It reads as one sentence, "Route
/// from YYZ to BZE". From 130% text the anchors stack, the plane disc on a
/// short rule between them.
class RouteBoard extends StatelessWidget {
  const RouteBoard({
    required this.origin,
    required this.destination,
    this.originName,
    this.destinationName,
    super.key,
  });

  final String origin;
  final String destination;
  final String? originName;
  final String? destinationName;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    Widget anchor(String label, String code, String? name, bool end) => Padding(
      padding: const EdgeInsets.all(RouteHead.cellInset),
      child: Column(
        crossAxisAlignment: end
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(trCopy(context, label), style: t.ticketLabel),
          const SizedBox(height: 4),
          Text(code, style: t.code),
          if (name != null) ...[
            const SizedBox(height: 2),
            Text(
              name,
              textAlign: end ? TextAlign.end : TextAlign.start,
              style: t.caption,
            ),
          ],
        ],
      ),
    );
    return Semantics(
      label: trCopy(context, 'Route from $origin to $destination'),
      excludeSemantics: true,
      child: RouteHead(
        from: anchor('From', origin, originName, false),
        to: (stacked) => anchor('To', destination, destinationName, !stacked),
      ),
    );
  }
}

/// The layout of a route head: [from] and [to] anchors joined by the
/// dashed route line with the Lemon plane disc, the line level with the
/// codes' centre. Each anchor takes at most what leaves the line 76 pt, so
/// a long airport name wraps instead of pushing the other end off. From
/// 130% text, or under 280 pt, the anchors stack: [from], a short rule with
/// the plane disc (and [stackedTrailing], the swap button), then [to].
class RouteHead extends StatelessWidget {
  const RouteHead({
    required this.from,
    required this.to,
    this.stackedTrailing,
    super.key,
  });

  final Widget from;

  /// Built for the layout in use (true when stacked), so a trailing anchor
  /// can align to the start once stacked.
  final Widget Function(bool stacked) to;
  final Widget? stackedTrailing;

  /// The padding around an anchor's text (a ticket cell's inset), so a
  /// read-only head and the ticket's cells line up.
  static const cellInset = 6.0;

  /// The least room the route line keeps between the anchors: each takes
  /// at most what leaves the line this much. The line keeps its dashes
  /// down to this width.
  static const lineRoom = 76.0;

  /// Whether the anchors stack at this text size and width.
  static bool stacks(BuildContext context, double width) =>
      djlStacks(context) || width < 280;

  /// How far below an anchor's top its code's centre sits.
  static double codeCentre(BuildContext context) {
    final t = DjlType.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    return cellInset +
        LineGlyph.lineHeight(context, t.ticketLabel) +
        4 +
        scaler.scale(t.code.fontSize!) * t.code.height! / 2;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const disc = 28.0;
      if (stacks(context, constraints.maxWidth)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: AlignmentDirectional.centerStart, child: from),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: cellInset),
              child: Row(
                children: [
                  SizedBox(
                    width: disc,
                    child: Column(
                      children: [
                        Container(
                          width: 1.4,
                          height: 10,
                          color: DjlColor.control,
                        ),
                        const PlaneDisc(size: disc),
                        Container(
                          width: 1.4,
                          height: 10,
                          color: DjlColor.control,
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  ?stackedTrailing,
                ],
              ),
            ),
            Align(alignment: AlignmentDirectional.centerStart, child: to(true)),
          ],
        );
      }
      final most = (constraints.maxWidth - lineRoom) / 2;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: most),
            child: from,
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: codeCentre(context) - disc / 2),
              // The line keeps its dashes for every route at 100%, a long
              // airport name on each side included (PM decision 132 (13)).
              child: const RouteLine(
                height: disc,
                middle: PlaneDisc(),
                minDashWidth: lineRoom,
              ),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: most),
            child: to(false),
          ),
        ],
      );
    },
  );
}

/// One leg on fare detail: its label ("Outbound · YYZ to BZE", exact), then
/// a vertical stop timeline: the departure (time large, the day, the
/// airport, its zone as a place), the duration and "Nonstop" on the rail or
/// the layover callout ("Layover in MIA · 1 h 35 min") on the Desk tone,
/// then the arrival with the amber "Next day" marker above its time when it
/// lands the next day.
///
/// Each stop is one node read as its time sentence ("Depart Sun, Feb 7,
/// 2027 · 08:10", as the detail has always worded it), then the airport and
/// the zone. Timeline labels wrap and the day drops under the time at large
/// text sizes; nothing is clipped.
class FareTimeline extends StatelessWidget {
  const FareTimeline({required this.index, required this.segment, super.key});

  final int index;
  final Map<String, dynamic> segment;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final depart = wallTime(segment['departureLocal']);
    final arrive = wallTime(segment['arrivalLocal']);
    final minutes = segment['durationMinutes'];
    final layover = stopCodes(segment);
    final layoverMinutes = segment['layoverMinutes'];
    final stopsLine = stopsSentence(segment);
    final rail = <Widget>[
      // A duration ("8 h 45 min") and the stops keep their units together
      // at every text size (PM decision 132 (7)).
      if (minutes is int)
        KeptText(
          trCopy(context, durationText(minutes)),
          style: t.geist(14, 560, color: t.secondary),
          plainWhenSafe: true,
        ),
      if (layover.isEmpty)
        KeptText(
          trCopy(context, stopsLine),
          style: t.geist(14, 560, color: t.secondary),
          plainWhenSafe: true,
        )
      else
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: _Layover(
            layoverMinutes is int
                ? 'Layover in ${layover.first} · ${durationText(layoverMinutes)}'
                : 'Layover in ${layover.first}',
            stops: stopsLine,
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            trCopy(context, legLabel(index, segment)),
            style: t.headline,
          ),
        ),
        const SizedBox(height: 14),
        _Stop(
          spoken: _spoken('Depart', segment['departureLocal']),
          time: depart?.clock,
          day: depart == null ? null : shortDay(depart.day),
          code: '${segment['origin'] ?? ''}',
          airport: _text(segment['originLabel']),
          zone: _text(segment['departureTimeZone']),
          rail: rail,
        ),
        _Stop(
          spoken: _spoken(
            'Arrive',
            segment['arrivalLocal'],
            nextDay: arrivesNextDay(segment),
          ),
          time: arrive?.clock,
          day: arrive == null ? null : shortDay(arrive.day),
          code: '${segment['destination'] ?? ''}',
          airport: _text(segment['destinationLabel']),
          zone: _text(segment['arrivalTimeZone']),
          nextDay: arrivesNextDay(segment),
          last: true,
        ),
      ],
    );
  }

  /// "Depart Sun, Feb 7, 2027 · 08:10", "Arrive Mon, Feb 8, 2027 · 06:15 ·
  /// Next day": the stop's time sentence, as the detail always read it.
  static String? _spoken(String verb, Object? local, {bool nextDay = false}) {
    if (local is! String) return null;
    return '$verb ${formatLocalTime(local)}${nextDay ? ' · Next day' : ''}';
  }
}

class _Stop extends StatelessWidget {
  const _Stop({
    required this.spoken,
    required this.time,
    required this.day,
    required this.code,
    required this.airport,
    required this.zone,
    this.rail = const [],
    this.nextDay = false,
    this.last = false,
  });

  final String? spoken;
  final String? time;
  final String? day;
  final String code;
  final String? airport;
  final String? zone;
  final List<Widget> rail;
  final bool nextDay;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final timeStyle = t.geist(24, 700, height: 1.1, trackingEm: -.02);
    final scaler = MediaQuery.textScalerOf(context);
    // The dot sits level with the time's line, under the next-day marker
    // when there is one, at every text size.
    final pill = nextDay
        ? (scaler.scale(13) * 1.2 + 10).clamp(28.0, double.infinity) + 6
        : 0.0;
    // The dot grows with the text, capped at 1.5x (PM decision 97).
    final dot = TravelIcons.glyphSize(context, _StopDot.size);
    final dotTop = pill + math.max(0.0, (scaler.scale(24) * 1.1 - dot) / 2);
    final head = Semantics(
      label: trCopy(context, spoken),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (nextDay)
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: StatusPill('Next day', tone: DjlTone.warning),
              ),
            Wrap(
              spacing: 10,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                if (time != null)
                  Text(trCopy(context, time!), style: timeStyle),
                if (day != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: KeptText(
                      trCopy(context, day!),
                      style: t.geist(14, 600, height: 1.3),
                      plainWhenSafe: true,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: math.max(22.0, dot + 4),
            child: Column(
              children: [
                SizedBox(height: dotTop),
                _StopDot(diameter: dot),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 1.5,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: djlHairline(context),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      head,
                      const SizedBox(height: 4),
                      Text(
                        trCopy(
                          context,
                          airport == null ? code : '$code · $airport',
                        ),
                        style: t.geist(15, 600, height: 1.35),
                      ),
                      // "Toronto time" stays on one line (PM decision 132
                      // (7)).
                      if (zone != null)
                        OneLine(zonePlace(zone!), style: t.caption),
                    ],
                  ),
                ),
                if (rail.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 14, bottom: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: rail,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StopDot extends StatelessWidget {
  const _StopDot({required this.diameter});

  /// The dot's diameter at 100% text.
  static const size = 12.0;

  /// The dot's diameter at the reader's text size.
  final double diameter;

  @override
  Widget build(BuildContext context) => Container(
    width: diameter,
    height: diameter,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: DjlColor.paper,
      border: Border.all(color: DjlColor.ink, width: 2),
    ),
  );
}

/// The layover callout on the Desk tone: "Layover in MIA · 1 h 35 min",
/// read with the stops sentence it explains.
class _Layover extends StatelessWidget {
  const _Layover(this.text, {required this.stops});

  final String text;
  final String stops;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final style = t.geist(14.5, 600, height: 1.35);
    return Semantics(
      container: true,
      label: trCopy(context, '$stops. $text'),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 9, 14, 9),
        decoration: BoxDecoration(
          color: DjlColor.desk,
          borderRadius: BorderRadius.circular(DjlRadius.control),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LineGlyph(
              TravelIcons.time,
              size: 16,
              line: style,
              color: DjlColor.ink,
              strokeWidth: 1.7,
            ),
            const SizedBox(width: 8),
            // "Layover in MIA · 1 h 35 min": the duration never leaves a
            // unit alone on a line, and the dot never starts one (PM
            // decisions 93, 124 and 132 (7)).
            Flexible(
              child: KeptText(
                trCopy(context, text),
                style: style,
                plainWhenSafe: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

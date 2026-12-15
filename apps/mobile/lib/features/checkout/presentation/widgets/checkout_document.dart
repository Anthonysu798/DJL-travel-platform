/// The pieces of checkout's quote document that come from the offer: the
/// face (what is bought, when and where), the toned block for the tier the
/// quote carries, and the price stub's facts (docs/design/mobile.md 6.10).
///
/// Everything here formats server data with the shared presenters; nothing
/// computes a price, a tier or a deadline.
library;

import 'package:djl_travel/core/i18n.dart';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/offer_kind.dart';
import '../../../../core/travel_format.dart';
import '../../../../shared/offer_kinds/offer_kind_view.dart';
import '../../../../ui/ui.dart';
import '../../../hotels/presentation/widgets/hotel_kind_view.dart'
    show propertyPhotoAsset;

/// "1 guest", "2 nights": a count with its noun.
String countOf(int count, String noun) =>
    '$count $noun${count == 1 ? '' : 's'}';

int? _int(Object? value) => value is int ? value : null;

String? _text(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

/// The calendar day of an API date or local timestamp ("2027-02-06",
/// "2027-02-06T10:00:00"), or null.
DateTime? _day(Object? value) {
  final match = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})',
  ).firstMatch(_text(value) ?? '');
  if (match == null) return null;
  return DateTime(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  );
}

/// "15:00" from "15:00" or from a local timestamp "2027-02-07T08:10:00-05:00".
String? _clock(Object? value) {
  final text = _text(value);
  if (text == null) return null;
  final match = RegExp(r'(?:^|T)(\d{2}:\d{2})').firstMatch(text);
  return match?.group(1);
}

/// The flight segments the details carry, in order.
List<Map<String, dynamic>> _segments(Map<String, dynamic> details) {
  final segments = details['segments'];
  return segments is List
      ? segments.whereType<Map<String, dynamic>>().toList()
      : const [];
}

/// What the quote document says about the offer, before any quote: the line
/// under the title, the photo, the dated route, the zone line and the price
/// stub's facts.
@immutable
class OfferFace {
  const OfferFace({
    required this.title,
    required this.subtitle,
    required this.caption,
    this.photo,
    this.zoneNote,
    this.routes = const [],
  });

  /// Reads [offer] through its [kind] (null for a kind this build cannot
  /// show: the title and the offer's own subtitle only).
  factory OfferFace.of(Offer offer, OfferKind? kind) {
    final details = offer.details;
    switch (kind) {
      case OfferKind.hotel:
        final checkIn = details['checkIn'] ?? details['startDate'];
        final checkOut = details['checkOut'] ?? details['endDate'];
        final start = _day(checkIn);
        final end = _day(checkOut);
        final nights =
            _int(details['nights']) ??
            (start != null && end != null
                ? end.difference(start).inDays
                : null);
        final guests = _int(details['guests']);
        final asset = propertyPhotoAsset(offer);
        final zone = _text(details['timeZone']);
        // Times only when the catalog carries both (mobile.md 4.8);
        // otherwise the days alone, set smaller.
        final timed =
            _clock(details['localCheckInTime']) != null &&
            _clock(details['localCheckOutTime']) != null;
        RouteAnchor anchor(String label, DateTime day, Object? time) => timed
            ? RouteAnchor(
                label: label,
                value: _clock(time)!,
                detail: humanDay(day),
              )
            : RouteAnchor(label: label, value: shortDay(day));

        return OfferFace(
          title: offer.title,
          subtitle: [
            ?_text(details['room']),
            if (guests != null) countOf(guests, 'guest'),
          ].join(' · ').ifEmpty(offer.subtitle),
          caption: [
            if (start != null && end != null) compactRange(start, end),
            if (nights != null && nights > 0) countOf(nights, 'night'),
          ].join(' · ').ifEmpty(offer.subtitle),
          photo: asset == null ? null : AssetImage(asset),
          zoneNote: zone == null ? null : 'Times shown in ${zonePlace(zone)}',
          routes: [
            if (start != null && end != null)
              FaceRoute(
                from: anchor('Check-in', start, details['localCheckInTime']),
                to: anchor('Check-out', end, details['localCheckOutTime']),
                span: nights != null && nights > 0
                    ? countOf(nights, 'night')
                    : dayRange(start, end),
                timed: timed,
              ),
          ],
        );
      case OfferKind.flight:
        final legs = _segments(details);
        final start = _day(details['startDate']);
        final end = _day(details['endDate']);
        final passengers = _int(details['passengers']);
        RouteAnchor? anchor(Object? code, Object? local) {
          final day = _day(local);
          final clock = _clock(local);
          if (_text(code) == null || day == null || clock == null) {
            return null;
          }
          return RouteAnchor(
            label: _text(code)!,
            value: clock,
            detail: humanDay(day),
          );
        }

        return OfferFace(
          title: offer.title,
          subtitle: offer.subtitle,
          caption: [
            if (start != null)
              end == null ? shortDay(start) : compactRange(start, end),
            if (passengers != null) countOf(passengers, 'passenger'),
          ].join(' · ').ifEmpty(offer.subtitle),
          routes: [
            for (final leg in legs)
              if ((
                    anchor(leg['origin'], leg['departureLocal']),
                    anchor(leg['destination'], leg['arrivalLocal']),
                  )
                  case (final RouteAnchor from, final RouteAnchor to))
                FaceRoute(
                  from: from,
                  to: to,
                  span: switch (_int(leg['durationMinutes'])) {
                    final int minutes when minutes > 0 => durationText(minutes),
                    _ => switch (_int(leg['stops'])) {
                      0 || null => 'Nonstop',
                      final int stops => countOf(stops, 'stop'),
                    },
                  },
                  timed: true,
                ),
          ],
        );
      case OfferKind.car:
        final start = _day(details['pickupLocal'] ?? details['startDate']);
        final end = _day(details['dropoffLocal'] ?? details['endDate']);
        final days = _int(details['rentalDays']);
        return OfferFace(
          title: offer.title,
          subtitle: offer.subtitle,
          caption: [
            if (start != null && end != null) compactRange(start, end),
            if (days != null && days > 0) countOf(days, 'day'),
          ].join(' · ').ifEmpty(offer.subtitle),
        );
      case null:
        return OfferFace(
          title: offer.title,
          subtitle: offer.subtitle,
          caption: offer.subtitle,
        );
    }
  }

  final String title;
  final String subtitle;

  /// The price stub's line under the title: "Jan 8 – 10 · 2 nights".
  final String caption;
  final ImageProvider? photo;

  /// "Times shown in Toronto time", for a stay whose zone is known.
  final String? zoneNote;

  /// The dated routes: a stay's check-in and check-out, each flight leg.
  final List<FaceRoute> routes;
}

/// One dated route of the face.
@immutable
class FaceRoute {
  const FaceRoute({
    required this.from,
    required this.to,
    required this.span,
    required this.timed,
  });

  final RouteAnchor from;
  final RouteAnchor to;
  final String span;

  /// Whether the anchors' values are times (set large) or days.
  final bool timed;
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}

/// The dated routes of [face] (a hairline between flight legs), or null when
/// it has none. Each [DatedRoute] stacks its anchors by itself whenever they
/// do not both fit on one line with a short route between them (a long
/// date, a narrow column, large text), so an anchor is never cut off. Cars
/// show their kind's own pick-up and drop-off lines instead
/// ([OfferKindView.checkoutSections]).
Widget? faceRoutes(BuildContext context, OfferFace face) {
  if (face.routes.isEmpty) return null;
  final t = DjlType.of(context);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (index, route) in face.routes.indexed) ...[
        if (index > 0)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: DjlSpace.md),
            child: Hairline(),
          ),
        DatedRoute(
          from: route.from,
          to: route.to,
          span: route.span,
          valueStyle: route.timed
              ? t.figL
              : t.geist(21, 740, height: 1.15, trackingEm: -.02),
        ),
      ],
    ],
  );
}

/// The quote document's title style ([QuoteDocument] sets its title in it).
TextStyle quoteTitleStyle(BuildContext context) =>
    DjlType.of(context).geist(23, 760, height: 1.15, trackingEm: -.025);

/// The side of the small photo beside a document's title.
const facePhotoSide = QuoteDocument.thumbnail;

/// [face]'s photo for a document [width] wide, or null where it would cost
/// the title its words: from 175% text, and whenever a word of the title
/// would not fit beside the photo, so the title never breaks inside a word
/// (PM decision 75: the thumbnail is dropped and the title wraps between
/// words).
ImageProvider? facePhoto(BuildContext context, OfferFace face, double width) {
  final photo = face.photo;
  if (photo == null || djlTextScale(context) >= 1.75) return null;
  final room = width - DjlSpace.lg * 2 - facePhotoSide - DjlSpace.sm;
  final style = quoteTitleStyle(context);
  final scaler = MediaQuery.textScalerOf(context);
  final direction = Directionality.of(context);
  for (final word in face.title.split(RegExp(r'\s+'))) {
    if (word.isEmpty) continue;
    final painter = TextPainter(
      text: TextSpan(text: trCopy(context, word), style: style),
      textDirection: direction,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final fits = painter.width <= room;
    painter.dispose();
    if (!fits) return null;
  }
  return photo;
}

/// [face] as the quote document's face alone ([QuoteDocument.face]): before
/// any quote can be asked for (signed out, a kind this build cannot show, a
/// failed request), with [route] (the dated routes or a rental's lines) and
/// [footer] (a failure notice) inside it. Its photo stays only while every
/// word of the title fits beside it ([facePhoto], PM decision 75).
Widget quoteFace(
  OfferFace face, {
  Widget? route,
  List<Widget> footer = const [],
  Key? key,
}) => LayoutBuilder(
  builder: (context, constraints) => QuoteDocument.face(
    key: key,
    title: face.title,
    subtitle: face.subtitle.isEmpty ? null : face.subtitle,
    photo: facePhoto(context, face, constraints.maxWidth),
    route: route,
    zoneNote: face.zoneNote,
    footer: footer,
  ),
);

/// The quote's cancellation tier on its toned block ([TierBlock]: free
/// mint; fee, late and ended amber; none neutral), labelled "Cancellation"
/// like the quote's other stamps, with "Free cancellation has ended." under
/// a late tier. [summary] is the kind's own wording
/// ([OfferKindView.cancellationSummary]) of the quote's tier, never the
/// offer's (PM decision 9).
TierBlock tierBlock(CancellationSummary summary) => TierBlock(
  summary.sentence,
  tier: summary.tone,
  label: 'Cancellation',
  note: summary.note,
);

import 'package:djl_travel/core/i18n.dart';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/offer_kind.dart';
import '../../../../core/travel_format.dart';
import '../../../../core/travel_icons.dart';
import '../../../../shared/offer_kinds/offer_kind_view.dart';
import '../../../../shared/widgets/offer_details.dart';
import '../../../../shared/widgets/travel_widgets.dart';
import '../../../../ui/ui.dart';
import '../pages/hotel_search_controller.dart'
    show daysBetween, guestsLabel, nightsLabel;

class HotelKindView extends OfferKindView {
  const HotelKindView();

  @override
  OfferKind get kind => OfferKind.hotel;
  @override
  TravelIconData get icon => TravelIcons.hotel;
  @override
  String get detailsTitle => 'Hotel details';
  @override
  String get unitPriceLabel => 'Per night';
  @override
  String get totalLabel => 'Stay total';
  @override
  String get chooseAnotherLabel => 'Choose another room';
  @override
  String get pendingStatusLabel => 'Booking confirmation pending';
  @override
  bool get hasPayAtProperty => true;

  /// "2 nights · 1 guest" under the stay total (PM decision 92).
  @override
  String? totalCaption(Offer offer) => hotelTotalCaption(offer);

  /// The stay (mobile.md 6.7): the photograph, the category pill when the
  /// catalog tags one the web names, the stay route panel (the room and the
  /// party, check-in and check-out with their nights between them, the
  /// property's time zone as a place), and "Your room" with the amenities
  /// the details carry. Nothing is drawn that the details do not carry; the
  /// rating never is.
  ///
  /// This is the plain page any entry point gets from the registry. The
  /// app's own entry point ([hotelOfferDetails]) lays the same stay out
  /// through [HotelDetailView]: the photo as the hero, the category above
  /// the name, and the Cancellation section with its timeline.
  @override
  List<Widget> offerSections(BuildContext context, Offer offer) {
    final category = hotelCategoryLabel(offer);
    return [
      PropertyPhoto(offer: offer, height: 220),
      if (category != null) ...[
        const SizedBox(height: DjlSpace.md),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: _Capsule(category, icon: TravelIcons.property),
        ),
      ],
      const SizedBox(height: DjlSpace.md),
      ..._staySections(offer),
    ];
  }

  /// The trip's booking details on the receipt: the dated route and the
  /// zone and party line ([tripSectionsFor]). Called without the receipt's
  /// state, a trip the server reports cancelled is drawn struck (mobile.md
  /// 6.11); any other is live.
  @override
  List<Widget> tripSections(BuildContext context, Trip trip) => tripSectionsFor(
    context,
    trip,
    TripSectionsState(cancelled: trip.status == 'cancelled'),
  );

  /// The receipt's dated route (mobile.md 6.11): "Check-in 15:00 — 2 nights
  /// — Check-out 11:00" with the dates under the times, then one line
  /// "Times shown in Toronto time · 1 guest". A cancelled trip keeps it,
  /// struck and muted (6.13).
  @override
  List<Widget> tripSectionsFor(
    BuildContext context,
    Trip trip,
    TripSectionsState state,
  ) => [HotelStay(details: trip.details, struck: state.cancelled)];
}

/// The stay's route panel and "Your room", shared by the plain page and
/// [HotelDetailView].
List<Widget> _staySections(Offer offer) {
  final amenities = [
    if (offer.details['amenities'] case final List list)
      for (final item in list)
        if (item is String && item.isNotEmpty) item,
  ];
  return [
    HotelStayPanel(details: offer.details),
    if (amenities.isNotEmpty) ...[
      const SizedBox(height: DjlSpace.xxl),
      const Heading('Your room'),
      const SizedBox(height: DjlSpace.sm),
      Wrap(
        spacing: DjlSpace.xs,
        runSpacing: DjlSpace.xs,
        children: [
          for (final amenity in amenities)
            _Capsule(amenity, icon: hotelAmenityIcons[amenity]),
        ],
      ),
    ],
  ];
}

/// The hotel detail as the app opens it (mobile.md 6.7, the layout hooks of
/// [OfferKindView]): the stay's photograph full bleed under the glass back,
/// flown in from its result card ([stayPhotoHeroTag]); on the white sheet
/// the category pill, the name and the place; the stay route panel and
/// "Your room"; then "Cancellation" before "Price details": the terms and
/// [offerCancellationTimeline] in one polite live region; the price details
/// sheet carries the toned tier block ([OfferKindView.priceDetailsTier]).
///
/// The registry keeps [HotelKindView] for every other screen (checkout, the
/// receipt), so only the detail page changes layout.
class HotelDetailView extends HotelKindView {
  const HotelDetailView();

  /// The photograph that opens the page, under the tag its result card
  /// gives it, so it flies between them (crossfades in place under reduced
  /// motion), carrying the page's glass Back, scrim and sheet edge so they
  /// arrive with it ([DetailHeroChrome], PM decision 125 (8)). A stay
  /// without a photo this build carries shows the labelled placeholder in
  /// its place.
  @override
  Widget? offerHero(BuildContext context, Offer offer) => PhotoHero(
    tag: stayPhotoHeroTag(offer.id),
    child: DetailHeroChrome(
      route: ModalRoute.of(context),
      child: PropertyPhoto(
        offer: offer,
        height: OfferDetails.heroHeight,
        radius: 0,
      ),
    ),
  );

  /// The category pill above the name, when the catalog tags one the web
  /// names. It lands with the photograph flown in from the result card.
  @override
  List<Widget> offerLead(BuildContext context, Offer offer) => [
    if (hotelCategoryLabel(offer) case final category?)
      PhotoHeroLanding(
        tag: stayPhotoHeroTag(offer.id),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: _Capsule(category, icon: TravelIcons.property),
        ),
      ),
  ];

  @override
  List<Widget> offerSections(BuildContext context, Offer offer) =>
      _staySections(offer);

  /// The Cancellation section's timeline, with only the steps the offer
  /// carries: "When you book" (what is paid online), "Cancelling now" (the
  /// server's tier in force, on the Lemon dot, its exact line in the tier's
  /// tone) and "Check-in" (date, time and place). A late tier says "Free
  /// cancellation has ended." first, where the generic terms (hidden for
  /// it) would be. A deadline passing while the page is open swaps the
  /// tier's line for the exact ended sentence in place. Tier none is one
  /// neutral block with the cancel glyph and no deadline step. Without a
  /// tier this build can read there is no section: the terms stay under
  /// the price, and no dated promise is made.
  @override
  Widget? offerCancellationTimeline(
    BuildContext context,
    Offer offer,
    DateTime now,
  ) {
    final summary = cancellationSummary(
      offer.details,
      cancellationStatusOf(offer.details),
      offer.currency,
      now,
      refundable: offer.capabilities.contains('cancel'),
    );
    if (summary == null) return null;
    if (summary.tone == TierTone.none) {
      return TierBlock(summary.sentence, tier: TierTone.none);
    }
    final checkIn = stayCheckInLine(offer.details);
    final timeline = CancellationTimeline(
      // The section around it is the live region.
      live: false,
      steps: [
        TimelineStep(
          when: 'When you book',
          what: '${money(offer.totalMinor, offer.currency)} paid online',
        ),
        TimelineStep(
          when: 'Cancelling now',
          what: summary.sentence,
          tier: summary.tone,
          current: true,
        ),
        if (checkIn != null) TimelineStep(when: 'Check-in', what: checkIn),
      ],
    );
    final note = summary.note;
    if (note == null) return timeline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          trCopy(context, note),
          style: DjlType.of(context).geist(15, 450, height: 1.45),
        ),
        const SizedBox(height: 14),
        timeline,
      ],
    );
  }
}

/// The check-in step of a stay's cancellation timeline: "Sat, Feb 6, 2027
/// · 15:00 (Toronto time)", the property's local time and its zone as a
/// place when the details carry them, or null without a check-in date.
String? stayCheckInLine(Map<String, dynamic> details) {
  final checkIn = details['checkIn'];
  if (checkIn is! String || DateTime.tryParse(checkIn) == null) return null;
  final zone = details['timeZone'];
  final day = _stayDay(checkIn, details['localCheckInTime']);
  return zone is String && zone.isNotEmpty ? '$day (${zonePlace(zone)})' : day;
}

/// The amenities that carry a glyph (mobile.md 4.8, as the web maps them);
/// any other amenity is its text alone.
const hotelAmenityIcons = <String, TravelIconData>{
  'Wi-Fi': TravelIcons.wifi,
  'Air conditioning': TravelIcons.airVent,
  'Pool': TravelIcons.pool,
};

/// The synthetic stay photos bundled with the app, by the file name the API
/// sends in details.photoPath ("/images/stays/harbourfront.webp"). They are
/// the same licensed files the web serves from that path.
const bundledStayPhotos = {
  'banff-pines',
  'chesterman-shore',
  'coal-harbour',
  'creekside-chalet',
  'harbourfront',
  'lake-rosseau',
  'maison-rempart',
  'midtown-lantern',
  'rive-gauche',
  'shibuya-garden',
  'southbank-house',
  'yorkville-court',
};

/// The bundled asset for [offer]'s photo, or null when it has none this
/// build carries. The photo is read from details.photoPath, the path the web
/// renders, and only a known local stay photo is used: a photo is never
/// fetched from the API host (so no loopback address, emulator alias or
/// App Transport Security exception is involved) and an unknown path shows
/// the placeholder.
String? propertyPhotoAsset(Offer offer) {
  final path = offer.details['photoPath'];
  if (path is String) {
    final match = RegExp(
      r'^/images/stays/([a-z0-9-]+)\.webp$',
    ).firstMatch(path);
    final name = match?.group(1);
    if (name != null && bundledStayPhotos.contains(name)) {
      return 'assets/images/stays/$name.webp';
    }
  }
  return offer.id == 'hotel-nonrefundable'
      ? 'assets/images/harbour-house.webp'
      : null;
}

/// The stay's photograph from the bundle, with the 1 px photo outline, or
/// the labelled Desk panel ("Property photo unavailable") when the stay has
/// none this build carries or it cannot be decoded. A photo is never faked
/// or stood in for another place.
class PropertyPhoto extends StatelessWidget {
  const PropertyPhoto({
    required this.offer,
    required this.height,
    this.radius = DjlRadius.inner,
    super.key,
  });
  final Offer offer;
  final double height;

  /// The corner radius: the inner radius in a document, none full bleed.
  final double radius;

  @override
  Widget build(BuildContext context) {
    final asset = propertyPhotoAsset(offer);
    return PhotoFrame(
      image: asset == null ? null : AssetImage(asset),
      height: height,
      radius: radius,
      semanticLabel: trCopy(
        context,
        '${offer.title} · synthetic property photo',
      ),
    );
  }
}

/// The hotel categories the web names (apps/web/src/lib/categories.ts); a
/// category outside this list shows no pill.
const hotelCategoryLabels = {
  'beachfront': 'Beachfront',
  'lakefront': 'Lakefront',
  'mountain': 'Mountain',
  'ski': 'Ski',
  'waterfront': 'Waterfront',
  'city': 'City',
  'historic': 'Historic',
};

/// The label of [offer]'s category pill, or null when the catalog tags no
/// category the web names.
String? hotelCategoryLabel(Offer offer) =>
    hotelCategoryLabels[offer.details['category']];

/// The price stub's caption on a stay's detail: "2 nights · Feb 6 – 8", or
/// null when the details carry no dates (the stub then reads its total's
/// label).
String? hotelPriceStubCaption(Offer offer) {
  final checkIn = DateTime.tryParse('${offer.details['checkIn']}');
  final checkOut = DateTime.tryParse('${offer.details['checkOut']}');
  if (checkIn == null || checkOut == null || !checkOut.isAfter(checkIn)) {
    return null;
  }
  final nights = daysBetween(checkIn, checkOut);
  return '${nightsLabel(nights)} · ${compactRange(checkIn, checkOut)}';
}

/// The caption under a stay's total (mobile.md 6.7, PM decision 92): "2
/// nights · 1 guest", or the part the details carry; null when they carry
/// neither the dates nor the party.
String? hotelTotalCaption(Offer offer) {
  final checkIn = DateTime.tryParse('${offer.details['checkIn']}');
  final checkOut = DateTime.tryParse('${offer.details['checkOut']}');
  final guests = offer.details['guests'];
  final parts = [
    if (checkIn != null && checkOut != null && checkOut.isAfter(checkIn))
      nightsLabel(daysBetween(checkIn, checkOut)),
    if (guests is int && guests > 0) guestsLabel(guests),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// A stay's detail page as the app opens it (mobile.md 6.7, PM decisions 66
/// and 88): laid out by [HotelDetailView], ending with the Ink price stub,
/// which leads with the stay total over "2 nights · Feb 6 – 8" and carries
/// "Review final quote"; its facts open the price details sheet.
Widget hotelOfferDetails(Offer offer) => OfferDetails(
  offer: offer,
  priceStub: true,
  priceStubCaption: hotelPriceStubCaption(offer),
  kindView: const HotelDetailView(),
);

/// The tier sentence a stay's result card shows (PM decision 61, item 5):
/// the line the detail shows for the server's tier, in its tone (free mint;
/// fee, late and ended amber; none neutral). Once the tier's deadline has
/// passed at [now] it reads "Free cancellation has ended." or "The
/// cancellation deadline has passed." with no date (PM decision 19); tier
/// none never promises a refund (PM decision 26). Null without a tier.
({String text, TierTone tone})? hotelTierLine(Offer offer, DateTime now) {
  final status = cancellationStatusOf(offer.details);
  if (status == null) return null;
  final tier = status.tierValue;
  if (tier == CancellationTier.none) {
    return (
      text: offer.capabilities.contains('cancel')
          ? closedRefundableRate
          : noRefundAfterBooking,
      tone: TierTone.none,
    );
  }
  if (hasEnded(status, now)) {
    return (text: resultCardEnded(status), tone: TierTone.ended);
  }
  final deadline = status.deadlineAt;
  final until = deadline == null
      ? ''
      : ' until ${deadlineText(offer.details, deadline)}';
  final fee = money(status.feeMinor ?? 0, offer.currency);
  return switch (tier) {
    CancellationTier.free => (text: 'Free$until', tone: TierTone.free),
    CancellationTier.fee => (text: '$fee fee$until', tone: TierTone.fee),
    CancellationTier.late => (text: '$fee fee$until', tone: TierTone.late),
    _ => null,
  };
}

/// The stay route panel on the detail (mobile.md 6.7, PM decision 91): the
/// room with the bed glyph and the party; check-in and check-out on the
/// route line with the nights on it, each end's local time set large
/// ([DjlType.figL]) over its short date ("15:00" over "Sat, Feb 6"); then
/// the property's zone as a place ("Times shown in Toronto time"). Without
/// both local times the ends show their dates ("Sat, Feb 6" over "2027").
/// The ends stay side by side while they fit, the nights capsule whole
/// between them, and stack with the nights on a short rule when they do not
/// (large text, a narrow screen).
///
/// Each end carries its exact sentence ("Sat, Feb 6, 2027 · 15:00") as its
/// label, and the route speaks those sentences as one ("Check-in Sat, Feb
/// 6, 2027 15:00, Check-out Mon, Feb 8, 2027 11:00, 2 nights"), so each is
/// heard once. Details without
/// both dates list the dates they carry, each under its label.
class HotelStayPanel extends StatelessWidget {
  const HotelStayPanel({required this.details, super.key});

  final Map<String, dynamic> details;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final room = details['room'];
    final guests = details['guests'];
    final zone = details['timeZone'];
    final checkIn = details['checkIn'];
    final checkOut = details['checkOut'];
    final checkInText = checkIn is String
        ? _stayDay(checkIn, details['localCheckInTime'])
        : null;
    final checkOutText = checkOut is String
        ? _stayDay(checkOut, details['localCheckOutTime'])
        : null;
    final start = DateTime.tryParse('$checkIn');
    final end = DateTime.tryParse('$checkOut');
    final nights = start != null && end != null && end.isAfter(start)
        ? nightsLabel(daysBetween(start, end))
        : null;
    final Widget? route;
    if (nights != null && checkInText != null && checkOutText != null) {
      final inTime = _clockOf(details['localCheckInTime']);
      final outTime = _clockOf(details['localCheckOutTime']);
      final timed = inTime != null && outTime != null;
      RouteAnchor anchor(
        String label,
        DateTime day,
        String? time,
        String sentence,
      ) => timed
          ? RouteAnchor(
              label: label,
              value: time!,
              detail: shortDay(day),
              sentence: sentence,
            )
          : RouteAnchor(
              label: label,
              value: shortDay(day),
              detail: '${day.year}',
              sentence: sentence,
            );
      route = DatedRoute(
        from: anchor('Check-in', start!, inTime, checkInText),
        to: anchor('Check-out', end!, outTime, checkOutText),
        span: nights,
        // Side by side while the ends and the whole capsule fit (the
        // comp keeps them so at 130%); stacked only when they do not.
        stackAtLargeText: false,
        // Dates alone are set smaller than times.
        valueStyle: timed ? null : t.geist(22, 720, height: 1.15),
      );
    } else if (checkInText != null || checkOutText != null) {
      Widget anchor(String label, String value) => Semantics(
        label: trCopy(context, value),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(trCopy(context, label), style: t.ticketLabel),
            const SizedBox(height: 3),
            // Its date, time and place stay whole (PM decision 132 (7)).
            KeptText(
              trCopy(context, value),
              style: t.geist(17, 680, height: 1.3),
              binding: KeptBinding.sentence,
              plainWhenSafe: true,
            ),
          ],
        ),
      );
      final spoken = [
        if (checkInText != null)
          'Check-in ${checkInText.replaceAll(' · ', ' ')}',
        if (checkOutText != null)
          'Check-out ${checkOutText.replaceAll(' · ', ' ')}',
      ].join(', ');
      route = Semantics(
        label: trCopy(context, spoken),
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (checkInText != null) anchor('Check-in', checkInText),
            if (checkInText != null && checkOutText != null)
              const SizedBox(height: 12),
            if (checkOutText != null) anchor('Check-out', checkOutText),
          ],
        ),
      );
    } else {
      route = null;
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: DjlColor.desk,
        borderRadius: BorderRadius.circular(DjlRadius.card),
        border: djlHighContrast(context)
            ? Border.all(color: DjlColor.control)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (room is String || guests is int)
            MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (room is String) ...[
                    LineGlyph(
                      TravelIcons.hotel,
                      size: 20,
                      line: t.headline,
                      color: DjlColor.ink,
                      strokeWidth: TravelIcons.restStroke,
                    ),
                    const SizedBox(width: 10),
                  ],
                  // The party sits on the room's baseline; where it would
                  // take more than half the row (310% on a phone), it wraps
                  // under the room instead of running past the panel (PM
                  // decision 130 (4)).
                  Expanded(
                    child: _RoomAndParty(
                      room: room is String ? room : null,
                      party: guests is int ? guestsLabel(guests) : null,
                    ),
                  ),
                ],
              ),
            ),
          if (route != null) ...[const SizedBox(height: 16), route],
          if (zone is String) ...[
            const SizedBox(height: 14),
            const Hairline(),
            const SizedBox(height: 12),
            MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LineGlyph(
                    TravelIcons.time,
                    size: 16,
                    line: t.caption,
                    color: t.secondary,
                    strokeWidth: TravelIcons.restStroke,
                  ),
                  const SizedBox(width: 8),
                  // The place moves under the words at large text; neither
                  // runs past the panel.
                  Expanded(
                    child: Wrap(
                      spacing: 4,
                      children: [
                        Text(
                          trCopy(context, 'Times shown in'),
                          style: t.caption,
                        ),
                        // "Toronto time" stays whole (PM decision 132 (7)).
                        OneLine(zonePlace(zone), style: t.caption),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The stay panel's room with the party beside it on its baseline, or
/// wrapped under it where the party would take more than half the row, so
/// neither runs past the panel at any text size (PM decision 130 (4)).
class _RoomAndParty extends StatelessWidget {
  const _RoomAndParty({required this.room, required this.party});

  final String? room;
  final String? party;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final room = this.room;
    final party = this.party;
    final roomText = room == null
        ? null
        : Text(trCopy(context, room), style: t.headline);
    final partyText = party == null
        ? null
        : Text(trCopy(context, party), style: t.caption);
    if (partyText == null) return roomText ?? const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: trCopy(context, party), style: t.caption),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final partyWidth = painter.width;
        painter.dispose();
        final beside =
            roomText == null ||
            !constraints.hasBoundedWidth ||
            partyWidth + 12 <= constraints.maxWidth / 2;
        if (beside) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: roomText ?? const SizedBox.shrink()),
              const SizedBox(width: 12),
              partyText,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [roomText, const SizedBox(height: 4), partyText],
        );
      },
    );
  }
}

/// A Desk capsule with an optional leading glyph: the category pill and the
/// amenities ("Wi-Fi", "Air conditioning").
class _Capsule extends StatelessWidget {
  const _Capsule(this.label, {this.icon});

  final String label;
  final TravelIconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final style = t.geist(14, 560, height: 1.3);
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 7, 14, 7),
      decoration: BoxDecoration(
        color: DjlColor.desk,
        borderRadius: BorderRadius.circular(DjlRadius.pill),
        border: djlHighContrast(context)
            ? Border.all(color: DjlColor.control)
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            LineGlyph(
              icon!,
              size: 16,
              line: style,
              color: DjlColor.ink,
              strokeWidth: TravelIcons.restStroke,
            ),
            const SizedBox(width: 6),
          ],
          Flexible(child: Text(trCopy(context, label), style: style)),
        ],
      ),
    );
  }
}

/// A stay's booking details on the receipt (mobile.md 6.11): check-in and
/// check-out on the dated route with the nights between them (the local
/// times set large with the dates under them when the details carry both
/// times, the dates alone otherwise), then one line with the property's
/// zone as a place and the party ("Times shown in Toronto time · 1
/// guest"). The route reads as one sentence. [struck] shows a cancelled
/// booking: the dates struck and the route muted (6.13). Without both dates
/// each date the details carry is its own line.
class HotelStay extends StatelessWidget {
  const HotelStay({required this.details, this.struck = false, super.key});
  final Map<String, dynamic> details;

  /// A cancelled booking.
  final bool struck;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final checkIn = details['checkIn'];
    final checkOut = details['checkOut'];
    final start = checkIn is String ? DateTime.tryParse(checkIn) : null;
    final end = checkOut is String ? DateTime.tryParse(checkOut) : null;
    final zone = details['timeZone'];
    final guests = details['guests'];
    final line = [
      if (zone is String && zone.isNotEmpty)
        'Times shown in ${zonePlace(zone)}',
      if (guests is int) guestsLabel(guests),
    ].join(' · ');
    final Widget dates;
    if (start != null && end != null && end.isAfter(start)) {
      final inTime = _clockOf(details['localCheckInTime']);
      final outTime = _clockOf(details['localCheckOutTime']);
      final timed = inTime != null && outTime != null;
      RouteAnchor anchor(String label, DateTime day, String? time) => timed
          ? RouteAnchor(label: label, value: time!, detail: humanDay(day))
          : RouteAnchor(label: label, value: humanDay(day));
      final nights = details['nights'] is int && (details['nights'] as int) > 0
          ? details['nights'] as int
          : daysBetween(start, end);
      dates = DatedRoute(
        from: anchor('Check-in', start, inTime),
        to: anchor('Check-out', end, outTime),
        span: nightsLabel(nights),
        struck: struck,
        // The dates alone are set smaller than times.
        valueStyle: timed ? null : t.geist(19, 720, height: 1.2),
      );
    } else {
      dates = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (checkIn is String && start != null)
            BookingLine(
              'Check-in',
              _stayDay(checkIn, details['localCheckInTime']),
            ),
          if (checkOut is String && end != null)
            BookingLine(
              'Check-out',
              _stayDay(checkOut, details['localCheckOutTime']),
            ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: DjlSpace.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        // The route and the line are read as two nodes, in that order, in
        // any list that would otherwise merge them.
        children: [
          Semantics(container: true, child: dates),
          if (line.isNotEmpty) ...[
            const SizedBox(height: 10),
            // "Times shown in Toronto time · 1 guest": units together, the
            // dot held to the word before it (PM decisions 93 and 124).
            KeptText(
              trCopy(context, line),
              style: t.geist(14, 450, height: 1.35, color: t.secondary),
              plainWhenSafe: true,
            ),
          ],
        ],
      ),
    );
  }
}

/// A local time the details carry ("15:00"), or null.
String? _clockOf(Object? time) =>
    time is String && RegExp(r'^\d{2}:\d{2}$').hasMatch(time) ? time : null;

/// "Sat, Feb 6, 2027 · 15:00": the stay date with the property's local time.
String _stayDay(String date, Object? time) =>
    [humanDate(date), if (time is String && time.isNotEmpty) time].join(' · ');

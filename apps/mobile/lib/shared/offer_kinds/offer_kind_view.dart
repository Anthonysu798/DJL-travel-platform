import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../core/cancellation.dart';
import '../../core/offer_kind.dart';
import '../../core/validation/field_rules.dart';
import '../../features/cars/presentation/widgets/car_kind_view.dart';
import '../../features/flights/presentation/widgets/flight_kind_view.dart';
import '../../features/hotels/presentation/widgets/hotel_kind_view.dart';
import '../../core/travel_icons.dart';
import '../../ui/type.dart' show DjlType;
import '../../ui/money.dart' show TierBlock, TierTone;
import '../widgets/travel_widgets.dart';

export '../../core/cancellation.dart';

/// How one product kind looks in the shared details, checkout, trips and
/// receipt screens.
abstract class OfferKindView {
  const OfferKindView();

  OfferKind get kind;
  TravelIconData get icon;

  /// App bar title on the offer details screen.
  String get detailsTitle;

  /// Label for [Offer.unitMinor].
  String get unitPriceLabel;

  /// Label for the trip or stay total.
  String get totalLabel;

  /// Label for [Offer.baseMinor], the server's pre-tax price.
  String get basePriceLabel => 'Base price';

  /// Label for [Offer.taxMinor].
  String get taxLabel => 'Taxes';

  /// Checkout action when the offer can no longer be booked.
  String get chooseAnotherLabel;

  /// Trip status text while the supplier has not yet confirmed.
  String get pendingStatusLabel;

  /// Whether part of the price is paid at the property (shown separately).
  bool get hasPayAtProperty;

  /// The caption under the binding total that ends the detail's "Price
  /// details" and the price details sheet (PM decision 92): what the total
  /// covers, in words the kind already shows ("2 nights · 1 guest", "Round
  /// trip · 1 passenger", "Rental total · 3 days"). Null (the default) when
  /// the details do not say; the total then reads its label alone.
  String? totalCaption(Offer offer) => null;

  /// The rows of "Price details" above the double rule, on the detail page
  /// and in the price details sheet alike, as (label, amount): by default
  /// the unit price, the server's pre-tax price and the tax. A kind that
  /// breaks its price down further (cars: the rental and each fee, PM
  /// decision 108) keeps the page to this one ledger.
  List<(String, String)> priceRows(Offer offer) => [
    (unitPriceLabel, money(offer.unitMinor, offer.currency)),
    (basePriceLabel, money(offer.baseMinor, offer.currency)),
    (taxLabel, money(offer.taxMinor, offer.currency)),
  ];

  /// The kind-specific sections of the offer details screen, after the
  /// offer's name and place.
  List<Widget> offerSections(BuildContext context, Offer offer);

  // Detail page layout hooks (mobile.md 6.7 to 6.9). Each default keeps
  // today's page, so a kind adopts them one at a time.

  /// The photograph that opens the detail page (mobile.md 6.7): drawn full
  /// bleed under the status bar with the glass back over it, the page's
  /// white sheet sliding 28 pt over its foot, and the navigation title
  /// fading in over a Paper bar once it has scrolled away. Null (the
  /// default) keeps the navigation bar over a plain page.
  Widget? offerHero(BuildContext context, Offer offer) => null;

  /// What reads above the offer's name (the hotel's category pill), in the
  /// order photo, lead, name, place, [offerSections]. Empty by default.
  List<Widget> offerLead(BuildContext context, Offer offer) => const [];

  /// The kind's cancellation timeline for the detail's "Cancellation"
  /// section, which then sits before "Price details": its heading, then the
  /// terms sentence and this timeline as one polite live region (build the
  /// timeline with `live: false`). Null (the default) keeps the terms and
  /// [offerCancellation] under the price.
  Widget? offerCancellationTimeline(
    BuildContext context,
    Offer offer,
    DateTime now,
  ) => null;

  /// The tier block in the detail's price details sheet: the tier in force
  /// at [now], toned (free mint; fee, late and ended amber; none neutral)
  /// and labelled "Cancellation", with "Free cancellation has ended." under
  /// a late tier. By default it shows whenever the page shows
  /// [offerCancellation] lines; a kind whose page states its tiers elsewhere
  /// (cars, in their timeline) overrides it to give the sheet its tier.
  Widget? priceDetailsTier(Offer offer, DateTime now) {
    if (offerCancellation(offer, now).isEmpty) return null;
    final summary = cancellationSummary(
      offer.details,
      cancellationStatusOf(offer.details),
      offer.currency,
      now,
      refundable: offer.capabilities.contains('cancel'),
    );
    if (summary == null) return null;
    return TierBlock(
      summary.sentence,
      tier: summary.tone,
      label: 'Cancellation',
      note: summary.note,
    );
  }

  /// The kind-specific booking details on the receipt.
  List<Widget> tripSections(BuildContext context, Trip trip);

  /// [tripSections] for a trip in [state]: a kind that strikes a cancelled
  /// trip's dates and mutes its route (mobile.md 6.11, 6.13) overrides this.
  /// By default it is [tripSections].
  List<Widget> tripSectionsFor(
    BuildContext context,
    Trip trip,
    TripSectionsState state,
  ) => tripSections(context, trip);

  /// The largest label style [tripSectionsFor] draws, so the receipt's
  /// "Booking details" heading over them never renders smaller than them
  /// ([SectionHead.labels], PM decisions 132 (19) and 134 (1)): the caption
  /// ("Check-in", "Traveler") by default.
  TextStyle receiptLabels(DjlType t) => t.caption;

  /// Which name rule checkout applies to the lead traveler.
  TravelerNameRule get travelerName => TravelerNameRule.traveler;

  /// Label for the lead traveler's name on the receipt.
  String get travelerLabel => 'Traveler';

  /// Kind-specific lines under the final total at checkout, such as what is
  /// paid at a rental counter.
  List<Widget> checkoutSections(BuildContext context, Offer offer) => const [];

  /// The fee tier a cancellation quote falls in, shown before the traveler
  /// confirms, or null when the kind has a single tier.
  String? cancellationTier(Trip trip, CancellationQuote quote) => null;

  /// When the cancellation [tier] in force ends ([deadlineAt], a UTC
  /// instant), read from an offer's or trip's [details]. See [deadlineText].
  String cancellationDeadline(
    Map<String, dynamic> details,
    String tier,
    String deadlineAt,
  ) => deadlineText(details, deadlineAt);

  /// Whether [tripSections] already show the cancellation tiers (and so a
  /// tier that has ended), so the receipt does not repeat them.
  bool get tripSectionsShowCancellation => false;

  /// The cancellation lines under the offer details' price and terms, as of
  /// [now] (the screen's clock).
  List<Widget> offerCancellation(Offer offer, DateTime now) =>
      cancellationBeforePurchase(
        offer.details,
        cancellationStatusOf(offer.details),
        offer.currency,
        now,
        refundable: offer.capabilities.contains('cancel'),
      );

  /// What cancelling would cost if the offer were booked now, from the
  /// server's [status] (Offer.details.cancellation or the quote's details).
  /// Empty when [status] is null or its tier is unknown: the terms text then
  /// stands alone and no dated promise is made. Once its deadline has passed
  /// at [now], the dated line is replaced by [cancellationEndedSentence]; no
  /// fee is computed here.
  ///
  /// Tier none always has its line, whatever deadline it carries, so a
  /// nonrefundable rate never leaves the policy empty (the generic terms are
  /// hidden for it): "No refund after booking." for a nonrefundable rate (as
  /// on the web), or, for a [refundable] rate whose window has closed, "The
  /// cancellation deadline has passed. This booking cannot be refunded."
  List<Widget> cancellationBeforePurchase(
    Map<String, dynamic> details,
    CancellationStatus? status,
    String currency,
    DateTime now, {
    bool refundable = false,
  }) {
    final summary = cancellationSummary(
      details,
      status,
      currency,
      now,
      refundable: refundable,
    );
    if (summary == null) return const [];
    if (summary.tone == TierTone.ended) {
      return [CancellationEndedNote(summary.sentence)];
    }
    return [
      BookingLine('Cancellation', summary.sentence),
      if (summary.note case final note?) _CaptionNote(note),
    ];
  }

  /// The tier in force at [now], worded as [cancellationBeforePurchase]
  /// words it, with its tone and, for a late tier, its note. Null when
  /// [status] is null, or its tier is unknown and its deadline has not
  /// passed. Tier none always has its sentence; an ended tier (one this
  /// build cannot name included) reads [cancellationEndedSentence].
  CancellationSummary? cancellationSummary(
    Map<String, dynamic> details,
    CancellationStatus? status,
    String currency,
    DateTime now, {
    bool refundable = false,
  }) {
    if (status == null) return null;
    if (status.tierValue == CancellationTier.none) {
      return CancellationSummary(
        refundable ? closedRefundableRate : noRefundAfterBooking,
        TierTone.none,
      );
    }
    // An ended tier, including one this build cannot name (whose generic
    // terms are hidden once its deadline has passed), always says so.
    if (hasEnded(status, now)) {
      return CancellationSummary(
        cancellationEndedSentence(
          status,
          deadlineText(details, status.deadlineAt!),
        ),
        TierTone.ended,
      );
    }
    String until() => status.deadlineAt == null
        ? ''
        : ' until ${cancellationDeadline(details, status.tier, status.deadlineAt!)}';
    final fee = money(status.feeMinor ?? 0, currency);
    return switch (status.tierValue) {
      CancellationTier.free => CancellationSummary(
        'Free${until()}',
        TierTone.free,
      ),
      CancellationTier.fee => CancellationSummary(
        '$fee fee${until()}',
        TierTone.fee,
      ),
      CancellationTier.late => CancellationSummary(
        '$fee fee${until()}',
        TierTone.late,
        note: 'Free cancellation has ended.',
      ),
      // Handled above.
      CancellationTier.none => null,
      null => null,
    };
  }
}

/// The late tier's note under the fallback cancellation line, in the
/// caption role, which steps up to Ink under Increase Contrast (mobile.md
/// 4.9, PM decision 129 (18)). Still a [Text] of the note's words.
class _CaptionNote extends Text {
  const _CaptionNote(super.data);

  @override
  Widget build(BuildContext context) => DefaultTextStyle.merge(
    style: DjlType.of(context).caption,
    child: Builder(builder: super.build),
  );
}

/// The cancellation tier in force, as one toned summary: the exact
/// [sentence], its [tone], and a [note] under a late tier ("Free
/// cancellation has ended.").
@immutable
class CancellationSummary {
  const CancellationSummary(this.sentence, this.tone, {this.note});

  final String sentence;
  final TierTone tone;
  final String? note;

  @override
  bool operator ==(Object other) =>
      other is CancellationSummary &&
      other.sentence == sentence &&
      other.tone == tone &&
      other.note == note;

  @override
  int get hashCode => Object.hash(sentence, tone, note);

  @override
  String toString() => 'CancellationSummary($sentence, $tone, $note)';
}

/// What the receipt knows about a trip when it draws its booking details
/// ([OfferKindView.tripSectionsFor]).
@immutable
class TripSectionsState {
  const TripSectionsState({this.cancelled = false, this.pending = false});

  /// A live, confirmed trip.
  static const live = TripSectionsState();

  /// The booking is cancelled (or declined): kinds strike its dates and
  /// mute its route ([DatedRoute.struck]).
  final bool cancelled;

  /// The supplier has not confirmed the booking yet.
  final bool pending;

  @override
  bool operator ==(Object other) =>
      other is TripSectionsState &&
      other.cancelled == cancelled &&
      other.pending == pending;

  @override
  int get hashCode => Object.hash(cancelled, pending);
}

/// The policy line of a nonrefundable rate (tier none), as on the web.
const noRefundAfterBooking = 'No refund after booking.';

/// The policy line of a refundable rate whose cancellation window has closed
/// (tier none), as on the web.
const closedRefundableRate =
    'The cancellation deadline has passed. This booking cannot be refunded.';

/// [deadlineAt] (a UTC instant) worded for a traveler from an offer's or
/// trip's [details]: in the local wall time and place those details carry for
/// that instant ("Fri, Feb 5, 2027 · 10:00 (Toronto time)"; an Etc/ or
/// missing zone reads "local time"), otherwise in the device zone.
String deadlineText(Map<String, dynamic> details, String deadlineAt) {
  final wall = details['cancellationDeadline'];
  if (wall is String &&
      sameInstant(details['cancellationDeadlineAt'], deadlineAt)) {
    return '${formatLocalTime(wall)} (${zonePlace(detailsZone(details))})';
  }
  return instantTime(deadlineAt);
}

/// The zone a deadline in [details] is read in, in the web client's order:
/// the deadline's own zone, then the pick-up counter's, the property's, or
/// the first departure airport's. Null when none is named.
String? detailsZone(Map<String, dynamic> details) {
  String? text(Object? value) =>
      value is String && value.isNotEmpty ? value : null;
  final segments = details['segments'];
  final first = segments is List && segments.isNotEmpty && segments.first is Map
      ? segments.first as Map
      : const {};
  return text(details['cancellationTimeZone']) ??
      text(details['pickupZone']) ??
      text(details['timeZone']) ??
      text(first['departureTimeZone']);
}

/// A tier that ended while the screen was open: [cancellationEndedSentence].
class CancellationEndedNote extends StatelessWidget {
  const CancellationEndedNote(this.sentence, {super.key});
  final String sentence;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(top: 8), child: Notice(sentence));
}

/// Whether [a] and [b] are ISO 8601 strings for the same instant.
bool sameInstant(Object? a, Object? b) {
  if (a is! String || b is! String) return false;
  final first = DateTime.tryParse(a);
  final second = DateTime.tryParse(b);
  return first != null && second != null && first.isAtSameMomentAs(second);
}

/// The view for [wire], or null for a kind this build cannot show. Callers
/// fail closed on null: no booking, no cancellation, a neutral notice.
///
/// Registering a new kind is one line here; the switch is exhaustive.
OfferKindView? offerKindView(String wire) => switch (OfferKind.tryParse(wire)) {
  OfferKind.hotel => const HotelKindView(),
  OfferKind.flight => const FlightKindView(),
  OfferKind.car => const CarKindView(),
  null => null,
};

/// Neutral copy for an offer or trip whose kind this build does not support.
const unsupportedKindMessage =
    'Details for this trip type are not available in this version of the app. Update the app to see them.';

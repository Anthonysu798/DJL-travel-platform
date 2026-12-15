import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/app_services.dart';
import '../../../../core/offer_kind.dart';
import '../../../../core/travel_icons.dart';
import '../../../../core/validation/field_rules.dart';
import '../../../../shared/offer_kinds/offer_kind_view.dart';
import '../../../../shared/widgets/travel_widgets.dart';
import '../../../../ui/documents.dart'
    show KeptBinding, KeptText, keepParenthesesWhole, plainText;
import '../../../../ui/glyph.dart';
import '../../../../ui/layout.dart' show HoldRoom, ReserveRoom;
import '../../../../ui/money.dart' show Amount, TierBlock, TierTone;
import '../../../../ui/notices.dart' show UnsupportedKindNotice;
import '../../../../ui/route.dart' show RouteTag;
import '../../../../ui/tokens.dart';
import '../../../../ui/type.dart';
import '../../data/cars_repository.dart';
import 'car_details.dart' show carTotalCaption;
import 'car_labels.dart';

/// How a rental car looks on the shared detail, checkout, receipt and trip
/// screens (docs/design/mobile.md 6.9, "Vehicle detail").
class CarKindView extends OfferKindView {
  const CarKindView();

  @override
  OfferKind get kind => OfferKind.car;
  @override
  TravelIconData get icon => TravelIcons.car;
  @override
  String get detailsTitle => 'Rental details';
  @override
  String get unitPriceLabel => 'Daily rate';
  @override
  String get totalLabel => 'Rental total';
  // The offer's pre-tax price includes the young-driver and one-way fees, so
  // it is not the rental-only price on the "Rental, 3 days" row.
  @override
  String get basePriceLabel => 'Price before tax (rental and fees)';
  // The web's label for the same row (car-view.tsx PriceBreakdown, PM
  // decision 129 (6)); "Sales tax on the online price" stays a "What's
  // included" line.
  @override
  String get taxLabel => 'Taxes';
  @override
  String get chooseAnotherLabel => 'Back to car search';
  @override
  String get pendingStatusLabel => 'Rental confirmation pending';
  @override
  bool get hasPayAtProperty => false;

  /// "3 days" under "Rental total" (PM decisions 92 and 98): the rental
  /// length only, so the label is never repeated; null for malformed
  /// details. The price stub keeps "Rental total · 3 days".
  @override
  String? totalCaption(Offer offer) => carTotalCaption(offer);

  /// One "Price details" ledger (PM decisions 98 and 108): the daily rate,
  /// the rental for its days and each fee paid online, the server's
  /// pre-tax price when the fees make it more than the rental, and the
  /// sales tax, ending under the double rule in "Rental total" · "3 days".
  /// The deposit and the counter charges stay in their own "At the
  /// counter" section and never join it. Malformed details keep the
  /// generic rows.
  @override
  List<(String, String)> priceRows(Offer offer) {
    final car = carDetailsOf(offer.details);
    if (car == null) return super.priceRows(offer);
    final currency = offer.currency;
    return [
      (unitPriceLabel, money(offer.unitMinor, currency)),
      (
        'Rental, ${CarLabels.days(car.rentalDays)}',
        money(car.baseMinor, currency),
      ),
      if (car.youngDriverFeeMinor > 0)
        ('Young driver fee', money(car.youngDriverFeeMinor, currency)),
      if (car.oneWayFeeMinor > 0)
        ('One-way fee', money(car.oneWayFeeMinor, currency)),
      if (offer.baseMinor != car.baseMinor)
        (basePriceLabel, money(offer.baseMinor, currency)),
      (taxLabel, money(offer.taxMinor, currency)),
    ];
  }

  @override
  TravelerNameRule get travelerName => TravelerNameRule.leadDriver;
  @override
  String get travelerLabel => 'Lead driver';

  /// A rental's booking details draw labels larger than the caption: the
  /// counter charges' amount lines ("Each extra kilometre, paid at the
  /// counter", [BookingLine] at 15) and the deposit stamp's label (14).
  @override
  TextStyle receiptLabels(DjlType t) => t.geist(15, 450, height: 1.35);

  /// The vehicle detail's sections, in reading order: the labelled class
  /// placeholder, the specs, the pick-up and drop-off timeline, what to
  /// bring, the included and not-included checklist, the deposit held at
  /// the counter (never part of the online total) and the cancellation
  /// tiers. The one "Price details" ledger ([priceRows]) and the price stub
  /// follow from the shared page.
  @override
  List<Widget> offerSections(BuildContext context, Offer offer) {
    final car = carDetailsOf(offer.details);
    // Malformed details fail closed: no deposit, no tiers.
    if (car == null) {
      return const [UnsupportedKindNotice(unsupportedKindMessage)];
    }
    return [
      CarVehiclePanel(car: car),
      const SizedBox(height: DjlSpace.md),
      CarSpecRow(car: car),
      const SizedBox(height: DjlSpace.xxl),
      const Heading('Pick-up and drop-off'),
      const SizedBox(height: DjlSpace.sm),
      RentalTimeline(car: car),
      const SizedBox(height: DjlSpace.xl),
      const Heading('What to bring'),
      const SizedBox(height: DjlSpace.xs),
      _Prose(car.pickupInstructions),
      const SizedBox(height: DjlSpace.xxl),
      CarChecklist(
        included: _included(car, offer.currency),
        excluded: _excluded(car),
      ),
      const SizedBox(height: DjlSpace.xxl),
      const Heading('At the counter'),
      const SizedBox(height: DjlSpace.xs),
      ...counterCharges(car),
      const SizedBox(height: DjlSpace.xxl),
      const Heading('Cancellation'),
      const SizedBox(height: DjlSpace.sm),
      // A deadline passing while the page is open swaps its step in place:
      // the timeline takes the room of the taller of its two readings
      // before the deadline and keeps it after, so nothing after it moves
      // (PM decision 92).
      _CancellationRoom(offer: offer, car: car),
    ];
  }

  // The timeline in [offerSections] already states the tiers.
  @override
  List<Widget> offerCancellation(Offer offer, DateTime now) => const [];

  /// The price details sheet's tier block (the sheet-only tier hook): the
  /// page states the tiers in its timeline, which the sheet does not
  /// repeat, so the sheet carries the tier in force at [now] as one toned
  /// block labelled "Cancellation", worded as checkout words it: "Free until
  /// Fri, Feb 5, 2027 · 10:00 (Toronto time)" in mint; the late fee "until
  /// pick-up at …" in amber with "Free cancellation has ended." under it;
  /// an ended tier in amber; tier none neutral. A prepaid rate reads its
  /// timeline's own "Nonrefundable once booked." (neutral), whatever tier
  /// the server sent. Without a server tier (an older server) the timeline
  /// states only the generic terms and the sheet adds no block: no tier is
  /// promised that the server did not compute. Malformed details show no
  /// block (they fail closed).
  @override
  Widget? priceDetailsTier(Offer offer, DateTime now) {
    final car = carDetailsOf(offer.details);
    if (car == null) return null;
    final status = cancellationStatusOf(offer.details);
    final lateFee = status?.lateFeeMinor ?? car.lateCancellationFeeMinor;
    if (offer.refundable != true || lateFee == null) {
      return const TierBlock(
        prepaidRateSentence,
        tier: TierTone.none,
        label: 'Cancellation',
      );
    }
    final summary = cancellationSummary(
      offer.details,
      status,
      offer.currency,
      now,
      refundable: offer.capabilities.contains('cancel'),
    );
    if (summary == null) return null;
    return TierBlock(
      // "(Toronto time)" moves to the next line whole, as on the stamps.
      keepParenthesesWhole(summary.sentence),
      tier: summary.tone,
      label: 'Cancellation',
      note: summary.note,
    );
  }

  // The timeline in [tripSections] states the tiers of a confirmed rental.
  @override
  bool get tripSectionsShowCancellation => true;

  @override
  List<Widget> tripSections(BuildContext context, Trip trip) =>
      tripSectionsFor(context, trip, TripSectionsState.live);

  /// The rental on the receipt: the vehicle, class, company and driver age,
  /// the pick-up and drop-off timeline, what to bring, the counter charges
  /// and, while it can still be cancelled, the cancellation tiers. For a
  /// cancelled booking ([TripSectionsState.cancelled], mobile.md 6.11 and
  /// 6.13) the timeline's dates are struck and its route muted, as the
  /// trip stub strikes them in My Trips; every word stays the same.
  @override
  List<Widget> tripSectionsFor(
    BuildContext context,
    Trip trip,
    TripSectionsState state,
  ) {
    final car = carDetailsOf(trip.details);
    if (car == null) {
      return const [UnsupportedKindNotice(unsupportedKindMessage)];
    }
    return [
      BookingLine('Vehicle', car.vehicleName),
      BookingLine('Class', CarLabels.vehicleClass(car.vehicleClass)),
      BookingLine('Rental company', car.supplier),
      BookingLine('Driver age', CarLabels.driverAgeWords(car.driverAgeBand)),
      const SizedBox(height: DjlSpace.sm),
      RentalTimeline(car: car, struck: state.cancelled),
      const SizedBox(height: DjlSpace.sm),
      _Prose(car.pickupInstructions),
      if (trip.status == 'confirmed' &&
          trip.supplierStatus == 'accepted' &&
          car.fuelPolicy == 'full_to_full') ...[
        const SizedBox(height: DjlSpace.sm),
        const _Prose(
          'Return the car with a full tank at the drop-off location and local time shown above.',
        ),
      ],
      const SizedBox(height: DjlSpace.sm),
      ...counterCharges(car),
      // The tiers matter only once the rental is confirmed and while it can
      // still be cancelled: a pending or held booking does not show them.
      if (cancellationVisibleStatuses.contains(trip.status)) ...[
        const SizedBox(height: DjlSpace.sm),
        const Heading('Cancellation'),
        const SizedBox(height: DjlSpace.xs),
        CarCancellationTimeline(
          car: car,
          refundable: car.lateCancellationFeeMinor != null,
          currency: trip.currency,
          status: cancellationStatusOf(trip.details),
          now: nowIn(context),
          endedHint: refreshStatusHint,
        ),
      ],
    ];
  }

  @override
  List<Widget> checkoutSections(BuildContext context, Offer offer) {
    final car = carDetailsOf(offer.details);
    if (car == null) return const [];
    return [
      BookingLine('Pick-up', '${car.pickupLabel}\n${_pickUpTime(car)}'),
      BookingLine('Drop-off', '${car.dropoffLabel}\n${_dropOffTime(car)}'),
      ...counterCharges(car),
    ];
  }

  @override
  String? cancellationTier(Trip trip, CancellationQuote quote) =>
      switch (quote.tierValue) {
        CancellationTier.free => 'Free cancellation',
        CancellationTier.late =>
          'Late cancellation, within 24 hours of pick-up',
        // A tier this build does not know: describe it by the fee.
        _ =>
          quote.feeMinor == 0
              ? 'Free cancellation'
              : 'Late cancellation, within 24 hours of pick-up',
      };

  // The late tier runs until pick-up, which the rental shows in the pick-up
  // counter's local time.
  @override
  String cancellationDeadline(
    Map<String, dynamic> details,
    String tier,
    String deadlineAt,
  ) {
    final car = carDetailsOf(details);
    if (tier == CancellationTier.late.value && car != null) {
      return 'pick-up at ${_pickUpTime(car)}';
    }
    return super.cancellationDeadline(details, tier, deadlineAt);
  }

  List<CarChecklistItem> _included(CarDetails car, String currency) => [
    CarChecklistItem(CarLabels.mileage(car)),
    CarChecklistItem('Fuel policy: ${CarLabels.fuel(car.fuelPolicy)}'),
    if (car.airConditioning) const CarChecklistItem('Air conditioning'),
    const CarChecklistItem('One driver'),
    const CarChecklistItem('Sales tax on the online price'),
    if (car.youngDriverFeeMinor > 0)
      CarChecklistItem(
        'Young driver fee ${money(car.youngDriverFeeMinor, currency)}',
      ),
    if (car.oneWayFeeMinor > 0)
      CarChecklistItem('One-way fee ${money(car.oneWayFeeMinor, currency)}'),
  ];

  List<CarChecklistItem> _excluded(CarDetails car) => [
    const CarChecklistItem(
      'Protection products. Ask the rental company at the counter.',
    ),
    const CarChecklistItem('Additional drivers and child seats'),
    const CarChecklistItem('Refuelling if the car is not returned full'),
    if (car.mileage == 'limited')
      const CarChecklistItem('Kilometres beyond the allowance'),
  ];
}

/// The short cancellation line on a car result card, from the tier the
/// server computed for now. Without that tier it states the generic terms.
/// Once the tier's deadline has passed at [now] (a list fetched before it and
/// shown after it), it reads [resultCardEnded] ("Free cancellation has
/// ended." or "The cancellation deadline has passed.", PM decision 19), never
/// the generic free promise, and computes no date or fee until fresh server
/// data arrives. Without a tier, the older cancellationDeadlineAt field ends
/// the generic free promise the same way once it has passed.
String carResultCancellation(Offer offer, {DateTime? now}) {
  if (offer.refundable != true) return 'Prepaid, nonrefundable';
  final status = cancellationStatusOf(offer.details);
  if (now != null) {
    if (status != null && hasEnded(status, now)) {
      return resultCardEnded(status);
    }
    if (status == null && legacyDeadlineEnded(offer.details, now)) {
      return freeCancellationHasEnded;
    }
  }
  return switch (status?.tierValue) {
    CancellationTier.free => 'Free cancellation',
    CancellationTier.late => () {
      final fee =
          status?.feeMinor ??
          status?.lateFeeMinor ??
          carDetailsOf(offer.details)?.lateCancellationFeeMinor;
      return fee == null
          ? freeCancellationHasEnded
          : '$freeCancellationEnded · ${money(fee, offer.currency)} to cancel';
    }(),
    CancellationTier.none => 'No refund if cancelled now',
    _ => 'Free cancellation until 24 hours before pick-up',
  };
}

/// Whether [offer] passes "Free cancellation only", the same rule as the
/// server's refundable=true for cars: with a server tier, only a free tier
/// still in force at [now] (a free tier read before its deadline and checked
/// after it is no longer a free promise; fee, late and none are out).
/// Without a tier, the older cancellationDeadlineAt ends the free promise
/// the same way once it has passed at [now], as the card's line says (PM
/// decisions 45 and 129 (6)). A prepaid (nonrefundable) rate is never kept,
/// whatever tier it carries.
bool freeCancellationNow(Offer offer, {DateTime? now}) {
  if (offer.refundable != true) return false;
  final status = cancellationStatusOf(offer.details);
  if (status == null) {
    return now == null || !legacyDeadlineEnded(offer.details, now);
  }
  if (status.tierValue != CancellationTier.free) return false;
  return now == null || !hasEnded(status, now);
}

/// "Sat, Feb 6, 2027 · 10:00 (Toronto time)": the pick-up in its counter's
/// own place and 24-hour clock.
String _pickUpTime(CarDetails car) =>
    '${formatLocalTime(car.pickupLocal)} (${zonePlace(car.pickupZone)})';

String _dropOffTime(CarDetails car) =>
    '${formatLocalTime(car.dropoffLocal)} (${zonePlace(car.dropoffZone)})';

/// A prepaid rate's single tier, word for word ("Prepaid rate" above it on
/// the timeline).
const prepaidRateSentence = 'Nonrefundable once booked.';

/// The deposit's hold sentence, word for word.
const depositHoldSentence =
    'The deposit is a hold on the lead driver’s card at pick-up. It is not charged online.';

/// What happens at the counter: the deposit as its own stamp, in the counter
/// currency (depositCurrency, which can differ from the offer currency), and
/// any per-kilometre charge. None of it is charged online or added to the
/// online total.
List<Widget> counterCharges(CarDetails car) => [
  DepositStamp(car: car),
  if (car.mileage == 'limited') ...[
    const SizedBox(height: DjlSpace.xxs),
    BookingLine(
      'Each extra kilometre, paid at the counter',
      money(car.extraKmMinor, car.depositCurrency),
    ),
  ],
];

/// The deposit held at the counter, stamped apart from the money paid
/// online: "Deposit held at the counter" over the amount in the counter
/// currency, then the hold sentence. One node for screen readers.
class DepositStamp extends StatelessWidget {
  const DepositStamp({required this.car, super.key});

  final CarDetails car;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final label = t.geist(14, 600, height: 1.35);
    return MergeSemantics(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 16, 14),
        decoration: BoxDecoration(
          color: DjlColor.stub,
          borderRadius: BorderRadius.circular(DjlRadius.control),
          border: djlHighContrast(context)
              ? Border.all(color: DjlColor.control)
              : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LineGlyph(
              TravelIcons.deposit,
              size: 18,
              line: label,
              color: DjlColor.ink,
              strokeWidth: TravelIcons.restStroke,
            ),
            const SizedBox(width: DjlSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trCopy(context, 'Deposit held at the counter'),
                    style: label,
                  ),
                  const SizedBox(height: 2),
                  Amount(
                    money(car.depositMinor, car.depositCurrency),
                    figure: t.figS,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    trCopy(context, depositHoldSentence),
                    style: t.caption.copyWith(height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The labelled class placeholder (PM decision 61, item 4): a Desk panel
/// with the car glyph and the class name, standing in for vehicle artwork
/// this release does not ship. The glyph is decorative; the class is read.
class CarVehiclePanel extends StatelessWidget {
  const CarVehiclePanel({required this.car, super.key});

  final CarDetails car;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      decoration: BoxDecoration(
        color: DjlColor.desk,
        borderRadius: BorderRadius.circular(DjlRadius.inner),
      ),
      child: Column(
        children: [
          ExcludeSemantics(
            child: TravelIcon(
              TravelIcons.car,
              size: 52,
              color: t.secondary,
              strokeWidth: 1.3,
            ),
          ),
          const SizedBox(height: DjlSpace.xs),
          Text(
            trCopy(context, CarLabels.vehicleClass(car.vehicleClass)),
            textAlign: TextAlign.center,
            style: t.section,
          ),
        ],
      ),
    );
  }
}

/// Seats, bags, doors, transmission and air conditioning as one glyph row.
/// The glyphs are decorative and grow with the text; the words carry the
/// meaning.
class CarSpecRow extends StatelessWidget {
  const CarSpecRow({required this.car, super.key});

  final CarDetails car;

  /// The specs in reading order, each with its glyph.
  static List<(TravelIconData, String)> specsOf(CarDetails car) => [
    (TravelIcons.seats, CarLabels.seats(car.seats)),
    (TravelIcons.bags, CarLabels.bags(car.bags)),
    (TravelIcons.doors, CarLabels.doors(car.doors)),
    (TravelIcons.transmission, CarLabels.transmission(car.transmission)),
    if (car.airConditioning) (TravelIcons.airConditioning, 'Air conditioning'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final style = t.geist(15, 520, height: 1.35);
    return Wrap(
      spacing: DjlSpace.md,
      runSpacing: DjlSpace.xs,
      children: [
        for (final (icon, label) in specsOf(car))
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LineGlyph(
                icon,
                size: 17,
                line: style,
                color: DjlColor.ink,
                strokeWidth: TravelIcons.restStroke,
              ),
              const SizedBox(width: 6),
              Flexible(child: Text(trCopy(context, label), style: style)),
            ],
          ),
      ],
    );
  }
}

/// One line of the [CarChecklist].
@immutable
class CarChecklistItem {
  const CarChecklistItem(this.label);

  final String label;
}

/// One checklist with two groups: what the rental includes (checked, in
/// Success) and what is not included (a cancel circle, Secondary). Each line
/// is its own text; the glyphs are decorative.
class CarChecklist extends StatelessWidget {
  const CarChecklist({
    required this.included,
    required this.excluded,
    super.key,
  });

  final List<CarChecklistItem> included;
  final List<CarChecklistItem> excluded;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final style = t.geist(15, 450, height: 1.4);
    Widget line(CarChecklistItem item, {required bool inside}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LineGlyph(
            inside ? TravelIcons.included : TravelIcons.excluded,
            size: 18,
            line: style,
            color: inside ? DjlColor.success : t.secondary,
            strokeWidth: 1.7,
          ),
          const SizedBox(width: DjlSpace.sm),
          // "Young driver fee USD 25.00": the amount whole (PM decision
          // 134 (3)).
          Expanded(
            child: KeptText(
              trCopy(context, item.label),
              semanticsLabel: trCopy(context, item.label),
              style: style,
              binding: KeptBinding.money,
              plainWhenSafe: true,
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Heading("What's included"),
        const SizedBox(height: DjlSpace.xxs),
        for (final item in included) line(item, inside: true),
        const SizedBox(height: DjlSpace.lg),
        const Heading('Not included'),
        const SizedBox(height: DjlSpace.xxs),
        for (final item in excluded) line(item, inside: false),
      ],
    );
  }
}

/// A short paragraph in the reading style (pick-up instructions).
class _Prose extends StatelessWidget {
  const _Prose(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(trCopy(context, text), style: DjlType.of(context).body);
}

/// The pick-up and drop-off as a two-stop timeline on a Desk panel: each
/// stop's counter (with its code) over its date and time in the counter's
/// own place, one dashed rail from the pick-up dot to the drop-off dot with
/// the rental days on it, and the counter type under a hairline. It reads
/// in visual order.
///
/// [struck] shows a cancelled booking's rental (mobile.md 6.11, 6.13), as
/// [DatedRoute.struck] shows a stay's or a flight's: the dates and times
/// struck through, the counters and the stop dots in Secondary ink. The
/// words, and what is read, stay the same.
class RentalTimeline extends StatelessWidget {
  const RentalTimeline({required this.car, this.struck = false, super.key});

  final CarDetails car;

  /// A cancelled booking: struck dates and times, a muted route.
  final bool struck;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: DjlColor.desk,
        borderRadius: BorderRadius.circular(DjlRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Stop(
            label: 'Pick-up',
            place: '${car.pickupLabel} (${car.pickup})',
            time: _pickUpTime(car),
            railBelow: true,
            struck: struck,
          ),
          // The rail runs on beside the days, unbroken from dot to dot.
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(
                  width: _Stop.railWidth,
                  child: CustomPaint(painter: _RailPainter()),
                ),
                const SizedBox(width: DjlSpace.sm),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: RouteTag(
                        CarLabels.days(car.rentalDays),
                        muted: struck,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _Stop(
            label: 'Drop-off',
            place: '${car.dropoffLabel} (${car.dropoff})',
            time: _dropOffTime(car),
            railAbove: true,
            struck: struck,
          ),
          const SizedBox(height: DjlSpace.sm),
          SizedBox(height: 1, child: ColoredBox(color: djlHairline(context))),
          const SizedBox(height: DjlSpace.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LineGlyph(
                TravelIcons.location,
                size: 16,
                line: t.caption,
                color: t.secondary,
                strokeWidth: TravelIcons.restStroke,
              ),
              const SizedBox(width: DjlSpace.xs),
              Expanded(
                child: Text(
                  trCopy(context, CarLabels.counter(car.counter)),
                  style: t.caption,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stop extends StatelessWidget {
  const _Stop({
    required this.label,
    required this.place,
    required this.time,
    this.railAbove = false,
    this.railBelow = false,
    this.struck = false,
  });

  final String label;
  final String place;
  final String time;

  /// A cancelled booking: the date and time struck, the counter and the dot
  /// in Secondary ink.
  final bool struck;

  /// The rail reaches this stop's dot from above (the drop-off) or leaves it
  /// downwards (the pick-up).
  final bool railAbove;
  final bool railBelow;

  static const railWidth = 18.0;
  static const _dot = 10.0;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final ink = struck ? t.secondary : DjlColor.ink;
    final placeStyle = t.geist(16, 650, height: 1.35, color: ink);
    final timeStyle = t
        .geist(15, 480, height: 1.4, color: t.secondary)
        .copyWith(
          decoration: struck ? TextDecoration.lineThrough : null,
          decorationColor: t.secondary,
        );
    // The dot grows with the text (capped at 1.5x, PM decision 97) and sits
    // on the label's first line.
    final size = TravelIcons.glyphSize(context, _dot);
    final dotTop = math.max(
      0.0,
      (LineGlyph.lineHeight(context, t.ticketLabel) - size) / 2,
    );
    const rail = CustomPaint(painter: _RailPainter());
    final dot = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: DjlColor.paper,
        border: Border.all(color: ink, width: 1.6),
      ),
    );
    return MergeSemantics(
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: railWidth,
              child: Column(
                children: [
                  SizedBox(
                    height: dotTop,
                    width: railWidth,
                    child: railAbove ? rail : null,
                  ),
                  dot,
                  if (railBelow)
                    const Expanded(
                      child: SizedBox(width: railWidth, child: rail),
                    ),
                ],
              ),
            ),
            const SizedBox(width: DjlSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(trCopy(context, label), style: t.ticketLabel),
                  const SizedBox(height: 3),
                  // One text, "Counter (CODE)\nDate · time (Place time)", so
                  // the stop is read as one line pair. "(Toronto time)" is
                  // kept whole on a line at any size, and read as the exact
                  // sentence (PM decision 95).
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: trCopy(context, keepParenthesesWhole(place)),
                          style: placeStyle,
                        ),
                        const TextSpan(text: '\n'),
                        TextSpan(
                          text: trCopy(context, keepParenthesesWhole(time)),
                          style: timeStyle,
                        ),
                      ],
                    ),
                    semanticsLabel: trCopy(context, '$place\n$time'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The vehicle detail's cancellation timeline in a room that never moves
/// the page when its deadline passes on the open page (PM decision 92): the
/// timeline as it will read at the deadline is reserved while that is still
/// ahead, and the room is held once it has passed.
class _CancellationRoom extends StatelessWidget {
  const _CancellationRoom({required this.offer, required this.car});

  final Offer offer;
  final CarDetails car;

  @override
  Widget build(BuildContext context) {
    final status = cancellationStatusOf(offer.details);
    final now = nowIn(context);
    final ended = hasEnded(status, now);
    final deadline = DateTime.tryParse(status?.deadlineAt ?? '');
    CarCancellationTimeline at(DateTime moment) => CarCancellationTimeline(
      car: car,
      refundable: offer.refundable == true,
      currency: offer.currency,
      status: status,
      now: moment,
    );
    return HoldRoom(
      hold: ended,
      child: ReserveRoom(
        reserve: ended || deadline == null ? null : at(deadline),
        child: at(now),
      ),
    );
  }
}

/// The dashed Control Border rail between the two stops.
class _RailPainter extends CustomPainter {
  const _RailPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = DjlColor.control
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    final x = size.width / 2;
    for (var y = 2.0; y < size.height - 2; y += 7) {
      canvas.drawLine(
        Offset(x, y),
        Offset(x, (y + 3.5).clamp(0, size.height - 2)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RailPainter oldDelegate) => false;
}

/// The cancellation tiers in order: free until the deadline, then the late
/// fee until pick-up, then no refund. A prepaid rate has one tier.
///
/// [status] is the tier the server computed (CancellationStatus), as sent.
/// The timeline only renders it and computes no rule: once the free window
/// has ended (tier late or none) no "Free cancellation until" step is shown.
/// The tier in force carries the Lemon dot with an Ink ring and its line in
/// the tier's tone (free mint; fee and late amber; none neutral). When the
/// deadline of [status] has passed at [now] (a screen left open past it),
/// the dated step is replaced by [cancellationEndedSentence], announced in
/// place. Without [status] (an older server) the steps state the generic
/// terms, never a dated deadline that may already have passed, and none is
/// marked as in force.
class CarCancellationTimeline extends StatelessWidget {
  const CarCancellationTimeline({
    required this.car,
    required this.refundable,
    required this.currency,
    required this.now,
    this.status,
    this.endedHint = freshTermsHint,
    super.key,
  });
  final CarDetails car;
  final bool refundable;
  final String currency;
  final DateTime now;
  final CancellationStatus? status;

  /// What to do once a tier has ended: a fresh quote before purchase, a
  /// status refresh on a receipt.
  final String endedHint;

  @override
  Widget build(BuildContext context) {
    final status = this.status;
    final lateFee = status?.lateFeeMinor ?? car.lateCancellationFeeMinor;
    if (!refundable || lateFee == null) {
      return const _Steps([
        _Step(
          title: 'Prepaid rate',
          body: prepaidRateSentence,
          tone: _Tone.none,
          current: true,
        ),
      ]);
    }
    final pickUp = _pickUpTime(car);
    final lateStep = _Step(
      title: '${money(lateFee, currency)} fee',
      body: 'From then until pick-up at $pickUp',
      tone: _Tone.fee,
    );
    const noRefund = _Step(title: 'No refund', body: 'After the pick-up time');
    const ended = _Step(title: 'Free cancellation has ended', ended: true);
    final steps = switch (status?.tierValue) {
      // The free window ended while this screen was open: the dated step is
      // replaced, the later tiers stay as the supplier set them.
      CancellationTier.free when hasEnded(status, now) => [
        _endedStep(status!),
        lateStep,
        noRefund,
      ],
      CancellationTier.free when status?.deadlineAt != null => [
        _Step(
          title: 'Free cancellation',
          body: 'Until ${_freeUntil(status!.deadlineAt!)}',
          tone: _Tone.free,
          current: true,
        ),
        lateStep,
        noRefund,
      ],
      // A late tier read before pick-up and shown after it.
      CancellationTier.late when hasEnded(status, now) => [_endedStep(status!)],
      CancellationTier.late => [
        ended,
        _Step(
          title: '${money(status?.feeMinor ?? lateFee, currency)} fee',
          body: 'Cancelling now, until pick-up at $pickUp',
          tone: _Tone.fee,
          current: true,
        ),
        noRefund,
      ],
      CancellationTier.none => const [
        ended,
        _Step(
          title: 'No refund',
          body: 'Cancellation is no longer available.',
          tone: _Tone.none,
          current: true,
        ),
      ],
      // No status, or one this build cannot read: the generic terms.
      _ => [
        const _Step(
          title: 'Free cancellation',
          body: 'Until 24 hours before pick-up',
        ),
        lateStep,
        noRefund,
      ],
    };
    return _Steps(steps);
  }

  /// "Free cancellation ended at Fri, Feb 5, 2027 · 10:00 (Toronto time)."
  /// with what to do next under it.
  _Step _endedStep(CancellationStatus status) {
    final sentence = cancellationEndedSentence(
      status,
      _freeUntil(status.deadlineAt!),
      hint: endedHint,
    );
    final lead = sentence.substring(0, sentence.length - endedHint.length - 1);
    return _Step(title: lead, body: endedHint, ended: true, announce: true);
  }

  /// The free deadline in the counter's wall time when the details carry
  /// that instant, otherwise in the traveler's device zone.
  String _freeUntil(String deadlineAt) {
    final wall = car.cancellationDeadline;
    if (wall != null && sameInstant(car.cancellationDeadlineAt, deadlineAt)) {
      return '${formatLocalTime(wall)} (${zonePlace(car.cancellationTimeZone ?? car.pickupZone)})';
    }
    return instantTime(deadlineAt);
  }
}

enum _Tone { free, fee, none }

@immutable
class _Step {
  const _Step({
    required this.title,
    this.body,
    this.tone,
    this.current = false,
    this.ended = false,
    this.announce = false,
  });

  final String title;
  final String? body;

  /// The tone of the step's line; neutral when null.
  final _Tone? tone;

  /// The tier in force now: the Lemon dot with an Ink ring.
  final bool current;

  /// A tier that no longer applies: a hairline dot and quiet text.
  final bool ended;

  /// Read out when it appears (a tier that ended while the screen was open).
  final bool announce;
}

class _Steps extends StatelessWidget {
  const _Steps(this.steps);

  final List<_Step> steps;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    Color tone(_Step step) => switch (step.tone) {
      _ when step.ended => t.secondary,
      _Tone.free => DjlColor.success,
      _Tone.fee => DjlColor.warning,
      _Tone.none => DjlColor.ink,
      null => t.secondary,
    };
    final titleStyle = t.geist(15, 650, height: 1.35);
    // The dots grow with the text, capped at 1.5x (PM decision 97).
    final rail = math.max(
      22.0,
      TravelIcons.glyphSize(context, _Dot.current) + 4,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < steps.length; i++)
          MergeSemantics(
            child: Semantics(
              liveRegion: steps[i].announce,
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: rail,
                      child: Column(
                        children: [
                          SizedBox(
                            height: math.max(
                              LineGlyph.lineHeight(context, titleStyle),
                              TravelIcons.glyphSize(context, _Dot.current),
                            ),
                            child: Center(child: _Dot(step: steps[i])),
                          ),
                          if (i < steps.length - 1)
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
                    const SizedBox(width: DjlSpace.sm),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          bottom: i < steps.length - 1 ? 18 : 0,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // "(Toronto time)" kept whole on a line, read
                            // as the exact sentence (PM decision 95).
                            KeptText(
                              trCopy(context, steps[i].title),
                              semanticsLabel: trCopy(
                                context,
                                plainText(steps[i].title),
                              ),
                              style: titleStyle.copyWith(
                                color: steps[i].ended ? t.secondary : null,
                              ),
                              binding: KeptBinding.sentence,
                              plainWhenSafe: true,
                            ),
                            if (steps[i].body case final String body) ...[
                              const SizedBox(height: 2),
                              KeptText(
                                trCopy(context, body),
                                semanticsLabel: trCopy(
                                  context,
                                  plainText(body),
                                ),
                                style: t.geist(
                                  15,
                                  steps[i].current ? 580 : 450,
                                  height: 1.4,
                                  color: tone(steps[i]),
                                ),
                                binding: KeptBinding.sentence,
                                plainWhenSafe: true,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.step});

  final _Step step;

  /// The dots' sizes at 100% text.
  static const current = 16.0;
  static const other = 12.0;

  @override
  Widget build(BuildContext context) {
    final current = step.current && !step.ended;
    final size = TravelIcons.glyphSize(
      context,
      current ? _Dot.current : _Dot.other,
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: current ? DjlColor.lemon : DjlColor.paper,
        border: Border.all(
          color: current
              ? DjlColor.ink
              : step.ended
              ? djlHairline(context)
              : DjlColor.control,
          width: current ? 2 : 1.5,
        ),
      ),
    );
  }
}

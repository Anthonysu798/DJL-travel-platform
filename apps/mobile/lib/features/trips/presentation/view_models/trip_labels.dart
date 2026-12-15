/// The words and tones a trip is read with on My Trips and the receipt
/// (docs/design/mobile.md 6.11 and 6.12). Every label here is parity-tested
/// copy: change none of them without the web and the PM.
library;

import 'package:djl_contracts/djl_contracts.dart';

import '../../../../shared/offer_kinds/offer_kind_view.dart';
import '../../../../ui/money.dart' show DjlTone;

/// The booking status in words. A pending booking uses its kind's own
/// pending label ("Ticket issuance pending" for a flight); any status this
/// build does not know reads "Booking status unavailable".
String tripStatus(Trip trip) => switch (trip.status) {
  'pending' =>
    offerKindView(trip.kind)?.pendingStatusLabel ??
        'Booking confirmation pending',
  'held' => 'Booking under review',
  'declined' => 'Booking declined',
  'confirmed' => 'Booking confirmed',
  'ticketed' => 'Ticket issued',
  'cancelled' => 'Booking cancelled',
  'cancellation_pending' => 'Cancellation pending',
  'recovery_required' => 'Booking needs attention',
  _ => 'Booking status unavailable',
};

/// The tone of [tripStatus] (mobile.md 6.11): mint for confirmed and issued,
/// amber for every pending state, Error for declined and needs attention,
/// neutral for cancelled and anything unknown. Lemon never marks a status.
DjlTone tripStatusTone(Trip trip) => switch (trip.status) {
  'confirmed' || 'ticketed' => DjlTone.success,
  'pending' || 'held' || 'cancellation_pending' => DjlTone.warning,
  'declined' || 'recovery_required' => DjlTone.error,
  _ => DjlTone.neutral,
};

/// Whether the status is a confirmed one, which carries a check glyph.
bool tripConfirmed(Trip trip) =>
    const {'confirmed', 'ticketed'}.contains(trip.status);

/// The payment in words, from the payment and booking statuses together.
String paymentLabel(Trip trip) => switch ((trip.paymentStatus, trip.status)) {
  ('captured', _) => 'Paid',
  ('authorized', _) => 'Authorized',
  ('declined', _) => 'Declined',
  ('voided', _) => 'Authorization released',
  ('refunded', _) => 'Refunded',
  ('not_started', 'declined') => 'No payment collected',
  ('not_started', _) => 'Pending',
  _ => 'Awaiting update',
};

/// The tone of [paymentLabel]: Paid in Success, Declined in Error, every
/// other label neutral (mobile.md 6.11).
DjlTone paymentTone(Trip trip) => switch (paymentLabel(trip)) {
  'Paid' => DjlTone.success,
  'Declined' => DjlTone.error,
  _ => DjlTone.neutral,
};

/// Whether the payment has been taken or held, the first step of a pending
/// booking's progress.
bool paymentDone(Trip trip) =>
    const {'captured', 'authorized'}.contains(trip.paymentStatus);

/// The refund state the server reports on a cancelled trip, in words:
/// "Refund pending" or "Refund settled"; null when it reports none.
String? refundLabel(Trip trip) => switch (trip.details['refundStatus']) {
  'pending' => 'Refund pending',
  'settled' => 'Refund settled',
  _ => null,
};

/// The tone of [refundLabel]: amber while pending, mint once settled.
DjlTone refundTone(Trip trip) => trip.details['refundStatus'] == 'settled'
    ? DjlTone.success
    : DjlTone.warning;

/// Booking statuses the web groups as closed ("Cancelled and declined" on
/// My Trips): apps/web/src/app/account/page.tsx.
const closedTripStatuses = {'cancelled', 'failed', 'declined'};

/// Statuses whose confirmation is still on its way: the receipt shows the
/// two-row progress and refreshes in the foreground.
const unconfirmedTripStatuses = {'pending', 'held'};

/// What the kind's booking details on the receipt are told about [trip]
/// ([OfferKindView.tripSectionsFor]): a closed booking (cancelled, failed or
/// declined, the bookings My Trips strikes) has its dates struck and its
/// route muted (mobile.md 6.11, 6.13); a pending or held one is not
/// confirmed yet. A cancellation the traveler confirmed and the server is
/// still completing ("Cancellation pending") is struck at once too, as
/// mobile.md 6.13 specifies on Confirm, while the refund tracker reads
/// "Cancellation requested" (PM decision 134 (1), FAM-1): the times are
/// struck when the cancellation is confirmed, not when its refund settles
/// (PM decision 120).
TripSectionsState tripSectionsState(Trip trip) => TripSectionsState(
  cancelled:
      closedTripStatuses.contains(trip.status) ||
      trip.status == 'cancellation_pending',
  pending: unconfirmedTripStatuses.contains(trip.status),
);

/// [trip] as it would read with [status] and [paymentStatus]: the receipt
/// lays out the states its status header can move to while it is open
/// ([receiptHeaderStatuses], [receiptHeaderPayments]) for their room only.
Trip tripAs(Trip trip, {String? status, String? paymentStatus}) => Trip(
  id: trip.id,
  kind: trip.kind,
  title: trip.title,
  status: status ?? trip.status,
  supplierStatus: trip.supplierStatus,
  paymentStatus: paymentStatus ?? trip.paymentStatus,
  riskStatus: trip.riskStatus,
  currency: trip.currency,
  totalMinor: trip.totalMinor,
  refundedMinor: trip.refundedMinor,
  version: trip.version,
  terms: trip.terms,
  details: trip.details,
  supplierReferences: trip.supplierReferences,
);

/// The receipt label of a supplier's confirmation code (contract v1.2.6,
/// Trip.supplierReferences.confirmationCode), by product kind.
String supplierConfirmationLabel(String kind) => switch (kind) {
  'flight' => 'Airline booking reference',
  'hotel' => 'Hotel confirmation code',
  'car' => 'Rental confirmation',
  _ => 'Supplier reference',
};

/// The receipt labels of a supplier's [documents], in order: "E-ticket" or,
/// when there are several, "E-ticket 1", "E-ticket 2"; the same for
/// vouchers; "Document" for a type this build does not know.
List<String> supplierDocumentLabels(List<SupplierDocument> documents) {
  String base(SupplierDocument document) =>
      switch (SupplierDocumentType.tryParse(document.type)) {
        SupplierDocumentType.eTicket => 'E-ticket',
        SupplierDocumentType.voucher => 'Voucher',
        null => 'Document',
      };
  final totals = <String, int>{};
  for (final document in documents) {
    totals.update(base(document), (n) => n + 1, ifAbsent: () => 1);
  }
  final seen = <String, int>{};
  return [
    for (final document in documents)
      if (totals[base(document)]! > 1)
        '${base(document)} ${seen.update(base(document), (n) => n + 1, ifAbsent: () => 1)}'
      else
        base(document),
  ];
}

/// The booking statuses the receipt's status header can show for [trip]
/// while it is open, its own first (PM decision 120): an unconfirmed
/// booking may be confirmed, issued, declined, held, need attention or be
/// cancelled; a confirmed one may be cancelled or need attention. The
/// header keeps the room of the tallest, so the title never moves when the
/// status changes.
List<String> receiptHeaderStatuses(Trip trip) => {
  trip.status,
  ...switch (trip.status) {
    'pending' || 'held' => const [
      'pending',
      'held',
      'confirmed',
      'ticketed',
      'declined',
      'recovery_required',
      'cancellation_pending',
      'cancelled',
    ],
    'confirmed' || 'ticketed' || 'cancellation_pending' => const [
      'cancellation_pending',
      'cancelled',
      'recovery_required',
    ],
    _ => const <String>[],
  },
}.toList();

/// The payment statuses the receipt's status header can show for [trip]
/// while it is open, its own first: a payment not yet taken may be
/// authorized, captured, declined or released; a captured one may be
/// refunded.
List<String> receiptHeaderPayments(Trip trip) => {
  trip.paymentStatus,
  ...switch (trip.paymentStatus) {
    'not_started' || 'authorized' => const [
      'not_started',
      'authorized',
      'captured',
      'declined',
      'voided',
    ],
    'captured' => const ['refunded'],
    _ => const <String>[],
  },
}.toList();

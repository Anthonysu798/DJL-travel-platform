import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_languages/booking_help.dart';

/// Select an offline explanation using the latest authorized receipt.
/// This never grants eligibility or infers an outcome from the clock.
BookingHelpTopic receiptTopic(Trip trip) {
  if (trip.status == 'cancelled' ||
      trip.status == 'refund_pending' ||
      trip.details['refundStatus'] == 'pending' ||
      trip.refundedMinor > 0) {
    return BookingHelpTopic.refund;
  }
  if (const {
    'pending',
    'held',
    'recovery_required',
    'cancelling',
    'cancellation_pending',
  }.contains(trip.status)) {
    return BookingHelpTopic.pending;
  }
  if (trip.status == 'ticketed' && trip.kind == 'flight') {
    return BookingHelpTopic.checkIn;
  }
  if (trip.status == 'confirmed' && trip.kind == 'car') {
    return BookingHelpTopic.carReturn;
  }
  return BookingHelpTopic.receipt;
}

import 'package:djl_contracts/djl_contracts.dart';

/// The server calculates the fee and remaining balance, including refunds
/// still processing. The client checks the quote belongs to this receipt
/// and cannot exceed the amount still paid before offering confirmation.
bool cancellationQuoteMatches(Trip trip, CancellationQuote quote) {
  final expires = DateTime.tryParse(quote.expiresAt);
  final deadline = DateTime.tryParse(quote.deadlineAt);
  return quote.id.trim().isNotEmpty &&
      quote.tripId == trip.id &&
      quote.currency == trip.currency &&
      quote.feeMinor >= 0 &&
      quote.refundMinor >= 0 &&
      quote.feeMinor <=
          trip.totalMinor - trip.refundedMinor - quote.refundMinor &&
      quote.tierValue != null &&
      quote.tierValue != CancellationTier.none &&
      (quote.tierValue != CancellationTier.free || quote.feeMinor == 0) &&
      expires != null &&
      expires.isUtc &&
      deadline != null &&
      deadline.isUtc &&
      !expires.isAfter(deadline);
}

/// The cancellation tier the server computed for "now" (a
/// CancellationStatus), read from a details map: Trip.details.cancellation,
/// and from contract 1.2.2 also Offer.details.cancellation and the quote's
/// details.cancellation.
///
/// Returns null when it is absent or malformed (an older server, or supplier
/// terms that could not be read). Screens then show the generic terms and
/// never a dated free-cancellation promise: the client computes no tier.
///
/// With [now] (the screen's clock when it is built), a tier read before its
/// own deadline and shown after it has passed is also null: a results list
/// fetched at 09:55 and a car opened at 10:02 must not still say "free until
/// 10:00". See [stillInForce].
CancellationStatus? cancellationStatusOf(Object? details, {DateTime? now}) {
  if (details is! Map) return null;
  final raw = details['cancellation'];
  if (raw is! Map<String, dynamic>) return null;
  final CancellationStatus status;
  try {
    status = CancellationStatus.fromJson(raw);
  } on Object {
    return null;
  }
  // A deadline that is not an instant can never be shown as a promise.
  final deadlineAt = status.deadlineAt;
  if (deadlineAt != null && DateTime.tryParse(deadlineAt) == null) return null;
  return now == null ? status : stillInForce(status, now);
}

/// [status] while its deadline is still ahead of [now], otherwise null (the
/// generic terms). A tier without a deadline (none) stays as sent. This only
/// stops showing a server answer that has gone stale; it never decides a
/// tier: a fresh read or a quote brings the server's current one.
CancellationStatus? stillInForce(CancellationStatus? status, DateTime now) {
  final deadlineAt = status?.deadlineAt;
  if (status == null || deadlineAt == null) return status;
  return stillAhead(deadlineAt, now) ? status : null;
}

/// Whether [instant] (an ISO 8601 instant) is later than [now]. Anything
/// that is not an instant is not ahead, so it is never shown as a deadline.
bool stillAhead(Object? instant, DateTime now) {
  if (instant is! String) return false;
  final at = DateTime.tryParse(instant);
  return at != null && at.isAfter(now);
}

/// Whether [status] carries a deadline that has passed at [now]: the tier it
/// describes has ended, and only a fresh read or quote gives the current one.
/// A tier without a deadline (none) never ends this way.
bool hasEnded(CancellationStatus? status, DateTime now) {
  final deadlineAt = status?.deadlineAt;
  return deadlineAt != null && !stillAhead(deadlineAt, now);
}

/// Whether the generic offer terms ("Free cancellation until 24 hours before
/// pick-up") and a "Refundable" label must be hidden before purchase: the
/// server's [status] says free cancellation is over (tier late or none), or,
/// with [now], the deadline of the tier it describes has passed (an ended
/// tier reads like a late one: PM decision 8). The tier line alone then
/// explains the cancellation. Without a status (supplier terms unavailable)
/// the generic terms stay.
bool hidesGenericTerms(CancellationStatus? status, {DateTime? now}) =>
    switch (status?.tierValue) {
      CancellationTier.late || CancellationTier.none => true,
      _ => now != null && hasEnded(status, now),
    };

/// The sentence that replaces a dated tier once its deadline has passed while
/// the screen was open, with [at] already worded in its place
/// ("Fri, Feb 5, 2027 · 10:00 (Toronto time)"), followed by [hint], what to
/// do next. It never states a fee: a fresh quote or status read gives the
/// current terms. The words match the web client.
String cancellationEndedSentence(
  CancellationStatus status,
  String at, {
  String hint = freshTermsHint,
}) => status.tierValue == CancellationTier.free
    ? 'Free cancellation ended at $at. $hint'
    : 'The cancellation deadline passed at $at. $hint';

/// What to do once a tier has ended before purchase.
const freshTermsHint = 'Get a fresh quote to see the current terms.';

/// What to do once a booked trip's tier has ended, next to the receipt's
/// "Refresh status" action.
const refreshStatusHint = 'Refresh status to see the current terms.';

/// The opening of a late tier's line ("Free cancellation has ended · USD
/// 15.00 to cancel"): the free window is over and a fee applies.
const freeCancellationEnded = 'Free cancellation has ended';

/// The result-card sentence for a free tier whose deadline has passed since
/// it was read (PM decision 19). It names no date and no fee: only fresh
/// server data does.
const freeCancellationHasEnded = 'Free cancellation has ended.';

/// The result-card sentence for a fee (or later) tier whose deadline has
/// passed since it was read (PM decision 19), with no date and no fee.
const cancellationDeadlineHasPassed = 'The cancellation deadline has passed.';

/// The result-card sentence for [status] once its deadline has passed: a
/// free tier says free cancellation has ended, any other tier that its
/// deadline has passed. The same words as the web's result cards.
String resultCardEnded(CancellationStatus status) =>
    status.tierValue == CancellationTier.free
    ? freeCancellationHasEnded
    : cancellationDeadlineHasPassed;

/// Whether [details] carry no server tier but the older
/// cancellationDeadlineAt field, and that deadline has passed at [now]. A
/// result card then hides the generic terms too (PM decision 19, which
/// narrows decision 2 for this case only).
bool legacyDeadlineEnded(Map<String, dynamic> details, DateTime now) {
  if (details['cancellation'] != null) return false;
  final legacy = details['cancellationDeadlineAt'];
  return legacy is String &&
      DateTime.tryParse(legacy) != null &&
      !stillAhead(legacy, now);
}

/// Whether [offer] passes "Refundable only" for flights, the same rule as the
/// server's refundable=true (stays use the server filter alone, PM decision
/// 21): with a server tier, a free or fee
/// tier still in force at [now] (late and none are out, and so is a tier
/// whose deadline has passed since it was read, which no longer says what
/// cancelling costs). Without a tier, the offer's cancel capability.
bool refundableNow(Offer offer, DateTime now) {
  final status = cancellationStatusOf(offer.details);
  if (status == null) return offer.capabilities.contains('cancel');
  return switch (status.tierValue) {
    CancellationTier.free || CancellationTier.fee => !hasEnded(status, now),
    _ => false,
  };
}

/// Trip statuses whose cancellation tier is shown. A pending or held booking
/// is not yet confirmed, so its tier stays hidden until it is.
const cancellationVisibleStatuses = {'confirmed', 'ticketed'};

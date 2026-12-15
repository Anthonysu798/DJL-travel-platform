// The cancellation tier in force at an instant (CancellationStatus in the contract). One rule for every surface:
// the trip view (Trip.details.cancellation), offer details on search results and offer detail, and quotes
// (Offer.details.cancellation, Quote.details.cancellation). Clients render it and compute no rules.

/**
 * Cancellation tiers at a given instant:
 *   free - cancelling now costs nothing, until deadlineAt;
 *   fee  - cancelling now costs the fixed cancellation fee (hotels, flights), until deadlineAt;
 *   late - the free window has ended; cancelling now costs the late fee until deadlineAt (a car's pick-up);
 *   none - cannot be cancelled now (nonrefundable, past the last deadline, or a trip not in a serviceable state).
 */
export const cancellationTiers = Object.freeze(['free', 'fee', 'late', 'none']);

/** A supplier fee is in minor units of the booked currency. Never relabel a
 * different currency or allow an invalid date to reach a financial write. */
export function validCancellationTerms(terms, currency) {
  return terms?.deadline instanceof Date && Number.isFinite(terms.deadline.getTime()) &&
    Number.isSafeInteger(terms.feeMinor) && terms.feeMinor >= 0 &&
    typeof currency === 'string' && /^[A-Z]{3}$/.test(currency) && terms.currency === currency;
}

/** A refundable car rate's late fee (details.lateCancellationFeeMinor), or undefined for every other offer. */
export function lateFeeOf(offer) {
  const fee = offer?.details?.lateCancellationFeeMinor;
  return Number.isSafeInteger(fee) && fee >= 0 ? fee : undefined;
}

/** The tier in force at `now` for supplier terms ({feeMinor, deadline}) of an offer. */
export function cancellationTier(offer, terms, now) {
  if (!(terms?.deadline instanceof Date) || !(now instanceof Date) || !(terms.deadline > now)) return 'none';
  if (terms.feeMinor === 0) return 'free';
  return lateFeeOf(offer) === undefined ? 'fee' : 'late';
}

/**
 * CancellationStatus {tier, feeMinor?, deadlineAt?, lateFeeMinor?} for supplier terms at `now`. `terms` null or
 * undefined means the rate cannot be cancelled (tier none). `remainingMinor` caps the fee at what is still
 * refundable (a booked trip); an offer has no such cap.
 */
export function cancellationStatus(offer, terms, now, { remainingMinor } = {}) {
  const lateFeeMinor = lateFeeOf(offer);
  const late = lateFeeMinor === undefined ? {} : { lateFeeMinor };
  const tier = terms ? cancellationTier(offer, terms, now) : 'none';
  if (tier === 'none') return { tier, ...late };
  const feeMinor = remainingMinor === undefined ? terms.feeMinor : Math.min(Math.max(0, remainingMinor), terms.feeMinor);
  return { tier, feeMinor, deadlineAt: terms.deadline.toISOString(), ...late };
}

// The offer fields that state a free-cancellation (or fee) deadline. Once it has passed they are never sent.
const deadlineFields = Object.freeze(['cancellationDeadline', 'cancellationTimeZone', 'cancellationDeadlineAt']);

/**
 * The offer without a cancellation deadline that has already passed at `now`, so a passed deadline is never
 * presented as a promise before purchase (the tier is late or none then). Returns a copy; the input is unchanged.
 */
export function withoutPassedDeadline(offer, now) {
  const at = Date.parse(offer?.details?.cancellationDeadlineAt);
  if (!(now instanceof Date) || !Number.isFinite(at) || at > now.getTime()) return offer;
  const details = { ...offer.details };
  for (const field of deadlineFields) delete details[field];
  return { ...offer, details };
}

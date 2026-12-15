// Read only normalized supplier fields. Null means no applicable refundable tier.
// Catalog, filtering and cancellation quotes must agree on both the fee and the instant.
export function supplierPolicy(offer, now) {
  const { details, currency, totalMinor } = offer;
  if (!details || !Number.isSafeInteger(totalMinor) || totalMinor < 0 || !Number.isFinite(now?.getTime())) return null;
  if (offer.kind === 'flight') {
    const rule = details.refundBeforeDeparture;
    const deadline = Date.parse(details.departureAt ?? '');
    const feeMinor = rule?.penaltyMinor;
    if (rule?.allowed !== true || !Number.isSafeInteger(feeMinor) || feeMinor < 0 || feeMinor > totalMinor ||
      !Number.isFinite(deadline) || deadline <= now.getTime()) return null;
    return { feeMinor, currency, deadline: new Date(deadline) };
  }
  if (offer.kind === 'hotel' && Array.isArray(details.cancellationTimeline)) {
    const tier = details.cancellationTimeline.find(item => Date.parse(item?.before) > now.getTime());
    if (!tier || !Number.isSafeInteger(tier.refundMinor) || tier.refundMinor < 0 || tier.refundMinor > totalMinor) return null;
    return { feeMinor: totalMinor - tier.refundMinor, currency, deadline: new Date(tier.before) };
  }
  return null;
}

import { supplierPolicy } from './shared/offer-policy.mjs';
import { ServiceError } from '../../errors.mjs';
import { kindModule, offerRecord } from './kinds/index.mjs';
import { cancellationStatus, withoutPassedDeadline } from './shared/cancellation.mjs';
import { repriceOffer } from './shared/scenarios.mjs';

// `now` is the request clock: absent dates browse a sample trip dated from it (today + 35 days in the local zone).
export function searchOffers(kind, input = {}, { now } = {}) {
  return kindModule(kind).search(input, { now });
}

export function getOffer(id, input = {}, { now } = {}) {
  const { module, record } = offerRecord(id);
  return module.offerFor(record, input, { now });
}

export function reprice(offer, scenario = offer.scenario) {
  return repriceOffer(offer, kindModule(offer.kind), scenario);
}

// `now` lets a kind with tiered terms (cars: free, then a late fee until pickup) pick the tier in force.
export function cancellationTerms(offer, now) {
  if (!offer?.capabilities?.includes('cancel')) throw new ServiceError('NOT_CANCELLABLE', 409, 'This booking is nonrefundable.');
  return kindModule(offer.kind).cancellationTerms(offer.details, now);
}

/**
 * The offer as shown at `now` (search results and offer detail): details.cancellation carries the tier in force
 * (CancellationStatus, the same rule as Trip.details.cancellation), and a free-cancellation deadline that has already
 * passed is left out. A nonrefundable rate is tier none. Returns a copy.
 */
export function offerAt(offer, now) {
  if (!(now instanceof Date) || !offer?.details || typeof offer.details !== 'object') return offer;
  // Explicit supplier data always wins, including expired or unavailable terms.
  // The synthetic fixtures use a different deadline and a fixed fee.
  const mapped = Object.hasOwn(offer.details, 'refundBeforeDeparture') || Object.hasOwn(offer.details, 'cancellationTimeline');
  const terms = !offer.capabilities?.includes('cancel') ? null
    : mapped ? supplierPolicy(offer, now) : cancellationTerms(offer, now);
  const shown = withoutPassedDeadline(offer, now);
  return { ...shown, details: { ...shown.details, cancellation: cancellationStatus(offer, terms, now) } };
}

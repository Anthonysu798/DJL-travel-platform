import { ServiceError } from '../../../errors.mjs';

// Supplier repricing at quote time. Scenario fixtures are shared across kinds; the kind supplies its wording.
export function repriceOffer(offer, kindModule, scenario = offer.scenario) {
  if (scenario === 'unavailable_return' && offer.details.endDate) {
    throw new ServiceError('RETURN_UNAVAILABLE', 409, 'The return leg is unavailable. Choose another flight or search one way.');
  }
  if (scenario === 'sold_out') throw new ServiceError('SOLD_OUT', 409, kindModule.soldOutMessage);
  if (scenario !== 'rate_changes_then_expires') return offer;
  const details = { ...offer.details };
  if (typeof details.stayTotalMinor === 'number') details.stayTotalMinor += 1200;
  // Kinds that itemize the base rate in details (cars) keep the breakdown summing to the new total.
  if (typeof details.baseMinor === 'number') details.baseMinor += 1200;
  return { ...offer, totalMinor: offer.totalMinor + 1200, baseMinor: offer.baseMinor + 1200, details };
}

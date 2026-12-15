import { wallTime } from './time.mjs';

const money = minor => (minor / 100).toFixed(2);

/** Traveler-facing amount with its ISO currency code, for example "USD 15.00" (never "$15.00"). */
export const moneyText = (currency, minor) => currency + ' ' + money(minor);

// Every mock offer is priced in USD (exponent 2).
const offerCurrency = 'USD';

/**
 * Builds the supplier-independent offer shape shared by every kind.
 * The kind module supplies its cancellation policy and any kind-specific detail fields.
 * @param {object} source fixture record (base, tax, fee, refundable, scenario, id, title, subtitle)
 * @param {object} kindModule registered kind (kind, cancellationFeeMinor, cancellationTerms, deadlineZone, decorateDetails?)
 * @param {number} units priced units (nights, legs x passengers, ...)
 * @param {object} details kind-specific details; mutated with pricing and cancellation fields
 */
export function formatOffer(source, kindModule, units, details) {
  const baseMinor = source.base * units;
  const taxMinor = source.tax * units;
  const propertyFeeMinor = (source.fee ?? 0) * units;
  const totalMinor = baseMinor + taxMinor;
  const terms = source.refundable
    ? 'Cancel before the deadline for a refund less a ' + moneyText(offerCurrency, kindModule.cancellationFeeMinor) + ' fee.'
    : 'This rate is nonrefundable.';
  kindModule.decorateDetails?.(details, { totalMinor, propertyFeeMinor });
  const propertyTerms = propertyFeeMinor ? ' Pay ' + moneyText(offerCurrency, propertyFeeMinor) + ' separately at the property.' : '';
  if (source.refundable) {
    const cancellation = kindModule.cancellationTerms(details);
    const zone = kindModule.deadlineZone(details);
    details.cancellationDeadline = wallTime(cancellation.deadline, zone);
    details.cancellationTimeZone = zone;
    details.cancellationDeadlineAt = cancellation.deadline.toISOString();
  }
  return {
    id: source.id, kind: kindModule.kind, title: source.title, subtitle: source.subtitle, currency: offerCurrency,
    totalMinor, baseMinor, taxMinor, propertyFeeMinor,
    unitMinor: source.base + source.tax, terms: terms + propertyTerms,
    capabilities: source.refundable ? ['book', 'receipt', 'cancel', 'refund'] : ['book', 'receipt'],
    details, ...(source.scenario ? { scenario: source.scenario } : {}),
  };
}

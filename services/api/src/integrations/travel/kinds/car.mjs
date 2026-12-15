import { ServiceError } from '../../../errors.mjs';
import { formatOffer, moneyText } from '../shared/offer.mjs';
import { countryTerms, counterHours, hasRentalLocation, rentalLocations } from '../shared/rental-locations.mjs';
import { browseStartDate, day, dayMs, localInstant, plusDays, wallTime } from '../shared/time.mjs';
import { invalid, optionalEnum, optionalInteger } from '../../../validation/schema.mjs';

// Car rentals (docs/integrations/car-rentals-spec.md). One driver, priced per started 24 hours.
// Every price, fee, eligibility rule and deadline is computed here on the server from the request values.

export const vehicleClasses = Object.freeze(['economy', 'compact', 'midsize', 'fullsize', 'suv', 'premium', 'minivan']);
export const transmissions = Object.freeze(['automatic', 'manual']);
export const driverAgeBands = Object.freeze(['21_24', '25_69', '70_plus']);
export const defaultDriverAgeBand = '25_69';
export const carSortKeys = Object.freeze(['recommended', 'price', 'price_desc']);
export const suppliers = Object.freeze({ maple_drive: 'Maple Drive', northbound: 'Northbound Rentals', harbour: 'Harbour Car Hire' });
export const youngDriverFeePerDayMinor = 2500;
export const oneWayFeeMinor = 7500;
export const lateCancellationFeeMinor = 1500;
export const maxRentalDays = 30;

const datePattern = /^\d{4}-\d{2}-\d{2}$/;
const timePattern = /^(?:[01]\d|2[0-3]):[0-5]\d$/;
const locationPattern = /^[A-Za-z]{3}$/;

// Seats, bags, doors and the counter deposit (minor units of the pickup country's currency) per class.
const classSpecs = Object.freeze({
  economy: { seats: 4, bags: 1, doors: 4, depositMinor: 20000 },
  compact: { seats: 5, bags: 2, doors: 4, depositMinor: 25000 },
  midsize: { seats: 5, bags: 2, doors: 4, depositMinor: 30000 },
  fullsize: { seats: 5, bags: 3, doors: 4, depositMinor: 35000 },
  suv: { seats: 5, bags: 3, doors: 5, depositMinor: 40000 },
  premium: { seats: 5, bags: 3, doors: 4, depositMinor: 50000 },
  minivan: { seats: 7, bags: 4, doors: 5, depositMinor: 40000 },
});

const car = (id, vehicleName, vehicleClass, supplier, dailyRate, extra = {}) => ({
  id, title: vehicleName + ' or similar', vehicleName, vehicleClass, supplier, dailyRate, transmission: 'automatic',
  mileage: 'unlimited', includedKmPerDay: null, extraKmMinor: 0, counter: 'in_terminal', refundable: true, ...extra,
});

// Synthetic fixtures. Supplier names are fictional; vehicles are "or similar" examples of each class.
const fixtures = [
  car('car-refundable', 'Kia Rio', 'economy', 'maple_drive', 3900),
  car('car-nonrefundable', 'Toyota Corolla', 'compact', 'northbound', 4200, { refundable: false }),
  car('car-reprice', 'Hyundai Elantra', 'midsize', 'harbour', 4700, { scenario: 'rate_changes_then_expires' }),
  car('car-sold-out', 'Chevrolet Malibu', 'fullsize', 'maple_drive', 5200, { scenario: 'sold_out' }),
  car('car-timeout', 'Nissan Sentra', 'compact', 'northbound', 4300, { scenario: 'accept_then_timeout', counter: 'shuttle' }),
  car('car-unavailable', 'Mitsubishi Mirage', 'economy', 'harbour', 3600, { scenario: 'provider_unavailable' }),
  car('car-risk-hold', 'Mazda3', 'midsize', 'maple_drive', 4800, { scenario: 'risk_hold' }),
  car('car-refund-outage', 'Volkswagen Jetta', 'compact', 'harbour', 4400, { scenario: 'refund_processor_unavailable' }),
  car('car-suv', 'Toyota RAV4', 'suv', 'northbound', 6900),
  car('car-minivan', 'Chrysler Pacifica', 'minivan', 'maple_drive', 8200, { counter: 'shuttle' }),
  car('car-premium', 'BMW 3 Series', 'premium', 'harbour', 9900, { mileage: 'limited', includedKmPerDay: 200, extraKmMinor: 35 }),
  car('car-electric-midsize', 'Polestar 2', 'midsize', 'northbound', 7400),
  car('car-manual-compact', 'Volkswagen Golf', 'compact', 'harbour', 3800, { transmission: 'manual', refundable: false }),
];

// Offer detail browsing without a full query shows this sample rental: pick-up at 10:00 on today + 35 days in the
// pick-up counter's zone (browseStartDate, from the request clock), for 3 days. Search and quotes never fall back to it.
// The default drop-off is 72 elapsed hours after the pick-up instant (PM decision 12), so it always prices as 3 days,
// across DST changes and across zones; its wall time may differ from the pick-up time by an hour (or by the zone gap).
const catalogDefaults = Object.freeze({ pickup: 'YYZ', pickupTime: '10:00', days: 3 });
const defaultRentalMs = catalogDefaults.days * dayMs;

const present = value => value !== undefined && value !== null && value !== '';

function locationCode(value, field, required) {
  if (!present(value)) {
    if (required) throw invalid('INVALID_ROUTE', field === 'pickup' ? 'Choose a pick-up location.' : 'Choose a drop-off location.', field);
    return undefined;
  }
  const code = typeof value === 'string' && locationPattern.test(value.trim()) ? value.trim().toUpperCase() : '';
  if (!hasRentalLocation(code)) {
    throw invalid('INVALID_ROUTE', field === 'pickup' ? 'Choose a supported pick-up location.' : 'Choose a supported drop-off location.', field);
  }
  return code;
}

function calendar(value, field) {
  if (!present(value)) throw invalid('INVALID_DATES', 'Choose pick-up and drop-off dates and times.', field);
  try {
    if (typeof value !== 'string' || !datePattern.test(value)) throw new Error();
    day(value);
  } catch {
    throw invalid('INVALID_DATES', 'Enter valid local travel dates.', field);
  }
  return value;
}

function clock(value, field) {
  if (!present(value)) throw invalid('INVALID_DATES', 'Choose pick-up and drop-off dates and times.', field);
  if (typeof value !== 'string' || !timePattern.test(value)) throw invalid('INVALID_DATES', 'Enter a valid local time (HH:MM).', field);
  return value;
}

/** The age band, defaulting to 25_69. Anything else, including under 21, is not offered. */
export function driverAgeBand(value) {
  if (!present(value)) return defaultDriverAgeBand;
  if (typeof value !== 'string' || !driverAgeBands.includes(value.trim())) {
    throw invalid('DRIVER_AGE_UNSUPPORTED', 'Drivers must be 21 or older. Choose an age band of 21–24, 25–69 or 70+.', 'driverAge');
  }
  return value.trim();
}

function instant(localTime, zone, field) {
  try {
    return localInstant(localTime, zone);
  } catch {
    throw invalid('INVALID_DATES', 'This local time does not exist because of a clock change. Choose another time.', field);
  }
}

/** Started 24-hour periods between two instants (72h = 3, 72h01m = 4). */
export function rentalDaysBetween(pickupAt, dropoffAt) {
  return Math.ceil((dropoffAt.getTime() - pickupAt.getTime()) / dayMs);
}

/**
 * Validates a rental request and resolves its instants. `required` demands every field (search);
 * otherwise absent values take the browsing defaults (offer detail), dated from the request clock `now`.
 * Quotes require their fields up front.
 */
export function rentalPlan(input, { required = false, now } = {}) {
  const pickup = locationCode(input.pickup, 'pickup', required) ?? catalogDefaults.pickup;
  const dropoff = locationCode(input.dropoff, 'dropoff', false) ?? pickup;
  if (rentalLocations[pickup].country !== rentalLocations[dropoff].country) {
    throw invalid('INVALID_ROUTE', 'Return the car in the same country as pick-up.', 'dropoff');
  }
  const driverAge = driverAgeBand(input.driverAge);
  const pickupDateValue = input.pickupDate ?? input.startDate;
  const pickupDate = calendar(required || present(pickupDateValue) ? pickupDateValue
    : browseStartDate(now, rentalLocations[pickup].zone), 'pickupDate');
  const pickupTime = clock(required || present(input.pickupTime) ? input.pickupTime : catalogDefaults.pickupTime, 'pickupTime');
  const dropoffDateValue = input.dropoffDate ?? input.endDate;
  // Browsing with no drop-off date or time: pick-up + 72 elapsed hours. Any chosen drop-off value keeps the request's
  // own wall time, and an absent half of a chosen drop-off defaults as before (the other date, or the pick-up time).
  const defaultDropoff = !required && !present(dropoffDateValue) && !present(input.dropoffTime);
  const chosenDropoffDate = defaultDropoff ? undefined
    : calendar(required || present(dropoffDateValue) ? dropoffDateValue : plusDays(pickupDate, catalogDefaults.days), 'dropoffDate');
  const chosenDropoffTime = defaultDropoff ? undefined
    : clock(required || present(input.dropoffTime) ? input.dropoffTime : pickupTime, 'dropoffTime');
  if (pickupTime < counterHours.open || pickupTime > counterHours.close) {
    throw invalid('OUTSIDE_COUNTER_HOURS', `Pick-up counters are open ${counterHours.open}–${counterHours.close} local time.`, 'pickupTime');
  }
  const pickupLocal = `${pickupDate}T${pickupTime}:00`;
  const pickupAt = instant(pickupLocal, rentalLocations[pickup].zone, 'pickupTime');
  const dropoffZone = rentalLocations[dropoff].zone;
  let dropoffLocal, dropoffAt;
  if (defaultDropoff) {
    // Shown as the wall time at the drop-off counter; an instant always has one, so no clock-change gap applies.
    dropoffAt = new Date(pickupAt.getTime() + defaultRentalMs);
    dropoffLocal = wallTime(dropoffAt, dropoffZone);
  } else {
    dropoffLocal = `${chosenDropoffDate}T${chosenDropoffTime}:00`;
    dropoffAt = instant(dropoffLocal, dropoffZone, 'dropoffTime');
  }
  const dropoffDate = dropoffLocal.slice(0, 10);
  const dropoffTime = dropoffLocal.slice(11, 16);
  if (dropoffAt <= pickupAt) throw invalid('INVALID_DATES', 'Choose a drop-off after pick-up.', 'dropoffDate');
  const rentalDays = rentalDaysBetween(pickupAt, dropoffAt);
  if (rentalDays > maxRentalDays) throw invalid('INVALID_DATES', 'Choose a rental of 1 to 30 days.', 'dropoffDate');
  return { pickup, dropoff, driverAge, pickupDate, pickupTime, dropoffDate, dropoffTime, pickupLocal, dropoffLocal, pickupAt, dropoffAt, rentalDays };
}

/** A pickup must still be ahead of `now`. */
export function assertPickupAhead(pickupAt, now) {
  if (pickupAt.getTime() <= now.getTime()) throw invalid('INVALID_DATES', 'Choose a pick-up time in the future.', 'pickupDate');
}

/** Integer minor-unit price for a fixture over a plan: base, young-driver fee, one-way fee and pickup-country tax. */
export function carPrice(record, plan) {
  const baseMinor = record.dailyRate * plan.rentalDays;
  const youngDriverFeeMinor = plan.driverAge === '21_24' ? youngDriverFeePerDayMinor * plan.rentalDays : 0;
  const oneWay = plan.pickup !== plan.dropoff ? oneWayFeeMinor : 0;
  const feeMinor = youngDriverFeeMinor + oneWay;
  const { taxBps } = countryTerms[rentalLocations[plan.pickup].country];
  const taxMinor = Math.round((baseMinor + feeMinor) * taxBps / 10_000);
  return { baseMinor, youngDriverFeeMinor, oneWayFeeMinor: oneWay, feeMinor, taxMinor, totalMinor: baseMinor + feeMinor + taxMinor };
}

const instructions = {
  in_terminal: 'The rental counter is inside the arrivals hall. Bring the lead driver\'s licence and a card for the deposit.',
  shuttle: 'Take the free supplier shuttle from the arrivals curb to the rental lot. Bring the lead driver\'s licence and a card for the deposit.',
};

function quantityOfOne(value) {
  if (value !== undefined && value !== null && Number(value) !== 1) {
    throw new ServiceError('INVALID_QUANTITY', 400, 'A car rental has one driver.', { field: 'quantity' });
  }
}

function buildOffer(record, plan) {
  const pickupLocation = rentalLocations[plan.pickup];
  const dropoffLocation = rentalLocations[plan.dropoff];
  const spec = classSpecs[record.vehicleClass];
  const price = carPrice(record, plan);
  const supplier = suppliers[record.supplier];
  const details = {
    pickup: plan.pickup, dropoff: plan.dropoff, pickupLabel: pickupLocation.label, dropoffLabel: dropoffLocation.label,
    pickupLocal: plan.pickupLocal, dropoffLocal: plan.dropoffLocal, pickupZone: pickupLocation.zone, dropoffZone: dropoffLocation.zone,
    startDate: plan.pickupDate, endDate: plan.dropoffDate,
    rentalDays: plan.rentalDays, vehicleClass: record.vehicleClass, vehicleName: record.title,
    seats: spec.seats, bags: spec.bags, doors: spec.doors, transmission: record.transmission, fuelPolicy: 'full_to_full', airConditioning: true,
    mileage: record.mileage, includedKm: record.mileage === 'limited' ? record.includedKmPerDay * plan.rentalDays : null,
    extraKmMinor: record.extraKmMinor,
    counter: record.counter, supplier, supplierCode: record.supplier, driverAgeBand: plan.driverAge, drivers: 1,
    depositMinor: spec.depositMinor, depositCurrency: countryTerms[pickupLocation.country].currency,
    youngDriverFeeMinor: price.youngDriverFeeMinor, oneWayFeeMinor: price.oneWayFeeMinor,
    baseMinor: price.baseMinor, taxMinor: price.taxMinor, feeMinor: price.feeMinor,
    ...(record.refundable ? { lateCancellationFeeMinor } : {}),
    pickupInstructions: instructions[record.counter],
  };
  // Online charges are base + fees + tax; the offer's pre-tax baseMinor therefore includes the fees.
  const offer = formatOffer({
    id: record.id, title: record.title, subtitle: supplier + ' · ' + pickupLocation.label, refundable: record.refundable,
    scenario: record.scenario, base: price.baseMinor + price.feeMinor, tax: price.taxMinor, fee: 0,
  }, carKind, 1, details);
  const terms = record.refundable
    ? `Free cancellation until 24 hours before pick-up. After that, cancelling before pick-up costs ${moneyText(offer.currency, lateCancellationFeeMinor)}.`
    : 'This prepaid rate is nonrefundable.';
  return { ...offer, refundable: record.refundable, unitMinor: record.dailyRate, terms: terms + ' The deposit is held at the counter and is not charged online.' };
}

const byClass = (items, query) => query.vehicleClass
  ? items.filter(offer => offer.details.vehicleClass === String(query.vehicleClass).trim().toLowerCase())
  : items;
const byTransmission = (items, query) => query.transmission
  ? items.filter(offer => offer.details.transmission === String(query.transmission).trim().toLowerCase())
  : items;
const bySupplier = (items, query) => query.supplier
  ? items.filter(offer => offer.details.supplierCode === String(query.supplier).trim().toLowerCase())
  : items;
const bySeats = (items, query) => query.seats ? items.filter(offer => offer.details.seats >= Number(query.seats)) : items;

const lower = text => text.trim().toLowerCase();
const rules = Object.freeze({
  location: field => Object.freeze({ code: 'INVALID_ROUTE', message: field === 'pickup' ? 'Choose a supported pick-up location.' : 'Choose a supported drop-off location.', max: 8, pattern: locationPattern, emptyAsAbsent: field === 'dropoff' }),
  date: Object.freeze({ code: 'INVALID_DATES', message: 'Enter valid local travel dates.', max: 10, pattern: datePattern }),
  time: Object.freeze({ code: 'INVALID_DATES', message: 'Enter a valid local time (HH:MM).', max: 5, pattern: timePattern }),
  age: Object.freeze({ code: 'DRIVER_AGE_UNSUPPORTED', message: 'Drivers must be 21 or older. Choose an age band of 21–24, 25–69 or 70+.', max: 16, emptyAsAbsent: true }),
});

const carKind = Object.freeze({
  kind: 'car',
  collection: 'cars',
  fixtures: Object.freeze(fixtures.map(record => Object.freeze(record))),
  searchFields: Object.freeze({ start: ['pickupDate', 'startDate'], end: ['dropoffDate', 'endDate'], party: [] }),
  quoteFields: Object.freeze(['quantity', 'startDate', 'endDate', 'pickup', 'dropoff', 'pickupDate', 'pickupTime', 'dropoffDate', 'dropoffTime', 'driverAge']),
  quoteRules: Object.freeze({
    pickup: rules.location('pickup'), dropoff: rules.location('dropoff'), pickupDate: rules.date, dropoffDate: rules.date,
    pickupTime: rules.time, dropoffTime: rules.time, driverAge: rules.age,
  }),
  // A quote names the pickup and drop-off dates; startDate/endDate may repeat them but must agree.
  quoteDateFields: Object.freeze({ startDate: 'pickupDate', endDate: 'dropoffDate' }),
  quoteRequiredFields: Object.freeze({
    pickup: Object.freeze({ code: 'INVALID_ROUTE', message: 'Choose a pick-up location before requesting a quote.' }),
    pickupTime: Object.freeze({ code: 'INVALID_DATES', message: 'Choose a pick-up time before requesting a quote.' }),
    dropoffTime: Object.freeze({ code: 'INVALID_DATES', message: 'Choose a drop-off time before requesting a quote.' }),
  }),
  quoteRequiresEndDate: true,
  // Calendar-date bound for the coarse window check; the exact limit is 30 started days (rentalPlan).
  maxSpanDays: maxRentalDays + 1,
  spanMessage: 'Choose a rental of 1 to 30 days.',
  cancellationFeeMinor: lateCancellationFeeMinor,
  fulfilledStatus: 'confirmed',
  fulfillDelayMs: 0,
  requiredTravelerFields: Object.freeze(['passengerName']),
  travelerRules: Object.freeze({
    passengerName: Object.freeze({ min: 1, max: 80, message: 'Enter the lead driver\'s name as it appears on their licence (up to 80 characters).' }),
  }),
  soldOutMessage: 'This vehicle class is no longer available.',
  sortKeys: carSortKeys,

  // GET /v1/cars requires the full rental request; GET /v1/offers/:id browses defaults for absent values.
  parseSearch(query, { now, purpose = 'offer' } = {}) {
    const options = { code: 'INVALID_QUERY', normalize: lower };
    optionalEnum(query.vehicleClass, vehicleClasses, { ...options, field: 'vehicleClass', message: 'Choose a supported vehicle class.' });
    optionalEnum(query.transmission, transmissions, { ...options, field: 'transmission', message: 'Choose automatic or manual.' });
    optionalEnum(query.supplier, Object.keys(suppliers), { ...options, field: 'supplier', message: 'Choose a supported rental company.' });
    optionalInteger(query.seats, { field: 'seats', code: 'INVALID_QUERY', message: 'Choose 2 to 9 seats.', min: 2, max: 9 });
    const plan = rentalPlan(query, { required: purpose === 'catalog', now });
    if (purpose === 'catalog' && now) assertPickupAhead(plan.pickupAt, now);
  },
  search(input, { now } = {}) {
    const plan = rentalPlan(input, { now });
    return carKind.fixtures.map(record => buildOffer(record, plan));
  },
  offerFor(record, input, { now } = {}) {
    quantityOfOne(input.quantity);
    return buildOffer(record, rentalPlan(input, { now }));
  },
  filters: Object.freeze([byClass, byTransmission, bySupplier, bySeats]),
  // "Free cancellation only" keeps rates whose current tier is free: a rate inside 24 hours of pick-up (late) is dropped.
  refundableTiers: Object.freeze(['free']),
  /**
   * Refundable rentals cancel free until 24 elapsed hours before the pickup instant, then for the late fee
   * until pickup. Without `now` (offer display) the free window is returned.
   */
  cancellationTerms(details, now) {
    const pickupAt = localInstant(details.pickupLocal, details.pickupZone);
    const freeUntil = new Date(pickupAt.getTime() - dayMs);
    if (now === undefined || now.getTime() < freeUntil.getTime()) return { feeMinor: 0, deadline: freeUntil };
    return { feeMinor: lateCancellationFeeMinor, deadline: pickupAt };
  },
  assertNotStarted(details, now) {
    assertPickupAhead(localInstant(details.pickupLocal, details.pickupZone), now);
  },
  partySize() {
    return 1;
  },
  deadlineZone(details) {
    return details.pickupZone;
  },
});

export { carKind as car };

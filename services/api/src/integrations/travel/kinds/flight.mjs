import { ServiceError } from '../../../errors.mjs';
import { airports, blockMinutes, hasAirport, scheduledLeg } from '../shared/airports.mjs';
import { formatOffer } from '../shared/offer.mjs';
import { quantity } from '../shared/party.mjs';
import { browseStartDate, day, dayMs, localDuration, localInstant, plusDays } from '../shared/time.mjs';
import { optionalEnum, optionalString } from '../../../validation/schema.mjs';

const fixtures = [
  { id: 'flight-overnight', title: 'Air Meridian', subtitle: 'Toronto · Belize City', base: 38200, tax: 5650, carrier: 'Air Meridian', cabin: 'Economy', refundable: true, scenario: 'overnight_roundtrip' },
  { id: 'flight-direct', title: 'Coastal Airways', subtitle: 'Toronto · Belize City', base: 42000, tax: 6150, carrier: 'Coastal Airways', cabin: 'Economy Light', refundable: false },
  { id: 'flight-risk-decline', title: 'Atlantic Connections Flight Services', subtitle: 'Toronto · Belize City', base: 40500, tax: 5900, carrier: 'Atlantic Connections Flight Services', cabin: 'Economy', refundable: true, scenario: 'risk_decline' },
  { id: 'flight-premium', title: 'Air Meridian', subtitle: 'Toronto · Belize City', base: 53500, tax: 7950, carrier: 'Air Meridian', cabin: 'Premium Economy', refundable: true },
  { id: 'flight-return-unavailable', title: 'Island Connector', subtitle: 'Toronto · Belize City', base: 38800, tax: 5900, carrier: 'Island Connector', cabin: 'Economy', refundable: true, scenario: 'unavailable_return' },
  { id: 'flight-business', title: 'Coastal Airways', subtitle: 'Toronto · Belize City', base: 89000, tax: 10500, carrier: 'Coastal Airways', cabin: 'Business', refundable: true },
  { id: 'flight-risk', title: 'North Atlantic Air', subtitle: 'Toronto · Belize City', base: 39000, tax: 5800, carrier: 'North Atlantic Air', cabin: 'Economy', refundable: true, scenario: 'risk_hold' },
];
// Browsing without dates or airports shows this sample route, departing today + 35 days in the origin airport's zone
// (browseStartDate, from the request clock `now`). Quotes never fall back to the date (see validation/requests.mjs).
const catalogDefaults = { origin: 'YYZ', destination: 'BZE' };
export const cabinCodes = Object.freeze(['economy', 'premium_economy', 'business']);

export function cabinCode(value) {
  const label = typeof value === 'string' ? value.trim().toLowerCase().replace(/ /g, '_') : '';
  return label === 'economy_light' ? 'economy' : label;
}

function airportsFor(input) {
  return [
    String(input.origin ?? catalogDefaults.origin).toUpperCase(),
    String(input.destination ?? catalogDefaults.destination).toUpperCase(),
  ];
}

const baggage = record => record.refundable ? 'Cabin bag and one checked bag' : 'Cabin bag only';

function offerDetails(record, { startDate, endDate, origin, destination, passengers }, segments) {
  return {
    startDate, ...(endDate ? { endDate } : {}), origin, destination, passengers, carrier: record.carrier, cabin: record.cabin,
    segments, baggage: baggage(record), durationMinutes: segments[0].durationMinutes,
  };
}

// The original BZE fixtures keep their published local schedules.
function fixtureSchedule(record, trip) {
  const { startDate, endDate, origin, destination } = trip;
  const overnight = record.scenario === 'overnight_roundtrip';
  const departureLocal = startDate + (overnight ? 'T22:30:00' : 'T09:30:00');
  const arrivalLocal = (overnight ? plusDays(startDate, 1) + 'T06:15:00' : startDate + 'T13:15:00');
  const segments = [{
    origin, destination, originLabel: airports[origin].label, destinationLabel: airports[destination].label,
    departureLocal, arrivalLocal, departureTimeZone: airports[origin].zone, arrivalTimeZone: airports[destination].zone,
    dayOffset: overnight ? 1 : 0, durationMinutes: localDuration(departureLocal, airports[origin].zone, arrivalLocal, airports[destination].zone),
    stops: overnight ? 1 : 0, ...(overnight ? { layover: 'MIA', layoverMinutes: 95 } : {}),
  }];
  if (endDate) {
    segments.push({
      origin: destination, destination: origin, originLabel: airports[destination].label, destinationLabel: airports[origin].label,
      departureLocal: endDate + 'T10:40:00', arrivalLocal: endDate + 'T16:45:00', durationMinutes:
        localDuration(endDate + 'T10:40:00', airports[destination].zone, endDate + 'T16:45:00', airports[origin].zone),
      departureTimeZone: airports[destination].zone, arrivalTimeZone: airports[origin].zone,
      dayOffset: 0, stops: 0,
    });
  }
  return formatOffer({ ...record, subtitle: airports[origin].label + ' · ' + airports[destination].label }, flight,
    segments.length * trip.passengers, offerDetails(record, trip, segments));
}

// Routes that do not touch the original BZE fixtures run on distance-based schedules and fares.
function distanceSchedule(record, trip) {
  const { startDate, endDate, origin, destination } = trip;
  const outbound = blockMinutes(origin, destination);
  const scale = Math.min(3.4, Math.max(0.4, outbound / 270));
  const fare = value => Math.round(value * scale / 50) * 50;
  const departure = record.scenario === 'overnight_roundtrip' ? 'T22:30:00' : 'T09:30:00';
  const segments = [scheduledLeg(origin, destination, startDate + departure)];
  if (endDate) segments.push(scheduledLeg(destination, origin, endDate + 'T10:40:00'));
  return formatOffer({ ...record, base: fare(record.base), tax: fare(record.tax), subtitle: airports[origin].label + ' · ' + airports[destination].label },
    flight, segments.length * trip.passengers, offerDetails(record, trip, segments));
}

function buildOffer(record, input, now) {
  const [origin, destination] = airportsFor(input);
  // An unknown origin is refused below (INVALID_ROUTE); its default date only needs to be a valid date.
  const startDate = input.startDate ?? input.departureDate ?? browseStartDate(now, hasAirport(origin) ? airports[origin].zone : 'UTC');
  const endDate = input.endDate ?? input.returnDate;
  day(startDate);
  if (endDate && day(endDate) <= day(startDate)) throw new ServiceError('INVALID_DATES', 400, 'Choose a return date after departure.');
  if (!hasAirport(origin) || !hasAirport(destination) || origin === destination) {
    throw new ServiceError('INVALID_ROUTE', 400, 'Choose distinct supported airports.');
  }
  const passengers = quantity(input.quantity ?? input.passengers ?? input.guests);
  const trip = { startDate, endDate, origin, destination, passengers };
  return origin !== 'BZE' && destination !== 'BZE' ? distanceSchedule(record, trip) : fixtureSchedule(record, trip);
}

const cabinFilter = (items, query) => query.cabin && query.cabin !== 'any'
  ? items.filter(offer => cabinCode(offer.details.cabin) === cabinCode(query.cabin))
  : items;
const stopsFilter = (items, query) => ['0', '1'].includes(query.stops)
  ? items.filter(offer => offer.details.segments.every(segment => segment.stops <= Number(query.stops)))
  : items;

export const flight = Object.freeze({
  kind: 'flight',
  collection: 'flights',
  fixtures: Object.freeze(fixtures.map(record => Object.freeze(record))),
  searchFields: Object.freeze({ start: ['startDate', 'departureDate'], end: ['endDate', 'returnDate'], party: ['quantity', 'passengers', 'guests'] }),
  quoteFields: Object.freeze(['quantity', 'startDate', 'endDate', 'origin', 'destination', 'cabin']),
  // Rules for the quote fields only this kind reads (shared date and party fields are checked centrally).
  quoteRules: Object.freeze({
    origin: Object.freeze({ code: 'INVALID_ROUTE', message: 'Choose distinct supported airports.', max: 8, pattern: /^[A-Za-z]{3}$/ }),
    destination: Object.freeze({ code: 'INVALID_ROUTE', message: 'Choose distinct supported airports.', max: 8, pattern: /^[A-Za-z]{3}$/ }),
    cabin: Object.freeze({ message: 'Choose a supported cabin.', max: 40, emptyAsAbsent: true }),
  }),
  // One-way fares have no end date.
  quoteRequiresEndDate: false,
  maxSpanDays: 365,
  spanMessage: 'Choose a return date within 365 days of departure.',
  cancellationFeeMinor: 7500,
  fulfilledStatus: 'ticketed',
  // Ticketing waits briefly so travelers see the pending state before the supplier answers.
  fulfillDelayMs: 1_500,
  requiredTravelerFields: Object.freeze([]),
  soldOutMessage: 'This fare is sold out. Choose another flight.',

  // Validates the kind-specific catalog and offer query keys. Unknown airports still return no offers.
  parseSearch(query) {
    const airport = { code: 'INVALID_QUERY', message: 'Choose a supported airport.', max: 8, pattern: /^[A-Za-z]{0,8}$/ };
    optionalString(query.origin, { ...airport, field: 'origin' });
    optionalString(query.destination, { ...airport, field: 'destination' });
    optionalEnum(query.cabin, ['any', ...cabinCodes], { field: 'cabin', code: 'INVALID_QUERY', message: 'Choose a supported cabin.', normalize: cabinCode });
    optionalEnum(query.stops, ['0', '1'], { field: 'stops', code: 'INVALID_QUERY', message: 'Choose nonstop or up to one stop.' });
  },
  search(input, { now } = {}) {
    const [origin, destination] = airportsFor(input);
    return hasAirport(origin) && hasAirport(destination) && origin !== destination
      ? flight.fixtures.map(record => buildOffer(record, input, now))
      : [];
  },
  offerFor(record, input, { now } = {}) {
    if (input.cabin && cabinCode(input.cabin) !== cabinCode(record.cabin)) {
      throw new ServiceError('CABIN_UNAVAILABLE', 409, 'This flight is unavailable in the selected cabin.');
    }
    return buildOffer(record, input, now);
  },
  filters: Object.freeze([cabinFilter, stopsFilter]),
  // Refundable until 24 hours before the first departure, less the fee.
  cancellationTerms(details) {
    const departure = details.segments[0];
    return {
      feeMinor: flight.cancellationFeeMinor,
      deadline: new Date(localInstant(departure.departureLocal, departure.departureTimeZone).getTime() - dayMs),
    };
  },
  partySize(details) {
    return details.passengers;
  },
  deadlineZone(details) {
    return details.segments[0].departureTimeZone;
  },
});

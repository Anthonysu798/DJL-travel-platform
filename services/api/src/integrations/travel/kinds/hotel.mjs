import { ServiceError } from '../../../errors.mjs';
import { formatOffer } from '../shared/offer.mjs';
import { quantity } from '../shared/party.mjs';
import { browseStartDate, day, dayMs, localInstant, plusDays } from '../shared/time.mjs';
import { hasHiddenCharacters, invalid, optionalEnum, optionalString } from '../../../validation/schema.mjs';

const fixtures = [
  { id: 'hotel-refund', title: 'Grand Resort & Residences', subtitle: 'Belize City, Belize', base: 14000, tax: 1800, fee: 0, area: 'Belize City', room: 'Bay View King', refundable: true, scenario: 'refundable_hotel' },
  { id: 'hotel-nonrefundable', title: 'Harbour House', subtitle: 'Belize City, Belize', base: 12000, tax: 1500, fee: 600, area: 'Belize City', room: 'Courtyard Queen', refundable: false },
  { id: 'hotel-reprice', title: 'The Palms Waterfront', subtitle: 'Belize City, Belize', base: 16000, tax: 2000, fee: 0, area: 'Belize City', room: 'Terrace King', refundable: true, scenario: 'rate_changes_then_expires' },
  { id: 'hotel-sold-out', title: 'Caye House', subtitle: 'Belize City, Belize', base: 11500, tax: 1400, fee: 0, area: 'Belize City', room: 'Studio', refundable: true, scenario: 'sold_out' },
  { id: 'hotel-timeout', title: 'Old Port Lodge', subtitle: 'Belize City, Belize', base: 15000, tax: 1700, fee: 100, area: 'Belize City', room: 'Lagoon King', refundable: true, scenario: 'accept_then_timeout' },
  { id: 'hotel-unavailable', title: 'Pier Studio', subtitle: 'Belize City, Belize', base: 11000, tax: 1400, fee: 0, area: 'Belize City', room: 'Pier Studio', refundable: true, scenario: 'provider_unavailable' },
  { id: 'hotel-long-name', title: 'The Garden Residences at the Old Harbour Promenade', subtitle: 'Belize City, Belize', base: 16500, tax: 2100, fee: 0, area: 'Belize City', room: 'Garden Suite', refundable: true },
  { id: 'hotel-refund-outage', title: 'Reef Lodge', subtitle: 'Belize City, Belize', base: 14500, tax: 1700, fee: 0, area: 'Belize City', room: 'Reef King', refundable: true, scenario: 'refund_processor_unavailable' },
  // Synthetic stays in Canada and major international cities. Names are fictional; photos are licensed stock (see docs/design).
  { id: 'hotel-toronto-harbourfront', title: 'The Harbourfront', subtitle: 'Toronto, Ontario, Canada', base: 21500, tax: 2800, fee: 0, area: 'Toronto', room: 'Lake View King', refundable: true, category: 'waterfront', zone: 'America/Toronto', rating: 4.7, photo: 'harbourfront' },
  { id: 'hotel-toronto-yorkville', title: 'Yorkville Court', subtitle: 'Toronto, Ontario, Canada', base: 18900, tax: 2450, fee: 0, area: 'Toronto', room: 'Studio King', refundable: false, category: 'city', zone: 'America/Toronto', rating: 4.5, photo: 'yorkville-court' },
  { id: 'hotel-vancouver-coal-harbour', title: 'Coal Harbour House', subtitle: 'Vancouver, British Columbia, Canada', base: 24000, tax: 3100, fee: 0, area: 'Vancouver', room: 'Harbour View Queen', refundable: true, category: 'waterfront', zone: 'America/Vancouver', rating: 4.6, photo: 'coal-harbour' },
  { id: 'hotel-banff-pines', title: 'Banff Pines Lodge', subtitle: 'Banff, Alberta, Canada', base: 26500, tax: 3400, fee: 1500, area: 'Banff', room: 'Mountain View King', refundable: true, category: 'mountain', zone: 'America/Edmonton', rating: 4.8, photo: 'banff-pines' },
  { id: 'hotel-whistler-creekside', title: 'Creekside Chalet', subtitle: 'Whistler, British Columbia, Canada', base: 31000, tax: 4000, fee: 0, area: 'Whistler', room: 'Loft Suite', refundable: true, category: 'ski', zone: 'America/Vancouver', rating: 4.7, photo: 'creekside-chalet' },
  { id: 'hotel-tofino-shore', title: 'Chesterman Shore Inn', subtitle: 'Tofino, British Columbia, Canada', base: 27500, tax: 3600, fee: 0, area: 'Tofino', room: 'Ocean View King', refundable: false, category: 'beachfront', zone: 'America/Vancouver', rating: 4.8, photo: 'chesterman-shore' },
  { id: 'hotel-muskoka-cottages', title: 'Lake Rosseau Cottages', subtitle: 'Muskoka, Ontario, Canada', base: 29500, tax: 3800, fee: 2000, area: 'Muskoka', room: 'Two-Bedroom Cottage', refundable: true, category: 'lakefront', zone: 'America/Toronto', rating: 4.6, photo: 'lake-rosseau' },
  { id: 'hotel-quebec-rempart', title: 'Maison du Rempart', subtitle: 'Québec City, Quebec, Canada', base: 17500, tax: 2300, fee: 0, area: 'Québec City', room: 'Old Town Queen', refundable: true, category: 'historic', zone: 'America/Toronto', rating: 4.7, photo: 'maison-rempart' },
  { id: 'hotel-new-york-midtown', title: 'Midtown Lantern Hotel', subtitle: 'New York, New York, United States', base: 32500, tax: 4600, fee: 0, area: 'New York', room: 'Skyline Suite', refundable: true, category: 'city', zone: 'America/New_York', rating: 4.5, photo: 'midtown-lantern' },
  { id: 'hotel-london-southbank', title: 'Southbank House', subtitle: 'London, United Kingdom', base: 28800, tax: 5760, fee: 0, area: 'London', room: 'Riverside King', refundable: false, category: 'city', zone: 'Europe/London', rating: 4.6, photo: 'southbank-house' },
  { id: 'hotel-tokyo-garden', title: 'Shibuya Garden Hotel', subtitle: 'Tokyo, Japan', base: 21000, tax: 2100, fee: 0, area: 'Tokyo', room: 'Garden Twin', refundable: true, category: 'city', zone: 'Asia/Tokyo', rating: 4.7, photo: 'shibuya-garden' },
  { id: 'hotel-paris-rive-gauche', title: 'Hôtel Rive Gauche', subtitle: 'Paris, France', base: 26000, tax: 2600, fee: 0, area: 'Paris', room: 'Classic Double', refundable: true, category: 'historic', zone: 'Europe/Paris', rating: 4.5, photo: 'rive-gauche' },
];

export const hotelCategories = ['beachfront', 'lakefront', 'mountain', 'ski', 'waterfront', 'city', 'historic'];
const propertyZone = record => record.zone ?? 'America/Belize';

// Browsing without dates shows a one-night sample stay from today + 35 days in the property's zone (browseStartDate,
// from the request clock `now`). Quotes never fall back to it (see validation/requests.mjs).
function buildOffer(record, input, now) {
  const checkIn = input.startDate ?? input.checkIn ?? browseStartDate(now, propertyZone(record));
  const checkOut = input.endDate ?? input.checkOut ?? plusDays(checkIn, 1);
  const guests = quantity(input.quantity ?? input.guests);
  const nights = (day(checkOut) - day(checkIn)) / dayMs;
  if (nights < 1 || nights > 30) throw new ServiceError('INVALID_DATES', 400, 'Choose a stay of 1 to 30 nights.');
  return formatOffer(record, hotel, nights, {
    destination: record.area, checkIn, checkOut, startDate: checkIn, endDate: checkOut, guests, nights,
    room: record.room, amenities: ['Wi-Fi', 'Air conditioning', 'Pool'], rating: record.rating ?? 4.6, timeZone: propertyZone(record),
    ...(record.category ? { category: record.category } : {}), ...(record.photo ? { photoPath: '/images/stays/' + record.photo + '.webp' } : {}),
    localCheckInTime: '15:00', localCheckOutTime: '11:00',
  });
}

export const hotel = Object.freeze({
  kind: 'hotel',
  collection: 'hotels',
  fixtures: Object.freeze(fixtures.map(record => Object.freeze(record))),
  // Query keys this kind reads for search and offer detail. Aliases stay accepted for existing clients.
  searchFields: Object.freeze({ start: ['startDate', 'checkIn'], end: ['endDate', 'checkOut'], party: ['quantity', 'guests'] }),
  // Quote body fields this kind understands beyond offerId.
  quoteFields: Object.freeze(['quantity', 'startDate', 'endDate']),
  // A stay reads no kind-specific quote fields.
  quoteRules: Object.freeze({}),
  // A stay needs both dates at quote time.
  quoteRequiresEndDate: true,
  maxSpanDays: 30,
  spanMessage: 'Choose a stay of 1 to 30 nights.',
  cancellationFeeMinor: 2500,
  fulfilledStatus: 'confirmed',
  fulfillDelayMs: 0,
  requiredTravelerFields: Object.freeze([]),
  soldOutMessage: 'This room is sold out. Choose another room.',

  // Validates the kind-specific catalog and offer query keys. Shared keys are checked in validation/requests.mjs.
  // The destination (and its alias q) is free text, at most 100 UTF-16 code units (packages/contracts/limits.json
  // hotelDestination, PM decisions 50 and 56). Control and format characters (Unicode Cc and Cf) are refused with their
  // own sentence, before the length (PM decision 55). Both clients show both sentences word for word
  // (tests/contract/limits-parity.test.mjs reads them from this parser's behaviour).
  parseSearch(query) {
    const rules = { code: 'INVALID_QUERY', message: 'Enter a destination of up to 100 characters.', max: 100 };
    for (const field of ['destination', 'q']) {
      if (hasHiddenCharacters(query[field])) throw invalid('INVALID_QUERY', 'Remove hidden characters from the destination.', field);
      optionalString(query[field], { ...rules, field });
    }
    optionalEnum(query.category, hotelCategories, {
      field: 'category', code: 'INVALID_QUERY', message: 'Choose a supported stay category.', normalize: text => text.trim().toLowerCase(),
    });
  },
  search(input, { now } = {}) {
    const destination = String(input.destination ?? input.q ?? '').trim().toLowerCase();
    const category = String(input.category ?? '').trim().toLowerCase();
    return hotel.fixtures.filter(record => (!destination || record.subtitle.toLowerCase().includes(destination)) &&
        (!category || record.category === category))
      .map(record => buildOffer(record, input, now));
  },
  offerFor(record, input, { now } = {}) {
    return buildOffer(record, input, now);
  },
  // Kind-specific catalog filters, applied after the shared refundable filter.
  filters: Object.freeze([]),
  decorateDetails(details, { totalMinor, propertyFeeMinor }) {
    details.propertyFeeMinor = propertyFeeMinor;
    details.stayTotalMinor = totalMinor + propertyFeeMinor;
    details.propertyFeeCurrency = 'USD';
  },
  // Refundable until 15:00 local time on the day before check-in, less the fee.
  cancellationTerms(details) {
    const cutOff = plusDays(details.checkIn, -1);
    return { feeMinor: hotel.cancellationFeeMinor, deadline: localInstant(cutOff + 'T15:00:00', details.timeZone) };
  },
  partySize(details) {
    return details.guests;
  },
  deadlineZone(details) {
    return details.timeZone;
  },
});

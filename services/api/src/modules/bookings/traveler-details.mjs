// Traveler details a supplier needs to book (contract v1.2.6). The travel adapter declares what its supplier documents
// as required on offer.details.travelerRequirements ({travelers, fields, contact, minimumAge?}); the mock declares
// nothing, so mock checkout is unchanged. The domain owns every rule: it publishes the requirements on the quote
// (with the date-of-birth range computed here), parses Purchase.travelers and Purchase.contactPhone with the other
// traveler fields, and checks them against the quote the purchase is for. Both clients mirror these sentences.
//
// Personal data (security_baseline.at_rest, minimize): the details are stored only as one envelope-encrypted traveler
// field (SUPPLIER_TRAVELERS_FIELD, through the key service), passed to the supplier by the order worker, and dropped as
// soon as the supplier has the booking or the booking can no longer be fulfilled. They are never returned by the API,
// shown to staff or logged.
import { ServiceError } from '../../errors.mjs';
import { isSafeName } from '../../security/names.mjs';
import { SUPPLIER_TRAVELERS_FIELD } from './store.mjs';

export { SUPPLIER_TRAVELERS_FIELD };

export const travelerTitles = Object.freeze(['mr', 'ms', 'mrs', 'miss', 'dr']);
export const travelerGenders = Object.freeze(['m', 'f']);
export const travelerDetailFields = Object.freeze(['title', 'givenName', 'familyName', 'gender', 'bornOn']);
export const contactDetailFields = Object.freeze(['contactEmail', 'contactPhone']);
/** limits.json travelerNamePart and contactPhone. */
export const travelerNamePart = Object.freeze({ min: 1, max: 60 });
export const contactPhoneRule = Object.freeze({ min: 8, max: 16 });
export const maxTravelers = 9;
/** The oldest date of birth accepted, in years before the first travel date. */
export const maxAgeYears = 120;
const e164 = /^\+[1-9][0-9]{6,14}$/;
const isoDate = /^(\d{4})-(\d{2})-(\d{2})$/;

export const travelerDetailsMessages = Object.freeze({
  givenNameMissing: 'Enter the given names.',
  familyNameMissing: 'Enter the family name.',
  nameTooLong: 'Enter a name of up to 60 characters.',
  nameHidden: 'Remove line breaks and hidden characters from the name.',
  titleMissing: 'Select a title.',
  genderMissing: 'Select a gender.',
  bornOnInvalid: 'Enter a valid date of birth.',
  bornOnTooYoung: 'Every passenger must be 18 or older on the travel date.',
  phoneInvalid: 'Enter a phone number with the country code, for example +1 416 555 0100.',
  emailMissing: 'Enter a contact email.',
  everyPassenger: 'Enter details for every passenger.',
  notTaken: 'This booking does not take passenger details.',
  detailNotTaken: 'This booking does not take this detail.',
  entryInvalid: 'Enter valid passenger details.',
});
const messages = travelerDetailsMessages;

const refused = (field, message) => new ServiceError('INVALID_TRAVELER', 400, message, { field });
const entryField = (index, name) => `travelers[${index}]` + (name ? '.' + name : '');

/** A real calendar date in YYYY-MM-DD form, or undefined. */
function calendarDate(value) {
  if (typeof value !== 'string') return undefined;
  const match = isoDate.exec(value);
  if (!match) return undefined;
  const [year, month, day] = match.slice(1).map(Number);
  const date = new Date(Date.UTC(year, month - 1, day));
  return date.getUTCFullYear() === year && date.getUTCMonth() === month - 1 && date.getUTCDate() === day ? value : undefined;
}

/** `date` minus whole years; 29 February becomes 28 February in a year without it. */
export function yearsBefore(date, years) {
  const [year, month, day] = date.split('-').map(Number);
  const target = year - years;
  const last = new Date(Date.UTC(target, month, 0)).getUTCDate();
  return [String(target).padStart(4, '0'), String(month).padStart(2, '0'), String(Math.min(day, last)).padStart(2, '0')].join('-');
}

/**
 * Quote.travelerRequirements for an offer, or undefined when its supplier declares nothing usable. Unknown fields and
 * contacts are dropped (never guessed); givenName and familyName are always asked when anything is.
 */
export function publicRequirements(offer) {
  const declared = offer?.details?.travelerRequirements;
  if (!declared || typeof declared !== 'object') return undefined;
  const travelers = declared.travelers;
  if (!Number.isSafeInteger(travelers) || travelers < 1 || travelers > maxTravelers) return undefined;
  const listed = Array.isArray(declared.fields) ? declared.fields : [];
  const fields = travelerDetailFields.filter(field => listed.includes(field) || field === 'givenName' || field === 'familyName');
  const contact = contactDetailFields.filter(field => Array.isArray(declared.contact) && declared.contact.includes(field));
  const requirements = { travelers, fields, contact };
  if (fields.includes('bornOn')) {
    const start = calendarDate(offer.details.startDate) ?? calendarDate(offer.details.checkIn);
    const minimumAge = Number.isSafeInteger(declared.minimumAge) && declared.minimumAge >= 0 && declared.minimumAge < maxAgeYears ? declared.minimumAge : 0;
    // Without a travel date the age rule cannot be checked, so nothing can be booked safely: no requirements are
    // published and the purchase is refused below (fail closed).
    if (!start) return undefined;
    requirements.bornOnEarliest = yearsBefore(start, maxAgeYears);
    requirements.bornOnLatest = yearsBefore(start, minimumAge);
  }
  return requirements;
}

/** True when the offer's supplier declared traveler requirements at all (usable or not). */
export const declaresRequirements = offer => offer?.details?.travelerRequirements != null;

function cleanNamePart(value, field, missing) {
  if (value === undefined || value === null) throw refused(field, missing);
  if (typeof value !== 'string') throw refused(field, messages.entryInvalid);
  if (!isSafeName(value)) throw refused(field, messages.nameHidden);
  const trimmed = value.trim();
  if (trimmed.length < travelerNamePart.min) throw refused(field, missing);
  if (trimmed.length > travelerNamePart.max) throw refused(field, messages.nameTooLong);
  return trimmed;
}

/**
 * Purchase.travelers, parsed before the quote (and so the requirements) is known: undefined when absent, else the
 * cleaned entries (names trimmed). Each entry may carry only the documented fields, each valid when present.
 */
export function parseTravelers(value) {
  if (value === undefined || value === null) return undefined;
  if (!Array.isArray(value) || value.length < 1 || value.length > maxTravelers) throw refused('travelers', messages.everyPassenger);
  return value.map((entry, index) => {
    if (!entry || typeof entry !== 'object' || Array.isArray(entry) || Object.keys(entry).some(key => !travelerDetailFields.includes(key))) {
      throw refused(entryField(index), messages.entryInvalid);
    }
    const cleaned = {};
    if (entry.title !== undefined) {
      if (!travelerTitles.includes(entry.title)) throw refused(entryField(index, 'title'), messages.titleMissing);
      cleaned.title = entry.title;
    }
    cleaned.givenName = cleanNamePart(entry.givenName, entryField(index, 'givenName'), messages.givenNameMissing);
    cleaned.familyName = cleanNamePart(entry.familyName, entryField(index, 'familyName'), messages.familyNameMissing);
    if (entry.gender !== undefined) {
      if (!travelerGenders.includes(entry.gender)) throw refused(entryField(index, 'gender'), messages.genderMissing);
      cleaned.gender = entry.gender;
    }
    if (entry.bornOn !== undefined) {
      if (!calendarDate(entry.bornOn)) throw refused(entryField(index, 'bornOn'), messages.bornOnInvalid);
      cleaned.bornOn = entry.bornOn;
    }
    return cleaned;
  });
}

/** Purchase.contactPhone: E.164 exactly as sent (clients strip spaces and punctuation), or undefined when absent. */
export function parseContactPhone(value) {
  if (value === undefined || value === null || value === '') return undefined;
  if (typeof value !== 'string' || !e164.test(value)) throw refused('contactPhone', messages.phoneInvalid);
  return value;
}

/**
 * Checks parsed details against the quote's requirements (publicRequirements). Without requirements the purchase is
 * today's: travelers are refused and a phone is ignored. With them every traveler, every listed field, the adult
 * range and each listed contact must be present, and no unlisted traveler field may be sent.
 */
export function checkTravelerDetails(requirements, { travelers, contactEmail, contactPhone }) {
  if (!requirements) {
    if (travelers !== undefined) throw refused('travelers', messages.notTaken);
    return;
  }
  if (!travelers || travelers.length !== requirements.travelers) throw refused('travelers', messages.everyPassenger);
  const missing = { title: messages.titleMissing, givenName: messages.givenNameMissing, familyName: messages.familyNameMissing,
    gender: messages.genderMissing, bornOn: messages.bornOnInvalid };
  travelers.forEach((traveler, index) => {
    for (const field of travelerDetailFields) {
      const asked = requirements.fields.includes(field);
      if (asked && traveler[field] === undefined) throw refused(entryField(index, field), missing[field]);
      if (!asked && traveler[field] !== undefined) throw refused(entryField(index, field), messages.detailNotTaken);
    }
    if (requirements.fields.includes('bornOn')) {
      if (traveler.bornOn < requirements.bornOnEarliest) throw refused(entryField(index, 'bornOn'), messages.bornOnInvalid);
      if (traveler.bornOn > requirements.bornOnLatest) throw refused(entryField(index, 'bornOn'), messages.bornOnTooYoung);
    }
  });
  if (requirements.contact.includes('contactEmail') && !contactEmail) throw refused('contactEmail', messages.emailMissing);
  if (requirements.contact.includes('contactPhone') && !contactPhone) throw refused('contactPhone', messages.phoneInvalid);
}

/**
 * The quote's requirements, checked against the purchase's details (the purchase's INVALID_TRAVELER check after the
 * kind's name rule). A supplier that declared requirements the domain cannot state (no travel date for its age rule)
 * is never booked blind: PROVIDER_UNAVAILABLE.
 */
export function quoteTravelerRequirements(offer, details) {
  const requirements = publicRequirements(offer);
  if (!requirements && declaresRequirements(offer)) {
    throw new ServiceError('PROVIDER_UNAVAILABLE', 503, 'The provider is temporarily unavailable.');
  }
  checkTravelerDetails(requirements, details);
  return requirements;
}

/** The lead traveler's name, stored as passengerName so the receipt and support see who travels. */
export const leadTravelerName = travelers => travelers?.length ? travelers[0].givenName + ' ' + travelers[0].familyName : undefined;

/**
 * The plaintext the purchase encrypts into SUPPLIER_TRAVELERS_FIELD: the travelers with only their listed fields, and
 * the contact the supplier needs, in the port's CreateOrderRequest shape.
 */
export function supplierTravelersValue(travelers, { contactEmail, contactPhone }) {
  return JSON.stringify({ travelers, contact: { ...(contactEmail ? { email: contactEmail } : {}), ...(contactPhone ? { phoneNumber: contactPhone } : {}) } });
}

/** The details the order worker passes to create(): {travelers, contact}, or undefined when none were stored. */
export async function storedTravelerDetails(security, booking) {
  const envelope = booking.traveler_fields?.[SUPPLIER_TRAVELERS_FIELD];
  if (!envelope) return undefined;
  const value = JSON.parse(await security.decryptField({ recordId: booking.id, field: SUPPLIER_TRAVELERS_FIELD, envelope }));
  return { travelers: value.travelers, contact: value.contact };
}

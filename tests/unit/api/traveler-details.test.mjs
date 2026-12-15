// Traveler details a supplier needs to book (contract v1.2.6): the server rules every client mirrors. Pure functions,
// no database. The adapter declares what it needs on offer.details.travelerRequirements; the domain publishes the
// requirements on the quote, parses Purchase.travelers and Purchase.contactPhone, and checks them against the quote.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  checkTravelerDetails, parseContactPhone, parseTravelers, publicRequirements, travelerDetailsMessages as messages,
} from '../../../services/api/src/modules/bookings/traveler-details.mjs';

const flightOffer = (passengers = 2) => ({ id: 'flight-duffel-x', kind: 'flight', details: { startDate: '2027-03-15', passengers,
  travelerRequirements: { travelers: passengers, fields: ['title', 'givenName', 'familyName', 'gender', 'bornOn'],
    contact: ['contactEmail', 'contactPhone'], minimumAge: 18 } } });
const hotelOffer = () => ({ id: 'hotel-duffel-x', kind: 'hotel', details: { checkIn: '2027-03-15', startDate: '2027-03-15',
  travelerRequirements: { travelers: 1, fields: ['givenName', 'familyName'], contact: ['contactEmail', 'contactPhone'] } } });
const adult = (extra = {}) => ({ title: 'ms', givenName: 'Ada', familyName: 'Lovelace', gender: 'f', bornOn: '1990-05-01', ...extra });
const refused = (field, message) => ({ code: 'INVALID_TRAVELER', status: 400, ...(message ? { message } : {}), details: { field } });

test('the quote publishes what the supplier needs, with the adult date-of-birth range from the first travel date', () => {
  assert.deepEqual(publicRequirements(flightOffer()), {
    travelers: 2, fields: ['title', 'givenName', 'familyName', 'gender', 'bornOn'], contact: ['contactEmail', 'contactPhone'],
    bornOnEarliest: '1907-03-15', bornOnLatest: '2009-03-15',
  });
  // Hotels never ask for a date of birth, so no range is sent.
  assert.deepEqual(publicRequirements(hotelOffer()), { travelers: 1, fields: ['givenName', 'familyName'], contact: ['contactEmail', 'contactPhone'] });
  // A leap-day departure: 18 years earlier has no 29 February, so the last day of February is the latest birth date.
  const leap = flightOffer(1);
  leap.details.startDate = '2028-02-29';
  assert.equal(publicRequirements(leap).bornOnLatest, '2010-02-28');
  // Mock offers (and any supplier that declares nothing) carry no requirements.
  assert.equal(publicRequirements({ id: 'hotel-refund', kind: 'hotel', details: {} }), undefined);
  // Unknown or malformed declarations are dropped, never guessed.
  assert.equal(publicRequirements({ details: { travelerRequirements: { travelers: 0, fields: ['givenName'], contact: [] } } }), undefined);
  assert.deepEqual(publicRequirements({ details: { startDate: '2027-03-15', travelerRequirements: { travelers: 1, fields: ['givenName', 'familyName', 'shoeSize'], contact: ['fax'] } } }),
    { travelers: 1, fields: ['givenName', 'familyName'], contact: [] });
});

test('Purchase.travelers is parsed before the quote is read: shape, names, titles, genders and dates', () => {
  assert.equal(parseTravelers(undefined), undefined);
  assert.deepEqual(parseTravelers([adult({ givenName: '  Ada  ', familyName: ' Lovelace ' })]), [adult()]);
  assert.deepEqual(parseTravelers([{ givenName: 'Ada', familyName: 'Lovelace' }]), [{ givenName: 'Ada', familyName: 'Lovelace' }]);
  assert.throws(() => parseTravelers('Ada'), refused('travelers'));
  assert.throws(() => parseTravelers([]), refused('travelers'));
  assert.throws(() => parseTravelers(Array.from({ length: 10 }, () => adult())), refused('travelers'));
  assert.throws(() => parseTravelers([adult(), null]), refused('travelers[1]'));
  assert.throws(() => parseTravelers([adult({ passport: 'X1' })]), refused('travelers[0]'));
  assert.throws(() => parseTravelers([adult({ givenName: '' })]), refused('travelers[0].givenName', messages.givenNameMissing));
  assert.throws(() => parseTravelers([adult({ familyName: '   ' })]), refused('travelers[0].familyName', messages.familyNameMissing));
  assert.throws(() => parseTravelers([adult(), adult({ familyName: 'x'.repeat(61) })]), refused('travelers[1].familyName', messages.nameTooLong));
  assert.deepEqual(parseTravelers([adult({ familyName: 'x'.repeat(60) })])[0].familyName, 'x'.repeat(60));
  for (const unsafe of ['Ada\nLovelace', 'Ada\u200bLovelace', 'Ada\u2028', 'Ada\ud800']) {
    assert.throws(() => parseTravelers([adult({ givenName: unsafe })]), refused('travelers[0].givenName', messages.nameHidden), JSON.stringify(unsafe));
  }
  assert.throws(() => parseTravelers([adult({ title: 'sir' })]), refused('travelers[0].title', messages.titleMissing));
  assert.throws(() => parseTravelers([adult({ gender: 'x' })]), refused('travelers[0].gender', messages.genderMissing));
  for (const bornOn of ['1990-02-30', '1990-5-1', '01/05/1990', 19900501]) {
    assert.throws(() => parseTravelers([adult({ bornOn })]), refused('travelers[0].bornOn', messages.bornOnInvalid), String(bornOn));
  }
});

test('contactPhone is E.164 as sent; clients remove spaces and punctuation first', () => {
  assert.equal(parseContactPhone(undefined), undefined);
  assert.equal(parseContactPhone(''), undefined);
  assert.equal(parseContactPhone('+14165550100'), '+14165550100');
  for (const phone of ['4165550100', '+1 416 555 0100', '+0123456789', '+1234', '+1234567890123456', 14165550100]) {
    assert.throws(() => parseContactPhone(phone), refused('contactPhone', messages.phoneInvalid), String(phone));
  }
});

test('the details must match the quote: every traveler, every listed field, the adult range and the contact', () => {
  const flight = publicRequirements(flightOffer());
  const contact = { contactEmail: 'ada@example.invalid', contactPhone: '+14165550100' };
  assert.doesNotThrow(() => checkTravelerDetails(flight, { travelers: [adult(), adult({ title: 'mr', gender: 'm', givenName: 'Alan' })], ...contact }));
  assert.throws(() => checkTravelerDetails(flight, { travelers: undefined, ...contact }), refused('travelers', messages.everyPassenger));
  assert.throws(() => checkTravelerDetails(flight, { travelers: [adult()], ...contact }), refused('travelers', messages.everyPassenger));
  const { gender: _gender, ...noGender } = adult();
  assert.throws(() => checkTravelerDetails(flight, { travelers: [adult(), noGender], ...contact }), refused('travelers[1].gender', messages.genderMissing));
  const { title: _title, ...noTitle } = adult();
  assert.throws(() => checkTravelerDetails(flight, { travelers: [noTitle, adult()], ...contact }), refused('travelers[0].title', messages.titleMissing));
  const { bornOn: _bornOn, ...noBirth } = adult();
  assert.throws(() => checkTravelerDetails(flight, { travelers: [adult(), noBirth], ...contact }), refused('travelers[1].bornOn', messages.bornOnInvalid));
  // 18 on the travel date is allowed; a day younger is not. Before the earliest date reads as an invalid date.
  assert.doesNotThrow(() => checkTravelerDetails(flight, { travelers: [adult({ bornOn: '2009-03-15' }), adult()], ...contact }));
  assert.throws(() => checkTravelerDetails(flight, { travelers: [adult({ bornOn: '2009-03-16' }), adult()], ...contact }),
    refused('travelers[0].bornOn', messages.bornOnTooYoung));
  assert.throws(() => checkTravelerDetails(flight, { travelers: [adult({ bornOn: '1907-03-14' }), adult()], ...contact }),
    refused('travelers[0].bornOn', messages.bornOnInvalid));
  assert.throws(() => checkTravelerDetails(flight, { travelers: [adult(), adult()], contactEmail: 'ada@example.invalid' }),
    refused('contactPhone', messages.phoneInvalid));
  assert.throws(() => checkTravelerDetails(flight, { travelers: [adult(), adult()], contactPhone: '+14165550100' }),
    refused('contactEmail', messages.emailMissing));

  // A hotel lead guest: names only, never a date of birth; details it does not list are refused, not stored.
  const hotel = publicRequirements(hotelOffer());
  assert.doesNotThrow(() => checkTravelerDetails(hotel, { travelers: [{ givenName: 'Ada', familyName: 'Lovelace' }], ...contact }));
  assert.throws(() => checkTravelerDetails(hotel, { travelers: [{ givenName: 'Ada', familyName: 'Lovelace', bornOn: '1990-05-01' }], ...contact }),
    refused('travelers[0].bornOn'));

  // A quote without requirements: today's checkout. Travelers sent anyway are refused; a phone is ignored.
  assert.doesNotThrow(() => checkTravelerDetails(undefined, { travelers: undefined }));
  assert.doesNotThrow(() => checkTravelerDetails(undefined, { travelers: undefined, contactPhone: '+14165550100' }));
  assert.throws(() => checkTravelerDetails(undefined, { travelers: [adult()] }), refused('travelers', messages.notTaken));
});

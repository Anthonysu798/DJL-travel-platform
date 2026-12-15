import { ServiceError } from '../../errors.mjs';
import { parseEmail } from '../../security/email.mjs';
import { isSafeName } from '../../security/names.mjs';

// Traveler details captured at purchase. Both are optional unless the kind requires them; when present they
// must be usable.

export const defaultNameRule = Object.freeze({ min: 2, max: 90, message: 'Enter a valid passenger name.' });
// The widest name any kind accepts. Purchase parses with this before the quote (and so the kind) is known,
// then applies the kind's own rule with travelerName().
export const anyKindNameRule = Object.freeze({ min: 1, max: 90, message: defaultNameRule.message });

const invalidName = message => new ServiceError('INVALID_TRAVELER', 400, message, { field: 'passengerName' });

// Passenger and lead-driver names follow the same rule as saved account names (security/core.mjs isSafeName, defined in
// security/names.mjs): no controls, format characters, line or paragraph separators, or lone surrogates.
export function cleanName(value, rule = defaultNameRule) {
  if (value == null || value === '') return undefined;
  if (typeof value !== 'string' || value.trim().length < rule.min || value.length > rule.max || !isSafeName(value)) {
    throw invalidName(rule.message);
  }
  return value.trim();
}

/**
 * The kind's rule for an already parsed name: required for kinds that list passengerName in
 * requiredTravelerFields (the lead driver of a car), and bounded by the kind's travelerRules.
 */
export function travelerName(name, module) {
  const rule = module.travelerRules?.passengerName ?? defaultNameRule;
  if (name === undefined) {
    if (module.requiredTravelerFields.includes('passengerName')) throw invalidName(rule.message);
    return undefined;
  }
  if (name.length < rule.min || name.length > rule.max) throw invalidName(rule.message);
  return name;
}

// The booking contact email follows the same rule as account and sign-up emails (security/email.mjs parseEmail): one
// plausible address of at most 254 characters with no whitespace, control (Cc) or format (Cf) characters such as bidi
// overrides, and no lone surrogates, so the address staff reveal is the one the traveler typed and reads the same way.
export function cleanEmail(value) {
  if (value == null || value === '') return undefined;
  const email = parseEmail(value);
  if (!email) throw new ServiceError('INVALID_TRAVELER', 400, 'Enter a valid contact email.', { field: 'contactEmail' });
  return email;
}

export function acceptedTotal(value) {
  if (!Number.isSafeInteger(value) || value <= 0) {
    throw new ServiceError('INVALID_PRICE', 400, 'Accept the quoted total before payment.', { field: 'acceptedTotalMinor' });
  }
  return value;
}

// An opaque payment method reference issued by the payment provider's client SDK (tok_..., pm_...). The domain
// only checks its shape; whether the provider accepts it is decided by paymentsProvider.verifyPaymentMethod (and then
// authorize). Starting with a letter keeps raw card numbers (all digits) out of the request fingerprint and the
// provider call.
const paymentMethodPattern = /^[A-Za-z][A-Za-z0-9_-]{2,254}$/;

export function paymentMethodRef(value) {
  if (typeof value !== 'string' || !paymentMethodPattern.test(value)) {
    throw new ServiceError('INVALID_PAYMENT_TOKEN', 400, 'Select a mock payment method.');
  }
  return value;
}

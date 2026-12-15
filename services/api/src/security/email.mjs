// Email address rules shared by traveler sign-up, password sign-in and saved
// traveler details. Raw input is bounded before Unicode normalization so an
// oversized value costs nothing, and only a single plausible address passes.

export const maxRawEmail = 320;
export const maxEmail = 254;
const shape = /^[^@]+@[^@]+\.[^@.]+$/;

// Returns the NFKC-normalized, trimmed address, or null when it is not a
// single plausible address. Case is preserved; callers that key on the
// address lower-case it themselves.
export function parseEmail(raw) {
  if (typeof raw !== 'string' || raw.length > maxRawEmail) return null;
  const email = raw.normalize('NFKC').trim();
  // Format characters (bidi overrides, zero-width joiners) and lone surrogates are refused as well, so an
  // address cannot display differently from the one that is stored and keyed.
  if (email.length > maxEmail || /[\s\p{Cc}\p{Cf}]/u.test(email) || !email.isWellFormed() || !shape.test(email)) return null;
  return email;
}

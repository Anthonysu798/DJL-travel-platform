// The one rule for every person name the platform stores: saved account names (security/core.mjs) and the passenger or
// lead-driver name captured at purchase (modules/bookings/validation.mjs). Dependency-free on purpose, so validation
// modules can share it without loading the identity and passkey code; security/core.mjs re-exports it.
//
// Refused: controls (Cc), invisible format characters such as bidi overrides and zero-width joiners (Cf), and line or
// paragraph separators (Zl, Zp). They can reorder or hide text where staff or the traveler later read the name. Lone
// surrogates are refused too: they cannot be stored as UTF-8. (ZWNJ/ZWJ in names is an open product question; until it
// is decided they stay refused with the rest of Cf.)
const unsafeNameCharacters = /[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/u;

export function isSafeName(name) {
  return typeof name === 'string' && name.isWellFormed() && !unsafeNameCharacters.test(name);
}

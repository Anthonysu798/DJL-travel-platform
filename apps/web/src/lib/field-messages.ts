// Every inline message the traveler forms share with the mobile app, one constant per rule, named and worded exactly
// as apps/mobile/lib/core/validation/field_rules.dart (FieldMessages) and
// apps/mobile/lib/features/cars/domain/rental_rules.dart (RentalRules) word them (V11-MOB.2, PM decision 40). Where
// the API words a rule, that wording wins; where only one client had a rule, the other adopts it with this wording.
// The forms import these constants, so this file is the web side of the message parity check
// (tests/contract/limits-parity.test.mjs compares the two apps in both directions).
//
// The texts are plain literals (no interpolation) so a parity test can read them as written; field-messages.test.ts
// checks each number against the limit the form enforces.

export const fieldMessages = {
  // Checkout traveler name, hotels and flights (optional, 2-90 characters when given): mobile's rules and wording.
  travelerNameHidden: "Remove line breaks and hidden characters from the name.",
  travelerNameShort: "Enter at least 2 characters for the traveler name.",
  travelerNameLong: "Use 90 characters or fewer.",

  // Car lead driver (required, 1-80 characters): the API's travelerRules message (kinds/car.mjs) for any name it
  // refuses, too long included.
  leadDriverMissing: "Enter the lead driver's name as it appears on their licence.",
  leadDriverInvalid: "Enter the lead driver's name as it appears on their licence (up to 80 characters).",

  // Checkout contact email (optional).
  contactEmailInvalid: "Enter a contact email like name@example.com, or leave it blank.",
  emailLong: "Use 254 characters or fewer.",

  // Saved traveler details (account). An email the browser does not read as one gets emailShape; one it accepts but
  // the API's saved-email shape refuses gets savedEmailInvalid, the API's wording.
  savedNameMissing: "Enter your full name to save your details.",
  savedNameShort: "Enter your full name as it appears on your ID.",
  savedNameLong: "Use 90 characters or fewer.",
  savedEmailMissing: "Enter your email address to save your details.",
  savedEmailInvalid: "Enter a valid email address.",

  // Account emails and passwords. The too-long password text is the API's (security/travelers.mjs).
  emailShape: "Enter an email address like name@example.com.",
  signInEmailMissing: "Enter the email address you signed up with.",
  newAccountEmailMissing: "Enter an email address for your account.",
  signInPasswordMissing: "Enter your password.",
  newPasswordMissing: "Create a password for your account.",
  newPasswordLong: "Use 128 characters or fewer for your password.",

  // Hotel and flight search. destinationLong and destinationHidden are the API's wording (kinds/hotel.mjs
  // parseSearch, PM decisions 50 and 55).
  destinationMissing: "Enter a destination.",
  destinationLong: "Enter a destination of up to 100 characters.",
  destinationHidden: "Remove hidden characters from the destination.",
  sameAirports: "Choose a different arrival airport.",
  checkInPast: "Choose a check-in date from today onward.",
  checkOutOrder: "Choose a checkout date after check-in.",
  stayLength: "Choose a stay of 1 to 30 nights.",
  departPast: "Choose a departure date from today onward.",
  returnOrder: "Choose a return date after departure.",
  returnLength: "Choose a return date within 365 days of departure.",
} as const;

/** "Use at least 15 characters: N more to go." (FieldMessages.newPasswordShort). */
export function newPasswordShort(more: number) {
  return `Use at least 15 characters: ${more} more to go.`;
}

/** Car search messages, the API's wording (kinds/car.mjs, validation/dates.mjs), as RentalRules words them. */
export const rentalMessages = {
  sameCountry: "Return the car in the same country as pick-up.",
  counterHours: "Pick-up counters are open 07:00–23:00 local time.",
  futurePickup: "Choose a pick-up time in the future.",
  horizon: "Choose dates within the next 18 months.",
  dropoffOrder: "Choose a drop-off after pick-up.",
  rentalLength: "Choose a rental of 1 to 30 days.",
  clockChange: "This local time does not exist because of a clock change. Choose another time.",
  driverAge: "Drivers must be 21 or older. Choose an age band of 21–24, 25–69 or 70+.",
} as const;

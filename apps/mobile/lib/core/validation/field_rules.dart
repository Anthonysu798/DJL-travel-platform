/// Which name rule applies to the lead traveler at checkout.
enum TravelerNameRule {
  /// Hotels and flights: optional, 2–90 characters when given.
  traveler,

  /// Car rentals: required, the lead driver's name as written on their
  /// licence, 1–80 characters.
  leadDriver,
}

/// Every inline message the mobile forms show, one constant per rule and
/// worded exactly as the web shows it (V11-MOB.2, PM decision 40). Where the
/// API words a rule, that wording wins; where only one client had a rule,
/// the other adopts it with this wording. Each group names the web source
/// that holds the same text, so the contract parity test can compare them
/// in both directions. Car search messages live in RentalRules.
///
/// The texts are plain literals (no interpolation) so the parity test reads
/// them as written; field_rules_test checks each number against its limit.
abstract final class FieldMessages {
  // Checkout traveler name, hotels and flights (optional). The web adds
  // these rules with this wording to checkout-form.tsx (decision 40).
  static const travelerNameHidden =
      'Remove line breaks and hidden characters from the name.';
  static const travelerNameShort =
      'Enter at least 2 characters for the traveler name.';
  static const travelerNameLong = 'Use 90 characters or fewer.';

  // Car lead driver (required): web car-view.tsx carTraveler.missing and
  // .invalid, and the API's travelerRules message (kinds/car.mjs), which
  // also refuses a name over 80 characters.
  static const leadDriverMissing =
      "Enter the lead driver's name as it appears on their licence.";
  static const leadDriverInvalid =
      "Enter the lead driver's name as it appears on their licence (up to 80 characters).";

  // Checkout contact email (optional): web checkout-form.tsx
  // contactEmailMessage, and the default tooLong of form-validation.tsx.
  static const contactEmailInvalid =
      'Enter a contact email like name@example.com, or leave it blank.';
  static const emailLong = 'Use 254 characters or fewer.';

  // Saved traveler details (account): web account-panel.tsx detailsRules.
  // An email the browser does not read as one gets emailShape (the web's
  // type="email" message); one it accepts but the API's saved-email shape
  // refuses gets savedEmailInvalid (savedEmailMessage, the API's wording).
  static const savedNameMissing = 'Enter your full name to save your details.';
  static const savedNameShort =
      'Enter your full name as it appears on your ID.';
  static const savedNameLong = 'Use 90 characters or fewer.';
  static const savedEmailMissing =
      'Enter your email address to save your details.';
  static const savedEmailInvalid = 'Enter a valid email address.';

  // Account emails: web account-panel.tsx signInRules and createRules, and
  // form-validation.tsx's type="email" message.
  static const emailShape = 'Enter an email address like name@example.com.';
  static const signInEmailMissing =
      'Enter the email address you signed up with.';
  static const newAccountEmailMissing =
      'Enter an email address for your account.';

  // Passwords: web account-panel.tsx; the too-long text is the API's
  // (security/travelers.mjs).
  static const signInPasswordMissing = 'Enter your password.';
  static const newPasswordMissing = 'Create a password for your account.';
  static const newPasswordLong =
      'Use 128 characters or fewer for your password.';

  /// "Use at least 15 characters: N more to go." (web createRules).
  static String newPasswordShort(int more) =>
      'Use at least 15 characters: $more more to go.';

  // Hotel and flight search: web hotels/search-validation.ts.
  static const destinationMissing = 'Enter a destination.';
  static const sameAirports = 'Choose a different arrival airport.';
  static const checkInPast = 'Choose a check-in date from today onward.';
  static const checkOutOrder = 'Choose a checkout date after check-in.';
  static const stayLength = 'Choose a stay of 1 to 30 nights.';
  static const departPast = 'Choose a departure date from today onward.';
  static const returnOrder = 'Choose a return date after departure.';
  static const returnLength =
      'Choose a return date within 365 days of departure.';

  // A hotel destination over 100 characters: the API's refusal, as the API
  // words it (travel kinds/hotel.mjs parseSearch). The web's hotel search
  // form shows the same text from fieldMessages (PM decision 50).
  static const destinationLong = 'Enter a destination of up to 100 characters.';

  // A hotel destination with control or format characters (line breaks,
  // tabs, zero-width or bidi characters): the API's own refusal (travel
  // kinds/hotel.mjs parseSearch), checked before the length. The web's hotel
  // search form shows the same text from fieldMessages (PM decision 55).
  static const destinationHidden =
      'Remove hidden characters from the destination.';
}

/// Field rules that mirror the API's validation, with the web app's wording
/// ([FieldMessages]).
///
/// Each rule returns null when the value is acceptable, or one plain-language
/// message to show under the field. The server stays authoritative: these
/// checks only save a round trip and explain problems before submission.
abstract final class FieldRules {
  /// Passenger name limits (services/api bookings `cleanName`).
  static const nameMin = 2;
  static const nameMax = 90;

  /// Email length limit used by every API email check.
  static const emailMax = 254;

  /// Traveler password limits (services/api security/travelers.mjs).
  static const passwordMin = 15;
  static const passwordMax = 128;

  static final _controlOrFormat = RegExp(r'[\p{Cc}\p{Cf}]', unicode: true);
  static final _spaceOrControl = RegExp(r'[\s\p{Cc}]', unicode: true);
  static final _contactEmail = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _accountEmail = RegExp(r'^[^@]+@[^@]+\.[^@.]+$');

  /// What a browser accepts in an `<input type="email">` (the HTML
  /// standard's "valid email address"), which the web's saved-details form
  /// checks before the API's shape.
  static final _browserEmail = RegExp(
    r"^[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*$",
  );

  /// The checkout traveler or passenger name (hotels and flights): optional,
  /// 2–90 characters when given, no line breaks or hidden characters.
  static String? travelerName(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return null;
    if (_controlOrFormat.hasMatch(value)) {
      return FieldMessages.travelerNameHidden;
    }
    if (value.length < nameMin) return FieldMessages.travelerNameShort;
    if (value.length > nameMax) return FieldMessages.travelerNameLong;
    return null;
  }

  /// The name in saved traveler details: required (the API stores a profile
  /// only with a name and an email), 2–90 characters, no line breaks or
  /// hidden characters.
  static String? savedName(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return FieldMessages.savedNameMissing;
    if (_controlOrFormat.hasMatch(value)) {
      return FieldMessages.travelerNameHidden;
    }
    if (value.length < nameMin) return FieldMessages.savedNameShort;
    if (value.length > nameMax) return FieldMessages.savedNameLong;
    return null;
  }

  /// Lead driver name limits (services/api kinds/car.mjs travelerRules).
  static const driverNameMax = 80;

  /// The car rental lead driver: required, 1–80 characters, no line breaks
  /// or hidden characters, in the web's and the API's wording (PM decision
  /// 40). Over 80 characters (a longer saved name filled in) is the API's
  /// refusal, which the web shows under the field too.
  static String? leadDriverName(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return FieldMessages.leadDriverMissing;
    if (value.length > driverNameMax || _controlOrFormat.hasMatch(value)) {
      return FieldMessages.leadDriverInvalid;
    }
    return null;
  }

  /// The checkout contact email (bookings `cleanEmail`): optional.
  static String? contactEmail(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return null;
    if (value.length > emailMax) return FieldMessages.emailLong;
    if (!_contactEmail.hasMatch(value)) {
      return FieldMessages.contactEmailInvalid;
    }
    return null;
  }

  /// The email in saved traveler details: required, then the browser's
  /// email check and the API's saved-email shape, as the web form runs them.
  static String? savedEmail(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return FieldMessages.savedEmailMissing;
    if (value.length > emailMax) return FieldMessages.emailLong;
    if (!_browserEmail.hasMatch(value)) return FieldMessages.emailShape;
    if (!_accountEmail.hasMatch(value)) return FieldMessages.savedEmailInvalid;
    return null;
  }

  /// The email on the password sign-in form.
  static String? signInEmail(String raw) =>
      _accountEmailRule(raw, missing: FieldMessages.signInEmailMissing);

  /// The password on the sign-in form. Only presence is checked so the form
  /// never hints at account rules.
  static String? signInPassword(String raw) =>
      raw.isEmpty ? FieldMessages.signInPasswordMissing : null;

  /// The email for a new account.
  static String? newAccountEmail(String raw) =>
      _accountEmailRule(raw, missing: FieldMessages.newAccountEmailMissing);

  /// A new account password: 15–128 characters. The server also rejects
  /// predictable passwords, which only it can judge.
  static String? newPassword(String raw) {
    if (raw.isEmpty) return FieldMessages.newPasswordMissing;
    final length = passwordLength(raw);
    if (length < passwordMin) {
      return FieldMessages.newPasswordShort(passwordMin - length);
    }
    if (length > passwordMax) return FieldMessages.newPasswordLong;
    return null;
  }

  /// Password length in Unicode code points. The server counts NFKC
  /// characters; for the composed text keyboards produce the counts match, and
  /// the server's own message covers any remaining difference.
  static int passwordLength(String raw) => raw.runes.length;

  /// Longest hotel destination the API accepts (travel kinds/hotel.mjs).
  /// The app sends the destination trimmed, and the API counts what it
  /// receives in UTF-16 code units, as Dart's String.length does.
  static const destinationMax = 100;

  /// The hotel search destination: required, no control or format
  /// characters (PM decision 55), and at most [destinationMax] characters
  /// after trimming (PM decision 50), in the API's wording and order.
  static String? destination(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return FieldMessages.destinationMissing;
    if (_controlOrFormat.hasMatch(value)) {
      return FieldMessages.destinationHidden;
    }
    if (value.length > destinationMax) return FieldMessages.destinationLong;
    return null;
  }

  /// Flight origin and destination must differ.
  static String? differentAirports(String origin, String destination) =>
      origin == destination ? FieldMessages.sameAirports : null;

  /// The second date of a range must follow the first.
  static String? dateOrder(DateTime start, DateTime end, {required bool stay}) {
    if (end.isAfter(start)) return null;
    return stay ? FieldMessages.checkOutOrder : FieldMessages.returnOrder;
  }

  /// Longest hotel stay the API accepts (travel kinds/hotel.mjs).
  static const maxStayNights = 30;

  /// Longest round trip the API accepts (travel kinds/flight.mjs).
  static const maxReturnDays = 365;

  /// Hotel dates, checked in the web's order: check-in from [today] onward,
  /// check-out after check-in, then at most [maxStayNights] nights.
  static String? stayDates(
    DateTime checkIn,
    DateTime checkOut, {
    required DateTime today,
  }) {
    if (_daysBetween(today, checkIn) < 0) {
      return FieldMessages.checkInPast;
    }
    final order = dateOrder(checkIn, checkOut, stay: true);
    if (order != null) return order;
    if (_daysBetween(checkIn, checkOut) > maxStayNights) {
      return FieldMessages.stayLength;
    }
    return null;
  }

  /// Flight dates: departure from [today] onward and, for a round trip
  /// ([returnDate] not null), a return after departure and within
  /// [maxReturnDays] days of it.
  static String? flightDates(
    DateTime depart,
    DateTime? returnDate, {
    required DateTime today,
  }) {
    if (_daysBetween(today, depart) < 0) {
      return FieldMessages.departPast;
    }
    if (returnDate == null) return null;
    final order = dateOrder(depart, returnDate, stay: false);
    if (order != null) return order;
    if (_daysBetween(depart, returnDate) > maxReturnDays) {
      return FieldMessages.returnLength;
    }
    return null;
  }

  /// Whole calendar days from [start] to [end], ignoring the time of day and
  /// daylight-saving shifts.
  static int _daysBetween(DateTime start, DateTime end) => DateTime.utc(
    end.year,
    end.month,
    end.day,
  ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;

  static String? _accountEmailRule(String raw, {required String missing}) {
    final value = raw.trim();
    if (value.isEmpty) return missing;
    if (value.length > emailMax) return FieldMessages.emailLong;
    if (_spaceOrControl.hasMatch(value) || !_accountEmail.hasMatch(value)) {
      return FieldMessages.emailShape;
    }
    return null;
  }
}

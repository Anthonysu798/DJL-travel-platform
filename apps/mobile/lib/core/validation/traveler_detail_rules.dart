/// The traveler details a supplier needs (contract v1.2.6,
/// Quote.travelerRequirements): the rules and the API's exact sentences.
///
/// The API (services/api modules/bookings) refuses the same values with the
/// same sentences and names the field (`travelers[<index>].<field>`,
/// contactPhone, contactEmail). These checks only save a round trip.
library;

/// The sentences, worded as the API and the web checkout word them.
abstract final class TravelerDetailMessages {
  static const givenNameMissing = 'Enter the given names.';
  static const familyNameMissing = 'Enter the family name.';
  static const nameLong = 'Enter a name of up to 60 characters.';
  static const nameHidden =
      'Remove line breaks and hidden characters from the name.';
  static const titleMissing = 'Select a title.';
  static const genderMissing = 'Select a gender.';
  static const bornOnInvalid = 'Enter a valid date of birth.';
  static const bornOnTooLate =
      'Every passenger must be 18 or older on the travel date.';
  static const phoneInvalid =
      'Enter a phone number with the country code, for example +1 416 555 0100.';
  static const contactEmailMissing = 'Enter a contact email.';
  static const contactEmailInvalid = 'Enter a valid contact email.';

  // Server only: the client always sends the entries the quote asks for.
  static const travelersCount = 'Enter details for every passenger.';
  static const travelersNotTaken =
      'This booking does not take passenger details.';

  /// Every sentence the API may send for these fields, trusted as
  /// traveler-facing text (TravelFailure).
  static const all = {
    givenNameMissing,
    familyNameMissing,
    nameLong,
    nameHidden,
    titleMissing,
    genderMissing,
    bornOnInvalid,
    bornOnTooLate,
    phoneInvalid,
    contactEmailMissing,
    travelersCount,
    travelersNotTaken,
  };
}

/// The checks, in the API's order.
abstract final class TravelerDetailRules {
  /// limits.json travelerNamePart.
  static const nameMax = 60;

  /// The wire values of Purchase.travelers[].title and gender, and the
  /// labels the traveler reads.
  static const titles = {
    'mr': 'Mr',
    'ms': 'Ms',
    'mrs': 'Mrs',
    'miss': 'Miss',
    'dr': 'Dr',
  };
  static const genders = {'m': 'Male', 'f': 'Female'};

  static final _controlOrFormat = RegExp(r'[\p{Cc}\p{Cf}]', unicode: true);
  static final _separators = RegExp('[  ]');
  static final _date = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
  static final _e164 = RegExp(r'^\+[1-9][0-9]{6,14}$');
  static final _phonePunctuation = RegExp(r'[\s\-.()]');
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// A given or family name: required, at most [nameMax] after trimming,
  /// no line breaks or hidden characters (nor a lone surrogate).
  static String? name(String raw, {required String missing}) {
    final value = raw.trim();
    if (value.isEmpty) return missing;
    if (_controlOrFormat.hasMatch(value) ||
        _separators.hasMatch(value) ||
        _loneSurrogate(value)) {
      return TravelerDetailMessages.nameHidden;
    }
    if (value.length > nameMax) return TravelerDetailMessages.nameLong;
    return null;
  }

  static String? title(String? value) =>
      titles.containsKey(value) ? null : TravelerDetailMessages.titleMissing;

  static String? gender(String? value) =>
      genders.containsKey(value) ? null : TravelerDetailMessages.genderMissing;

  /// A date of birth: a real YYYY-MM-DD date within [earliest] and
  /// [latest] (both YYYY-MM-DD, from the quote; compared as text, which
  /// orders these dates correctly).
  static String? bornOn(String raw, {String? earliest, String? latest}) {
    final value = raw.trim();
    if (!_realDate(value)) return TravelerDetailMessages.bornOnInvalid;
    if (earliest != null && value.compareTo(earliest) < 0) {
      return TravelerDetailMessages.bornOnInvalid;
    }
    if (latest != null && value.compareTo(latest) > 0) {
      return TravelerDetailMessages.bornOnTooLate;
    }
    return null;
  }

  /// The phone as sent: spaces, dashes, dots and brackets removed.
  static String phoneValue(String raw) => raw.replaceAll(_phonePunctuation, '');

  /// The contact phone: required, E.164 once [phoneValue] has cleaned it.
  static String? phone(String raw) => _e164.hasMatch(phoneValue(raw))
      ? null
      : TravelerDetailMessages.phoneInvalid;

  /// The contact email when the supplier requires one.
  static String? requiredEmail(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return TravelerDetailMessages.contactEmailMissing;
    if (value.length > 254 || !_email.hasMatch(value)) {
      return TravelerDetailMessages.contactEmailInvalid;
    }
    return null;
  }

  static bool _realDate(String value) {
    final match = _date.firstMatch(value);
    if (match == null) return false;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (month < 1 || month > 12 || day < 1) return false;
    final date = DateTime.utc(year, month, day);
    return date.year == year && date.month == month && date.day == day;
  }

  static bool _loneSurrogate(String value) {
    final units = value.codeUnits;
    for (var i = 0; i < units.length; i++) {
      final unit = units[i];
      if (unit >= 0xD800 && unit <= 0xDBFF) {
        if (i + 1 < units.length &&
            units[i + 1] >= 0xDC00 &&
            units[i + 1] <= 0xDFFF) {
          i++;
          continue;
        }
        return true;
      }
      if (unit >= 0xDC00 && unit <= 0xDFFF) return true;
    }
    return false;
  }
}

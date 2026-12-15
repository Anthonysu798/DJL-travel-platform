import 'package:djl_travel/core/validation/field_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('travelerName (checkout, hotels and flights)', () {
    test('length boundaries match the API (2..90)', () {
      expect(
        FieldRules.travelerName('A'),
        'Enter at least 2 characters for the traveler name.',
      );
      expect(FieldRules.travelerName('Al'), isNull);
      expect(FieldRules.travelerName('a' * 90), isNull);
      expect(FieldRules.travelerName('a' * 91), 'Use 90 characters or fewer.');
    });

    test('surrounding spaces are trimmed before counting', () {
      expect(FieldRules.travelerName('  Al  '), isNull);
      expect(
        FieldRules.travelerName(' A '),
        'Enter at least 2 characters for the traveler name.',
      );
    });

    test('control and format characters are rejected', () {
      for (final value in ['Ex\nample', 'Ex\u0000ample', 'Ex​ample']) {
        expect(
          FieldRules.travelerName(value),
          'Remove line breaks and hidden characters from the name.',
          reason: value.codeUnits.toString(),
        );
      }
    });

    test('empty is allowed (the name is optional at checkout)', () {
      expect(FieldRules.travelerName('   '), isNull);
      expect(FieldRules.travelerName(''), isNull);
    });
  });

  group('savedName (account details, web account-panel.tsx)', () {
    test('required, with the web wording', () {
      expect(
        FieldRules.savedName('  '),
        'Enter your full name to save your details.',
      );
      expect(
        FieldRules.savedName('A'),
        'Enter your full name as it appears on your ID.',
      );
      expect(FieldRules.savedName('Al'), isNull);
      expect(FieldRules.savedName('a' * 90), isNull);
      expect(FieldRules.savedName('a' * 91), 'Use 90 characters or fewer.');
      expect(
        FieldRules.savedName('Ex\nample'),
        'Remove line breaks and hidden characters from the name.',
      );
    });
  });

  group('leadDriverName (PM decision 40)', () {
    test('missing has the web and API wording without the limit', () {
      for (final value in ['', '   ']) {
        expect(
          FieldRules.leadDriverName(value),
          "Enter the lead driver's name as it appears on their licence.",
        );
      }
    });

    test('hidden characters and over 80 characters read as the API '
        'refusal', () {
      for (final value in ['Ex\nample', 'Ex\u0000ample', 'a' * 81]) {
        expect(
          FieldRules.leadDriverName(value),
          "Enter the lead driver's name as it appears on their licence "
          '(up to 80 characters).',
          reason: value.length.toString(),
        );
      }
      expect(FieldRules.leadDriverName('A'), isNull);
      expect(FieldRules.leadDriverName('a' * 80), isNull);
      expect(FieldRules.leadDriverName('  Alex Driver  '), isNull);
    });

    test('the old mobile-only wordings are gone', () {
      expect(
        FieldRules.leadDriverName(''),
        isNot(contains('(up to 80 characters)')),
      );
      expect(
        FieldRules.leadDriverName('Ex\nample'),
        isNot(FieldMessages.travelerNameHidden),
      );
    });
  });

  group('contactEmail (checkout, optional)', () {
    final at254 = '${'a' * 242}@example.com';
    final at255 = '${'a' * 243}@example.com';

    test('254 characters pass and 255 fail', () {
      expect(at254.length, 254);
      expect(FieldRules.contactEmail(at254), isNull);
      expect(FieldRules.contactEmail(at255), 'Use 254 characters or fewer.');
    });

    test('optional checkout wording invites leaving it blank', () {
      expect(FieldRules.contactEmail(''), isNull);
      expect(
        FieldRules.contactEmail('name@example'),
        'Enter a contact email like name@example.com, or leave it blank.',
      );
      expect(FieldRules.contactEmail('name@example.com'), isNull);
    });
  });

  group('savedEmail (account details, web account-panel.tsx)', () {
    test('required, with the web wording', () {
      expect(
        FieldRules.savedEmail(' '),
        'Enter your email address to save your details.',
      );
      expect(FieldRules.savedEmail('name@example.com'), isNull);
      expect(
        FieldRules.savedEmail('${'a' * 243}@example.com'),
        'Use 254 characters or fewer.',
      );
    });

    test('what a browser refuses as an email reads as the type="email" '
        'message', () {
      for (final bad in [
        'name',
        'a b@example.com',
        'name@',
        '@example.com',
        'name@example.com.',
        'name@-example.com',
        'a@b@c.com',
      ]) {
        expect(
          FieldRules.savedEmail(bad),
          'Enter an email address like name@example.com.',
          reason: bad,
        );
      }
    });

    test('what a browser accepts but the API shape refuses reads as the '
        "API's message", () {
      expect(
        FieldRules.savedEmail('name@example'),
        'Enter a valid email address.',
      );
      expect(
        FieldRules.savedEmail('name@localhost'),
        'Enter a valid email address.',
      );
    });
  });

  group('FieldMessages', () {
    test('each number in a message is the limit its rule enforces', () {
      expect(
        FieldMessages.travelerNameShort,
        contains('${FieldRules.nameMin}'),
      );
      expect(FieldMessages.travelerNameLong, contains('${FieldRules.nameMax}'));
      expect(FieldMessages.savedNameLong, contains('${FieldRules.nameMax}'));
      expect(
        FieldMessages.leadDriverInvalid,
        contains('up to ${FieldRules.driverNameMax} characters'),
      );
      expect(FieldMessages.emailLong, contains('${FieldRules.emailMax}'));
      expect(
        FieldMessages.newPasswordLong,
        contains('${FieldRules.passwordMax}'),
      );
      expect(
        FieldMessages.newPasswordShort(3),
        'Use at least ${FieldRules.passwordMin} characters: 3 more to go.',
      );
      expect(
        FieldMessages.stayLength,
        contains('1 to ${FieldRules.maxStayNights} nights'),
      );
      expect(
        FieldMessages.returnLength,
        contains('${FieldRules.maxReturnDays} days'),
      );
      expect(
        FieldMessages.destinationLong,
        contains('up to ${FieldRules.destinationMax} characters'),
      );
    });
  });

  group('account emails', () {
    test('sign-in and sign-up have their own missing wording', () {
      expect(
        FieldRules.signInEmail(''),
        'Enter the email address you signed up with.',
      );
      expect(
        FieldRules.newAccountEmail(' '),
        'Enter an email address for your account.',
      );
    });

    test('format follows the identity service rule', () {
      for (final bad in [
        'name',
        'name@',
        'name@example',
        'name@example.',
        'a@b@c',
        'tab\t@x.io',
      ]) {
        expect(
          FieldRules.signInEmail(bad),
          'Enter an email address like name@example.com.',
          reason: bad,
        );
      }
      expect(FieldRules.newAccountEmail('Name@Example.com'), isNull);
      expect(
        FieldRules.newAccountEmail('${'a' * 243}@example.com'),
        'Use 254 characters or fewer.',
      );
    });
  });

  group('passwords', () {
    test('sign-in only checks presence', () {
      expect(FieldRules.signInPassword(''), 'Enter your password.');
      expect(FieldRules.signInPassword('x'), isNull);
    });

    test('new password boundaries (15..128 characters)', () {
      expect(FieldRules.newPassword(''), 'Create a password for your account.');
      expect(
        FieldRules.newPassword('a' * 14),
        'Use at least 15 characters: 1 more to go.',
      );
      expect(FieldRules.newPassword('a' * 15), isNull);
      expect(FieldRules.newPassword('a' * 128), isNull);
      expect(
        FieldRules.newPassword('a' * 129),
        'Use 128 characters or fewer for your password.',
      );
    });

    test('length counts code points, not UTF-16 units', () {
      final emoji = '🧳' * 15;
      expect(emoji.length, 30);
      expect(FieldRules.passwordLength(emoji), 15);
      expect(FieldRules.newPassword(emoji), isNull);
      expect(
        FieldRules.newPassword('🧳' * 14),
        'Use at least 15 characters: 1 more to go.',
      );
    });
  });

  group('search rules', () {
    test('destination is required', () {
      expect(FieldRules.destination('  '), 'Enter a destination.');
      expect(FieldRules.destination('Belize'), isNull);
    });

    // PM decision 50: the API refuses a destination over 100 characters
    // with this sentence (travel kinds/hotel.mjs); the app shows it first.
    test('destination is at most 100 characters, counted after trimming', () {
      const tooLong = 'Enter a destination of up to 100 characters.';
      expect(FieldRules.destinationMax, 100);
      expect(FieldRules.destination('a' * 100), isNull);
      expect(FieldRules.destination('a' * 101), tooLong);
      // The app sends the trimmed text, so surrounding spaces do not count.
      expect(FieldRules.destination('  ${'a' * 100}  '), isNull);
      expect(FieldRules.destination(' ${'a' * 101} '), tooLong);
      // Inner spaces do: they reach the API.
      expect(FieldRules.destination('${'a' * 50} ${'a' * 50}'), tooLong);
      // UTF-16 code units, as the API (JavaScript) counts them: 50 emoji
      // are 100 units, 51 are 102.
      expect(FieldRules.destination('🏝' * 50), isNull);
      expect(FieldRules.destination('🏝' * 51), tooLong);
      // An empty destination is still "missing", never "too long".
      expect(FieldRules.destination(''), 'Enter a destination.');
    });

    // PM decision 55: the API refuses control and format characters in the
    // destination with its own sentence, before the length (travel
    // kinds/hotel.mjs); the app refuses them first, with the same words.
    group('hidden characters in the destination', () {
      const hidden = 'Remove hidden characters from the destination.';

      test('is the API\'s sentence', () {
        expect(FieldMessages.destinationHidden, hidden);
      });

      test('denied: Cc and Cf characters inside the destination', () {
        for (final character in [
          '\u0000', // NUL
          '\n', // line feed
          '\t', // tab
          '\u007f', // DEL
          '\u0085', // next line (C1)
          '\u200b', // zero-width space
          '\u200d', // zero-width joiner
          '\u202e', // right-to-left override
          '\u2066', // left-to-right isolate
          '\u00ad', // soft hyphen
          '\ufeff', // byte order mark
        ]) {
          expect(
            FieldRules.destination('Belize${character}City'),
            hidden,
            reason: 'U+${character.codeUnitAt(0).toRadixString(16)}',
          );
        }
      });

      test('denied: hidden characters are reported before the length', () {
        expect(FieldRules.destination('${'a' * 150}\u200b'), hidden);
        expect(
          FieldRules.destination('a' * 150),
          FieldMessages.destinationLong,
        );
      });

      test('allowed: plain text, accents, symbols, and the surrounding '
          'whitespace the app trims before sending', () {
        for (final destination in [
          'Belize City',
          'Québec City',
          'São Paulo · Brasil',
          '  Toronto\n',
          '\tBanff ',
        ]) {
          expect(
            FieldRules.destination(destination),
            isNull,
            reason: destination,
          );
        }
      });

      test('an empty or blank destination is still "missing"', () {
        expect(FieldRules.destination(' \n '), 'Enter a destination.');
      });
    });

    test('airports must differ', () {
      expect(
        FieldRules.differentAirports('YYZ', 'YYZ'),
        'Choose a different arrival airport.',
      );
      expect(FieldRules.differentAirports('YYZ', 'BZE'), isNull);
    });

    test('date order wording follows the product', () {
      final day = DateTime(2027, 2, 6);
      expect(
        FieldRules.dateOrder(day, day.add(const Duration(days: 1)), stay: true),
        isNull,
      );
      expect(
        FieldRules.dateOrder(day, day, stay: true),
        'Choose a checkout date after check-in.',
      );
      expect(
        FieldRules.dateOrder(day, day, stay: false),
        'Choose a return date after departure.',
      );
    });

    group('stayDates', () {
      final today = DateTime(2027, 1, 7, 9);
      final checkIn = DateTime(2027, 2, 6);

      test('check-in must be today or later', () {
        expect(
          FieldRules.stayDates(
            DateTime(2027, 1, 6),
            DateTime(2027, 1, 8),
            today: today,
          ),
          'Choose a check-in date from today onward.',
        );
        expect(
          FieldRules.stayDates(
            DateTime(2027, 1, 7),
            DateTime(2027, 1, 8),
            today: today,
          ),
          isNull,
        );
      });

      test('check-out must follow check-in', () {
        expect(
          FieldRules.stayDates(checkIn, checkIn, today: today),
          'Choose a checkout date after check-in.',
        );
      });

      test('a stay is 1 to 30 nights (30 allowed, 31 refused)', () {
        expect(
          FieldRules.stayDates(checkIn, DateTime(2027, 3, 8), today: today),
          isNull,
        );
        expect(
          FieldRules.stayDates(checkIn, DateTime(2027, 3, 9), today: today),
          'Choose a stay of 1 to 30 nights.',
        );
      });

      test('nights count calendar days across a daylight-saving change', () {
        // 30 calendar nights spanning the March 2027 clock change.
        expect(
          FieldRules.stayDates(
            DateTime(2027, 3, 1),
            DateTime(2027, 3, 31),
            today: today,
          ),
          isNull,
        );
      });
    });

    group('flightDates', () {
      final today = DateTime(2027, 1, 7, 23, 59);
      final depart = DateTime(2027, 2, 7);

      test('departure must be today or later', () {
        expect(
          FieldRules.flightDates(DateTime(2027, 1, 6), null, today: today),
          'Choose a departure date from today onward.',
        );
        expect(
          FieldRules.flightDates(DateTime(2027, 1, 7), null, today: today),
          isNull,
        );
      });

      test('one way ignores the return date', () {
        expect(FieldRules.flightDates(depart, null, today: today), isNull);
      });

      test('a return follows departure within 365 days', () {
        expect(
          FieldRules.flightDates(depart, depart, today: today),
          'Choose a return date after departure.',
        );
        expect(
          FieldRules.flightDates(depart, DateTime(2028, 2, 7), today: today),
          isNull,
        );
        expect(
          FieldRules.flightDates(depart, DateTime(2028, 2, 8), today: today),
          'Choose a return date within 365 days of departure.',
        );
      });
    });
  });
}

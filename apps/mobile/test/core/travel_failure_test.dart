import 'package:djl_travel/core/travel_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every known code has its own traveler message', () {
    const expected = {
      'offline': 'Connection interrupted. Check your connection and try again.',
      'payment_step_up_required':
          'Complete mock payment verification to continue.',
      'quote_used': 'This quote already belongs to a booking. Check My Trips.',
      'idempotency_conflict':
          'This purchase key already belongs to a different request.',
      'provider_unavailable':
          'Our travel partner is not answering. Try again in a moment.',
      'invalid_dates': 'Choose valid local travel dates and try again.',
      'return_unavailable':
          'This return flight is unavailable. Choose a different return date or fare.',
      'unavailable_return':
          'This return flight is unavailable. Choose a different return date or fare.',
      'not_cancellable':
          'This trip cannot be cancelled online. Check the booking terms.',
      'cancellation_deadline': 'The cancellation deadline has passed.',
      'purchase_unresolved':
          'Check your previous purchase before starting a new one.',
      'payment_declined':
          'The test payment was declined. Choose another test payment and try again.',
      'sold_out': 'This offer is unavailable. Go back to choose another.',
      'offer_unavailable':
          'This offer is unavailable. Go back to choose another.',
      'quote_expired':
          'This offer expired. Request a fresh quote or choose another offer.',
      'offer_expired':
          'This offer expired. Request a fresh quote or choose another offer.',
      'expired':
          'This offer expired. Request a fresh quote or choose another offer.',
      'price_changed':
          'The price changed. Review a fresh quote before you pay.',
      'changed_price':
          'The price changed. Review a fresh quote before you pay.',
      'reprice': 'The price changed. Review a fresh quote before you pay.',
      'not_found':
          'This item is unavailable. Refresh or go back to choose another.',
      'unavailable':
          'This item is unavailable. Refresh or go back to choose another.',
      'unauthorized': 'Sign in to continue.',
      'session_expired': 'Sign in to continue.',
      'forbidden': 'This item is not available to your account.',
      'session_unavailable': 'Check your email and password, then try again.',
      'email_unavailable':
          'An account already uses this email. Sign in instead.',
      'too_many_attempts':
          'Too many attempts. Wait a few minutes, then try again.',
      'rate_limited': 'Too many attempts. Wait a few minutes, then try again.',
      'invalid_details': 'Check the details you entered and try again.',
      'invalid_traveler':
          'Check the traveler name and contact email, then try again.',
      'unsupported_kind':
          'This trip type is not available in this version of the app.',
      'invalid_endpoint':
          'This app is not configured for a secure connection. Install an official build.',
    };
    for (final MapEntry(key: code, value: message) in expected.entries) {
      expect(TravelFailure(code).message, message, reason: code);
    }
    expect(
      const TravelFailure('something_new').message,
      'This action could not be completed. Try again.',
    );
  });

  test('fromResponse keeps a trusted server message as the detail', () {
    final failure = TravelFailure.fromResponse(400, {
      'error': {
        'code': 'INVALID_DETAILS',
        'message': 'Use at least 15 characters for your password.',
      },
    });
    expect(failure.code, 'invalid_details');
    expect(failure.message, 'Use at least 15 characters for your password.');
  });

  test('the server span rules for stays and round trips are trusted', () {
    for (final message in [
      'Choose a stay of 1 to 30 nights.',
      'Choose a return date within 365 days of departure.',
    ]) {
      final failure = TravelFailure.fromResponse(400, {
        'error': {'code': 'INVALID_DATES', 'message': message},
      });
      expect(failure.message, message);
    }
  });

  test('fromResponse drops unknown messages and malformed codes', () {
    final failure = TravelFailure.fromResponse(400, {
      'error': {'code': 'BAD CODE <script>', 'message': 'SELECT * FROM x'},
    });
    expect(failure.code, 'unavailable');
    expect(failure.detail, isNull);
    expect(failure.message, isNot(contains('SELECT')));
  });

  test('fromResponse falls back to the status when there is no body', () {
    expect(TravelFailure.fromResponse(401, null).code, 'unauthorized');
    expect(TravelFailure.fromResponse(403, 'text').code, 'forbidden');
    expect(TravelFailure.fromResponse(503, null).uncertain, isTrue);
    expect(TravelFailure.fromResponse(409, null).uncertain, isFalse);
  });

  test('fromResponse keeps a well-formed field on 4xx only', () {
    TravelFailure withField(int status, Object? field) =>
        TravelFailure.fromResponse(status, {
          'error': {'code': 'INVALID_DATES', 'message': 'x', 'field': field},
        });
    expect(withField(400, 'pickupDate').field, 'pickupDate');
    expect(withField(409, 'endDate').field, 'endDate');
    expect(withField(500, 'pickupDate').field, isNull);
    expect(withField(400, 'drop off<script>').field, isNull);
    expect(withField(400, 42).field, isNull);
    expect(withField(400, 'a' * 65).field, isNull);
    expect(TravelFailure.fromResponse(400, null).field, isNull);
  });

  test('Retry-After is read as whole seconds on 429 and 503 only', () {
    TravelFailure at(int status, String? header) =>
        TravelFailure.fromResponse(status, null, retryAfter: header);
    expect(at(429, '60').retryAfter, const Duration(seconds: 60));
    expect(at(503, ' 2 ').retryAfter, const Duration(seconds: 2));
    expect(at(429, '99999').retryAfter, const Duration(seconds: 99999));
    expect(at(429, '100000').retryAfter, isNull);
    expect(at(429, '0').retryAfter, isNull);
    expect(at(429, '-5').retryAfter, isNull);
    expect(at(429, '1.5').retryAfter, isNull);
    expect(at(429, 'Wed, 21 Oct 2026 07:28:00 GMT').retryAfter, isNull);
    expect(at(429, null).retryAfter, isNull);
    expect(at(400, '60').retryAfter, isNull);
    expect(at(500, '60').retryAfter, isNull);
  });

  // PM decision 53: a 429 that carries Retry-After says only
  // "Too many attempts."; the RetryWait countdown gives the time.
  group('rate limited (PM decision 53)', () {
    test('allowed: with Retry-After the notice is "Too many attempts."', () {
      final failure = TravelFailure.fromResponse(429, {
        'error': {
          'code': 'RATE_LIMITED',
          'message': 'Too many requests. Try again in 30 seconds.',
        },
      }, retryAfter: '30');
      expect(failure.code, 'rate_limited');
      expect(failure.retryAfter, const Duration(seconds: 30));
      expect(failure.message, 'Too many attempts.');
      expect(failure.message, TravelFailure.rateLimitedWaitMessage);
      // A bare 429 is rate_limited too.
      expect(
        TravelFailure.fromResponse(429, null, retryAfter: '5').message,
        'Too many attempts.',
      );
      // An upstream throttle (RATE_LIMITED at 503) is decided by its code.
      expect(
        TravelFailure.fromResponse(503, {
          'error': {'code': 'RATE_LIMITED', 'message': 'x'},
        }, retryAfter: '2').message,
        'Too many attempts.',
      );
    });

    test('denied: without Retry-After the sentence still asks to wait', () {
      for (final header in [null, '0', 'soon', '1.5']) {
        expect(
          TravelFailure.fromResponse(429, null, retryAfter: header).message,
          'Too many attempts. Wait a few minutes, then try again.',
          reason: '$header',
        );
      }
    });

    // Independent review (wave 2l): the password lock is a 429 with
    // Retry-After (the seconds left on the lock) shown beside RetryWait, so
    // its notice leaves the time to the countdown too. Its trusted "Wait 15
    // minutes" sentence would contradict a countdown of what is left.
    test(
      'allowed: the password lock with Retry-After is "Too many attempts."',
      () {
        for (final header in ['900', '120', '1']) {
          final failure = TravelFailure.fromResponse(429, {
            'error': {
              'code': 'TOO_MANY_ATTEMPTS',
              'message': 'Too many attempts. Wait 15 minutes, then try again.',
            },
          }, retryAfter: header);
          expect(failure.code, 'too_many_attempts');
          expect(failure.message, 'Too many attempts.', reason: header);
        }
        expect(
          const TravelFailure(
            'too_many_attempts',
            retryAfter: Duration(seconds: 9),
          ).message,
          'Too many attempts.',
        );
      },
    );

    test(
      'denied: the password lock without Retry-After keeps its sentence',
      () {
        // The API always sends Retry-After with the lock; without it the
        // trusted sentence (or the code's own) still gives a time to wait.
        expect(
          TravelFailure.fromResponse(429, {
            'error': {
              'code': 'TOO_MANY_ATTEMPTS',
              'message': 'Too many attempts. Wait 15 minutes, then try again.',
            },
          }).message,
          'Too many attempts. Wait 15 minutes, then try again.',
        );
        expect(
          const TravelFailure('too_many_attempts').message,
          'Too many attempts. Wait a few minutes, then try again.',
        );
      },
    );

    test('denied: other codes with Retry-After keep their own sentence', () {
      expect(
        const TravelFailure(
          'service_busy',
          retryAfter: Duration(seconds: 1),
        ).message,
        'The service is busy. Wait a moment, then try again.',
      );
    });
  });

  // PM decision 54: PROVIDER_UNAVAILABLE has its own traveler sentence in
  // place of the generic one, for that code only.
  group('provider unavailable (PM decision 54)', () {
    test(
      'allowed: a 503 PROVIDER_UNAVAILABLE, with or without Retry-After',
      () {
        for (final header in [null, '4']) {
          final failure = TravelFailure.fromResponse(503, {
            'error': {
              'code': 'PROVIDER_UNAVAILABLE',
              'message': 'The provider is temporarily unavailable.',
            },
          }, retryAfter: header);
          expect(
            failure.message,
            'Our travel partner is not answering. Try again in a moment.',
          );
          expect(failure.uncertain, isTrue);
        }
      },
    );

    test('denied: other 5xx codes keep the generic sentence', () {
      for (final code in [
        'MOCK_PROVIDER_OUTAGE',
        'PROVIDER_MISCONFIGURED',
        'REQUEST_FAILED',
      ]) {
        expect(
          TravelFailure.fromResponse(503, {
            'error': {'code': code, 'message': 'x'},
          }).message,
          'This action could not be completed. Try again.',
          reason: code,
        );
      }
      expect(
        TravelFailure.fromResponse(502, null).message,
        'This item is unavailable. Refresh or go back to choose another.',
      );
    });
  });

  // PM decision 59: the purchase-conflict terminal states read the API's
  // own sentences (services/api bookings/service.mjs), verbatim.
  test('purchase conflicts use the API\'s sentences (PM decision 59)', () {
    TravelFailure conflict(String code, String message) =>
        TravelFailure.fromResponse(409, {
          'error': {'code': code, 'message': message},
        });
    expect(
      conflict(
        'QUOTE_USED',
        'This quote already belongs to a booking. Check My Trips.',
      ).message,
      'This quote already belongs to a booking. Check My Trips.',
    );
    expect(
      conflict(
        'IDEMPOTENCY_CONFLICT',
        'This purchase key already belongs to a different request.',
      ).message,
      'This purchase key already belongs to a different request.',
    );
    // The sentence does not depend on the server's text reaching the app.
    expect(
      conflict('QUOTE_USED', 'Anything else.').message,
      TravelFailure.quoteUsedMessage,
    );
    expect(
      TravelFailure.messageForCode('idempotency_conflict'),
      TravelFailure.idempotencyConflictMessage,
    );
  });

  // PM decision 80: the API's CANCELLATION_DEADLINE (a 409 from
  // services/api servicing/service.mjs) reads its own sentence.
  group('cancellation deadline (PM decision 80)', () {
    TravelFailure refusal(String code, String message) =>
        TravelFailure.fromResponse(409, {
          'error': {'code': code, 'message': message},
        });

    test('allowed: CANCELLATION_DEADLINE reads "The cancellation deadline '
        'has passed."', () {
      final failure = refusal(
        'CANCELLATION_DEADLINE',
        'The cancellation deadline has passed.',
      );
      expect(failure.code, 'cancellation_deadline');
      expect(failure.uncertain, isFalse);
      expect(failure.message, 'The cancellation deadline has passed.');
      // The sentence does not depend on the server's text reaching the app.
      expect(
        refusal('CANCELLATION_DEADLINE', 'Anything else.').message,
        TravelFailure.cancellationDeadlineMessage,
      );
      expect(
        TravelFailure.messageForCode('cancellation_deadline'),
        'The cancellation deadline has passed.',
      );
    });

    test('denied: other cancellation refusals keep their own sentence', () {
      expect(
        refusal(
          'NOT_CANCELLABLE',
          'The cancellation deadline has passed.',
        ).message,
        'This trip cannot be cancelled online. Check the booking terms.',
      );
      expect(
        refusal(
          'NOT_SUPPORTED',
          'The cancellation deadline has passed.',
        ).message,
        genericFailureMessage,
      );
      // An unrelated code never borrows the deadline sentence.
      expect(
        const TravelFailure('refund_limit').message,
        isNot(TravelFailure.cancellationDeadlineMessage),
      );
    });
  });

  test('a busy service has its own message', () {
    expect(
      const TravelFailure('service_busy').message,
      'The service is busy. Wait a moment, then try again.',
    );
  });

  test('denied is true only for 401 and 403', () {
    expect(const TravelFailure('x', status: 401).denied, isTrue);
    expect(const TravelFailure('x', status: 403).denied, isTrue);
    expect(const TravelFailure('x', status: 404).denied, isFalse);
  });

  test('errorMessage hides anything that is not a TravelFailure', () {
    expect(errorMessage(StateError('private detail')), genericFailureMessage);
    expect(
      errorMessage(const TravelFailure('offline')),
      contains('Connection'),
    );
  });
}

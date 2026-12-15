import 'validation/traveler_detail_rules.dart';

/// A failed API call, reduced to a stable code that the app can explain.
///
/// The server's raw error body never reaches the UI. Only messages that the
/// server is known to author for travelers (see [_trustedServerMessages]) are
/// passed through as [detail]; everything else is described from [code].
class TravelFailure implements Exception {
  const TravelFailure(
    this.code, {
    this.status,
    this.uncertain = false,
    this.detail,
    this.field,
    this.retryAfter,
    this.clientSecret,
  });

  /// Builds a failure from an HTTP status, a decoded error body and the
  /// Retry-After header, keeping the server message only when it is on the
  /// trusted list.
  factory TravelFailure.fromResponse(
    int status,
    Object? body, {
    String? retryAfter,
  }) {
    var code = defaultCodeForStatus(status);
    String? detail;
    String? field;
    String? clientSecret;
    final error = body is Map ? body['error'] : null;
    if (error is Map) {
      final named = error['field'];
      if (status >= 400 &&
          status < 500 &&
          named is String &&
          // A plain field, or one traveler's field (contract v1.2.6:
          // travelers[0].bornOn).
          RegExp(
            r'^(?:[A-Za-z]{1,64}|travelers\[[0-8]\]\.[A-Za-z]{1,32})$',
          ).hasMatch(named)) {
        field = named;
      }
      final remote = error['code'];
      if (remote is String && RegExp(r'^[A-Za-z_]{2,64}$').hasMatch(remote)) {
        code = remote.toLowerCase();
      }
      // Contract v1.2.5: a Stripe-mode 3-D Secure step-up carries the
      // PaymentIntent client secret, for handleNextAction only.
      final secret = error['clientSecret'];
      if (status == 402 &&
          code == 'payment_step_up_required' &&
          secret is String &&
          RegExp(
            r'^pi_[A-Za-z0-9]{1,200}_secret_[A-Za-z0-9]{1,200}$',
          ).hasMatch(secret)) {
        clientSecret = secret;
      }
      final message = error['message'];
      // Older servers write "pickup"; the app always says "pick-up".
      final shown = message is String ? pickUpCopy(message) : null;
      if (shown != null && _trustedServerMessages.contains(shown)) {
        detail = shown;
      }
    }
    return TravelFailure(
      code,
      status: status,
      uncertain: status >= 500,
      detail: detail,
      field: field,
      retryAfter: status == 429 || status == 503
          ? parseRetryAfter(retryAfter)
          : null,
      clientSecret: clientSecret,
    );
  }

  /// The wait a Retry-After header asks for. The API sends whole seconds
  /// (1 to 5 digits); anything else, including an HTTP date, is ignored.
  static Duration? parseRetryAfter(String? header) {
    final value = header?.trim();
    if (value == null || !RegExp(r'^[0-9]{1,5}$').hasMatch(value)) {
      return null;
    }
    final seconds = int.parse(value);
    return seconds == 0 ? null : Duration(seconds: seconds);
  }

  final String code;
  final int? status;

  /// The outcome is unknown (timeout, connection loss or a server error), so
  /// a purchase must be recovered with the same idempotency key.
  final bool uncertain;

  /// A trusted, traveler-facing message from the server.
  final String? detail;

  /// The request field a 4xx validation error names (Error.error.field).
  /// Screens map it to an input; it is never shown as text.
  final String? field;

  /// How long to wait before retrying, from Retry-After on a 429 or 503.
  final Duration? retryAfter;

  /// The PaymentIntent client secret of a Stripe-mode 402
  /// payment_step_up_required (contract v1.2.5): passed to the Stripe SDK's
  /// handleNextAction only, never shown, stored or logged.
  final String? clientSecret;

  bool get denied => status == 401 || status == 403;

  static String defaultCodeForStatus(int status) => switch (status) {
    401 => 'unauthorized',
    403 => 'forbidden',
    404 => 'not_found',
    429 => 'rate_limited',
    _ => 'unavailable',
  };

  /// What the traveler reads. A refusal for too many attempts that carries
  /// Retry-After (a `rate_limited` throttle, or the `too_many_attempts`
  /// password lock) says only [rateLimitedWaitMessage]: the RetryWait
  /// countdown alone gives the time ("Try again in 30 seconds."), and an
  /// announcement joins the two (PM decision 53). That includes the lock's
  /// trusted "Wait 15 minutes" sentence, whose fixed time would contradict
  /// the countdown of the seconds left on the lock. Without Retry-After the
  /// sentence asks to wait.
  String get message => retryAfter != null && _countdownCodes.contains(code)
      ? rateLimitedWaitMessage
      : detail ?? messageForCode(code);

  /// Codes whose notice leaves the time to the Retry-After countdown: the
  /// ones [messageForCode] words as [rateLimitedMessage] (PM decision 53).
  static const _countdownCodes = {'rate_limited', 'too_many_attempts'};

  /// Traveler sentences both clients word the same: the web's
  /// `failureMessages` in apps/web/src/lib/http.ts (PM decisions 53 and 54),
  /// the API's own 409 sentences in
  /// services/api/src/modules/bookings/service.mjs (PM decision 59), and the
  /// API's CANCELLATION_DEADLINE sentence in
  /// services/api/src/modules/servicing/service.mjs (PM decision 80).
  /// tests/contract/limits-parity.test.mjs compares them.
  static const rateLimitedMessage =
      'Too many attempts. Wait a few minutes, then try again.';
  static const rateLimitedWaitMessage = 'Too many attempts.';
  static const providerUnavailableMessage =
      'Our travel partner is not answering. Try again in a moment.';
  static const quoteUsedMessage =
      'This quote already belongs to a booking. Check My Trips.';
  static const idempotencyConflictMessage =
      'This purchase key already belongs to a different request.';
  static const cancellationDeadlineMessage =
      'The cancellation deadline has passed.';

  static String messageForCode(String code) => switch (code) {
    'offline' => 'Connection interrupted. Check your connection and try again.',
    'profile_mismatch' =>
      'Connect to the matching DJL Travel test service and try again.',
    'payment_step_up_required' =>
      'Complete mock payment verification to continue.',
    'quote_used' => quoteUsedMessage,
    'idempotency_conflict' => idempotencyConflictMessage,
    'invalid_dates' => 'Choose valid local travel dates and try again.',
    'return_unavailable' || 'unavailable_return' =>
      'This return flight is unavailable. Choose a different return date or fare.',
    'not_cancellable' =>
      'This trip cannot be cancelled online. Check the booking terms.',
    'cancellation_deadline' => cancellationDeadlineMessage,
    'purchase_unresolved' =>
      'Check your previous purchase before starting a new one.',
    'payment_declined' =>
      'The test payment was declined. Choose another test payment and try again.',
    'sold_out' || 'offer_unavailable' =>
      'This offer is unavailable. Go back to choose another.',
    'quote_expired' || 'offer_expired' || 'expired' =>
      'This offer expired. Request a fresh quote or choose another offer.',
    'changed_price' ||
    'price_changed' ||
    'reprice' => 'The price changed. Review a fresh quote before you pay.',
    'not_found' || 'unavailable' =>
      'This item is unavailable. Refresh or go back to choose another.',
    'unauthorized' || 'session_expired' => 'Sign in to continue.',
    'forbidden' => 'This item is not available to your account.',
    'session_unavailable' => 'Check your email and password, then try again.',
    'email_unavailable' =>
      'An account already uses this email. Sign in instead.',
    'too_many_attempts' || 'rate_limited' => rateLimitedMessage,
    'service_busy' => 'The service is busy. Wait a moment, then try again.',
    'provider_unavailable' => providerUnavailableMessage,
    'invalid_details' => 'Check the details you entered and try again.',
    'invalid_traveler' =>
      'Check the traveler name and contact email, then try again.',
    'invalid_route' =>
      'Choose supported pick-up and drop-off locations in the same country.',
    'outside_counter_hours' =>
      'Pick-up counters are open 07:00–23:00 local time.',
    'driver_age_unsupported' =>
      'Drivers must be 21 or older. Choose an age band of 21–24, 25–69 or 70+.',
    'invalid_quantity' => 'A car rental has one driver.',
    'invalid_query' => 'Check the search filters and try again.',
    'unsupported_kind' =>
      'This trip type is not available in this version of the app.',
    'invalid_endpoint' =>
      'This app is not configured for a secure connection. Install an official build.',
    _ => 'This action could not be completed. Try again.',
  };

  /// Messages the API writes specifically for travelers. Anything not listed
  /// here is replaced by [messageForCode].
  static const _trustedServerMessages = {
    'Use at least 15 characters for your password.',
    'Use 128 characters or fewer for your password.',
    'Choose a less predictable password. A short phrase of unrelated words works well.',
    'Enter a valid email address.',
    'Enter an email and a password.',
    'An account already uses this email. Sign in instead.',
    'Check your email and password, then try again.',
    'Too many attempts. Wait 15 minutes, then try again.',
    'Enter a valid passenger name.',
    'Enter a valid contact email.',
    'Choose a stay of 1 to 30 nights.',
    'Choose a return date after departure.',
    'Choose a return date within 365 days of departure.',
    'Choose distinct supported airports.',
    // Car rentals (services/api kinds/car.mjs).
    'Choose a pick-up location.',
    'Choose a supported pick-up location.',
    'Choose a supported drop-off location.',
    'Choose a drop-off location.',
    'Choose pick-up and drop-off dates and times.',
    'Return the car in the same country as pick-up.',
    'Pick-up counters are open 07:00–23:00 local time.',
    'Choose a pick-up time in the future.',
    'Choose a drop-off after pick-up.',
    'Choose a rental of 1 to 30 days.',
    'Choose dates within the next 18 months.',
    'This local time does not exist because of a clock change. Choose another time.',
    'Drivers must be 21 or older. Choose an age band of 21–24, 25–69 or 70+.',
    "Enter the lead driver's name as it appears on their licence (up to 80 characters).",
    'This vehicle class is no longer available.',
    // Traveler details a supplier requires (contract v1.2.6).
    ...TravelerDetailMessages.all,
  };

  @override
  String toString() => 'TravelFailure($code, status: $status)';
}

/// [text] with "pickup" written "pick-up", the app's spelling everywhere.
String pickUpCopy(String text) => text
    .replaceAll(RegExp(r'\bPickup\b'), 'Pick-up')
    .replaceAll(RegExp(r'\bpickup\b'), 'pick-up');

const genericFailureMessage = 'This action could not be completed. Try again.';

String errorMessage(Object problem) =>
    problem is TravelFailure ? problem.message : genericFailureMessage;

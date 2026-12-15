import 'package:flutter/widgets.dart';

/// How checkout takes a payment in this deployment (GET /v1/payment-config,
/// contract v1.2.5).
enum PaymentMode {
  /// The synthetic test payment options, exactly as before.
  mock,

  /// Stripe card entry: a card field, a PaymentMethod (pm_) sent as the
  /// payment token, and the 3-D Secure step completed in the app.
  stripe,

  /// No payment can be taken now (an unknown provider, or the setting could
  /// not be read). Pay stays held.
  unavailable,
}

/// The payment step's sentences in Stripe mode.
abstract final class CardPaymentCopy {
  static const heading = 'Card details';
  static const unavailable =
      'Card payment is unavailable right now. Try again later.';
  static const unreadable =
      'We could not read this card. Check the details and try again.';
  static const stepUpRefused =
      'Your bank did not verify this card. Try again or use another card.';
  static const declined =
      'Your card was declined. Check the details or use another card.';
  static const loading = 'Loading payment options';
}

/// A card the card field could not turn into a PaymentMethod. [message] is a
/// traveler sentence; the SDK's own text is never shown.
class CardEntryFailure implements Exception {
  const CardEntryFailure([this.message = CardPaymentCopy.unreadable]);
  final String message;
}

/// Card entry for checkout. Card data stays inside the payment provider's
/// SDK: only the PaymentMethod id it creates reaches DJL. Null on
/// [AppServices] (every test and synthetic build) means mock mode with no
/// request made; the app wires the Stripe implementation in main.dart.
abstract interface class CardPayments {
  /// The deployment's payment mode, read from the API (and, in Stripe mode,
  /// the SDK configured with the mode's publishable key).
  Future<PaymentMode> mode();

  /// The card field, themed with the app's tokens where the SDK allows.
  /// [onCompleteChanged] reports whether the entered card is complete.
  Widget cardField({
    required bool enabled,
    required ValueChanged<bool> onCompleteChanged,
  });

  /// Creates a PaymentMethod from the card field: its id (pm_...). Throws
  /// [CardEntryFailure].
  Future<String> createPaymentMethod();

  /// Completes a 3-D Secure step-up with the PaymentIntent client secret
  /// (handleNextAction). True once the intent needs no further action.
  Future<bool> completeStepUp(String clientSecret);
}

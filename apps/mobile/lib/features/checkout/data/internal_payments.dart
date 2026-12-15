import 'package:djl_contracts/djl_contracts.dart'
    show CheckoutPaymentProvider, TravelProfile;
import 'package:flutter/widgets.dart';

import '../../../core/travel_api.dart';
import 'card_payments.dart';

class UnavailableCardPayments implements CardPayments {
  const UnavailableCardPayments();
  @override
  Future<PaymentMode> mode() async => PaymentMode.unavailable;
  @override
  Widget cardField({
    required bool enabled,
    required ValueChanged<bool> onCompleteChanged,
  }) => const SizedBox.shrink();
  @override
  Future<String> createPaymentMethod() async => throw const CardEntryFailure();
  @override
  Future<bool> completeStepUp(String clientSecret) async => false;
}

/// Neither internal launcher imports or initializes a native card SDK.
final class InternalMockPayments extends UnavailableCardPayments {
  InternalMockPayments(this._api);
  final TravelApi _api;

  @override
  Future<PaymentMode> mode() async {
    if (_api.requiredProfile != TravelProfile.mock) {
      return PaymentMode.unavailable;
    }
    try {
      final config = await _api.client.paymentConfig();
      if (config.providerValue == CheckoutPaymentProvider.mock) {
        return PaymentMode.mock;
      }
    } on Object {
      // Missing configuration never authorizes a payment.
    }
    return PaymentMode.unavailable;
  }
}

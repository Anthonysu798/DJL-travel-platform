import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_stripe/flutter_stripe.dart';

import '../../../core/travel_api.dart';
import '../../../core/app_config.dart';
import '../../../ui/tokens.dart';
import 'card_payments.dart';

/// Card entry through the Stripe mobile SDK (flutter_stripe). The card is
/// typed into Stripe's own native field; the app only ever holds the
/// PaymentMethod id it creates. The publishable key comes from the API
/// (GET /v1/payment-config): pk_test_ in a sandbox, pk_live_ in live mode.
/// No key is built into the app.
class StripeCardPayments implements CardPayments {
  StripeCardPayments(this._api);

  final TravelApi _api;
  Future<PaymentMode>? _mode;

  static final _publishableKey = RegExp(
    r'^pk_(?:test|live)_[A-Za-z0-9_]{1,250}$',
  );
  static final _paymentMethod = RegExp(r'^pm_[A-Za-z0-9_]{1,252}$');

  /// Read once per app run once it succeeds; a failure is read again at the
  /// next checkout.
  @override
  Future<PaymentMode> mode() => _mode ??= _readMode().then((mode) {
    if (mode == PaymentMode.unavailable) _mode = null;
    return mode;
  });

  Future<PaymentMode> _readMode() async {
    final PaymentConfig config;
    try {
      config = await _api.client.paymentConfig();
    } on Object {
      return PaymentMode.unavailable;
    }
    switch (config.providerValue) {
      case CheckoutPaymentProvider.mock:
        if (providerSandbox || _api.requiredProfile == TravelProfile.sandbox) {
          return PaymentMode.unavailable;
        }
        return PaymentMode.mock;
      case CheckoutPaymentProvider.stripe:
        final key = config.publishableKey;
        if (_api.requiredProfile == TravelProfile.mock ||
            key == null ||
            !_publishableKey.hasMatch(key) ||
            ((providerSandbox ||
                    _api.requiredProfile == TravelProfile.sandbox) &&
                !key.startsWith('pk_test_'))) {
          return PaymentMode.unavailable;
        }
        try {
          Stripe.publishableKey = key;
          await Stripe.instance.applySettings();
        } on Object {
          return PaymentMode.unavailable;
        }
        return PaymentMode.stripe;
      case CheckoutPaymentProvider.unavailable:
      case null:
        return PaymentMode.unavailable;
    }
  }

  /// Stripe's card field in the app's roles: Ink text and cursor on Paper,
  /// the control border and radius, Geist where the native field takes a
  /// family name.
  @override
  Widget cardField({
    required bool enabled,
    required ValueChanged<bool> onCompleteChanged,
  }) => CardField(
    disabled: !enabled,
    enablePostalCode: true,
    style: const TextStyle(
      color: DjlColor.ink,
      fontFamily: 'Geist',
      fontSize: 16,
    ),
    cursorColor: DjlColor.ink,
    decoration: const InputDecoration(
      filled: true,
      fillColor: DjlColor.paper,
      hintStyle: TextStyle(color: DjlColor.secondary),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(DjlRadius.control)),
        borderSide: BorderSide(color: DjlColor.control),
      ),
    ),
    onCardChanged: (details) => onCompleteChanged(details?.complete ?? false),
  );

  @override
  Future<String> createPaymentMethod() async {
    try {
      final method = await Stripe.instance.createPaymentMethod(
        params: const PaymentMethodParams.card(
          paymentMethodData: PaymentMethodData(),
        ),
      );
      if (!_paymentMethod.hasMatch(method.id)) throw const CardEntryFailure();
      return method.id;
    } on CardEntryFailure {
      rethrow;
    } on Object {
      // The SDK's own message is not shown; the field marks what is wrong.
      throw const CardEntryFailure();
    }
  }

  @override
  Future<bool> completeStepUp(String clientSecret) async {
    try {
      final intent = await Stripe.instance.handleNextAction(clientSecret);
      return switch (intent.status) {
        PaymentIntentsStatus.RequiresCapture ||
        PaymentIntentsStatus.Succeeded ||
        PaymentIntentsStatus.Processing => true,
        _ => false,
      };
    } on Object {
      return false;
    }
  }
}

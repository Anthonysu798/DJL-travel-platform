import 'dart:convert';

import 'package:djl_contracts/djl_contracts.dart';

import '../../../core/cancellation.dart';
import '../../../core/offer_kind.dart';
import '../../../core/travel_api.dart';

/// Final quotes and the saved details used to prefill checkout. The purchase
/// itself goes through TravelerSession.submit, which owns idempotent recovery.
abstract interface class CheckoutRepository {
  /// Requests a server-priced quote for [offer]. Throws `unsupported_kind`
  /// for a kind this build does not know.
  Future<PricedQuote> quote(Offer offer);

  /// The traveler's saved name and email, if they opted in.
  Future<Account> savedDetails();
}

/// A final quote and the cancellation tier the server computed when it was
/// issued.
class PricedQuote {
  const PricedQuote(this.quote, {this.cancellation});

  /// Reads a POST /v1/quotes response. [cancellation] comes from the
  /// response's details.cancellation (contract 1.2.2). It is optional, so it
  /// is read tolerantly: an absent or malformed tier is null and never makes
  /// the quote itself unreadable (the generated Quote.fromJson would throw).
  factory PricedQuote.fromJson(Map<String, dynamic> json) => PricedQuote(
    Quote.fromJson({...json}..remove('details')),
    cancellation: cancellationStatusOf(json['details']),
  );

  final Quote quote;

  /// Null when the server did not send a tier: checkout then shows only the
  /// quote's terms, never a dated free-cancellation promise.
  final CancellationStatus? cancellation;
}

/// The quote request the API expects for [offer]. The server rebuilds the
/// offer from these values; the client never sends a price.
QuoteRequest quoteRequestFor(Offer offer) {
  final kind = OfferKind.require(offer.kind);
  final details = offer.details;
  String? text(String key) =>
      details[key] is String ? details[key] as String : null;
  final quantity = details[kind.partySizeKey];
  return switch (kind) {
    OfferKind.hotel || OfferKind.flight => QuoteRequest(
      offerId: offer.id,
      quantity: quantity is int ? quantity : null,
      startDate:
          text('startDate') ?? (throw const TravelFailure('invalid_dates')),
      endDate: text('endDate'),
      origin: text('origin'),
      destination: text('destination'),
    ),
    OfferKind.car => _carQuoteRequest(offer.id, text, quantity),
  };
}

/// A car quote names the counters, both counter-local wall times and the
/// driver age band. startDate and endDate repeat the pickup and drop-off
/// dates, which the API requires to agree.
QuoteRequest _carQuoteRequest(
  String offerId,
  String? Function(String key) text,
  Object? quantity,
) {
  final pickup = text('pickup') ?? (throw const TravelFailure('invalid_route'));
  final (pickupDate, pickupTime) = _localParts(text('pickupLocal'));
  final (dropoffDate, dropoffTime) = _localParts(text('dropoffLocal'));
  return QuoteRequest(
    offerId: offerId,
    quantity: quantity is int ? quantity : 1,
    startDate: pickupDate,
    endDate: dropoffDate,
    pickup: pickup,
    dropoff: text('dropoff') ?? pickup,
    pickupDate: pickupDate,
    pickupTime: pickupTime,
    dropoffDate: dropoffDate,
    dropoffTime: dropoffTime,
    driverAge: text('driverAgeBand'),
  );
}

/// `YYYY-MM-DDTHH:MM[:SS]` as its date and `HH:MM` time.
(String, String) _localParts(String? local) {
  final match = RegExp(
    r'^(\d{4}-\d{2}-\d{2})T(\d{2}:\d{2})',
  ).firstMatch(local ?? '');
  if (match == null) throw const TravelFailure('invalid_dates');
  return (match.group(1)!, match.group(2)!);
}

class ApiCheckoutRepository implements CheckoutRepository {
  const ApiCheckoutRepository(this._api);

  final TravelApi _api;

  // The raw response is read so an optional details.cancellation that is
  // malformed is dropped instead of failing the whole quote.
  @override
  Future<PricedQuote> quote(Offer offer) async {
    final request = quoteRequestFor(offer);
    return PricedQuote.fromJson(
      await _api.client.transport(
        'POST',
        '/v1/quotes',
        request.toJson(),
        const {},
      ),
    );
  }

  @override
  Future<Account> savedDetails() => _api.client.account();
}

/// What a purchase's quote is issued for: the offer and the quote request
/// the server rebuilds it from (its dates, party, counters and driver age).
/// Stored with a purchase ([SubmittedPurchase.offer]) so checkout recovers
/// only the stored purchase of the offer it opens (PM decision 132 (5)).
/// Null for an offer no quote can be asked for.
String? checkoutOfferKey(Offer offer) {
  try {
    return jsonEncode({
      'offerId': offer.id,
      'kind': offer.kind,
      'request': quoteRequestFor(offer).toJson(),
    });
  } on Object {
    return null;
  }
}

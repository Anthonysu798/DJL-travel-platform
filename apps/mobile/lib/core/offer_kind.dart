import 'travel_failure.dart';

/// Product kinds this build can search, show, book and service.
///
/// Every `switch` over [OfferKind] is exhaustive, so adding a kind is one new
/// case here plus its screen set; the compiler then lists each place that
/// must handle it. A wire value this build does not know
/// never falls through to another kind: [tryParse] returns null and callers
/// fail closed.
enum OfferKind {
  hotel('hotel', partySizeKey: 'guests'),
  flight('flight', partySizeKey: 'passengers'),

  /// A rental car (docs/integrations/car-rentals-spec.md). One driver, so the
  /// party size sent with a quote is always 1.
  car('car', partySizeKey: 'passengers');

  const OfferKind(this.wire, {required this.partySizeKey});

  /// The `kind` value used by the API.
  final String wire;

  /// The offer `details` key that holds the party size sent with a quote.
  final String partySizeKey;

  static OfferKind? tryParse(String? wire) {
    for (final kind in values) {
      if (kind.wire == wire) return kind;
    }
    return null;
  }

  /// Like [tryParse], but throws `unsupported_kind` for unknown values.
  static OfferKind require(String? wire) =>
      tryParse(wire) ?? (throw const TravelFailure('unsupported_kind'));
}

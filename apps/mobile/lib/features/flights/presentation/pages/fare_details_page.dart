import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../shared/widgets/offer_details.dart';
import '../widgets/fare_view.dart';
import '../widgets/flight_kind_view.dart' show FlightKindView;

/// Fare detail (docs/design/mobile.md 6.8): the shared offer details for a
/// flight, laid out through the flight kind's hooks ([FlightKindView]):
///
/// - the shell's navigation bar (PM decision 89): the iOS glass back circle
///   or the Android back arrow, and "Fare details" as the route's one
///   landmark;
/// - the route panel, a stop timeline per leg and "Your fare";
/// - the "Cancellation" section before "Price details": the terms sentence
///   (hidden for late and none) and the cancellation timeline ("When you
///   book", "Cancelling now", "Departure") in one polite live region;
/// - "Price details", then the Ink price stub instead of its own button (PM
///   decision 66). The stub leads with the trip total over "Round trip · 1
///   passenger" (or "One way · …"), read in full beside the action or with
///   the stub stacked, never cut; it opens the price details by tap or by
///   the "Show price details" action, and offers "Review final quote".
///
/// An offer that cannot be booked keeps "This offer is unavailable. Choose
/// another option." with "Back to results" and shows no stub (PM decision
/// 85).
///
/// The page body is keyed `page-body`, so a test that counts the total once
/// scopes to it and finds it once in the stub too (PM decision 61, item 12).
class FareDetailsPage extends StatelessWidget {
  const FareDetailsPage({required this.offer, super.key});

  final Offer offer;

  @override
  Widget build(BuildContext context) => OfferDetails(
    offer: offer,
    priceStub: true,
    priceStubCaption: fareStubCaption(offer),
  );
}

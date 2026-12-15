import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../shared/widgets/offer_details.dart';
import '../../data/cars_repository.dart';
import 'car_labels.dart';

/// The vehicle detail (mobile.md 6.9): the shared offer details with the
/// car's sections (CarKindView.offerSections) and the Ink price stub,
/// which leads with the rental total over "Rental total · 3 days", opens the
/// price details by tap or "Show price details", and carries "Review final
/// quote". The deposit held at the counter is its own stamp on the page and
/// never part of that total.
///
/// Malformed car details fail closed: the unsupported notice and no stub.
class CarOfferDetails extends StatelessWidget {
  const CarOfferDetails({required this.offer, super.key});

  final Offer offer;

  @override
  Widget build(BuildContext context) {
    final caption = carPriceStubCaption(offer);
    return OfferDetails(
      offer: offer,
      priceStub: caption != null,
      priceStubCaption: caption,
    );
  }
}

/// "Rental total · 3 days": the price stub's caption for [offer], or null
/// when its car details are missing or malformed.
String? carPriceStubCaption(Offer offer) {
  final car = carDetailsOf(offer.details);
  if (car == null) return null;
  return 'Rental total · ${CarLabels.days(car.rentalDays)}';
}

/// "3 days": the caption under the page's and the price details sheet's
/// "Rental total" (PM decision 98), the rental length only, so the label is
/// never repeated; null when the car details are missing or malformed.
String? carTotalCaption(Offer offer) {
  final car = carDetailsOf(offer.details);
  if (car == null) return null;
  return CarLabels.days(car.rentalDays);
}

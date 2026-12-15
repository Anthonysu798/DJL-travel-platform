// Kind -> view. Register a new kind's view module here (one line) after adding it to lib/products.ts.
// Lookups for kinds without a view return the neutral fallback, never another kind's view.
import { productForKind, type ProductKind } from "@/lib/products";
import { carView } from "./car-view";
import { fallbackView } from "./fallback-view";
import { flightView } from "./flight-view";
import { hotelView } from "./hotel-view";
import type { OfferView } from "./types";

const views: Partial<Record<ProductKind, OfferView>> = {
  hotel: hotelView,
  flight: flightView,
  car: carView,
};

export function viewForKind(kind: unknown): OfferView {
  const product = productForKind(kind);
  return views[product.kind as ProductKind] ?? fallbackView;
}

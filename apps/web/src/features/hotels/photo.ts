import type { Offer } from "@contract";
import { text } from "@/lib/format";

/** The offer's own photo. Server-supplied; only local /images/ paths are rendered (see PropertyImage). */
export function photoFor(offer: Offer) {
  return text(offer.details, "photoPath") || (offer.id === "hotel-nonrefundable" ? "/images/harbour-house.webp" : undefined);
}

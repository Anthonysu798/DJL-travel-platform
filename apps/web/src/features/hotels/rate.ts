import type { Offer } from "@contract";

export function refundable(offer: Offer) {
  return offer.capabilities.includes("cancel");
}

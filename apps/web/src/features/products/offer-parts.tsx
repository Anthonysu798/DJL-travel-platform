// Offer pieces every kind shares. They read kind-specific labels from the product registry.
import { useCopy } from "#copy";
import type { Offer } from "@contract";
import { refundable } from "@/features/hotels/rate";
import { cancellationStatus } from "@/features/trips/cancellation-status";
import { count, money } from "@/lib/format";
import { productForKind } from "@/lib/products";
import { LivePolicy, LiveTermsLine } from "./live-terms";

/** The amount the traveler compares: the stay total when the kind has one, else the online total. */
export function offerTotal(offer: Offer) {
  return count(offer.details, "stayTotalMinor") ?? offer.totalMinor;
}

export function CostBreakdown({offer}: {offer: Offer}) {
  const tx=useCopy();
  const { copy } = productForKind(offer.kind);
  return <dl className="costs">
    {copy.unitLabel && <div><dt>{tx(copy.unitLabel)}</dt><dd>{tx(money(offer.unitMinor, offer.currency))}</dd></div>}
    <div><dt>{tx(copy.subtotalLabel)}</dt><dd>{tx(money(offer.baseMinor, offer.currency))}</dd></div>
    <div><dt>{tx("Taxes")}</dt><dd>{tx(money(offer.taxMinor, offer.currency))}</dd></div>
    {copy.payLaterLabel && offer.propertyFeeMinor > 0 && <>
      <div><dt>{tx("Pay now")}</dt><dd>{tx(money(offer.totalMinor, offer.currency))}</dd></div>
      <div><dt>{tx(copy.payLaterLabel)}</dt><dd>{tx(money(offer.propertyFeeMinor, offer.currency))}</dd></div>
    </>}
    <div className="total"><dt>{tx(copy.totalLabel)}</dt><dd>{tx(money(offerTotal(offer), offer.currency))}</dd></div>
  </dl>;
}

/**
 * The offer's terms and the tier in force now (server details.cancellation); a passed deadline is never shown as
 * ahead, and a late, none or ended tier stands alone without the generic terms sentence.
 */
export function CancellationPolicy({ offer }: { offer: Offer }) {
  // A nonrefundable rate's "none" line is shown when the server's status is none too: the generic terms sentence is
  // then hidden (decision 2), and without the line the panel would be left with its heading alone.
  const none = refundable(offer) || cancellationStatus(offer.details)?.tier === "none";
  return <LivePolicy offer={offer} layout="panel">
    <LiveTermsLine offer={offer} only={["free", "fee", "late", "deadline", "ended", ...(none ? ["none" as const] : [])]} />
  </LivePolicy>;
}

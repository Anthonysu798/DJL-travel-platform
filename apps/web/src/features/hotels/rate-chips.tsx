"use client";

import { useCopy } from "#copy";
import type { CancellationStatus, Offer } from "@contract";
import { Chip } from "@heroui/react/chip";
import { BadgeCheck, Ban, Building2 } from "@/components/icons";
import { useGenericTermsHidden } from "@/features/products/live-terms";
import { money } from "@/lib/format";
import { refundable } from "./rate";

// HeroUI chips for the two rate facts a traveler compares first. While the server's tier is late or none, or once
// its free (or fee) deadline has passed (ended counts as late, PM decision 8), the Refundable chip is left out: the
// tier line says what cancelling costs. A nonrefundable rate keeps its chip. `status` is a quote's newer status
// (the checkout summary follows the current quote, PM decision 9). `live` pages (detail, checkout) re-render at the
// deadline and on resume; result lists hold no timer but read the clock on every render.
export function RateChips({ offer, status, showFee = true, live = false }: { offer: Offer; status?: CancellationStatus; showFee?: boolean; live?: boolean }) {
  const tx=useCopy();
  const canRefund = refundable(offer);
  const hidden = useGenericTermsHidden(offer, status, live);
  return <div className="result-chips">
    {canRefund
      ? !hidden && <Chip color="success" size="sm"><BadgeCheck aria-hidden /> {tx("Refundable")}</Chip>
      : <Chip color="default" size="sm"><Ban aria-hidden /> {tx("Nonrefundable")}</Chip>}
    {showFee && offer.propertyFeeMinor > 0 && <Chip color="warning" size="sm"><Building2 aria-hidden /> {tx(money(offer.propertyFeeMinor, offer.currency))} {tx("due at property")}</Chip>}
  </div>;
}

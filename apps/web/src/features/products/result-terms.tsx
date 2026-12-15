"use client";

// The cancellation wording on a search result card (PM decisions 18 and 19). It is rendered on the client, like the
// RateChips beside it, so a card the router shows again from its cache (View car, the free deadline passes, Back)
// reads the device clock on that render instead of keeping the server's earlier output: once a free (or fee)
// deadline has passed the card says "Free cancellation has ended." (or "The cancellation deadline has passed.") with
// no date, and the generic terms sentence goes (ended counts as late, PM decision 8). An offer without a status
// does the same once its older cancellationDeadlineAt has passed. Before the deadline the server render and the
// client's first render are the same markup. Result lists hold no timer: any later render reads the clock again.
import { useCopy } from "#copy";
import type { Offer } from "@contract";
import { refundable } from "@/features/hotels/rate";
import { genericTermsHidden, OfferTermsLine } from "./offer-cancellation";

export function ResultTerms({ offer }: { offer: Offer }) {
  const tx=useCopy();
  // One reading of the clock for both parts, so the generic sentence and the tier line never disagree.
  const now = Date.now();
  // A late or none tier line explains the fee alone; the generic terms would contradict it.
  const hidden = genericTermsHidden(offer.details, undefined, now);
  return <>
    {!hidden && <p className="result-terms">{tx(offer.terms)}</p>}
    <OfferTermsLine offer={offer} now={now} brief only={refundable(offer) ? ["late", "none", "ended"] : ["late", "ended"]} />
  </>;
}

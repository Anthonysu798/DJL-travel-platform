"use client";

// The cancellation terms on pages a traveler may leave open (car and hotel detail timelines, flight policy, the
// checkout summary and the quote review). Each holds one timer to the deadline the shown terms depend on, and
// re-checks it when the page is shown again, focused or restored (visibilitychange, focus, pageshow: a device that
// slept never fires the pending timer on time). When a free (or fee) deadline is reached, the dated step is replaced
// by the "ended" wording and, since ended counts as late (PM decision 8), the generic terms sentence and the
// Refundable chip go too, with no reload. Fees and tiers still come only from the server: a fresh quote shows what
// applies after the deadline.
import { useCopy } from "#copy";
import type { ReactNode } from "react";
import type { CancellationStatus, Offer } from "@contract";
import { ShieldAlert, ShieldCheck } from "@/components/icons";
import { refundable } from "@/features/hotels/rate";
import { useDeadline } from "@/lib/use-deadline";
import { genericTermsHidden, OfferTermsLine, TermsSteps, termsDeadline } from "./offer-cancellation";

type TermsOffer = Pick<Offer, "kind" | "capabilities" | "details" | "currency">;

/**
 * Re-renders the caller when the deadline the shown terms depend on passes (the status's, else the offer's), and
 * on resume after it. Returns whether the generic terms sentence and the Refundable chip are hidden now: a late or
 * none tier, or a free or fee deadline that has passed. `live: false` (result lists) holds no timer; any re-render
 * still reads the clock.
 */
export function useGenericTermsHidden(offer: Pick<Offer, "details">, status?: CancellationStatus, live = true) {
  useDeadline(live ? termsDeadline(offer, status) : undefined);
  return genericTermsHidden(offer.details, status);
}

/** TermsSteps that turn into the "ended" step when their deadline passes on an open page. */
export function LiveTermsSteps({ offer }: { offer: TermsOffer }) {
  useDeadline(termsDeadline(offer));
  return <TermsSteps offer={offer} />;
}

/** OfferTermsLine that turns into the "ended" line when its deadline (the quote's status, else the offer's) passes. */
export function LiveTermsLine(props: Parameters<typeof OfferTermsLine>[0]) {
  useDeadline(termsDeadline(props.offer, props.status));
  return <OfferTermsLine {...props} />;
}

/** The generic offer.terms (or a quote's terms) sentence, left out while hidden (late, none or ended). */
export function LiveGenericTerms({ offer, status, terms, className }: { offer: TermsOffer; status?: CancellationStatus; terms: string; className?: string }) {
  const tx=useCopy();
  const hidden = useGenericTermsHidden(offer, status);
  return hidden ? null : <p className={className}>{tx(terms)}</p>;
}

/**
 * The "Cancellation terms" section of a detail page. Its refundable look, its icon and the generic terms sentence
 * follow the live state: once the free deadline passes they read as for a late tier. `children` are the tier
 * step(s) or line; they sit in a polite live region so the change is announced (PM decision 10).
 */
export function LivePolicy({ offer, layout, children }: { offer: Offer; layout: "timeline" | "panel"; children: ReactNode }) {
  const tx=useCopy();
  const hidden = useGenericTermsHidden(offer);
  const canRefund = refundable(offer) && !hidden;
  const look = canRefund ? "refundable" : "nonrefundable";
  const icon = canRefund ? <ShieldCheck size={20} aria-hidden /> : <ShieldAlert size={20} aria-hidden />;
  if (layout === "panel") {
    return <section className={`policy ${look}`} aria-labelledby="policy-heading">
      <span className="policy-icon">{icon}</span>
      <div aria-live="polite" data-slot="terms-live">
        <h2 id="policy-heading">{tx("Cancellation terms")}</h2>
        {!hidden && <p>{tx(offer.terms)}</p>}
        {children}
      </div>
    </section>;
  }
  return <section className={`detail-section policy-timeline ${look}`} aria-labelledby="policy-heading">
    <div className="policy-timeline-head">
      <span className="policy-icon">{icon}</span>
      <div>
        <h2 className="detail-section-title" id="policy-heading">{tx("Cancellation terms")}</h2>
        {!hidden && <p>{tx(offer.terms)}</p>}
      </div>
    </div>
    <div aria-live="polite" data-slot="terms-live">{children}</div>
  </section>;
}

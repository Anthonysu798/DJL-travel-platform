"use client";

import { useState } from "react";
import type { Offer } from "@contract";
import { Ban, ChevronDown, ShieldCheck } from "@/components/icons";
import { refundable } from "@/features/hotels/rate";
import { genericTermsHidden, offerTerms, OfferTermsLine } from "@/features/products/offer-cancellation";
import { cancellationStatus } from "@/features/trips/cancellation-status";
import { money, text } from "@/lib/format";
import { useCopy } from "#copy";
import { LegDetails } from "./fare-itinerary";

export function FarePolicy({ offer }: { offer: Offer }) {
  const tx = useCopy();
  const [open, setOpen] = useState(false);
  // Read one clock for the badge, deadline and terms, including on disclosure
  // and router-cache restore. Fees are always the server's own minor units.
  const now = Date.now();
  const status = cancellationStatus(offer.details);
  const terms = offerTerms(offer, { now, status });
  const hidden = genericTermsHidden(offer.details, status, now);
  const canRefund = refundable(offer);
  const showRefund = canRefund && !hidden;
  const deadline =
    showRefund && (terms.tier === "fee" || terms.tier === "free" || terms.tier === "deadline")
      ? terms.deadline
      : null;
  const fee = showRefund && terms.tier === "fee" ? terms.feeMinor : undefined;
  const beforeDeparture =
    fee !== undefined &&
    text(offer.details, "departureAt") !== "" &&
    text(offer.details, "departureAt") === status?.deadlineAt;
  return (
    <details className="fare-policy" onToggle={(event) => setOpen(event.currentTarget.open)}>
      <summary>
        <span className="fare-status">
          {showRefund ? (
            <span className="fare-badge" data-refund="yes">
              <ShieldCheck size={16} aria-hidden />
              {tx("Refundable")}
            </span>
          ) : !canRefund ? (
            <span className="fare-badge" data-refund="no">
              <Ban size={15} aria-hidden />
              {tx("Nonrefundable")}
            </span>
          ) : null}
          {fee !== undefined && (
            <span className="fare-fee">
              {tx.msg(
                beforeDeparture ? "{0} fee before departure" : "{0} cancellation fee",
                money(fee, offer.currency),
              )}
            </span>
          )}
          {showRefund && terms.tier === "free" && <span className="fare-fee">{tx("Free cancellation")}</span>}
          {showRefund && fee === undefined && terms.tier !== "free" && offer.terms && (
            <span className="fare-fee">{tx(offer.terms)}</span>
          )}
          {canRefund && hidden && (
            <span className="fare-closed">
              {tx(
                terms.tier === "ended"
                  ? terms.was === "free"
                    ? "Free cancellation has ended."
                    : "The cancellation deadline has passed."
                  : terms.tier === "late"
                    ? "Free cancellation has ended."
                    : "Cancellation is not available for this booking.",
              )}
            </span>
          )}
        </span>
        <span className="fare-disclosure">
          {tx("Fare details")} <ChevronDown size={16} aria-hidden />
        </span>
      </summary>
      {open && (
        <dl className="fare-more">
          <div>
            <dt>{tx("Cancellation terms")}</dt>
            <dd>
              {!hidden && offer.terms && <p className="result-terms">{tx(offer.terms)}</p>}
              {deadline && <p>{tx.msg("Cancellation deadline: {0}.", deadline)}</p>}
              {!canRefund && hidden && <p>{tx("This fare is nonrefundable.")}</p>}
              {canRefund && hidden && (
                <OfferTermsLine offer={offer} now={now} brief only={["late", "none", "ended"]} />
              )}
            </dd>
          </div>
          <div>
            <dt>{tx("Baggage")}</dt>
            <dd>{tx(text(offer.details, "baggage") || "Check with the airline")}</dd>
          </div>
          <LegDetails details={offer.details} />
        </dl>
      )}
    </details>
  );
}

"use client";

import { useCopy } from "#copy";
import { useEffect, useRef, useState } from "react";
import Link from "next/link";
import type { CancellationQuote, Trip } from "@contract";
import { Button } from "@/components/ui/button";
import { AirlineLogo } from "@/features/flights/airline-logo";
import { RefreshCw, LifeBuoy, Plane } from "@/components/icons";
import { PolicyNotes } from "@/components/policy-notes";
import { TravelerNotice } from "@/components/traveler-notice";
import { viewForKind } from "@/features/products/registry";
import { CancellationSummary, cancellationStatus, deadlineZone, detailsDeadline, expiredCancellation, invalidCancellation, quoteProblem, QuoteTier } from "./cancellation-status";
import { paymentStatusLabel, supplierStatusLabel, TripStatus } from "./trip-status";
import { receiptTopic } from "./booking-help";
import { SupplierReferenceRows } from "./supplier-references";
import { count, localDeadline, money, strings, text } from "@/lib/format";
import { ApiError, client, message } from "@/lib/http";
import { useDeadline } from "@/lib/use-deadline";
import { collectionHref, productForKind } from "@/lib/products";

const pendingStates = ["pending", "cancelling", "cancellation_pending", "refund_pending", "held"];
/** Delays between reads while a just-confirmed trip settles (payment capture, supplier acceptance). Bounded: then the traveler refreshes. */
export const settleDelays = [1000, 2000, 3000, 5000, 8000, 13000] as const;

/**
 * How the receipt keeps itself current. "pending": the booking or a cancellation or refund is in progress (steady polling).
 * "settling": right after purchase the trip can read confirmed while payment or supplier status is still not_started.
 */
export function refreshMode(trip: Trip | null): "pending" | "settling" | null {
  if (!trip) return null;
  if (pendingStates.includes(trip.status) || text(trip.details, "refundStatus") === "pending") return "pending";
  if (trip.status === "confirmed" && (trip.paymentStatus === "not_started" || trip.supplierStatus === "not_started")) return "settling";
  return null;
}

export function TripReceipt({ initial }: {initial: Trip}) {
  const tx=useCopy();
  const [trip, setTrip] = useState<Trip | null>(initial);
  const [estimate, setEstimate] = useState<{ quote: CancellationQuote; version: number } | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const lock = useRef(false);
  const id = initial.id;
  const mode = refreshMode(trip);
  const [settleExhausted, setSettleExhausted] = useState(false);
  // Re-render when the cancellation tier's deadline passes, so the receipt stops promising a window that has ended.
  // One timer, capped at 2^31-1 ms per step so a far deadline is still reached, shared with the offer pages.
  useDeadline(trip ? cancellationStatus(trip.details)?.deadlineAt : undefined);
  // The offer to cancel is usually much shorter than the policy deadline.
  // Recheck on resume, on the timer, and again at the actual confirmation tap.
  useDeadline(estimate?.quote.expiresAt);
  const problem = estimate && trip
    ? (estimate.version !== trip.version ? invalidCancellation : quoteProblem(trip, estimate.quote))
    : "";
  const quote = !problem && estimate ? estimate.quote : null;
  const decision = useRef<HTMLHeadingElement>(null);
  const review = useRef<HTMLButtonElement>(null);
  const focusInDecision = useRef(false);
  useEffect(() => {
    // Review is replaced by the quote. Start at its heading, never at the
    // destructive button. Restore the entry point only when focus left
    // with the removed panel (Keep, expiry, or a superseded estimate).
    const restore = focusInDecision.current;
    if (!quote) focusInDecision.current = false;
    const target = quote ? decision.current : restore ? review.current : null;
    if (!target || document.activeElement !== document.body) return;
    target.focus({ preventScroll: true });
    const region = quote ? target.parentElement : target;
    region?.scrollIntoView?.({ block: quote ? "start" : "nearest", behavior: "instant" });
  }, [quote]);

  useEffect(() => {
    setSettleExhausted(false);
    if (!mode) return;
    let active = true;
    let attempt = 0;
    let timer: ReturnType<typeof setTimeout>;
    // Pending trips poll steadily; a settling trip backs off and stops after settleDelays, since it normally settles in seconds.
    const nextDelay = () => mode === "pending" ? (attempt === 0 ? 1800 : 3000) : settleDelays[attempt];
    async function poll() {
      if (document.visibilityState === "visible" && !lock.current) {
        try {
          const latest = await client.trip(id);
          if (active) setTrip(latest);
        } catch (error) {
          if (active && error instanceof ApiError && [401, 403, 404].includes(error.status)) setTrip(null);
        }
      }
      attempt += 1;
      schedule();
    }
    function schedule() {
      if (!active) return;
      const delay = nextDelay();
      if (delay === undefined) { setSettleExhausted(true); return; }
      timer = setTimeout(poll, delay);
    }
    schedule();
    return () => { active = false; clearTimeout(timer); };
  }, [id, mode]);

  async function action(name: "quote" | "cancel" | "refresh") {
    if (lock.current || !trip) return;
    lock.current = true;
    setBusy(true);
    setError("");
    try {
      if (name === "quote") {
        setEstimate(null);
        const next = await client.cancellationQuote(id, {});
        const issue = quoteProblem(trip, next);
        if (issue) setError(issue);
        else setEstimate({ quote: next, version: trip.version });
      }
      if (name === "cancel" && quote) {
        const issue = quoteProblem(trip, quote);
        if (issue) {
          setEstimate(null);
          setError(issue);
          return;
        }
        setTrip(await client.cancel(id, {quoteId: quote.id}));
        setEstimate(null);
      }
      if (name === "refresh") {
        setEstimate(null);
        setTrip(await client.trip(id));
      }
    } catch (error) {
      if (error instanceof ApiError && name !== "refresh" &&
          ["QUOTE_EXPIRED", "STALE_REQUEST", "TRIP_NOT_SERVICEABLE", "CANCELLATION_DEADLINE"].includes(error.code)) {
        setEstimate(null);
        setError(error.code === "QUOTE_EXPIRED" ? expiredCancellation : invalidCancellation);
      } else setError(message(error));
      if (error instanceof ApiError && [401, 403, 404].includes(error.status)) setTrip(null);
    } finally {
      lock.current = false;
      setBusy(false);
    }
  }

  if (!trip) return <div className="stack"><h1 className="page-title">{tx("Trip unavailable")}</h1><TravelerNotice role="alert">{tx("This trip is unavailable.")}</TravelerNotice></div>;
  const product = productForKind(trip.kind);
  const { TripFacts, TripExtra, CancellationTier, traveler } = viewForKind(trip.kind);
  const ProductIcon = product.icon;
  const propertyFee = count(trip.details, "propertyFeeMinor") ?? 0;
  const cancellation = cancellationStatus(trip.details);
  const serviceable = ["confirmed", "ticketed"].includes(trip.status);
  // Tier none (contract v1.2) hides the cancel action even when the booked offer allowed cancelling.
  const canCancel = serviceable && strings(trip.details, "capabilities").includes("cancel") && cancellation?.tier !== "none";
  const settling = mode === "settling";
  // While a just-confirmed trip settles, a not_started step reads as in progress rather than as a final state.
  const statusText = (value: string, label: (value: unknown) => string) => settling && value === "not_started" ? "Updating…" : label(value);
  const origin = text(trip.details, "origin");
  const destination = text(trip.details, "destination");
  return <>
    <div className="title-block receipt-mast">
      <div className="flex flex-wrap items-center gap-3">
        {origin && destination ? <AirlineLogo code={text(trip.details,"carrierCode")} /> :
          <span className="trip-icon"><ProductIcon size={24} aria-hidden /></span>}
        <div className="grid gap-2">
          <h1 className="page-title">{tx(trip.title)}</h1>
          <div aria-live="polite"><TripStatus trip={trip} /></div>
        </div>
      </div>
      {origin && destination && <div className="receipt-route">
        <b>{origin}</b><span><Plane size={23} aria-hidden/></span><b>{destination}</b>
      </div>}
    </div>
    <div className="details-grid">
      <div className="details-main">
        <section className="panel" aria-labelledby="trip-details-heading">
          <div className="panel-head mb-4">
            <h2 className="section-title" id="trip-details-heading">{tx(product.copy.detailsHeading)}</h2>
            <Button variant="outline" size="sm" onClick={() => action("refresh")} disabled={busy}><RefreshCw data-icon="inline-start" aria-hidden /> {tx("Refresh status")}</Button>
          </div>
          <dl className="trip-facts">
            <div><dt>{tx("Trip reference")}</dt><dd className="reference">{trip.id}</dd></div>
            <SupplierReferenceRows kind={trip.kind} references={trip.supplierReferences} />
            <div><dt>{tx("Supplier status")}</dt><dd>{tx(statusText(trip.supplierStatus, supplierStatusLabel))}</dd></div>
            {text(trip.details, "passengerName") && <div><dt>{tx(traveler?.required ? "Lead driver" : "Traveler")}</dt><dd>{tx(text(trip.details, "passengerName"))}</dd></div>}
            <TripFacts trip={trip} />
          </dl>
          {TripExtra && <TripExtra trip={trip} />}
          {trip.status === "recovery_required" && <Button variant="accent" className="mt-5 w-fit" asChild><Link href={collectionHref(product)}>{tx("Search again")}</Link></Button>}
        </section>
        <section className="panel" aria-label={tx("Booking terms and help")}>
          <PolicyNotes items={[
            { id: "terms", title: "Booking terms", body: <p>{tx(trip.terms)}</p> },
            { id: "help", title: "Need help with this trip?", body: <><p><strong>{tx(receiptTopic(trip).title)}</strong></p><p>{tx(receiptTopic(trip).body)}</p><Link className="text-link" href="/support"><LifeBuoy size={16} aria-hidden /> {tx("Get help")}</Link></> },
          ]} />
        </section>
      </div>

      <aside className="sticky-aside" aria-labelledby="receipt-heading">
        <div className="panel panel-raised">
          <h2 className="section-title" id="receipt-heading">{tx("Receipt")}</h2>
          <dl className="costs">
            <div><dt>{tx("Payment status")}</dt><dd>{tx(statusText(trip.paymentStatus, paymentStatusLabel))}</dd></div>
            <div className="total"><dt>{tx("Online payment")}</dt><dd>{tx(money(trip.totalMinor, trip.currency))}</dd></div>
            {product.copy.payLaterLabel && propertyFee > 0 && <>
              <div><dt>{tx(product.copy.payLaterLabel)}</dt><dd>{tx(money(propertyFee, trip.currency))}</dd></div>
              <div><dt>{tx(product.copy.totalLabel)}</dt><dd>{tx(money(count(trip.details, "stayTotalMinor") ?? trip.totalMinor, trip.currency))}</dd></div>
            </>}
            <div><dt>{tx("Refunded")}</dt><dd>{tx(money(trip.refundedMinor, trip.currency))}</dd></div>
          </dl>
          {settling && settleExhausted && <p className="caption mt-3 mb-0">{tx("Payment and supplier confirmation are still updating. Use Refresh status to check again.")}</p>}
          {(error || (canCancel && problem)) && <TravelerNotice id="receipt-issue" role="alert" className="mt-4">{tx(error || problem)}</TravelerNotice>}
          {serviceable && cancellation?.tier === "none" && <div className="mt-4"><CancellationSummary trip={trip} status={cancellation} /></div>}
          {canCancel && !quote && (cancellation
            ? <div className="mt-4"><CancellationSummary trip={trip} status={cancellation} /></div>
            : CancellationTier && <div className="mt-4"><CancellationTier trip={trip} quote={null} /></div>)}
          {canCancel && quote && <div className="mt-4">{CancellationTier ? <CancellationTier trip={trip} quote={quote} /> : <QuoteTier quote={quote} />}</div>}
          {canCancel && quote && <div className="cancel-decision mt-5 rounded-xl border border-line bg-muted p-4"
            onFocusCapture={() => { focusInDecision.current = true; }}
            onBlurCapture={event => {
              if (event.relatedTarget instanceof Node && !event.currentTarget.contains(event.relatedTarget)) {
                focusInDecision.current = false;
              }
            }}>
            <h3 ref={decision} tabIndex={-1} className="result-title mb-3">{tx("Cancellation quote")}</h3>
            <dl className="costs">
              <div><dt>{tx("Cancellation fee")}</dt><dd>{tx(money(quote.feeMinor, quote.currency))}</dd></div>
              <div><dt>{tx("Refund to original payment method")}</dt><dd>{tx(money(quote.refundMinor, quote.currency))}</dd></div>
              <div><dt>{tx(quote.tier === "free" ? "Free cancellation until" : "Cancellation deadline")}</dt><dd>{tx(detailsDeadline(trip.details, quote.deadlineAt))}</dd></div>
            </dl>
            {/* Worded like a deadline, in the trip's own place (PM decision 13). */}
            <p className="caption mt-3 mb-0">{tx("Quote expires")} {tx(localDeadline(quote.expiresAt, deadlineZone(trip)))}</p>
            <div className="mt-4 flex flex-wrap gap-2">
              <Button variant="destructive" onClick={() => action("cancel")} disabled={busy}>{tx("Confirm cancellation")}</Button>
              <Button variant="outline" onClick={() => setEstimate(null)} disabled={busy}>{tx("Keep booking")}</Button>
            </div>
          </div>}
          {canCancel && !quote && <Button ref={review} variant="outline" className="mt-5 w-full scroll-mt-24" onClick={() => action("quote")}
            aria-describedby={error || problem ? "receipt-issue" : undefined} disabled={busy}>{tx("Review cancellation")}</Button>}
        </div>
      </aside>
    </div>
  </>;
}

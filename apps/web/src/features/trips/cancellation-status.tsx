// Trip.details.cancellation (contract v1.2 CancellationStatus): the cancellation tier in force when the trip was read.
// The server decides the tier and the fee; this file only words them. Only a cancellation quote binds a fee.
import { useCopy } from "#copy";
import type { CancellationQuote, CancellationStatus, CancellationTier, Trip } from "@contract";
import { cancellationTierValues } from "@contract";
import { Ban, Clock, ShieldAlert, ShieldCheck } from "@/components/icons";
import { localDeadline, money, text } from "@/lib/format";

const fee = (value: unknown) => typeof value === "number" && Number.isInteger(value) && value >= 0 ? value : undefined;

export const expiredCancellation = "This cancellation quote expired. Review cancellation again to see the current fee.";
export const invalidCancellation = "We couldn’t verify the cancellation terms. Refresh the trip and review them again.";

/** The server owns the calculation. A previous or pending refund can leave
 * less to return, but a quote must never exceed the remaining paid amount. */
export function quoteProblem(trip: Trip, quote: CancellationQuote, now = Date.now()) {
  if (!quote || quote.tripId !== trip.id || typeof quote.id !== "string" || !quote.id.trim() || quote.currency !== trip.currency ||
      !["free", "fee", "late"].includes(quote.tier) ||
      !Number.isSafeInteger(quote.feeMinor) || quote.feeMinor < 0 ||
      !Number.isSafeInteger(quote.refundMinor) || quote.refundMinor < 0 ||
      quote.feeMinor + quote.refundMinor > trip.totalMinor - trip.refundedMinor ||
      (quote.tier === "free" && quote.feeMinor !== 0)) return invalidCancellation;
  const instant = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$/;
  if (!instant.test(quote.expiresAt) || !instant.test(quote.deadlineAt)) return invalidCancellation;
  const end = Date.parse(quote.expiresAt), deadline = Date.parse(quote.deadlineAt);
  if (!Number.isFinite(end) || !Number.isFinite(deadline) || end > deadline) return invalidCancellation;
  return end <= now ? expiredCancellation : "";
}

/** Reads details.cancellation. A missing, malformed or unknown-tier value reads as undefined (terms unavailable). */
export function cancellationStatus(details: Record<string, unknown>): CancellationStatus | undefined {
  const value = details.cancellation;
  if (!value || typeof value !== "object" || Array.isArray(value)) return undefined;
  const raw = value as Record<string, unknown>;
  if (!cancellationTierValues.includes(raw.tier as CancellationTier)) return undefined;
  const deadlineAt = typeof raw.deadlineAt === "string" && Number.isFinite(Date.parse(raw.deadlineAt)) ? raw.deadlineAt : undefined;
  return {
    tier: raw.tier as CancellationTier,
    ...(fee(raw.feeMinor) !== undefined ? { feeMinor: fee(raw.feeMinor) } : {}),
    ...(deadlineAt ? { deadlineAt } : {}),
    ...(fee(raw.lateFeeMinor) !== undefined ? { lateFeeMinor: fee(raw.lateFeeMinor) } : {}),
  };
}

/** The local zone a deadline in these details is read in: the pick-up counter's, the property's or the departure airport's. */
export function detailsZone(data: Record<string, unknown>): string | undefined {
  const segments = Array.isArray(data.segments) ? data.segments : [];
  const first = segments[0] && typeof segments[0] === "object" ? segments[0] as Record<string, unknown> : {};
  return text(data, "cancellationTimeZone") || text(data, "pickupZone") || text(data, "timeZone") || text(first, "departureTimeZone") || undefined;
}

/**
 * `instant` worded in the local zone of these details. When the zone is missing or unknown, the server's own local
 * wall string for the deadline (details.cancellationDeadline) is used if it is the same instant, as on mobile, and
 * read as "(local time)"; never as UTC (PM decision 11).
 */
export function detailsDeadline(details: Record<string, unknown>, instant: string) {
  const deadlineAt = Date.parse(text(details, "cancellationDeadlineAt"));
  const wall = Number.isFinite(deadlineAt) && deadlineAt === Date.parse(instant) ? text(details, "cancellationDeadline") || undefined : undefined;
  return localDeadline(instant, detailsZone(details), wall);
}

/** The local zone a trip's cancellation deadline is read in. */
export function deadlineZone(trip: Trip): string | undefined {
  return detailsZone(trip.details);
}

/** Before a quote: what cancelling would cost now, and until when. */
export function CancellationSummary({ trip, status, now = Date.now() }: { trip: Trip; status: CancellationStatus; now?: number }) {
  const tx=useCopy();
  const deadline = status.deadlineAt ? detailsDeadline(trip.details, status.deadlineAt) : "";
  const car = trip.kind === "car";
  if (status.tier === "none") {
    return <p className="cancel-tier" data-tier="none"><Ban size={18} aria-hidden /><span>{tx("Cancellation is not available for this booking.")}</span></p>;
  }
  // The tier was read when the page loaded; once its deadline passes, the wording would be stale.
  if (status.deadlineAt && Date.parse(status.deadlineAt) <= now) {
    return <p className="cancel-tier" data-tier="ended"><ShieldAlert size={18} aria-hidden /><span>{tx("These cancellation terms ended")} {tx(deadline)}{tx(". Refresh status to see the current terms.")}</span></p>;
  }
  if (status.tier === "free") {
    const after = status.lateFeeMinor !== undefined ? " " + tx.msg("After that, cancelling before pick-up costs {0}.", money(status.lateFeeMinor, trip.currency)) : "";
    return <p className="cancel-tier" data-tier="free"><Clock size={18} aria-hidden /><span>{tx("Free cancellation until")} <strong>{tx(deadline || "the deadline in your booking terms")}</strong>.{after}</span></p>;
  }
  const cost = status.feeMinor !== undefined ? money(status.feeMinor, trip.currency) : undefined;
  const until = deadline ? <> {tx("until")} <strong>{tx(car ? `pick-up, ${deadline}` : deadline)}</strong></> : null;
  if (status.tier === "late") {
    return <p className="cancel-tier" data-tier="late"><ShieldAlert size={18} aria-hidden /><span>{tx("Free cancellation ended. Cancelling now costs")} {tx(cost ?? "a late cancellation fee")}{until}.</span></p>;
  }
  return <p className="cancel-tier" data-tier="fee"><ShieldAlert size={18} aria-hidden /><span>{tx("Cancelling now costs")} {tx(cost ?? "the cancellation fee in your booking terms")}{until}.</span></p>;
}

/** With a quote, for kinds without their own tier view: names the tier the server applied to this quote. */
export function QuoteTier({ quote }: { quote: CancellationQuote }) {
  const tx=useCopy();
  const cost = money(quote.feeMinor, quote.currency);
  // "No fee" only when the quote really withholds nothing; a fee always shows as a fee, whatever the tier says.
  if (quote.feeMinor === 0 && quote.tier !== "late" && quote.tier !== "fee") {
    return <p className="cancel-tier free" role="status"><ShieldCheck size={18} aria-hidden /><span><strong>{tx("Free cancellation")}</strong> {tx("No fee applies to this cancellation.")}</span></p>;
  }
  if (quote.tier === "late") {
    return <p className="cancel-tier late" role="status"><ShieldAlert size={18} aria-hidden /><span><strong>{tx("Late cancellation")}</strong> {tx.msg("Free cancellation has ended, so a {0} fee applies.", cost)}</span></p>;
  }
  return <p className="cancel-tier late" role="status"><ShieldAlert size={18} aria-hidden /><span><strong>{tx("Cancellation fee")}</strong> {tx.msg("A {0} fee applies to this cancellation.", cost)}</span></p>;
}

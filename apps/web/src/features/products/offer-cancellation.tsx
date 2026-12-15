// Cancellation terms before purchase (contract v1.2.2): offer, search result and quote details carry
// details.cancellation, a CancellationStatus the server computed for "now". This file only words it: the
// tier, fee and deadline all come from the server. When the field is absent (an older server, or the
// supplier's terms did not arrive), only a deadline that is still ahead is shown, never a passed one.
// A free or fee deadline that has passed is worded as ended, and ended counts as late for display (PM decision 8):
// the generic terms and the Refundable chip go. live-terms.tsx re-renders open pages at that instant.
import { useCopy } from "#copy";
import type { CancellationStatus, Offer, Quote } from "@contract";
import { Ban, Clock, ShieldAlert } from "@/components/icons";
import { refundable } from "@/features/hotels/rate";
import { cancellationStatus, detailsDeadline } from "@/features/trips/cancellation-status";
import { count, money, text } from "@/lib/format";

/** What to tell a traveler about cancelling, before they buy. Deadlines are already worded in the local zone. */
export type OfferTerms =
  | { tier: "free"; deadline: string; lateFeeMinor?: number }
  | { tier: "fee"; deadline: string; feeMinor?: number }
  | { tier: "late"; deadline?: string; feeMinor?: number }
  /** An older server: a deadline with no tier. */
  | { tier: "deadline"; deadline: string }
  | { tier: "none"; refundable: boolean }
  /**
   * A free (or fee) deadline the status named has passed (on an open page, or a status read before it and shown
   * after it): the terms it stated are over, and only fresh server data says what applies now.
   */
  | { tier: "ended"; deadline: string; was: "free" | "fee" }
  /** Nothing safe to add to the generic terms (no status, or a late tier whose pick-up has passed). */
  | { tier: "unknown" };

type TermsOffer = Pick<Offer, "kind" | "capabilities" | "details" | "currency">;

const ahead = (instant: string | undefined, now: number) => !!instant && Number.isFinite(Date.parse(instant)) && Date.parse(instant) > now;

/** The quote's own details.cancellation (v1.2.2), validated like any status; undefined when absent or unknown. */
export function quoteStatus(quote: Pick<Quote, "details"> | null | undefined): CancellationStatus | undefined {
  const cancellation = quote?.details?.cancellation;
  return cancellation ? cancellationStatus({ cancellation }) : undefined;
}

/**
 * True while the server's status (a quote's newer one, else the offer's) says the tier is late or none, or once
 * its free or fee deadline has passed (ended counts as late, PM decision 8): the generic offer.terms sentence
 * ("Free cancellation until 24 hours before pick-up ...") and the Refundable chip would then contradict the tier
 * line, so they are not shown before purchase. Without a status they are (PM decision 2), until the older
 * cancellationDeadlineAt field's deadline passes.
 */
export function genericTermsHidden(details: Record<string, unknown>, status?: CancellationStatus, now = Date.now()) {
  const current = status ?? cancellationStatus(details);
  if (current) {
    if (current.tier === "late" || current.tier === "none") return true;
    return !!current.deadlineAt && !ahead(current.deadlineAt, now);
  }
  // No status (an older server): the booked terms' own deadline, once passed, ends the free promise too.
  const legacy = text(details, "cancellationDeadlineAt");
  return !!legacy && Number.isFinite(Date.parse(legacy)) && !ahead(legacy, now);
}

/** The instant the terms shown for this offer next change on their own: the status deadline, else the older field's. */
export function termsDeadline(offer: Pick<Offer, "details">, status?: CancellationStatus) {
  const current = status ?? cancellationStatus(offer.details);
  if (current) return current.tier === "none" ? undefined : current.deadlineAt;
  return text(offer.details, "cancellationDeadlineAt") || undefined;
}

/**
 * The cancellation terms in force now for an offer. `status` overrides the offer's own (a quote's newer one).
 * A free or fee deadline that has passed since it was read is never worded as a promise: it is worded as ended
 * (whether it passed on an open page or before the status was shown). A late tier whose pick-up has passed says
 * nothing more.
 */
export function offerTerms(offer: TermsOffer, { now = Date.now(), status }: { now?: number; status?: CancellationStatus } = {}): OfferTerms {
  const current = status ?? cancellationStatus(offer.details);
  const at = (instant: string) => detailsDeadline(offer.details, instant);
  if (current) {
    if (current.tier === "none") return { tier: "none", refundable: refundable(offer as Offer) };
    if (current.deadlineAt && !ahead(current.deadlineAt, now)) {
      return current.tier === "free" || current.tier === "fee" ? { tier: "ended", deadline: at(current.deadlineAt), was: current.tier } : { tier: "unknown" };
    }
    if (current.tier === "free") return current.deadlineAt ? { tier: "free", deadline: at(current.deadlineAt), lateFeeMinor: current.lateFeeMinor } : { tier: "unknown" };
    if (current.tier === "fee") return current.deadlineAt ? { tier: "fee", deadline: at(current.deadlineAt), feeMinor: current.feeMinor } : { tier: "unknown" };
    if (current.tier === "late") return { tier: "late", deadline: current.deadlineAt ? at(current.deadlineAt) : undefined, feeMinor: current.feeMinor ?? current.lateFeeMinor };
    return { tier: "unknown" };
  }
  if (!refundable(offer as Offer)) return { tier: "none", refundable: false };
  // No status: the booked terms' own deadline, only while it is still ahead.
  const legacy = text(offer.details, "cancellationDeadlineAt");
  if (!legacy || !Number.isFinite(Date.parse(legacy))) return { tier: "unknown" };
  if (!ahead(legacy, now)) return { tier: "ended", deadline: at(legacy), was: offer.kind === "car" ? "free" : "fee" };
  return offer.kind === "car"
    ? { tier: "free", deadline: at(legacy), lateFeeMinor: count(offer.details, "lateCancellationFeeMinor") }
    : { tier: "deadline", deadline: at(legacy) };
}

const freshQuote = "Get a fresh quote to see the current terms.";
const endedMessage = (terms: Extract<OfferTerms, { tier: "ended" }>) =>
  terms.was === "free" ? "Free cancellation ended at {0}" : "The cancellation deadline passed at {0}";
const endedLead = (terms: Extract<OfferTerms, { tier: "ended" }>) =>
  endedMessage(terms).replace("{0}", terms.deadline);

/**
 * One sentence for a result card, a checkout summary or a quote. Empty for "unknown". `brief` (result cards)
 * words an ended tier with no date: "Free cancellation has ended." until fresh server data arrives.
 */
export function termsSentence(terms: OfferTerms, kind: string, currency: string, brief = false) {
  const car = kind === "car";
  const cost = (minor: number | undefined) => minor === undefined ? undefined : money(minor, currency);
  switch (terms.tier) {
    case "free": {
      const after = car && terms.lateFeeMinor !== undefined ? ` After that, cancelling before pick-up costs ${cost(terms.lateFeeMinor)}.` : "";
      return `Free cancellation until ${terms.deadline}.${after}`;
    }
    case "fee":
      return terms.feeMinor !== undefined ? `Cancelling costs ${cost(terms.feeMinor)} until ${terms.deadline}.` : `Cancellation deadline: ${terms.deadline}.`;
    case "late": {
      const fee = cost(terms.feeMinor);
      if (car) return `Free cancellation ended. Cancelling before pick-up costs ${fee ?? "a late cancellation fee"}.`;
      return `Free cancellation ended. Cancelling now costs ${fee ?? "a late cancellation fee"}${terms.deadline ? ` until ${terms.deadline}` : ""}.`;
    }
    case "deadline":
      return `Cancellation deadline: ${terms.deadline}.`;
    case "ended":
      if (brief) return terms.was === "free" ? "Free cancellation has ended." : "The cancellation deadline has passed.";
      return `${endedLead(terms)}. ${freshQuote}`;
    case "none":
      return terms.refundable ? "The cancellation deadline has passed. This booking cannot be refunded." : "No refund after booking.";
    default:
      return "";
  }
}

/** The tier line (checkout summary, quote review, result cards). Renders nothing when there is nothing to add. */
export function OfferTermsLine({ offer, status, now, brief, only, className }: {
  offer: TermsOffer; status?: CancellationStatus; now?: number; className?: string;
  /** A result card: an ended tier reads "Free cancellation has ended." with no date. */
  brief?: boolean;
  /** Show only these tiers (result cards show only the exceptions). */
  only?: OfferTerms["tier"][];
}) {
  const tx=useCopy();
  const terms = offerTerms(offer, { now, status });
  if (only && !only.includes(terms.tier)) return null;
  let sentence = termsSentence(terms, offer.kind, offer.currency, brief);
  if (tx.locale !== "en") {
    if (terms.tier === "fee" && terms.feeMinor !== undefined) {
      sentence = tx.msg("Cancelling costs {0} until {1}.", money(terms.feeMinor,offer.currency),terms.deadline);
    } else if (terms.tier === "deadline" || terms.tier === "fee") {
      sentence = tx.msg("Cancellation deadline: {0}.",terms.deadline);
    } else if (terms.tier === "free") {
      const after = offer.kind === "car" && terms.lateFeeMinor !== undefined
        ? " " + tx.msg("After that, cancelling before pick-up costs {0}.",money(terms.lateFeeMinor,offer.currency)) : "";
      sentence = tx.msg("Free cancellation until {0}.{1}",terms.deadline,after);
    } else if (terms.tier === "late") {
      const fee = terms.feeMinor === undefined ? "a late cancellation fee" : money(terms.feeMinor, offer.currency);
      sentence = offer.kind === "car"
        ? tx.msg("Free cancellation ended. Cancelling before pick-up costs {0}.", fee)
        : tx.msg("Free cancellation ended. Cancelling now costs {0}{1}.", fee, terms.deadline ? " " + tx.msg("until {0}", terms.deadline) : "");
    } else if (terms.tier === "ended" && !brief) {
      sentence = tx.msg(endedMessage(terms), terms.deadline) + ". " + tx(freshQuote);
    }
  }
  if (!sentence) return null;
  const Icon = terms.tier === "free" || terms.tier === "deadline" ? Clock : terms.tier === "none" ? Ban : ShieldAlert;
  const tone = terms.tier === "free" ? "free" : terms.tier === "late" || terms.tier === "fee" || terms.tier === "ended" ? "late" : "";
  return <p className={["cancel-tier", tone, className].filter(Boolean).join(" ")} data-tier={terms.tier}><Icon size={18} aria-hidden /><span>{tx(sentence)}</span></p>;
}

/** The deadline steps of a detail page's cancellation timeline (between "When you book" and pick-up or check-in). */
export function TermsSteps({ offer, now }: { offer: TermsOffer; now?: number }) {
  const tx=useCopy();
  const terms = offerTerms(offer, { now });
  const car = offer.kind === "car";
  const cost = (minor: number | undefined) => minor === undefined ? undefined : money(minor, offer.currency);
  switch (terms.tier) {
    case "free":
      return <>
        <li className="deadline" data-tier="free"><Clock size={18} aria-hidden /><div><strong>{tx("Free cancellation until")}</strong><span>{tx(terms.deadline)}</span></div></li>
        {car && terms.lateFeeMinor !== undefined && <li><ShieldAlert size={18} aria-hidden /><div><strong>{tx("Last 24 hours before pick-up")}</strong><span>{tx("Cancelling before pick-up costs")} {tx(cost(terms.lateFeeMinor))}</span></div></li>}
      </>;
    case "fee":
      return <li className="deadline" data-tier="fee"><Clock size={18} aria-hidden /><div><strong>{tx("Cancellation deadline")}</strong><span>{tx(terms.deadline)}{terms.feeMinor !== undefined ? tx.msg(". Cancelling before then costs {0}",cost(terms.feeMinor)!) : ""}</span></div></li>;
    case "late":
      return <li className="deadline late" data-tier="late"><ShieldAlert size={18} aria-hidden /><div><strong>{tx("Free cancellation ended")}</strong><span>{car
        ? <>{tx("Cancelling before pick-up costs")} {tx(cost(terms.feeMinor) ?? "a late cancellation fee")}</>
        : tx.msg("Cancelling now costs {0}{1}", cost(terms.feeMinor) ?? "a late cancellation fee", terms.deadline ? " " + tx.msg("until {0}", terms.deadline) : "")}</span></div></li>;
    case "ended":
      return <li className="deadline late" data-tier="ended"><ShieldAlert size={18} aria-hidden /><div><strong>{tx.msg(endedMessage(terms), terms.deadline)}.</strong>{tx(" ")}<span>{tx(freshQuote)}</span></div></li>;
    case "deadline":
      return <li className="deadline" data-tier="deadline"><Clock size={18} aria-hidden /><div><strong>{tx("Cancellation deadline")}</strong><span>{tx(terms.deadline)}</span></div></li>;
    case "none":
      return terms.refundable
        ? <li className="deadline" data-tier="none"><Ban size={18} aria-hidden /><div><strong>{tx("Cancellation closed")}</strong><span>{tx("The cancellation deadline has passed. This booking cannot be refunded.")}</span></div></li>
        : <li className="deadline" data-tier="none"><ShieldAlert size={18} aria-hidden /><div><strong>{tx(car ? "Prepaid rate" : "No refund after booking")}</strong><span>{tx(car ? "No refund after booking." : "This rate cannot be refunded after booking.")}</span></div></li>;
    default:
      return null;
  }
}


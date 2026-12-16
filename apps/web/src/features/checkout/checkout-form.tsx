"use client";

import { useCopy } from "#copy";
import { useEffect, useMemo, useRef, useState, type FormEvent } from "react";
import Link from "next/link";
import type { Account, Offer, Quote, QuoteRequest, TravelerRequirements } from "@contract";
import { Button } from "@/components/ui/button";
import { BadgeCheck, CreditCard, Lock } from "@/components/icons";
import { Checkbox } from "@/components/ui/checkbox";
import { Field, FieldGroup, FieldLabel, FieldTitle } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { NativeSelect, NativeSelectOption } from "@/components/ui/native-select";
import { TravelerNotice } from "@/components/traveler-notice";
import { FieldError, invalidProps, useFieldErrors, type FieldRules } from "@/components/form-validation";
import { ApiError, client, countdownMessage } from "@/lib/http";
import { useActiveTraveler } from "@/lib/use-active-traveler";
import { RetryNote } from "@/components/retry-note";
import { useRetryCountdown } from "@/lib/use-retry-countdown";
import { localDeadline, money } from "@/lib/format";
import type { TravelerField } from "@/features/products/types";
import { quoteStatus } from "@/features/products/offer-cancellation";
import { LiveGenericTerms, LiveTermsLine } from "@/features/products/live-terms";
import { detailsZone } from "@/features/trips/cancellation-status";
import { useDeadline } from "@/lib/use-deadline";
import { fieldMessages } from "@/lib/field-messages";
import { quoteMatchesOffer, usePublishQuote } from "./checkout-quote";
import { productForKind } from "@/lib/products";
import type { PaymentSetup } from "./payment-setup";
import { cardUnreadable, StripeCardField, type CardEntry } from "./stripe-card";
import {
  ContactPhone, normalizePhone, PassengerDetails, passengerRules, travelerDetailMessages, travelerFieldPattern, travelersFromForm,
} from "./passenger-details";

type Attempt = { quote: Quote; key: string };

const mockPayment: PaymentSetup = { provider: "mock" };
/** Stripe mode: the bank refused or the traveler abandoned the 3-D Secure step (handleNextAction). */
export const stepUpRefused = "Your bank did not verify this card. Try again or use another card.";
export const paymentUnavailable = "Card payment is unavailable right now. Try again later.";

function storedAttempt(storageKey: string) {
  try {
    const value: Attempt = JSON.parse(sessionStorage.getItem(storageKey) ?? "null");
    return value?.quote?.id && value?.key ? value : null;
  } catch {
    return null;
  }
}

/** Mirrors the booking API's traveler limits (services/api/src/modules/bookings/service.mjs). */
export const checkoutLimits = { passengerNameMax: 90, contactEmailMax: 254 } as const;

/** The booking API's contact email shape (services/api/src/modules/bookings/validation.mjs cleanEmail). */
export const contactEmailPattern = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;
const contactEmailMessage = fieldMessages.contactEmailInvalid;
/** The booking API's QUOTE_EXPIRED wording (services/api/src/modules/bookings/service.mjs), used when the quote expires on this page. */
export const quoteExpiredMessage = "This quote expired. Request a new total.";

/**
 * The expiry this page watches for a quote: its expiresAt while that is still ahead by this device's clock when
 * the quote arrives (or is restored). A quote that already reads as expired here is left to the server, so a
 * device clock running fast never makes checkout unusable.
 */
export function watchedExpiry(quote: Pick<Quote, "expiresAt"> | undefined, now = Date.now()) {
  return quote && Date.parse(quote.expiresAt) > now ? quote.expiresAt : undefined;
}

/**
 * "Quote expires Sun, Jan 10, 2027 · 10:00 (Toronto time)": the quote's expiry worded like a cancellation deadline,
 * in the offer's own place (the pick-up counter's, the property's or the departure airport's); "(local time)" when
 * the offer names no place (PM decision 13).
 */
export function quoteExpiryLabel(quote: Pick<Quote, "expiresAt">, offer: Pick<Offer, "details">) {
  return `Quote expires ${localDeadline(quote.expiresAt, detailsZone(offer.details))}`;
}

/** The purchase refusals that mean this key or its quote already belongs to a booking (409, PM decisions 24 and 44). */
const conflictCodes = ["QUOTE_USED", "IDEMPOTENCY_CONFLICT"];

/**
 * A 409 IDEMPOTENCY_CONFLICT (this key already has a booking) or QUOTE_USED (the quote belongs to a booking), on
 * the first attempt or on a same-key retry: the outcome is no longer uncertain. The stored attempt is removed, so
 * reopening this checkout never restores the refused key, and the screen ends in the terminal state (the message
 * and "Check My Trips"; no priced quote, no Pay and no fresh quote), like mobile (PM decision 44).
 */
export function conflictRefusal(error: unknown) {
  return error instanceof ApiError && conflictCodes.includes(error.code);
}

/**
 * A purchase refusal after which the same key can never book: a 4xx answer other than a rate limit or the
 * conflicts that send the traveler to My Trips (conflictRefusal, handled on their own). A network failure or a 5xx
 * is not terminal: the purchase may have reached the server, so its key is kept for a same-key retry.
 */
export function terminalRefusal(error: unknown) {
  // 401 and 403 (session ended, sign-in or origin checks) are refused before the server looks for an earlier booking
  // with this key, so they say nothing about a purchase that may already have been made with it: the key is kept.
  // The profile guard also precedes any purchase lookup.
  return error instanceof ApiError && error.status >= 400 && error.status < 500 && ![401, 403, 429].includes(error.status)
    && !(error.status === 409 && error.code === "NOT_SUPPORTED")
    && !conflictCodes.includes(error.code);
}
// Line breaks and hidden characters, which the booking API refuses in a traveler name.
const hiddenCharacters = /[\p{Cc}\p{Cf}]/u;

/** The booking API's shortest passenger name (services/api/src/modules/bookings/validation.mjs defaultNameRule). */
export const passengerNameMin = 2;

/**
 * Hotels and flights take an optional name; a kind can require one (a car's lead driver). When given, the same rules
 * and wording as the mobile app (PM decision 40): no line breaks or hidden characters, 2 to 90 characters.
 */
export const optionalTraveler: TravelerField = {
  label: "Traveler name (optional)", required: false, maxLength: checkoutLimits.passengerNameMax, minLength: passengerNameMin,
  short: fieldMessages.travelerNameShort, tooLong: fieldMessages.travelerNameLong, invalid: fieldMessages.travelerNameHidden,
};

/**
 * Where a server validation error belongs: one of the form's inputs (a supplier's traveler detail is named by its form
 * control, `travelers[<index>].<field>`, contract v1.2.6), or one of the trip's dates (changed on the search).
 */
export type CheckoutTarget = "name" | "email" | "phone" | "startDate" | "endDate" | `travelers[${number}].${string}`;

/**
 * Maps Error.error.field (contract v1.2) to the input it refers to. Car dates follow the contract rule:
 * pickupDate and startDate are the pick-up date, dropoffDate and endDate the drop-off date.
 */
export function checkoutTarget(field: string | undefined): CheckoutTarget | undefined {
  switch (field) {
    case "passengerName": return "name";
    case "contactEmail": return "email";
    case "contactPhone": return "phone";
    case "pickupDate": case "startDate": case "pickupTime": return "startDate";
    case "dropoffDate": case "endDate": case "dropoffTime": return "endDate";
    default: return field && travelerFieldPattern.test(field) ? field as CheckoutTarget : undefined;
  }
}

/** The target for a refused request: the field the server named, else (older servers) the traveler refusal's message. */
function targetOf(error: ApiError): CheckoutTarget | undefined {
  const named = checkoutTarget(error.field);
  if (named) return named;
  if (error.code === "INVALID_TRAVELER") return error.message === "Enter a valid contact email." ? "email" : "name";
  return undefined;
}

const dateLabels: Record<string, { startDate: string; endDate: string }> = {
  car: { startDate: "pick-up date", endDate: "drop-off date" },
  hotel: { startDate: "check-in date", endDate: "check-out date" },
  flight: { startDate: "departure date", endDate: "return date" },
};

/** The plain-language name of a trip date for a kind, e.g. ("car", "endDate") -> "drop-off date". */
export function dateLabel(kind: string, target: "startDate" | "endDate") {
  return (dateLabels[kind] ?? { startDate: "start date", endDate: "end date" })[target];
}

/**
 * The traveler name as the kind's rule reads it, in the mobile app's order: hidden characters, then too short, then
 * too long. The length checks also cover a name filled in from saved details, which the browser does not measure.
 */
export function travelerNameProblem(traveler: TravelerField, value: string) {
  if (traveler.invalid && hiddenCharacters.test(value)) return traveler.invalid;
  const length = value.trim().length;
  if (traveler.minLength && length > 0 && length < traveler.minLength) return traveler.short;
  if (length > traveler.maxLength) return traveler.tooLong;
  return undefined;
}

export function checkoutRules(traveler: TravelerField, requirements?: TravelerRequirements): FieldRules {
  return {
    email: {
      // Required when the quote's supplier needs a contact email (contract v1.2.6).
      missing: travelerDetailMessages.contactEmailMissing,
      email: contactEmailMessage, tooLong: fieldMessages.emailLong,
      check: (value) => contactEmailPattern.test(value.trim()) ? undefined : contactEmailMessage,
    },
    name: { missing: traveler.missing, tooLong: traveler.tooLong, check: (value) => travelerNameProblem(traveler, value) },
    ...(requirements ? passengerRules(requirements) : {}),
  };
}

type CheckoutProps = {
  offer: Offer; quoteRequest: QuoteRequest; account: Account; storageKey: string; back: string;
  traveler?: TravelerField;
  /** Shown under the final price, e.g. a counter deposit that is not part of this payment. */
  note?: string;
  /** How this deployment takes a payment (GET /v1/payment-config, read when the page renders). Mock unless told otherwise. */
  payment?: PaymentSetup;
};

export function CheckoutForm(props: CheckoutProps) {
  // A different traveler or offer is a different form, including all refs.
  return <CheckoutAttempt key={props.storageKey} {...props} />;
}

function CheckoutAttempt({offer, quoteRequest, account, storageKey, back, traveler = optionalTraveler, note, payment = mockPayment}: CheckoutProps) {
  const tx=useCopy();
  const current = useActiveTraveler();
  const [attempt, setAttempt] = useState<Attempt | null>(null);
  const [expiry, setExpiry] = useState<string | undefined>();
  const [restored, setRestored] = useState(false);
  const [ready, setReady] = useState(false);
  const [accepted, setAccepted] = useState(false);
  const [method, setMethod] = useState("tok_mock_success");
  const [verification, setVerification] = useState(false);
  const [busy, setBusy] = useState(false);
  // The supplier's traveler details (contract v1.2.6): asked only when the quote carries travelerRequirements.
  const requirements = attempt?.quote.travelerRequirements;
  const rules = useMemo(() => checkoutRules(traveler, requirements), [traveler, requirements]);
  const fields = useFieldErrors(rules);
  const [error, setError] = useState("");
  const [errorCode, setErrorCode] = useState("");
  /** The purchase was answered with a conflict (conflictRefusal): checkout ends here (PM decision 44). */
  const [conflict, setConflict] = useState(false);
  const [dateProblem, setDateProblem] = useState<"startDate" | "endDate" | null>(null);
  const retry = useRetryCountdown();
  const inFlight = useRef(false);
  const quoteHeading = useRef<HTMLHeadingElement>(null);
  const errorNotice = useRef<HTMLDivElement>(null);
  /** Stripe mode: the Payment Element's card entry, while it is mounted. */
  const card = useRef<CardEntry | null>(null);
  /**
   * Stripe mode: the ConfirmationToken sent with this key once a 3-D Secure step was started on it. A retry with the
   * same key sends it again, so the server books the intent the traveler verified instead of a new one.
   */
  const stepUpToken = useRef<{ key: string; token: string } | null>(null);

  useEffect(() => {
    const stored = storedAttempt(storageKey);
    if (stored) {
      setAttempt(stored);
      setExpiry(watchedExpiry(stored.quote));
      setRestored(true);
    }
    setReady(true);
    return () => { stepUpToken.current = null; };
  }, [storageKey]);

  useEffect(() => {
    if (error) errorNotice.current?.focus();
  }, [error]);

  // The summary aside follows this quote (PM decision 9).
  usePublishQuote(attempt?.quote);

  /** The expired-quote state, as a QUOTE_EXPIRED refusal shows it: no Pay button, a fresh quote first. */
  function expire() {
    if (!current()) return;
    try { sessionStorage.removeItem(storageKey); } catch { /* storage unavailable: nothing to clear */ }
    setAttempt(null);
    setAccepted(false);
    setVerification(false);
    setDateProblem(null);
    setError(quoteExpiredMessage);
    setErrorCode("QUOTE_EXPIRED");
  }

  // The server bounds expiresAt at the cancellation deadline the quote shows, so at that instant the quote and
  // its tier are over: show the expired-quote state (as a QUOTE_EXPIRED refusal would) and ask for a fresh
  // quote before payment. A purchase already in flight is left to the server's answer, and so is one that may
  // already have reached the server (sent with no answer, or restored after a reload: the attempt is still stored):
  // its key is kept, so a retry replays that booking instead of making a second one, and the server answers
  // QUOTE_EXPIRED when nothing was booked.
  useDeadline(attempt ? expiry : undefined, () => {
    if (inFlight.current || (attempt && storedAttempt(storageKey)?.key === attempt.key)) return;
    expire();
  });

  async function requestQuote() {
    if (inFlight.current || !current()) return;
    inFlight.current = true;
    setBusy(true);
    setError("");
    setErrorCode("");
    setDateProblem(null);
    setAccepted(false);
    setVerification(false);
    setRestored(false);
    setAttempt(null);
    stepUpToken.current = null;
    try {
      sessionStorage.removeItem(storageKey);
      const quote = await client.quote(quoteRequest);
      if (!current()) return;
      const randomBytes = crypto.getRandomValues(new Uint8Array(16));
      const key = Array.from(randomBytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
      const updated = { quote, key };
      setAttempt(updated);
      setExpiry(watchedExpiry(quote));
      retry.clear();
      setTimeout(() => { if (current()) quoteHeading.current?.focus(); }, 0);
    } catch (error) {
      if (!current()) return;
      setError(countdownMessage(error));
      if (error instanceof ApiError) {
        setErrorCode(error.code);
        const target = targetOf(error);
        if (target === "startDate" || target === "endDate") setDateProblem(target);
        if (error.status === 429 || error.status === 503) retry.start(error.retryAfter);
      }
    } finally {
      inFlight.current = false;
      if (current()) setBusy(false);
    }
  }

  async function pay(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!current() || !attempt || !accepted || inFlight.current || retry.waiting || payment.provider === "unavailable") return;
    if (!fields.validate(event.currentTarget)) return;
    if (!navigator.onLine) {
      setError("You’re offline. Check your connection and retry this checkout.");
      return;
    }
    inFlight.current = true;
    setBusy(true);
    setError("");
    setErrorCode("");
    setDateProblem(null);
    const form = new FormData(event.currentTarget);
    try {
      let paymentToken = verification ? "tok_mock_step_up_complete" : method;
      if (payment.provider === "stripe") {
        // The card is read by Stripe's Payment Element and turned into a ConfirmationToken; only its id is sent.
        const resumed = stepUpToken.current?.key === attempt.key ? stepUpToken.current.token : undefined;
        const read = resumed ? { token: resumed } : await (card.current?.tokenize() ?? Promise.resolve({ error: cardUnreadable }));
        if (!current()) return;
        if ("error" in read) {
          setError(read.error);
          return;
        }
        paymentToken = read.token;
      }
      sessionStorage.setItem(storageKey, JSON.stringify(attempt));
      const name = requirements ? "" : String(form.get("name") ?? "").trim();
      const email = String(form.get("email") ?? "").trim();
      const phone = requirements ? normalizePhone(String(form.get("phone") ?? "")) : "";
      const body = {
        quoteId: attempt.quote.id, acceptedTotalMinor: attempt.quote.totalMinor, paymentToken,
        ...(name ? {passengerName: name} : {}), ...(email ? {contactEmail: email} : {}),
        ...(requirements ? { travelers: travelersFromForm(form, requirements), ...(phone ? { contactPhone: phone } : {}) } : {}),
      };
      let trip;
      try {
        trip = await client.purchase(body, attempt.key);
      } catch (refusal) {
        if (!current()) return;
        // Stripe mode 3-D Secure (contract v1.2.5): the step is completed with the PaymentIntent client secret, then the
        // same purchase goes again under the same key and token, which books the intent the traveler verified.
        const entry = card.current;
        if (payment.provider !== "stripe" || !(refusal instanceof ApiError) || refusal.code !== "PAYMENT_STEP_UP_REQUIRED"
          || !refusal.clientSecret || !entry) throw refusal;
        stepUpToken.current = { key: attempt.key, token: paymentToken };
        const verified = await entry.completeStepUp(refusal.clientSecret);
        if (!current()) return;
        if (!verified) {
          stepUpToken.current = null;
          throw new ApiError(402, "PAYMENT_DECLINED", stepUpRefused);
        }
        trip = await client.purchase(body, attempt.key);
      }
      if (!current()) return;
      sessionStorage.removeItem(storageKey);
      window.location.assign(`/trips/${encodeURIComponent(trip.id)}`);
    } catch (error) {
      if (!current()) return;
      // A refusal that names a traveler field belongs on that input, like the client-side check.
      const target = error instanceof ApiError ? targetOf(error) : undefined;
      // A supplier's traveler detail or the phone (v1.2.6): the server's sentence is the client's, shown on that input.
      if (error instanceof ApiError && target && (target === "phone" || target.startsWith("travelers["))) {
        const control = target === "phone" ? "phone" : target;
        fields.setErrors({ [control]: error.message });
        (document.getElementsByName(control)[0] as HTMLElement | undefined)?.focus();
        return;
      }
      if (error instanceof ApiError && (target === "name" || target === "email")) {
        // The key is kept. The server answers a key that already has a booking before it checks the traveler fields
        // (PM decision 23): the same fields get that booking back, and different or refused fields get 409
        // IDEMPOTENCY_CONFLICT, which ends below in the conflict state, never here. So this refusal means the key had
        // no booking when it was checked. The corrected fields go out under the same key: if an earlier request with
        // it lands first, they get that booking or the conflict, never a second booking.
        // A name refusal shows what the client rule finds in the name sent, else the kind's refusal wording (a car's lead
        // driver), else the server's own message.
        const sent = String(form.get("name") ?? "");
        fields.setErrors(target === "email"
          ? { email: requirements && error.message === travelerDetailMessages.contactEmailMissing ? error.message : contactEmailMessage }
          : { name: travelerNameProblem(traveler, sent) ?? traveler.refused ?? error.message });
        document.getElementById(`checkout-${target}`)?.focus();
        return;
      }
      const verifyMock = payment.provider === "mock" && error instanceof ApiError &&
        error.status === 402 && error.code === "PAYMENT_STEP_UP_REQUIRED";
      setError(verifyMock ? "Confirm the mock payment verification below." : countdownMessage(error));
      if (conflictRefusal(error)) {
        // This key already has a booking, or its quote belongs to one: nothing is uncertain any more and this key can
        // never buy again. Release it, so reopening this checkout starts fresh instead of restoring the refused key,
        // and end here with the way to My Trips; never a fresh quote and a new key for this offer on this screen.
        try { sessionStorage.removeItem(storageKey); } catch { /* storage unavailable: nothing to clear */ }
        setAttempt(null);
        setRestored(false);
        setAccepted(false);
        setVerification(false);
        setConflict(true);
      }
      if (error instanceof ApiError) {
        setErrorCode(error.code);
        // A trip date is chosen on the search, so the notice links back there to change it.
        if (target === "startDate" || target === "endDate") setDateProblem(target);
        if (error.status === 429 || error.status === 503) retry.start(error.retryAfter);
        if (["QUOTE_EXPIRED", "PRICE_CHANGED", "SOLD_OUT"].includes(error.code)) {
          sessionStorage.removeItem(storageKey);
          setAttempt(null);
        }
        if (error.status === 402) {
          sessionStorage.removeItem(storageKey);
          setAccepted(false);
          setVerification(verifyMock);
          if (!verifyMock) setMethod("tok_mock_success");
        }
      }
      // A terminal refusal means nothing was booked with this key, so the expiry held back for a possible same-key
      // replay no longer needs holding: if the quote has expired meanwhile, show the expired state (no Pay button)
      // rather than a Pay button for a quote the server will refuse (PM decision 14). A quote that already read as
      // expired when it arrived (a fast device clock) is still left to the server.
      // Nothing to replay either, so the key is no longer held for the deadline: it expires the quote as usual.
      if (terminalRefusal(error)) {
        stepUpToken.current = null;
        try { sessionStorage.removeItem(storageKey); } catch { /* storage unavailable: nothing to clear */ }
      }
      const expiresAt = Date.parse(attempt.quote.expiresAt);
      const watched = expiry !== undefined || restored;
      const handled = error instanceof ApiError && ["QUOTE_EXPIRED", "PRICE_CHANGED", "SOLD_OUT"].includes(error.code);
      if (terminalRefusal(error) && !handled && watched && expiresAt <= Date.now()) expire();
    } finally {
      inFlight.current = false;
      if (current()) setBusy(false);
    }
  }

  const quote = attempt?.quote;
  const alert = error && <TravelerNotice role="alert" ref={errorNotice} tabIndex={-1}
    data-session-alert={errorCode === "QUOTE_EXPIRED" ? "" : undefined}>
    {tx(error)}
    {dateProblem && <> <Link className="text-link" href={back}>{tx("Change the")} {tx(dateLabel(offer.kind, dateProblem))}</Link></>}
  </TravelerNotice>;
  const retryNote = <RetryNote id="checkout-retry" retry={retry} className="caption m-0 mt-2 tabular" />;
  const myTrips = <Button asChild variant="outline" className="w-fit"><Link href="/trips">{tx("Check My Trips")}</Link></Button>;

  // The terminal state after a conflict (PM decision 44, mobile's decisions 24 and 29): the server's message and the
  // way to My Trips. No priced quote, no Pay and no "Check final price"; the page header keeps "Back to results".
  if (conflict) return <div className="details-main" data-checkout-state="conflict">
    {tx(alert)}
    {myTrips}
  </div>;

  const step = quote ? 2 : 1;
  return <div className="details-main">
    <ol className="checkout-steps" aria-label={tx("Checkout progress")}>
      {["Check final price", "Traveler and payment", "Confirmation"].map((label, index) => <li key={label}
        className={index + 1 < step ? "done" : undefined} aria-current={index + 1 === step ? "step" : undefined}>
        <span className="step-num">{index + 1 < step ? <BadgeCheck size={14} aria-hidden /> : index + 1}</span>{tx(label)}
      </li>)}
    </ol>
    {tx(!quote && alert)}
    {restored && errorCode === "QUOTE_EXPIRED" && myTrips}
    <section className="panel" aria-labelledby="quote-heading">
      <h2 className="section-title" id="quote-heading" tabIndex={-1} ref={quoteHeading}>{tx(quote ? "Review final price" : "Check current price")}</h2>
      <div className="stack mt-4">
        {restored && <TravelerNotice>{tx("This checkout may already have reached us. Check My Trips or retry with the same details.")}</TravelerNotice>}
        {quote ? <>
          {(quote.totalMinor !== offer.totalMinor || quote.currency !== offer.currency) && <TravelerNotice role="status">{tx("The price changed from")} {tx(money(offer.totalMinor, offer.currency))} {tx("to")} {tx(money(quote.totalMinor, quote.currency))}{tx(". Review and accept the updated total to continue.")}</TravelerNotice>}
          <dl className="costs">
            {/* The offer's own server lines, shown only while the quote confirms that same total: a changed
                price shows the new total alone (no client arithmetic, no stale lines). */}
            {quoteMatchesOffer(quote, offer) && <>
              <div><dt>{tx(productForKind(offer.kind).copy.subtotalLabel)}</dt><dd>{tx(money(offer.baseMinor, offer.currency))}</dd></div>
              <div><dt>{tx("Taxes")}</dt><dd>{tx(money(offer.taxMinor, offer.currency))}</dd></div>
            </>}
            <div className="total"><dt>{tx("Pay now")}</dt><dd>{tx(money(quote.totalMinor, quote.currency))}</dd></div>
            {offer.propertyFeeMinor > 0 && <>
              <div><dt>{tx("Pay at property")}</dt><dd>{tx(money(offer.propertyFeeMinor, quote.currency))}</dd></div>
              <div><dt>{tx("Stay total")}</dt><dd>{tx(money(quote.totalMinor + offer.propertyFeeMinor, quote.currency))}</dd></div>
            </>}
          </dl>
          {note && <p className="checkout-note m-0">{tx(note)}</p>}
          {/* The tier in force now: the quote's own details.cancellation (v1.2.2), else the offer's. A late or none
              tier stands alone; the generic terms would promise a free window that is over. */}
          <LiveTermsLine offer={offer} status={quoteStatus(quote)} />
          <LiveGenericTerms offer={offer} status={quoteStatus(quote)} terms={quote.terms} className="m-0" />
          <p className="caption m-0">{tx(quoteExpiryLabel(quote, offer))}</p>
        </> : <p className="m-0">{tx("Listed online total")} <strong className="tabular">{tx(money(offer.totalMinor, offer.currency))}</strong>{tx(". We confirm the current price with the supplier before you enter payment details.")}</p>}
      </div>
      {!quote && <div className="mt-5">
        {["SOLD_OUT", "RETURN_UNAVAILABLE"].includes(errorCode)
          ? <Button asChild variant="outline"><Link href={back}>{tx("Choose a different option")}</Link></Button>
          : <Button variant="accent" size="lg" className="min-h-12" onClick={requestQuote} disabled={!ready || busy || retry.waiting}
            aria-describedby={retry.waiting ? "checkout-retry" : undefined}>{tx(busy ? "Checking…" : error ? "Check again" : "Check final price")}</Button>}
        {retryNote}
      </div>}
    </section>
    {quote && <form method="post" onSubmit={pay} onInput={fields.recheck} noValidate>
      <section className="panel" aria-labelledby="payment-heading">
        <h2 className="section-title" id="payment-heading">{tx("Traveler and payment")}</h2>
        <div className="stack mt-4">
          {requirements && <PassengerDetails requirements={requirements} kind={offer.kind} account={account} errors={fields.errors} />}
          <FieldGroup>
            <div className="grid gap-4 sm:grid-cols-2">
              {!requirements && <Field data-invalid={fields.errors.name ? true : undefined}>
                <FieldLabel htmlFor="checkout-name">{tx(traveler.label)}</FieldLabel>
                <Input id="checkout-name" name="name" autoComplete="off" defaultValue={account.name} maxLength={traveler.maxLength} required={traveler.required}
                  {...invalidProps("checkout-name", fields.errors.name, traveler.hint ? "checkout-name-hint" : undefined)} />
                {traveler.hint && <p className="field-hint" id="checkout-name-hint">{tx(traveler.hint)}</p>}
                <FieldError id="checkout-name" message={fields.errors.name} />
              </Field>}
              <Field data-invalid={fields.errors.email ? true : undefined}>
                <FieldLabel htmlFor="checkout-email">{tx(requirements?.contact.includes("contactEmail") ? "Contact email" : "Contact email (optional)")}</FieldLabel>
                <Input id="checkout-email" name="email" type="email" autoComplete="off" defaultValue={account.email} maxLength={checkoutLimits.contactEmailMax}
                  required={requirements?.contact.includes("contactEmail") || undefined} {...invalidProps("checkout-email", fields.errors.email)} />
                <FieldError id="checkout-email" message={fields.errors.email} />
              </Field>
              {requirements?.contact.includes("contactPhone") && <ContactPhone error={fields.errors.phone} />}
            </div>
            {payment.provider === "mock" && <Field data-disabled={busy || undefined}>
              <FieldLabel htmlFor="checkout-payment"><CreditCard size={15} aria-hidden /> {tx("Mock payment method")}</FieldLabel>
              <NativeSelect id="checkout-payment" value={method} disabled={busy} onChange={(event) => {
                setMethod(event.target.value);
                setVerification(false);
                if (errorCode === "PAYMENT_STEP_UP_REQUIRED" || errorCode === "PAYMENT_DECLINED") {
                  setErrorCode("");
                  setError("");
                }
              }}>
                <NativeSelectOption value="tok_mock_success">{tx("Mock payment · Approve")}</NativeSelectOption>
                <NativeSelectOption value="tok_mock_decline">{tx("Mock payment · Decline")}</NativeSelectOption>
                <NativeSelectOption value="tok_mock_step_up">{tx("Mock payment · Request verification")}</NativeSelectOption>
              </NativeSelect>
            </Field>}
            {payment.provider === "stripe" && <Field data-disabled={busy || undefined}>
              <FieldTitle id="checkout-card-label" className="text-secondary"><CreditCard size={15} aria-hidden /> {tx("Card details")}</FieldTitle>
              {process.env.NEXT_PUBLIC_DJL_SANDBOX === "1" && <p className="field-hint">{tx("Duffel inventory and Stripe payments are simulated. No real charges.")}</p>}
              <div role="group" aria-labelledby="checkout-card-label">
                <StripeCardField publishableKey={payment.publishableKey} amountMinor={quote.totalMinor} currency={quote.currency} entry={card} disabled={busy} />
              </div>
            </Field>}
          </FieldGroup>
          {payment.provider === "unavailable" && <TravelerNotice role="status">{tx(paymentUnavailable)}</TravelerNotice>}
          {tx(alert)}
          <Field orientation="horizontal" className="consent-field">
            <Checkbox id="checkout-consent" checked={accepted} onCheckedChange={(value) => setAccepted(value === true)} required aria-describedby="checkout-consent-links" />
            <FieldLabel htmlFor="checkout-consent"><span>{tx("I accept the total of")} {tx(money(quote.totalMinor, quote.currency))} {tx("and the booking terms.")}</span></FieldLabel>
          </Field>
          <p id="checkout-consent-links" className="caption consent-links m-0">{tx("Read the")} <Link href="/terms" target="_blank" rel="noopener">{tx("Terms of service")}</Link> {tx("and the")} <Link href="/privacy" target="_blank" rel="noopener">{tx("Privacy notice")}</Link> {tx("(each opens in a new tab).")}</p>
          <div>
            <Button type="submit" variant="accent" size="lg" className="min-h-12 w-full sm:w-fit" disabled={!accepted || busy || retry.waiting || payment.provider === "unavailable"}
              aria-describedby={retry.waiting ? "checkout-retry" : undefined}><Lock data-icon="inline-start" aria-hidden />{busy ? tx("Processing…") : verification ? tx("Verify and pay") : tx.msg("Pay {0}", money(quote.totalMinor, quote.currency))}</Button>
            {retryNote}
          </div>
        </div>
      </section>
    </form>}
  </div>;
}

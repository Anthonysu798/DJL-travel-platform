"use client";

// The checkout summary follows the current quote (PM decision 9). CheckoutForm owns the quote; it publishes it
// here, and the summary aside reads it. Before a quote (or after the quote expired and was cleared) the summary
// shows the offer read at page load; once a quote exists its chip, tier line and terms come from the quote's own
// details.cancellation, so a fresh late quote shows the late tier with no Refundable chip, no generic terms and no
// request for another fresh quote.
import { createContext, useContext, useEffect, useMemo, useState, type ReactNode } from "react";
import type { Offer, Quote } from "@contract";
import { RateChips } from "@/features/hotels/rate-chips";
import { quoteStatus } from "@/features/products/offer-cancellation";
import { LiveGenericTerms, LiveTermsLine } from "@/features/products/live-terms";

type CurrentQuote = { quote: Quote | null; setQuote: (quote: Quote | null) => void };

const CheckoutQuoteContext = createContext<CurrentQuote | null>(null);

/** Shares the current checkout quote between the form and the summary aside. */
export function CheckoutQuoteProvider({ children }: { children: ReactNode }) {
  const [quote, setQuote] = useState<Quote | null>(null);
  const value = useMemo(() => ({ quote, setQuote }), [quote]);
  return <CheckoutQuoteContext.Provider value={value}>{children}</CheckoutQuoteContext.Provider>;
}

/** Publishes the form's current quote (none while there is no quote). A no-op outside a provider. */
export function usePublishQuote(quote: Quote | null | undefined) {
  const setQuote = useContext(CheckoutQuoteContext)?.setQuote;
  useEffect(() => { setQuote?.(quote ?? null); }, [setQuote, quote]);
}

/** The current quote (null before one exists or outside a provider). */
export function useCurrentQuote() {
  return useContext(CheckoutQuoteContext)?.quote ?? null;
}

/**
 * The summary's chip, tier line and terms. With a quote, its status (else the offer's, for an older server) and
 * its terms; without one, the offer's. All live: a deadline that passes while checkout is open reads as ended.
 */
export function CheckoutSummaryTerms({ offer }: { offer: Offer }) {
  const quote = useCurrentQuote();
  const status = quote ? quoteStatus(quote) : undefined;
  return <>
    <div className="mt-4"><RateChips offer={offer} status={status} live /></div>
    <LiveTermsLine offer={offer} status={status} className="mt-4" />
    <LiveGenericTerms offer={offer} status={status} terms={quote?.terms ?? offer.terms} className="panel-note" />
  </>;
}

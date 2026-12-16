import { requestCopy } from "@/i18n/server";
import type { Metadata } from "next";
import Link from "next/link";
import type { QuoteRequest } from "@contract";
import { Button } from "@/components/ui/button";
import { ArrowLeft } from "@/components/icons";
import { Trail } from "@/components/trail";
import { TravelerNotice } from "@/components/traveler-notice";
import { CheckoutForm } from "@/features/checkout/checkout-form";
import { loadPaymentSetup } from "@/features/checkout/payment-setup";
import { checkoutTitle } from "@/features/checkout/checkout-title";
import { selectedOffer } from "@/features/hotels/offer-detail";
import { CheckoutQuoteProvider, CheckoutSummaryTerms, CheckoutSummaryTotal } from "@/features/checkout/checkout-quote";
import { viewForKind } from "@/features/products/registry";
import { count, text } from "@/lib/format";
import { message } from "@/lib/http";
import { responsiveImage } from "@/lib/images";
import { isSearchKind, searchProduct } from "@/lib/products";
import { queryValue, searchKeys, searchParams, type SearchQuery } from "@/lib/search";
import { getSession, serverClient } from "@/lib/server-http";

export const dynamic = "force-dynamic";
// The title names the kind only (hotel, flight or car rental), never the offer or the traveler.
export async function generateMetadata({searchParams: params}: {searchParams: Promise<SearchQuery>}): Promise<Metadata> {
  const kind = queryValue(await params, "kind");
  return { title: checkoutTitle(isSearchKind(kind) ? kind : undefined), robots: { index: false, follow: false } };
}

export default async function CheckoutPage({searchParams: params}: {searchParams: Promise<SearchQuery>}) {
  const {tx}=await requestCopy();
  const query = await params;
  const kind = queryValue(query, "kind");
  const id = queryValue(query, "offer");
  // Fail closed: only live product routes reach checkout.
  if (!id || !isSearchKind(kind)) return <div className="wrap page"><div className="empty-state">
    <h1 className="page-title">{tx("Choose a trip first")}</h1><p>{tx("Search for a trip, then continue to checkout from its price details.")}</p>
    <Button asChild variant="accent"><Link href="/">{tx("Start a search")}</Link></Button></div></div>;
  const session = await getSession();
  const queryString = searchParams(query, [...searchKeys, "kind", "offer"]).toString();
  const results = searchParams(query, searchKeys).toString();
  const back = `/${kind}${results ? "?" + results : ""}`;
  if (!session) return <div className="wrap page"><div className="empty-state">
    <h1 className="page-title">{tx("Sign in to check out")}</h1><p>{tx("Sign in to create a booking and find it in My Trips.")}</p>
    <Button variant="accent" asChild><Link href={`/account?next=${encodeURIComponent("/checkout?" + queryString)}`}>{tx("Sign in")}</Link></Button></div></div>;

  try {
    const offer = await selectedOffer(id, kind, query);
    const api = await serverClient();
    // How this deployment takes a payment (mock choices, or Stripe card entry with the mode's publishable key).
    const [account, payment] = await Promise.all([api.account(), loadPaymentSetup(api)]);
    const details = offer.details;
    const product = searchProduct(kind);
    const view = viewForKind(offer.kind);
    const { SummaryFacts, SummaryMark } = view;
    const endDate = text(details, "endDate");
    // The server rebuilds and reprices the offer from these values; no client price is sent.
    const quoteRequest: QuoteRequest = {
      offerId: id,
      startDate: text(details, "startDate"),
      ...(endDate ? {endDate} : {}),
      quantity: count(details, product.quantityKey) ?? 1,
      ...view.quoteFields?.(details, query),
    };

    const photo = view.summaryPhoto?.(offer);
    const ProductIcon = product.icon;
    return <div className="wrap page">
      <div className="page-top">
        <Trail items={[{ label: "Home", href: "/" }, { label: product.label, href: back }, { label: "Checkout" }]} />
        <Link className="back-link" href={back}><ArrowLeft size={16} aria-hidden /> {tx("Back to results")}</Link>
      </div>
      <h1 className="page-title mb-6">{tx("Checkout")}</h1>
      <CheckoutQuoteProvider><div className="details-grid">
        <CheckoutForm offer={offer} quoteRequest={quoteRequest} account={account} back={back} storageKey={`djl.checkout.${session.alias}.${queryString}`}
          traveler={view.traveler} note={view.checkoutNote?.(offer)} payment={payment} />
        <aside className="sticky-aside" aria-labelledby="summary-heading">
          <div className="panel panel-raised">
            <div className="summary-offer">
              {SummaryMark ? <SummaryMark details={details} /> : <span className="summary-thumb">
                {/* eslint-disable-next-line @next/next/no-img-element */}
                {photo ? <img {...responsiveImage(photo, "64px")} alt="" /> : <ProductIcon size={24} aria-hidden />}
              </span>}
              <div>
                <h2 className="result-title" id="summary-heading">{tx(offer.title)}</h2>
                <p className="caption m-0">{tx(offer.subtitle)}</p>
              </div>
            </div>
            <SummaryFacts details={details} />
            <CheckoutSummaryTotal offer={offer} />
            {/* Live, and following the current quote (PM decision 9): the chip, the tier line and the terms come from
                the quote's details.cancellation once a quote exists; a passed free deadline reads as ended. */}
            <CheckoutSummaryTerms offer={offer} />
          </div>
        </aside>
      </div></CheckoutQuoteProvider>
    </div>;
  } catch (error) {
    return <div className="wrap page stack"><Link className="back-link" href={back}><ArrowLeft size={16} aria-hidden /> {tx("Back to results")}</Link><h1 className="page-title">{tx("Checkout unavailable")}</h1><TravelerNotice role="alert">{tx(message(error))}</TravelerNotice></div>;
  }
}

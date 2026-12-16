// "Back to results" is a document link: Next 16.2 can drop a client navigation back to the
// page the traveler just left (seen in tests/browser/traveler.mjs), and the results page is server-rendered anyway.
import { requestCopy } from "@/i18n/server";
import Link from "next/link";
import {RouteMap} from "@/features/journey/route-board";
import { cache } from "react";
import { ArrowLeft, ArrowRight, BadgeCheck } from "@/components/icons";
import { Button } from "@/components/ui/button";
import { TravelerNotice } from "@/components/traveler-notice";
import { refundable } from "./rate";
import { Trail } from "@/components/trail";
import { PolicyNotes } from "@/components/policy-notes";
import { CostBreakdown, offerTotal } from "@/features/products/offer-parts";
import { viewForKind } from "@/features/products/registry";
import { DetailPriceBar } from "@/features/products/detail-price-bar";
import { money } from "@/lib/format";
import { message } from "@/lib/http";
import { kindMatchesRoute, searchProduct } from "@/lib/products";
import { serverClient } from "@/lib/server-http";
import { searchKeys, searchParams, type SearchKind, type SearchQuery } from "@/lib/search";

// Kept for existing imports; these now live with the shared offer pieces.
export { CancellationPolicy, CostBreakdown } from "@/features/products/offer-parts";
export { HotelFacts } from "./hotel-facts";

// The search values the API needs to rebuild an offer for the traveler's search (cars: counters, wall times
// and the age band). Filters and sort never change an offer, so they stay out of the request.
const offerKeys = ["origin", "destination", "startDate", "endDate", "guests", "cabin",
  "pickup", "dropoff", "pickupDate", "pickupTime", "dropoffDate", "dropoffTime", "driverAge"];

// One request per render: generateMetadata and the page share the same offer.
const loadOffer = cache(async (id: string, kind: SearchKind, query: string) => {
  const api = await serverClient();
  const params = new URLSearchParams(query);
  const offer = params.size ? await api.offer(id, Object.fromEntries(params)) : await api.offer(id);
  // Fail closed: an offer of another (or unknown) kind never renders under this route.
  if (!kindMatchesRoute(offer.kind, kind)) throw new Error("Offer type changed.");
  return offer;
});

export async function selectedOffer(id: string, kind: SearchKind, query: SearchQuery) {
  return loadOffer(id, kind, searchParams(query, offerKeys).toString());
}

/** Page title for an offer: its name, or the collection label when it cannot be loaded. */
export async function offerTitle(id: string, kind: SearchKind, query: SearchQuery) {
  try {
    return (await selectedOffer(id, kind, query)).title;
  } catch {
    return searchProduct(kind).label;
  }
}

export async function OfferDetail({id, kind, query}: {id: string; kind: SearchKind; query: SearchQuery}) {
  const {tx}=await requestCopy();
  const product = searchProduct(kind);
  const backParams = searchParams(query, searchKeys);
  const back = `/${kind}${backParams.size ? "?" + backParams : ""}`;
  let offer;
  try {
    offer = await selectedOffer(id, kind, query);
  } catch (error) {
    return <div className="wrap page stack">
      <a href={back} className="back-link"><ArrowLeft size={16} aria-hidden /> {tx("Back to results")}</a>
      <h1 className="page-title">{tx("Option unavailable")}</h1>
      <TravelerNotice role="alert">{tx(message(error))}</TravelerNotice>
    </div>;
  }
  const view = viewForKind(offer.kind);
  const { DetailHead, DetailGallery, DetailMain } = view;
  const Breakdown = view.PriceBreakdown ?? CostBreakdown;
  const extraAssurance = view.detailAssurance?.(offer);
  const checkout = searchParams(query, searchKeys.filter((key) => !["sort", "stops", "cursor", "vehicleClass", "transmission", "supplier", "seats"].includes(key)));
  checkout.set("kind", kind);
  checkout.set("offer", id);
  const bookable = offer.capabilities.includes("book");
  return <div className={`${view.detailClass}${bookable ? " has-price-bar" : ""}`}>
    <div className="page-top">
      <Trail items={[
        { label: "Home", href: "/" },
        { label: product.label, href: back },
        ...(view.detailCrumbs?.(offer, back) ?? []),
        { label: offer.title },
      ]} />
      <a href={back} className="back-link"><ArrowLeft size={16} aria-hidden /> {tx("Back to results")}</a>
    </div>
    <DetailHead offer={offer} />
    {DetailGallery && <DetailGallery offer={offer} />}
    <div className="details-grid">
      <div className="details-main offer-panels">
        {typeof offer.details.origin==="string" && typeof offer.details.destination==="string" && <RouteMap from={offer.details.origin} to={offer.details.destination}/>}
        <DetailMain offer={offer} />
        <section className="panel detail-notes" aria-label={tx("More details")}>
          <PolicyNotes items={[
            { id: "price", title: "How this price works", body: <><p>{tx(product.copy.priceExplainer)}</p><p><Link className="underline underline-offset-4" href="/guides/total-price">{tx("What the total price includes")}</Link></p></> },
            { id: "change", title: "If something changes before you pay", body: <p>{tx("Prices are checked again when you continue. If the total changes, you will see the new amount and can choose whether to accept it.")}</p> },
          ]} />
        </section>
      </div>
      <aside className="sticky-aside" aria-labelledby="price-heading">
        <div className="price-card" id="price-card">
          <div className="price-card-head">
            <h2 id="price-heading">{tx("Price details")}</h2>
            <strong>{tx(money(offerTotal(offer), offer.currency))}</strong>
            <span>{tx(product.copy.priceCardNote)}</span>
          </div>
          <div className="price-card-body">
            <Breakdown offer={offer} />
            {bookable
              ? <Button asChild variant="accent" size="lg" className="mt-5 w-full min-h-12">
                <Link href={`/checkout?${checkout}`}>{tx("Check final price")} <ArrowRight data-icon="inline-end" aria-hidden /></Link>
              </Button>
              : <TravelerNotice role="status" className="mt-5">{tx("This option cannot be booked online right now. Go back to the results to choose another.")}</TravelerNotice>}
            <ul className="assurance">
              <li><BadgeCheck size={15} aria-hidden /> {tx("You see the final total before paying.")}</li>
              <li><BadgeCheck size={15} aria-hidden /> {tx(refundable(offer) ? "Cancellation terms apply as shown." : "This rate cannot be refunded after booking.")}</li>
              {extraAssurance && <li><BadgeCheck size={15} aria-hidden /> {tx(extraAssurance)}</li>}
            </ul>
          </div>
        </div>
      </aside>
    </div>
    {bookable && <DetailPriceBar total={money(offerTotal(offer), offer.currency)} note={product.copy.priceCardNote} href={`/checkout?${checkout}`} cardId="price-card" />}
  </div>;
}

import type { Metadata } from "next";
import { requestCopy } from "@/i18n/server";
import { listingHeading } from "@/features/hotels/listings";
import { duffel, type SearchKind } from "@/lib/products";
import type { SearchQuery } from "@/lib/search";
import { hasSearchInput, pageMetadata } from "@/lib/seo";

// Titles and descriptions for the collection pages. The bare collection (/hotels) is the indexable landing page;
// a search (/hotels?destination=…&startDate=…) is a result page for one visitor's dates, so it is crawled for its
// links but not indexed, which keeps endless date and filter combinations out of the index.
const landing: Record<SearchKind, { title: string; description: string }> = {
  hotels: {
    title: "Hotels: compare stay totals with taxes included",
    description: "Search hotels by city and dates. Every stay total includes taxes, and fees paid at the property are listed separately.",
  },
  flights: {
    title: "Flights: compare fares with taxes included",
    description: "Search flights by airport and date, and compare fares with taxes included before you pay.",
  },
  cars: duffel
    ? { title: "Compare car rental rates", description: "Compare car rental rates near your arrival airport." }
    : {
        title: "Airport car rentals with taxes included",
        description: "Rent a car at an airport counter. Rental totals include taxes and online fees, and the deposit is held at the counter.",
      },
};

export async function collectionMetadata(kind: SearchKind, query: SearchQuery): Promise<Metadata> {
  const { tx, locale } = await requestCopy();
  const copy = landing[kind];
  if (hasSearchInput(query)) {
    const heading = duffel && kind === "cars" ? copy.title : listingHeading(kind, query).replace(/\.$/, "");
    return pageMetadata({ path: `/${kind}`, title: tx(heading), description: tx(copy.description), locale, indexable: false });
  }
  return pageMetadata({ path: `/${kind}`, title: tx(copy.title), description: tx(copy.description), locale });
}

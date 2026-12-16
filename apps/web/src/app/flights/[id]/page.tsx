import type { Metadata } from "next";
import { OfferDetail, offerTitle } from "@/features/hotels/offer-detail";
import type { SearchQuery } from "@/lib/search";

type Props = { params: Promise<{ id: string }>; searchParams: Promise<SearchQuery> };

export async function generateMetadata({ params, searchParams }: Props): Promise<Metadata> {
  const { id } = await params;
  // An offer page is priced for one search's dates: crawled for links, never indexed.
  return { title: await offerTitle(id, "flights", await searchParams), robots: { index: false, follow: true } };
}

export default async function Page({ params, searchParams }: Props) {
  const { id } = await params;
  return <OfferDetail id={id} kind="flights" query={await searchParams} />;
}

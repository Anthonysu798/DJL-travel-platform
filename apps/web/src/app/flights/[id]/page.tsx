import type { Metadata } from "next";
import { OfferDetail, offerTitle } from "@/features/hotels/offer-detail";
import type { SearchQuery } from "@/lib/search";

type Props = { params: Promise<{ id: string }>; searchParams: Promise<SearchQuery> };

export async function generateMetadata({ params, searchParams }: Props): Promise<Metadata> {
  const { id } = await params;
  return { title: await offerTitle(id, "flights", await searchParams) };
}

export default async function Page({ params, searchParams }: Props) {
  const { id } = await params;
  return <OfferDetail id={id} kind="flights" query={await searchParams} />;
}

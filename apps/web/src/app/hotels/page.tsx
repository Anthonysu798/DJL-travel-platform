import type { Metadata } from "next";
import { Listings, listingHeading } from "@/features/hotels/listings";
import type { SearchQuery } from "@/lib/search";

type Props = { searchParams: Promise<SearchQuery> };

export async function generateMetadata({ searchParams }: Props): Promise<Metadata> {
  const heading = listingHeading("hotels", await searchParams);
  return { title: heading.replace(/\.$/, "") };
}

export default async function Page({ searchParams }: Props) {
  return <Listings kind="hotels" query={await searchParams} />;
}

import "./fares.css";
import type { Metadata } from "next";
import { Listings } from "@/features/hotels/listings";
import { collectionMetadata } from "@/features/guide/collection-metadata";
import { GuideLinks } from "@/features/guide/guide-links";
import { hasSearchInput } from "@/lib/seo";
import type { SearchQuery } from "@/lib/search";

type Props = { searchParams: Promise<SearchQuery> };

export async function generateMetadata({ searchParams }: Props): Promise<Metadata> {
  return collectionMetadata("flights", await searchParams);
}

export default async function Page({ searchParams }: Props) {
  const query = await searchParams;
  return <>
    <Listings kind="flights" query={query} />
    {!hasSearchInput(query) && <GuideLinks route="flights" />}
  </>;
}

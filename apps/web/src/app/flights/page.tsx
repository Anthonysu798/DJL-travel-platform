import "./fares.css";
import type { Metadata } from "next";
import { Listings } from "@/features/hotels/listings";
import { collectionMetadata } from "@/features/guide/collection-metadata";
import type { SearchQuery } from "@/lib/search";

type Props = { searchParams: Promise<SearchQuery> };

export async function generateMetadata({ searchParams }: Props): Promise<Metadata> {
  return collectionMetadata("flights", await searchParams);
}

export default async function Page({ searchParams }: Props) {
  return <Listings kind="flights" query={await searchParams} />;
}

import { SupplierRates } from "@/features/cars/supplier-rates";
import { duffel } from "@/lib/products";
import type { Metadata } from "next";
import { Listings } from "@/features/hotels/listings";
import { collectionMetadata } from "@/features/guide/collection-metadata";
import type { SearchQuery } from "@/lib/search";

type Props = { searchParams: Promise<SearchQuery> };

export async function generateMetadata({ searchParams }: Props): Promise<Metadata> {
  return collectionMetadata("cars", await searchParams);
}

export default async function Page({ searchParams }: Props) {
  if (duffel) return <SupplierRates query={await searchParams} />;
  return <Listings kind="cars" query={await searchParams} />;
}

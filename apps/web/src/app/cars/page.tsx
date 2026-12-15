import { SupplierRates } from "@/features/cars/supplier-rates";
import { duffel } from "@/lib/products";
import type { Metadata } from "next";
import { Listings, listingHeading } from "@/features/hotels/listings";
import type { SearchQuery } from "@/lib/search";

type Props = { searchParams: Promise<SearchQuery> };

export async function generateMetadata({ searchParams }: Props): Promise<Metadata> {
  if (duffel) return { title: "Compare car rental rates" };
  const heading = listingHeading("cars", await searchParams);
  return { title: heading.replace(/\.$/, "") };
}

export default async function Page({ searchParams }: Props) {
  if (duffel) return <SupplierRates query={await searchParams} />;
  return <Listings kind="cars" query={await searchParams} />;
}

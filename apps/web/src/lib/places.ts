import { fallbackProduct, productForRoute } from "./products";

// Licensed photographs for places and stay types (sources in docs/design/licenses/photo-credits.md).
export const destinationPhotos: Record<string, string> = {
  Toronto: "toronto", Vancouver: "vancouver", Banff: "banff", "Québec City": "quebec-city", Muskoka: "muskoka",
  Tofino: "tofino", Whistler: "whistler", "New York": "new-york", London: "london", Paris: "paris", Tokyo: "tokyo",
};

const categoryPhotos: Record<string, string> = {
  beachfront: "tofino", lakefront: "muskoka", mountain: "banff", ski: "whistler", waterfront: "vancouver", city: "toronto", historic: "quebec-city",
};

/** A place photo for a search: the city, then the stay type, then the product's own fallback photo. */
export function placePhoto({ destination, category, kind }: { destination?: string; category?: string; kind: string }) {
  const wanted = destination?.trim().toLowerCase();
  const city = wanted ? Object.keys(destinationPhotos).find((name) => name.toLowerCase() === wanted || wanted.startsWith(name.toLowerCase())) : undefined;
  if (city) return `/images/destinations/${destinationPhotos[city]}.webp`;
  if (category && categoryPhotos[category]) return `/images/destinations/${categoryPhotos[category]}.webp`;
  return (productForRoute(kind) ?? fallbackProduct).fallbackPhoto;
}

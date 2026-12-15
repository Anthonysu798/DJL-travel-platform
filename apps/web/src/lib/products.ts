// One registry for every product kind the traveler site knows about. Labels, routes, icons, the
// fallback photo and kind-specific copy live here so pages never branch on "hotel or else flight".
// Adding a kind means one entry here plus one view module in features/products.
// Unknown kinds resolve to `fallbackProduct`, a neutral description that never renders flight UI.
import type { ComponentType } from "react";
import { BedDouble, Car, Luggage, Plane, type IconProps } from "@/components/icons";

export type ProductCopy = {
  /** Accessible name of the search region, e.g. "Hotel search". */
  searchRegion: string;
  /** Search button label, e.g. "Search hotels". */
  searchAction: string;
  /** Results heading when the query does not name a place. */
  findHeading: string;
  resultsLead: string;
  resultsNote: string;
  emptyTitle: string;
  emptyHint: string;
  /** Result call to action, e.g. "View room". */
  viewAction: string;
  /** Trip page section heading, e.g. "Stay details". */
  detailsHeading: string;
  subtotalLabel: string;
  totalLabel: string;
  /** Note under the result price. */
  priceNote: string;
  /** Note under the price-card total on the detail page. */
  priceCardNote: string;
  /** Plain-language explanation of what the total covers. */
  priceExplainer: string;
  /** Row label for a per-unit price (hotels: per night). Omitted when the kind has no unit price. */
  unitLabel?: string;
  /** Row label for an amount paid outside checkout (hotels: at the property). */
  payLaterLabel?: string;
  /** Status label for a pending booking when it differs from the generic one. */
  pendingStatus?: string;
  /**
   * Checkout heading for a supplier's traveler entry (contract v1.2.6), e.g. "Lead guest". Omitted: "Passenger 1",
   * "Passenger 2" and so on.
   */
  travelerHeading?: string;
  /** Receipt row label for the supplier's confirmation code (contract v1.2.6). Omitted: "Supplier reference". */
  confirmationLabel?: string;
};

export type ProductDefinition = {
  /** The API's Offer.kind and Trip.kind value. */
  kind: string;
  /** URL segment of the collection, e.g. "hotels" for /hotels. */
  route: string;
  /** Plural label used in navigation and breadcrumbs. */
  label: string;
  /** Short label for a booking of this kind in trip lists. */
  tripLabel: string;
  noun: { one: string; many: string };
  icon: ComponentType<IconProps>;
  /** Licensed photo shown when a search has no place photo. Path under apps/web/public. */
  fallbackPhoto: string;
  /** Only enabled kinds get navigation, search and checkout. */
  enabled: boolean;
  /** The details field that holds the party size. */
  quantityKey: string;
  /** Extra sort options after "Recommended" and "Lowest total". */
  sortOptions: readonly { value: string; label: string }[];
  copy: ProductCopy;
};

// Public build profile only. The API independently enforces the adapter's supported kinds.
export const duffel = process.env.NEXT_PUBLIC_DJL_DUFFEL === "flights" || process.env.NEXT_PUBLIC_DJL_DUFFEL === "stays";
export const flightsOnly = process.env.NEXT_PUBLIC_DJL_DUFFEL === "flights";

const hotel = {
  kind: "hotel",
  route: "hotels",
  label: "Hotels",
  tripLabel: "Hotel stay",
  noun: { one: "stay", many: "stays" },
  icon: BedDouble,
  fallbackPhoto: "/images/home/hero-cove.webp",
  enabled: !flightsOnly,
  quantityKey: "guests",
  sortOptions: [{ value: "rating", label: "Guest rating" }],
  copy: {
    searchRegion: "Hotel search",
    searchAction: "Search hotels",
    findHeading: "Find a hotel.",
    resultsLead: "Every total includes taxes. Fees paid at the property are listed separately.",
    resultsNote: "Totals cover your whole stay",
    emptyTitle: "No stays available",
    emptyHint: "Try another destination or change your dates.",
    viewAction: "View room",
    detailsHeading: "Stay details",
    subtotalLabel: "Room subtotal",
    totalLabel: "Stay total",
    priceNote: "Stay total",
    priceCardNote: "Stay total for your dates",
    priceExplainer: "The stay total includes the room rate and taxes for every night. Any amount collected by the property is listed separately and paid there, not online.",
    unitLabel: "Nightly rate with taxes",
    payLaterLabel: "Pay at property",
    travelerHeading: "Lead guest",
    confirmationLabel: "Hotel confirmation code",
  },
} as const satisfies ProductDefinition;

const flight = {
  kind: "flight",
  route: "flights",
  label: "Flights",
  tripLabel: "Flight",
  noun: { one: "flight", many: "flights" },
  icon: Plane,
  fallbackPhoto: "/images/home/wing-clouds.webp",
  enabled: true,
  quantityKey: "passengers",
  sortOptions: [{ value: "duration", label: "Shortest flight" }],
  copy: {
    searchRegion: "Flight search",
    searchAction: "Search flights",
    findHeading: "Find a flight.",
    resultsLead: duffel ? "Compare fares with taxes included. Prices are checked again at checkout." : "Fares include taxes. Baggage and change rules are shown on each fare.",
    resultsNote: "Totals include taxes",
    emptyTitle: "No flights available",
    emptyHint: "Try different airports, dates or a different cabin.",
    viewAction: "View flight",
    detailsHeading: "Flight details",
    subtotalLabel: "Fare subtotal",
    totalLabel: "Flight total",
    priceNote: "Total fare with taxes",
    priceCardNote: "Fare total for every traveler",
    priceExplainer: "The fare total includes taxes for every traveler on this search. You see the final price before you pay, and the total you accept is the amount charged.",
    pendingStatus: "Pending ticket issuance",
    confirmationLabel: "Airline booking reference",
  },
} as const satisfies ProductDefinition;

// Car rentals (docs/integrations/car-rentals-spec.md v1.1): one driver, priced per started 24 hours.
const car = {
  kind: "car",
  route: "cars",
  label: "Cars",
  tripLabel: "Car rental",
  noun: { one: "car", many: "cars" },
  icon: Car,
  fallbackPhoto: "/images/destinations/banff.webp",
  enabled: !duffel,
  quantityKey: "drivers",
  sortOptions: [{ value: "price_desc", label: "Highest total" }],
  copy: {
    searchRegion: "Car search",
    searchAction: "Search cars",
    findHeading: "Find a car.",
    resultsLead: "Totals include taxes and fees charged online. Deposits are held at the counter.",
    resultsNote: "Totals cover the whole rental",
    emptyTitle: "No cars available",
    emptyHint: "Try another pick-up location or change your dates.",
    viewAction: "View car",
    detailsHeading: "Rental details",
    subtotalLabel: "Rental subtotal",
    totalLabel: "Rental total",
    priceNote: "Rental total with taxes",
    priceCardNote: "Rental total for your dates",
    priceExplainer: "The rental total includes the daily rate, any young driver or one-way fee, and taxes, all charged online. A refundable deposit is held on a card at the counter and never charged online.",
    unitLabel: "Daily rate before taxes",
    pendingStatus: "Pending supplier confirmation",
    confirmationLabel: "Rental confirmation",
  },
} as const satisfies ProductDefinition;

export const productRegistry = [hotel, flight, car] as const;

type Registered = (typeof productRegistry)[number];
/** Collection routes that are live: search, results, detail and checkout accept only these. */
export type SearchKind = Registered["route"];
export type ProductKind = Registered["kind"];

/** A neutral description for kinds this build does not know. It never claims to be a flight. */
export const fallbackProduct: ProductDefinition = {
  kind: "unknown",
  route: "",
  label: "Trips",
  tripLabel: "Booking",
  noun: { one: "option", many: "options" },
  icon: Luggage,
  fallbackPhoto: "/images/home/hero-cove.webp",
  enabled: false,
  quantityKey: "quantity",
  sortOptions: [],
  copy: {
    searchRegion: "Travel search",
    searchAction: "Search",
    findHeading: "Find your next trip.",
    resultsLead: "Totals include taxes.",
    resultsNote: "Totals include taxes",
    emptyTitle: "No options available",
    emptyHint: "Try a different search.",
    viewAction: "View details",
    detailsHeading: "Booking details",
    subtotalLabel: "Subtotal",
    totalLabel: "Total",
    priceNote: "Total with taxes",
    priceCardNote: "Total with taxes",
    priceExplainer: "The total includes taxes. You see the final price before you pay, and the total you accept is the amount charged.",
  },
};

const byKind = new Map<string, ProductDefinition>(productRegistry.map((product) => [product.kind, product]));
const byRoute = new Map<string, ProductDefinition>(productRegistry.map((product) => [product.route, product]));

/** The product for an API kind ("hotel"); unknown or missing kinds get the neutral fallback. */
export function productForKind(kind: unknown): ProductDefinition {
  return (typeof kind === "string" && byKind.get(kind)) || fallbackProduct;
}

/** The product for a collection route ("hotels"), or undefined when the route is unknown. */
export function productForRoute(route: unknown): ProductDefinition | undefined {
  return typeof route === "string" ? byRoute.get(route) : undefined;
}

/** True only for routes of enabled kinds. Use it to fail closed on query and path input. */
export function isSearchKind(route: unknown): route is SearchKind {
  return productForRoute(route)?.enabled === true;
}

/** Enabled products in display order (navigation, mode tabs, footer). */
export function enabledProducts(): ProductDefinition[] {
  return productRegistry.filter((product) => product.enabled);
}

/** The enabled product for a live route. Throws on programming errors so they surface in tests. */
export function searchProduct(route: SearchKind): ProductDefinition {
  const product = productForRoute(route);
  if (!product?.enabled) throw new Error(`Unsupported product route: ${String(route)}`);
  return product;
}

/** Whether an API offer kind matches a live route, e.g. ("hotel", "hotels"). */
export function kindMatchesRoute(kind: unknown, route: SearchKind) {
  return productForKind(kind) === productForRoute(route);
}

/** The link for a kind's collection page, or the home page when the kind is not live. */
export function collectionHref(product: ProductDefinition) {
  return product.enabled ? `/${product.route}` : "/";
}

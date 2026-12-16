export type { SearchKind } from "./products";
export type SearchQuery = Record<string, string | string[] | undefined>;
export const resultFocusKey = "djl.resultFocus";

export function queryValue(query: SearchQuery, key: string) {
  const value = query[key];
  return Array.isArray(value) ? value[0] ?? "" : value ?? "";
}

export function searchParams(query: SearchQuery, keys: readonly string[]) {
  const params = new URLSearchParams();
  keys.forEach((key) => {
    const value = queryValue(query, key);
    if (value) params.set(key, value);
  });
  return params;
}

export const searchKeys = [
  "q", "origin", "destination", "category", "startDate", "endDate", "guests", "children", "cabin", "rooms", "stops", "refundable", "sort", "journey",
  // Car rentals: the counters, local wall times and the driver's age band (never a date of birth).
  "pickup", "dropoff", "pickupDate", "pickupTime", "dropoffDate", "dropoffTime", "driverAge", "vehicleClass", "transmission", "supplier", "seats",
  "cursor",
];

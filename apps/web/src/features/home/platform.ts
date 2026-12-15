import type {Destination, DiscoveryHome, FareWatchRequest, HistoryEntryRequest} from "@contract";

import { isSearchKind, productForKind, type ProductKind, type SearchKind } from "@/lib/products";
import { queryValue, type SearchQuery } from "@/lib/search";

export const platformEnabled = process.env.NEXT_PUBLIC_DJL_PLATFORM === "1";

export function photoPath(url: string) {
  const key = url.match(/\/([a-f0-9]{64}-(?:320|640|960|1440))(?:\.webp)?$/)?.[1];
  return key ? "/media/"+key : undefined;
}
export function destinationLink(item:Destination, feed:DiscoveryHome) {
  const {defaults:d} = feed;
  if(item.action==="search_hotels" && isSearchKind("hotels"))return "/hotels?"+new URLSearchParams({destination:item.name,startDate:d.stayStart,endDate:d.stayEnd,guests:String(d.guests)});
  if(item.action==="search_cars" && isSearchKind("cars") && d.weekends.length)return "/cars?"+new URLSearchParams({pickup:item.code,pickupDate:d.weekends[0].start,dropoffDate:d.weekends[0].end});
  if(item.action!=="search_flights")return null;
  const origin=feed.routes.find(r=>r.destination===item.code)?.origin??d.origin;
  if(origin===item.code)return null;
  return "/flights?"+new URLSearchParams({origin,destination:item.code,startDate:d.flightDate,journey:"one-way",guests:"1",cabin:"economy"});
}

export function flightLink(watch:FareWatchRequest) {
  const {origin,destination,startDate,endDate,cabin,guests}=watch;
  return "/flights?"+new URLSearchParams({origin,destination,startDate,cabin,guests:String(guests),
    journey:endDate?"round-trip":"one-way",...(endDate?{endDate}:{})});
}

type ListingActions = { entry: HistoryEntryRequest; watch?: FareWatchRequest };

function passengers(query: SearchQuery) {
  const raw = queryValue(query, "guests") || "1";
  return /^[1-9]$/.test(raw) ? Number(raw) : undefined;
}

const listingActions: Record<SearchKind, (query: SearchQuery) => ListingActions | undefined> = {
  hotels(query) {
    const place = queryValue(query, "destination");
    const start = queryValue(query, "startDate"), end = queryValue(query, "endDate");
    const party = passengers(query);
    if (place && start && end && party) return { entry: { vertical: "hotel", place, start, end, party } };
  },
  flights(query) {
    const origin = queryValue(query, "origin").toUpperCase();
    const destination = queryValue(query, "destination").toUpperCase();
    const start = queryValue(query, "startDate"), end = queryValue(query, "endDate") || undefined;
    const party = passengers(query);
    if (!/^[A-Z]{3}$/.test(origin) || !/^[A-Z]{3}$/.test(destination) || origin === destination || !start || !party) return;
    const cabin = (queryValue(query, "cabin") || "economy").toLowerCase().replaceAll(" ", "_");
    const entry = { vertical: "flight", place: origin + "-" + destination, start, end, party };
    if (!["economy", "premium_economy", "business"].includes(cabin)) return { entry };
    return { entry, watch: { origin, destination, startDate: start, endDate: end, guests: party, cabin } };
  },
  cars(query) {
    const pickup = queryValue(query, "pickup"), dropoff = queryValue(query, "dropoff");
    const start = queryValue(query, "pickupDate"), end = queryValue(query, "dropoffDate");
    if (!pickup || !start || !end) return;
    const place = dropoff && dropoff !== pickup ? pickup + "-" + dropoff : pickup;
    return { entry: { vertical: "car", place, start, end,
      startTime: queryValue(query, "pickupTime") || undefined,
      endTime: queryValue(query, "dropoffTime") || undefined } };
  },
};

export function searchActions(kind: SearchKind, query: SearchQuery) {
  return isSearchKind(kind) && !query.cursor ? listingActions[kind](query) : undefined;
}

const historyRoutes: Record<ProductKind, (h: HistoryEntryRequest) => string> = {
  hotel: ({place, start, end, party}) => "/hotels?" + new URLSearchParams({
    destination: place, startDate: start, endDate: end ?? "", guests: String(party ?? 1),
  }),
  flight: ({place, start, end, party}) => {
    if (!/^[A-Z]{3}-[A-Z]{3}$/.test(place)) return "/";
    const [origin, destination] = place.split("-");
    return origin === destination ? "/" : flightLink({
      origin, destination, startDate: start, endDate: end, cabin: "any", guests: party ?? 1,
    });
  },
  car: ({place, start, end, startTime, endTime}) => {
    const [pickup, dropoff] = place.split("-");
    return "/cars?" + new URLSearchParams({pickup, pickupDate: start, dropoffDate: end ?? "",
      ...(dropoff ? {dropoff} : {}), pickupTime: startTime ?? "", dropoffTime: endTime ?? ""});
  },
};

export function historyLink(item: HistoryEntryRequest) {
  const product = productForKind(item.vertical);
  return product.enabled ? historyRoutes[product.kind as ProductKind](item) : "/";
}

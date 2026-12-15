import {platformEnabled} from "./platform";
import type { DiscoveryHome, Offer } from "@contract";
import { hotelCategories } from "@/lib/categories";
import { destinationPhotos } from "@/lib/places";
import { count, text } from "@/lib/format";
import { duffel } from "@/lib/products";
import { serverClient } from "@/lib/server-http";

// Local fixtures have fixed dates. Supplier routes roll forward with the calendar.
export const sampleStay = { startDate: "2027-02-06", endDate: "2027-02-08", guests: "2" } as const;
export const sampleNights = 2;
export const sampleFlightDate = "2027-02-06";

const routes = [
  ["YYZ", "YVR"], ["YYZ", "LHR"], ["YUL", "CDG"], ["YVR", "HND"], ["YYZ", "JFK"], ["YVR", "YYC"],
] as const;


export type StayCard = {
  id: string; title: string; city: string; region: string; country: string; room: string; photo: string;
  rating: number; refundable: boolean; stayTotal: number; perNight: number; propertyFee: number; currency: string; href: string;
};
export type CategoryCard = { id: string; label: string; stays: number; fromPerNight: number | null; currency: string; topRating: number; allRefundable: boolean };
export type DestinationCard = { flight?: RouteCard; city: string; country: string; photo: string; stays: number; fromPerNight: number; currency: string; href: string };
export type RouteCard = {
  origin: string; destination: string; originCity: string; destinationCity: string; carrier: string; carrierCode?: string; minutes: number;
  stops: number; dayOffset: number; departs: string; arrives: string; price: number; currency: string; href: string;
};
export type PriceSample = { title: string; city: string; base: number; tax: number; propertyFee: number; total: number; currency: string; deadline: string; deadlineZone: string; checkIn: string };

function place(offer: Offer) {
  const parts = offer.subtitle.split(",").map((part) => part.trim());
  return { city: parts[0] ?? offer.subtitle, region: parts.length > 2 ? parts[1] : "", country: parts.at(-1) ?? "" };
}

function stayCard(offer: Offer,dates=sampleStay as Record<string,string>): StayCard {
  const stayTotal = count(offer.details, "stayTotalMinor") ?? offer.totalMinor + offer.propertyFeeMinor;
  const where = place(offer);
  return {
    id: offer.id, title: offer.title, ...where, room: text(offer.details, "room"), photo: text(offer.details, "photoPath"),
    rating: count(offer.details, "rating") ?? 0, refundable: offer.capabilities.includes("cancel"),
    stayTotal, perNight: Math.round(stayTotal / sampleNights), propertyFee: offer.propertyFeeMinor, currency: offer.currency,
    href: `/hotels/${encodeURIComponent(offer.id)}?${new URLSearchParams({ destination: where.city, ...dates })}`,
  };
}

function routeHref(origin: string, destination: string, date: string) {
  return `/flights?${new URLSearchParams({ origin, destination, startDate: date, journey: "one-way", guests: "1", cabin: "economy" })}`;
}

const cities: Record<string, [string, string]> = {
  YYZ: ["Toronto", "Canada"], YUL: ["Montréal", "Canada"], YVR: ["Vancouver", "Canada"],
  YYC: ["Calgary", "Canada"], LHR: ["London", "United Kingdom"], CDG: ["Paris", "France"],
  JFK: ["New York", "United States"], HND: ["Tokyo", "Japan"],
};

// Share only anonymous route summaries. Details and checkout always retrieve a fresh supplier offer.
let recent: { date: string; until: number; data: ReturnType<typeof loadCards> } | undefined;
export async function loadHome(locale="en") {
  if(platformEnabled) {
    const api=await serverClient(true);
    const feed=await api.discoveryHome({locale}).catch(()=>null);
    if(!feed)return {feed:null,stays:[],categories:[],destinations:[],flights:[],sample:null,countries:[],failed:true};
    return loadCards(api,feed.defaults.flightDate,feed);
  }
  if (!duffel) return loadCards(await serverClient(), sampleFlightDate);
  const date = new Date(Date.now() + 35 * 86400000).toISOString().slice(0, 10);
  if (recent?.date === date && recent.until > Date.now()) return recent.data;
  const data = loadCards(await serverClient(true), date);
  recent = { date, until: Date.now() + 120_000, data };
  return data;
}

async function loadCards(api: Awaited<ReturnType<typeof serverClient>>, date: string,feed?:DiscoveryHome) {
  const options = feed?.defaults;
  const stayQuery=options?{startDate:options.stayStart,endDate:options.stayEnd,guests:String(options.guests)}:sampleStay;
  const pairs=feed?feed.routes.map(r=>[r.origin,r.destination] as const):routes;
  const prices=feed?api.flightDeals():null;
  const [hotelResult, ...flightResults] = await Promise.allSettled([
    duffel ? Promise.resolve({ items: [] as Offer[] }) : api.hotels({ ...stayQuery, limit: "50" }),
    ...pairs.map(([origin, destination]) => prices?prices.then(page=>({items:page.items.filter(o=>o.details.origin===origin&&o.details.destination===destination)})):api.flights({ origin, destination, startDate: date, journey: "one-way", guests: "1", cabin: "economy" })),
  ]);

  const offers = hotelResult.status === "fulfilled" ? hotelResult.value.items : [];
  // Featured inventory is the photographed Canadian and international set; fixture-only stays stay in search.
  const featured = offers.filter((offer) => text(offer.details, "photoPath").startsWith("/images/stays/"));
  const stays = featured.map(o=>stayCard(o,stayQuery));

  const categories: CategoryCard[] = hotelCategories.map(({ id, label }) => {
    const inCategory = featured.filter((offer) => text(offer.details, "category") === id).map(o=>stayCard(o,stayQuery));
    return {
      id, label, stays: inCategory.length, currency: inCategory[0]?.currency ?? "USD",
      fromPerNight: inCategory.length ? Math.min(...inCategory.map((stay) => stay.perNight)) : null,
      topRating: Math.max(0, ...inCategory.map((stay) => stay.rating)),
      allRefundable: inCategory.length > 0 && inCategory.every((stay) => stay.refundable),
    };
  }).filter((category) => category.stays > 0);

  const byCity = new Map<string, StayCard[]>();
  for (const stay of stays) byCity.set(stay.city, [...(byCity.get(stay.city) ?? []), stay]);
  const destinations: DestinationCard[] = [...byCity.entries()].filter(([city]) => destinationPhotos[city]).map(([city, list]) => ({
    city, country: list[0].country, photo: `/images/destinations/${destinationPhotos[city]}.webp`, stays: list.length,
    fromPerNight: Math.min(...list.map((stay) => stay.perNight)), currency: list[0].currency,
    href: `/hotels?${new URLSearchParams({ destination: city, ...sampleStay })}`,
  }));

  const flights: RouteCard[] = flightResults.flatMap((result, index) => {
    if (result.status !== "fulfilled") return [];
    const bookable = result.value.items.filter((offer) => offer.capabilities.includes("book"));
    if (!bookable.length) return [];
    const lowest = bookable.reduce((low, offer) => offer.totalMinor < low.totalMinor ? offer : low);
    const segment = (Array.isArray(lowest.details.segments) ? lowest.details.segments[0] : null) as Record<string, unknown> | null;
    if (!segment) return [];
    const [origin, destination] = pairs[index];
    return [{
      origin, destination, originCity: feed ? feed.destinations.find(d=>d.code===origin&&d.action==="search_flights")?.name??origin : duffel ? cities[origin][0] : text(segment, "originLabel"), destinationCity: feed ? feed.routes[index].city : duffel ? cities[destination][0] : text(segment, "destinationLabel"),
      carrier: text(lowest.details, "carrier"), carrierCode: text(lowest.details, "carrierCode"),
      minutes: count(segment, "durationMinutes") ?? 0, stops: count(segment, "stops") ?? 0,
      dayOffset: count(segment, "dayOffset") ?? 0, departs: text(segment, "departureLocal"), arrives: text(segment, "arrivalLocal"),
      price: lowest.totalMinor, currency: lowest.currency, href: routeHref(origin, destination, date),
    }];
  });

  if (duffel && !feed) {
    for (const flight of flights) {
      const [city, country] = cities[flight.destination];
      if (!destinationPhotos[city]) continue;
      destinations.push({ city, country, photo: `/images/destinations/${destinationPhotos[city]}.webp`,
        stays: 0, fromPerNight: 0, flight, currency: flight.currency, href: flight.href });
    }
  }
  const sampleOffer = featured.find((offer) => offer.propertyFeeMinor > 0 && offer.capabilities.includes("cancel")) ?? featured[0];
  const sample: PriceSample | null = sampleOffer ? {
    title: sampleOffer.title, city: place(sampleOffer).city, base: sampleOffer.baseMinor, tax: sampleOffer.taxMinor,
    propertyFee: sampleOffer.propertyFeeMinor, total: sampleOffer.totalMinor + sampleOffer.propertyFeeMinor, currency: sampleOffer.currency,
    deadline: text(sampleOffer.details, "cancellationDeadline"), deadlineZone: text(sampleOffer.details, "cancellationTimeZone"),
    checkIn: text(sampleOffer.details, "checkIn"),
  } : null;

  return {
    feed,stays, categories, destinations, flights, sample,
    countries: [...new Set(destinations.map(destination => destination.country))],
    failed: duffel ? !flights.length : hotelResult.status === "rejected",
  };
}

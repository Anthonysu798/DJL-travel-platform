import {SearchActions} from "@/features/home/platform-controls";
import {platformEnabled, searchActions} from "@/features/home/platform";
import { FareLoading, FeaturedLoading } from "../flights/fare-loading";
import { FlightFilter } from "../flights/flight-filter";
import { useCopy } from "#copy";
import { requestCopy } from "@/i18n/server";
import { Message } from "@/i18n/client";
import Link from "next/link";
import {FareChoices} from "@/features/flights/fare-choices";
import { JourneyHero } from "@/features/journey/journey-hero";
import { FeaturedFlights, RouteMap, airportCity,routePhoto } from "@/features/journey/route-board";
import { Suspense, type ReactNode } from "react";
import type { DjlClient, Offer, OfferPage } from "@contract";
import { ArrowRight, RefreshCw, SlidersHorizontal } from "@/components/icons";
import { Button } from "@/components/ui/button";

import { Field, FieldGroup, FieldLabel } from "@/components/ui/field";
import { NativeSelect, NativeSelectOption } from "@/components/ui/native-select";
import { Pagination, PaginationContent, PaginationItem } from "@/components/ui/pagination";
import { Skeleton } from "@/components/ui/skeleton";
import { TravelerNotice } from "@/components/traveler-notice";
import { cn } from "@/components/ui/utils";
import { SearchForm } from "./search-form";
import { PhoneFilters } from "./phone-filters";
import { ResultLink } from "./result-link";
import { RateChips } from "./rate-chips";
import { offerTotal } from "@/features/products/offer-parts";
import { ResultTerms } from "@/features/products/result-terms";
import { viewForKind } from "@/features/products/registry";
import { money } from "@/lib/format";
import { serverClient } from "@/lib/server-http";
import { ApiError, message } from "@/lib/http";
import { categoryLabel, hotelCategories } from "@/lib/categories";
import { responsiveImage } from "@/lib/images";
import { placePhoto } from "@/lib/places";
import { duffel, productForKind, searchProduct } from "@/lib/products";
import { rentalCounter } from "@/lib/rental-locations";
import { CarFilters, CarPrompt, carFilterNames, carHeading } from "@/features/cars/car-listing";
import { carServerProblem, hasCarSearch } from "@/features/cars/search-validation";
import { SearchRefusal } from "@/features/cars/search-refusal";
import { queryValue, searchKeys, searchParams, type SearchKind, type SearchQuery } from "@/lib/search";

export { photoFor } from "./photo";

/** Search keys the hotel and flight APIs accept on a collection request. */
const placeApiKeys = ["q", "origin", "destination", "category", "startDate", "endDate", "guests", "cabin", "stops", "refundable", "sort", "cursor"];
/** GET /v1/cars: the rental request, its filters and the page cursor. */
const carApiKeys = ["pickup", "dropoff", "pickupDate", "pickupTime", "dropoffDate", "dropoffTime", "driverAge", "vehicleClass", "transmission", "supplier", "seats", "refundable", "sort", "cursor"];

type ListingConfig = {
  backdrop?: (query: SearchQuery)=>string;
  search: (api: DjlClient, params: Record<string, string>) => Promise<OfferPage>;
  heading: (query: SearchQuery) => string;
  /** Query keys sent to the collection API. */
  apiKeys: readonly string[];
  /** Keys the filter form owns; the rest of the search rides along as hidden fields. */
  filterKeys: readonly string[];
  /** Kind-specific filters shown above "Sort by". */
  Filters: (props: { query: SearchQuery }) => ReactNode;
  Sort?: (props: { value: string }) => ReactNode;
  /** Optional navigation above the results, e.g. stay-type chips. */
  ResultsNav?: (props: { query: SearchQuery }) => ReactNode;
  /** When the query cannot run yet, what to show instead of results (cars need a full rental request). */
  prompt?: (query: SearchQuery) => ReactNode | null;
  /** The photo behind the results heading. */
  photo?: (query: SearchQuery) => string;
};

function StopsFilter({ query }: { query: SearchQuery }) {
  const tx=useCopy();
  return <Field>
    <FieldLabel htmlFor="filter-stops">{tx("Stops")}</FieldLabel>
    <FlightFilter name="stops" value={queryValue(query,"stops")} />
  </Field>;
}

function RefundableFilter({ query }: { query: SearchQuery }) {
  const tx=useCopy();
  return <Field orientation="horizontal">
    <input className="refund-filter" type="checkbox" id="filter-refundable" name="refundable" value="true" defaultChecked={queryValue(query, "refundable") === "true"} />
    <FieldLabel htmlFor="filter-refundable">{tx("Refundable only")}</FieldLabel>
  </Field>;
}

function StayTypeChips({ query }: { query: SearchQuery }) {
  const tx=useCopy();
  const categoryId = queryValue(query, "category");
  const chipParams = searchParams(query, ["destination", "startDate", "endDate", "guests", "rooms", "refundable", "sort"]);
  const chipHref = (id: string) => {
    const params = new URLSearchParams(chipParams);
    if (id) params.set("category", id);
    return `/hotels${params.size ? "?" + params : ""}`;
  };
  return <nav className="type-chips" aria-label={tx("Stay type")}>
    <Link href={chipHref("")} className="type-chip" aria-current={!categoryId ? "page" : undefined}>{tx("All stays")}</Link>
    {hotelCategories.map((category) => <Link key={category.id} href={chipHref(category.id)} className="type-chip"
      aria-current={categoryId === category.id ? "page" : undefined}>{tx(category.label)}</Link>)}
  </nav>;
}

// One entry per live collection. Enabling a kind requires a new entry here.
const listingConfig: Record<SearchKind, ListingConfig> = {
  hotels: {
    prompt: (query) => duffel && ["destination", "startDate", "endDate"].some(key => !queryValue(query, key))
      ? <p className="lead"><Message value={"Choose a city and dates to find available stays."}/></p> : null,
    search: (api, params) => api.hotels(params),
    heading: (query) => {
      const destination = queryValue(query, "destination");
      const category = categoryLabel(queryValue(query, "category"));
      if (category) return `${category} stays${destination ? ` in ${destination}` : ""}`;
      return destination ? `Stays in ${destination}` : searchProduct("hotels").copy.findHeading;
    },
    apiKeys: placeApiKeys,
    filterKeys: ["sort", "refundable", "cursor"],
    Filters: RefundableFilter,
    ResultsNav: StayTypeChips,
  },
  flights: {
    backdrop: query=>queryValue(query,"destination") ? routePhoto(queryValue(query,"destination")) : "/images/journey/air.webp",
    prompt: (query) => duffel && ["origin", "destination", "startDate"].some(key => !queryValue(query, key))
      ? <FeaturedFlights/> : null,
    search: (api, params) => api.flights(params),
    heading: (query) => {
      const origin = queryValue(query, "origin");
      const destination = queryValue(query, "destination");
      return origin && destination ? `Flights from ${origin} to ${destination}` : searchProduct("flights").copy.findHeading;
    },
    apiKeys: placeApiKeys,
    filterKeys: ["sort", "stops", "cursor"],
    Filters: StopsFilter,
    Sort: ({value}) => <FlightFilter name="sort" value={value} />,
  },
  cars: {
    search: (api, params) => api.cars(params),
    heading: (query) => carHeading(query, searchProduct("cars").copy.findHeading),
    apiKeys: carApiKeys,
    filterKeys: [...carFilterNames, "sort", "cursor"],
    Filters: CarFilters,
    prompt: (query) => hasCarSearch(Object.fromEntries(carApiKeys.map((key) => [key, queryValue(query, key)]))) ? null : <CarPrompt />,
    photo: (query) => placePhoto({ destination: rentalCounter(queryValue(query, "pickup"))?.city, kind: "cars" }),
  },
};

/** The results heading for a search, also used as the page title. */
export function listingHeading(kind: SearchKind, query: SearchQuery) {
  return listingConfig[kind].heading(query);
}

function listingLink(kind: SearchKind, offer: Offer, query: SearchQuery) {
  const params = searchParams(query, searchKeys.filter((key) => key !== "cursor"));
  return `/${kind}/${encodeURIComponent(offer.id)}${params.size ? "?" + params : ""}`;
}

/**
 * The filter and sort fields. The selects are uncontrolled (a plain GET form), so the form is keyed on the
 * whole search: a new search, "Clear filters" included, remounts it with the query's own values instead of
 * keeping the choices of the previous one (which the next Apply would silently send again).
 */
export function FilterForm({ kind, query }: { kind: SearchKind; query: SearchQuery }) {
  return <FilterFields key={searchParams(query, searchKeys).toString()} kind={kind} query={query} />;
}

function FilterFields({kind, query}: {kind: SearchKind; query: SearchQuery}) {
  const tx=useCopy();
  const { Filters, Sort, filterKeys } = listingConfig[kind];
  const params = searchParams(query, searchKeys.filter((key) => !filterKeys.includes(key) && !["sort", "stops", "refundable", "cursor"].includes(key)));
  return <form action={`/${kind}`}>
    {Array.from(params).map(([key, value]) => <input type="hidden" name={key} value={value} key={key} />)}
    <FieldGroup className={cn("filter-fields", kind)}>
      <Filters query={query} />
      <Field>
        <FieldLabel htmlFor="filter-sort">{tx("Sort by")}</FieldLabel>
        {Sort ? <Sort value={queryValue(query,"sort")} /> : <NativeSelect id="filter-sort" name="sort" defaultValue={queryValue(query, "sort")}>
          <NativeSelectOption value="">{tx("Recommended")}</NativeSelectOption>
          <NativeSelectOption value="price">{tx("Lowest total")}</NativeSelectOption>
          {searchProduct(kind).sortOptions.map((option) => <NativeSelectOption key={option.value} value={option.value}>{tx(option.label)}</NativeSelectOption>)}
        </NativeSelect>}
      </Field>
      <Button type="submit" variant="accent">{tx("Apply")}</Button>
    </FieldGroup>
  </form>;
}

/** One result row. The offer's own kind picks the view; unknown kinds get the neutral fallback. */
export function ResultRow({ offer, href, index }: { offer: Offer; href: string; index: number }) {
  const tx=useCopy();
  const view = viewForKind(offer.kind);
  const { copy } = productForKind(offer.kind);
  const { ResultMedia, ResultBody, ResultPolicy, ResultPrice } = view;
  const total = tx(money(offerTotal(offer), offer.currency));
  return <article className={cn("result-row", view.rowClass)} style={{ "--i": Math.min(index, 8) } as React.CSSProperties}>
    {ResultMedia && <ResultMedia offer={offer} />}
    <div className="result-body">
      <ResultBody offer={offer} />
      {ResultPolicy ? <ResultPolicy offer={offer} /> : <>
        <RateChips offer={offer} showFee={false} />
        <ResultTerms offer={offer} />
      </>}
    </div>
    <div className="result-price">
      <div>
        {ResultPrice ? <ResultPrice offer={offer} total={total} /> : <p className="price">{total}</p>}
        {view.priceNotes(offer).map((note) => <p className="price-note" key={note}>{tx(note)}</p>)}
        {copy.payLaterLabel && offer.propertyFeeMinor > 0 && <p className="price-split">{tx("Pay now")} {tx(money(offer.totalMinor, offer.currency))}<br />{tx(copy.payLaterLabel)} {tx(money(offer.propertyFeeMinor, offer.currency))}</p>}
      </div>
      <ResultLink href={href} label={tx(view.linkName?.(offer) ?? `${copy.viewAction}: ${offer.title}, ${money(offerTotal(offer), offer.currency)}`)}>{tx(copy.viewAction)} <ArrowRight data-icon="inline-end" aria-hidden /></ResultLink>
    </div>
  </article>;
}

/**
 * The search failed: say why. An outage offers the same search again; a refused search (a 4xx, such as a
 * hand-edited link) only needs the message, and the search bar above is where the traveler fixes it.
 */
export function ResultsError({ kind, query, failure, retry, field }: { kind: SearchKind; query: SearchQuery; failure: string; retry: boolean; field?: string }) {
  const tx=useCopy();
  const again = searchParams(query, searchKeys);
  // A car refusal that names a field is shown on that input in the search bar (the alert lives there), so
  // the notice here repeats it quietly instead of announcing it twice.
  const inline = kind === "cars" && !retry ? carServerProblem(field, failure) : null;
  return <div className="results-error">
    {inline && <SearchRefusal search={again.toString()} problem={inline} />}
    <TravelerNotice role={inline ? undefined : "alert"}>{tx(failure)}</TravelerNotice>
    {retry && <Button asChild variant="outline" className="w-fit"><a href={`/${kind}${again.size ? "?" + again : ""}`}><RefreshCw data-icon="inline-start" aria-hidden /> {tx("Try again")}</a></Button>}
  </div>;
}

/** No results: the kind's hint, and a way out of any filters that narrowed the list. */
function EmptyResults({ kind, query }: { kind: SearchKind; query: SearchQuery }) {
  const tx=useCopy();
  const product = searchProduct(kind);
  const { filterKeys } = listingConfig[kind];
  const filtered = filterKeys.some((key) => key !== "sort" && key !== "cursor" && queryValue(query, key));
  const cleared = searchParams(query, searchKeys.filter((key) => !filterKeys.includes(key)));
  return <div className="empty-state">
    <h3 className="result-title">{tx(product.copy.emptyTitle)}</h3>
    <p>{tx(filtered ? "No options match these filters. Clear them to see every option for your search." : product.copy.emptyHint)}</p>
    {filtered && <Button asChild variant="outline"><Link href={`/${kind}${cleared.size ? "?" + cleared : ""}`}>{tx("Clear filters")}</Link></Button>}
  </div>;
}

export async function Results({ kind, query }: { kind: SearchKind; query: SearchQuery }) {
  const {tx}=await requestCopy();
  const product = searchProduct(kind);
  const config = listingConfig[kind];
  let result: OfferPage | undefined;
  let failure = "";
  let retry = true;
  let field: string | undefined;
  try {
    const api = await serverClient();
    result = await config.search(api, Object.fromEntries(searchParams(query, config.apiKeys)));
  } catch (error) {
    failure = message(error);
    retry = !(error instanceof ApiError && error.status < 500);
    if (error instanceof ApiError) field = error.field;
  }
  if (!result) return <>
    {config.backdrop && <h2 id="result-count" className="sr-only">{tx(product.copy.searchRegion)}</h2>}
    <ResultsError kind={kind} query={query} failure={failure} retry={retry} field={field} />
  </>;
  const items = result.items;
  const nextParams = searchParams(query, searchKeys);
  if (result.nextCursor) nextParams.set("cursor", result.nextCursor);
  const { ResultsNav } = listingConfig[kind];
  const actions = platformEnabled ? searchActions(kind, query) : undefined;
  const content = <>
      {actions && <SearchActions {...actions} />}
      <div className="results-head">
        <h2 id="result-count" className="section-title">{tx(`${items.length} ${items.length === 1 ? product.noun.one : product.noun.many}`)}</h2>
        <p>{tx(product.copy.resultsNote)}</p>
      </div>
      {config.backdrop && <FareChoices offers={items} query={query}/>}
      {ResultsNav && <ResultsNav query={query} />}
      {items.length === 0 && <EmptyResults kind={kind} query={query} />}
      <div className="result-list">
        {items.map((offer, index) => <ResultRow key={offer.id} offer={offer} index={index} href={listingLink(kind, offer, query)} />)}
      </div>
      {result.nextCursor && <Pagination className="traveler-pagination" aria-label={tx("Search result pages")}>
        <PaginationContent><PaginationItem>
          <Button asChild variant="outline"><Link href={`/${kind}?${nextParams}`}>{tx("Next results")}</Link></Button>
        </PaginationItem></PaginationContent>
      </Pagination>}
  </>;
  return config.backdrop ? content : <ResultsFrame kind={kind} query={query}>{content}</ResultsFrame>;
}

// The route, dates and filter selections only depend on the URL. Keep them
// mounted across fare updates so the map and the controls remain usable.
function ResultsFrame({kind, query, children}: {kind: SearchKind; query: SearchQuery; children: ReactNode}) {
  const tx = useCopy();
  const config = listingConfig[kind];
  return <div className="results-layout">
    <aside className="filter-panel" aria-labelledby="filter-heading">
      {config.backdrop&&<RouteMap from={queryValue(query,"origin")} to={queryValue(query,"destination")}/>}
      <PhoneFilters heading={<h2 id="filter-heading"><SlidersHorizontal size={16} aria-hidden className="mr-2 inline" />{tx("Filter and sort")}</h2>}>
        <FilterForm kind={kind} query={query} />
      </PhoneFilters>
    </aside>
    <section aria-labelledby="result-count" className="results-collection">
      {config.backdrop&&<FareDays query={query}/>}
      {children}
    </section>
  </div>;
}

/** Holds the results area's place while the supplier answers, so the page does not shift. */
export function ResultsSkeleton() {
  const tx=useCopy();
  return <div className="results-layout results-pending">
    <div className="filter-panel" aria-hidden="true"><Skeleton className="h-64 w-full rounded-2xl" /></div>
    <div className="stack">
      <TravelerNotice role="status">{tx("Loading travel options…")}</TravelerNotice>
      <div className="result-list" aria-hidden="true">
        {[0, 1, 2].map((item) => <Skeleton key={item} className="h-56 w-full rounded-2xl" />)}
      </div>
    </div>
  </div>;
}

export function Listings({kind, query}: {kind: SearchKind; query: SearchQuery}) {
  const product = searchProduct(kind);
  const config=listingConfig[kind];
  const destination=queryValue(query,"destination");
  const photo=config.backdrop?.(query) ?? config.photo?.(query) ?? placePhoto({destination,category:queryValue(query,"category"),kind});
  const searchKey=searchParams(query,searchKeys).toString();
  const from=queryValue(query,"origin");
  const hasRoute=!!config.backdrop&&!!from&&!!destination;
  const heading=hasRoute?`${airportCity(from)} to ${airportCity(destination)}`:listingHeading(kind,query).replace(/\.$/,"");
  const prompt = config.prompt?.(query);
  const loading = config.backdrop
    ? (prompt ? <div className="browse-prompt"><FeaturedLoading /></div> : <FareLoading query={query} />)
    : <ResultsSkeleton />;
  // A new query needs a new boundary. Reusing it keeps stale fares visible
  // during transitions and can lose a synchronously resolved Flight ping.
  const results = <Suspense key={searchKey} fallback={loading}>
    {prompt ? <div className="browse-prompt">{prompt}</div> : <Results kind={kind} query={query} />}
  </Suspense>;
  return <>
    <JourneyHero query={Object.fromEntries(searchParams(query,searchKeys))} photo={photo} variant={kind} compact={!!destination} title={heading} description={product.copy.resultsLead}>
      <SearchForm key={searchKey} initialMode={kind} query={query}/>
    </JourneyHero>
    <div className="wrap journey-body">
      {config.backdrop && !prompt
        ? <ResultsFrame kind={kind} query={query}>{results}</ResultsFrame>
        : results}
    </div>
  </>;
}

function FareDays({query}:{query:SearchQuery}){
  const tx=useCopy();
 const day=queryValue(query,"startDate")
 const t=Date.parse(day+"T12:00Z")
 if(!Number.isFinite(t)) return null
 const back=queryValue(query,"endDate")
 const today=new Date().toISOString().slice(0,10)
 return <nav className="fare-days" aria-label={tx("Nearby departure dates")}>{[-2,-1,0,1,2].map(delta=>{
  const date=new Date(t+delta*86400000)
  const value=date.toISOString().slice(0,10)
  const label=date.toLocaleDateString("en-CA",{month:"short",day:"numeric",timeZone:"UTC"})
  const content=<><small>{tx(date.toLocaleDateString("en-CA",{weekday:"short",timeZone:"UTC"}))}</small>{tx(label)}</>
  const params=searchParams(query,searchKeys)
  params.delete("cursor")
  params.set("startDate",value)
  if(delta===0||value<today||(back&&value>=back))return <span key={value} aria-current={delta===0?"date":undefined}>{content}</span>
  return <Link key={value} prefetch={false} href={`/flights?${params}`}>{content}</Link>
 })}</nav>
}

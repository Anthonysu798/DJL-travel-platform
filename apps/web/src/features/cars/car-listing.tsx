// Car pieces of the /cars results page: the heading, the filter fields and the prompt shown until the
// search is complete (GET /v1/cars needs a pick-up counter and both date-time pairs).
import { useCopy } from "#copy";
import Link from "next/link";
import { Airport, ArrowUpRight } from "@/components/icons";
import { Checkbox } from "@/components/ui/checkbox";
import { Field, FieldLabel } from "@/components/ui/field";
import { NativeSelect, NativeSelectOption } from "@/components/ui/native-select";
import { rentalCounter, rentalCounters, type RentalCounter } from "@/lib/rental-locations";
import { queryValue, type SearchQuery } from "@/lib/search";
import { rentalSuppliers, seatOptions, vehicleClasses, wallLabel } from "./car-format";
import { RevealMotion } from "./reveal-motion";
import { sampleRental, sampleRentalHref } from "./sample";

/** "Cars at Toronto Pearson Airport", or "One-way cars from Toronto to Montréal". */
export function carHeading(query: SearchQuery, fallback: string) {
  const from = rentalCounter(queryValue(query, "pickup"));
  const to = rentalCounter(queryValue(query, "dropoff"));
  if (!from) return fallback;
  return to && to.code !== from.code && to.country === from.country ? `One-way cars from ${from.city} to ${to.city}` : `Cars at ${from.label}`;
}

function Select({ id, name, label, query, options, any }: {
  id: string; name: string; label: string; query: SearchQuery; options: readonly { value: string; label: string }[]; any: string;
}) {
  const tx=useCopy();
  return <Field>
    <FieldLabel htmlFor={id}>{tx(label)}</FieldLabel>
    <NativeSelect id={id} name={name} defaultValue={queryValue(query, name)}>
      <NativeSelectOption value="">{tx(any)}</NativeSelectOption>
      {options.map((option) => <NativeSelectOption key={option.value} value={option.value}>{tx(option.label)}</NativeSelectOption>)}
    </NativeSelect>
  </Field>;
}

export function CarFilters({ query }: { query: SearchQuery }) {
  const tx=useCopy();
  return <>
    <Select id="filter-class" name="vehicleClass" label={tx("Vehicle class")} query={query} options={vehicleClasses} any="Any class" />
    <Select id="filter-transmission" name="transmission" label={tx("Transmission")} query={query} any="Any transmission"
      options={[{ value: "automatic", label: "Automatic" }, { value: "manual", label: "Manual" }]} />
    <Select id="filter-supplier" name="supplier" label={tx("Rental company")} query={query} options={rentalSuppliers} any="Any company" />
    <Select id="filter-seats" name="seats" label={tx("Seats")} query={query} options={seatOptions} any="Any seats" />
    <Field orientation="horizontal">
      <Checkbox id="filter-refundable" name="refundable" value="true" defaultChecked={queryValue(query, "refundable") === "true"} />
      <FieldLabel htmlFor="filter-refundable">{tx("Free cancellation only")}</FieldLabel>
    </Field>
  </>;
}

/** Filters that narrow a car search; the empty state offers to clear them. */
export const carFilterNames = ["vehicleClass", "transmission", "supplier", "seats", "refundable"] as const;

/** One counter card, linked to the sample rental from that counter. */
export function CounterCard({ counter }: { counter: RentalCounter }) {
  const tx=useCopy();
  return <Link className="counter-card" href={sampleRentalHref(counter)}>
    <span className="counter-country">{tx(counter.countryName.replace(/^the /, ""))}</span>
    <span className="counter-code">{counter.code}</span>
    <span className="counter-city">{tx(counter.city)}</span>
    <span className="counter-label"><Airport size={14} aria-hidden /> {tx(counter.label)}</span>
    <span className="counter-go" aria-hidden="true"><ArrowUpRight size={18} /></span>
  </Link>;
}

/** Shown on /cars until a complete search exists: every counter, linked to the sample rental. */
export function CarPrompt() {
  const tx=useCopy();
  return <RevealMotion className="car-prompt">
    <div className="results-head">
      <h2 className="section-title">{tx("Pick up at the airport")}</h2>
      <p>{tx("Sample rental")} {tx(wallLabel(`${sampleRental.pickupDate}T${sampleRental.pickupTime}`))} {tx("to")} {tx(wallLabel(`${sampleRental.dropoffDate}T${sampleRental.dropoffTime}`))}{tx(". Change any detail above.")}</p>
    </div>
    <ul className="counter-grid" aria-label={tx("Rental counters")}>
      {rentalCounters.map((counter) => <li key={counter.code} data-car-reveal><CounterCard counter={counter} /></li>)}
    </ul>
  </RevealMotion>;
}

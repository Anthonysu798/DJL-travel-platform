"use client";

import { useCloseEditor } from "@/features/journey/search-dock";
import { useCopy } from "#copy";
import { useCallback, useEffect, useId, useRef, useState, useTransition, type ChangeEvent, type FormEvent, type KeyboardEvent, type MouseEvent } from "react";
import { useRouter } from "next/navigation";
import { AirportField } from "../flights/airport-field";
import { ArrowsLeftRight, Armchair, CalendarDays, MapPin, PlaneLanding, PlaneTakeoff, Search, Users } from "@/components/icons";
import { Button } from "@/components/ui/button";
import { Field, FieldLabel } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { NativeSelect, NativeSelectOption } from "@/components/ui/native-select";
import { FieldError } from "@/components/form-validation";
import { cn } from "@/components/ui/utils";

import { enabledProducts, searchProduct } from "@/lib/products";
import { queryValue, type SearchKind, type SearchQuery } from "@/lib/search";
import { CarSearchForm } from "@/features/cars/car-search-form";
import { DateRangePopover } from "./date-range-popover";
import { GuestsField } from "./guests-field";
import { endDateTyping, noteDateTyping } from "./date-typing";
import { localToday, missingFields, missingProblem, needsEndDate, normalizeSearch, searchPlace, validateSearch, type PlaceKind, type SearchProblem } from "./search-validation";

// Field labels and extra controls per place-based kind (cars have their own form). Enabling a kind requires a new entry here.
const fieldCopy: Record<PlaceKind, { start: string; end: string; party: string; partyHint: string; defaultParty: string; journey: boolean; cabin: boolean }> = {
  hotels: { start: "Check-in", end: "Check-out", party: "Guests", partyHint: "Adults and children, one room", defaultParty: "2", journey: false, cabin: false },
  flights: { start: "Departure", end: "Return", party: "Passengers", partyHint: "Travelers on this booking", defaultParty: "1", journey: true, cabin: true },
};

const friendly = new Intl.DateTimeFormat("en-US", { weekday: "short", month: "short", day: "numeric", timeZone: "UTC" });

function friendlyDate(value: string) {
  return /^\d{4}-\d{2}-\d{2}$/.test(value) ? friendly.format(new Date(value + "T00:00:00Z")) : "";
}


/**
 * The search desk: optional booking-type tabs, then the live kind's form. Switching kinds remounts the
 * form with the query's own values, so nothing typed for one kind leaks into another.
 */
export function SearchForm({ initialMode, query = {}, allowModeSwitch = false }:
  { initialMode: SearchKind; query?: SearchQuery; allowModeSwitch?: boolean }) {
  const tx=useCopy();
  const [mode, setMode] = useState(initialMode);
  const product = searchProduct(mode);
  return <section className="search-shell" aria-label={tx(product.copy.searchRegion)}>
    {allowModeSwitch && enabledProducts().length > 1 && <div className="mode-tabs" role="group" aria-label={tx("Booking type")}>
      {enabledProducts().map(({ route, label, icon: Icon }) => <button key={route} className="mode-tab" type="button" aria-pressed={mode === route}
        onClick={() => setMode(route as SearchKind)}><Icon size={18} aria-hidden /> {tx(label)}</button>)}
    </div>}
    {mode === "cars" ? <CarSearchForm query={query} /> : <PlaceSearchForm key={mode} mode={mode} query={query} />}
  </section>;
}

function PlaceSearchForm({ mode, query }: { mode: PlaceKind; query: SearchQuery }) {
  const tx=useCopy();
  const router = useRouter();
  const closeEditor = useCloseEditor();
  const id = useId();
  const [journey, setJourney] = useState(queryValue(query, "journey") || "one-way");
  const [problem, setProblem] = useState<SearchProblem | null>(null);
  const [pending, startTransition] = useTransition();
  const product = searchProduct(mode);
  const fields = fieldCopy[mode];
  const airports = searchPlace(mode) === "airports";
  const round = fields.journey && journey === "round-trip";
  const showEnd = needsEndDate(mode, round);
  // Set after mount so the server and client render the same markup.
  const [today, setToday] = useState<string>();
  useEffect(() => setToday(localToday()), []);
  const problemId = `${id}-search-error`;
  const startRef = useRef<HTMLInputElement>(null);
  const endRef = useRef<HTMLInputElement>(null);
  const [calendar, setCalendar] = useState<"start" | "end" | null>(null);
  const [dates, setDates] = useState({ startDate: queryValue(query, "startDate"), endDate: queryValue(query, "endDate") });
  const closeCalendar = useCallback((refocus: boolean) => {
    setCalendar((field) => {
      if (refocus && field) (field === "start" ? startRef : endRef).current?.focus();
      return null;
    });
  }, []);

  // While a new search loads, the results on screen are stale: dim them and block clicks.
  useEffect(() => {
    if (!pending) return;
    document.body.dataset.searching = "";
    return () => { delete document.body.dataset.searching; };
  }, [pending]);

  function invalidField(name: string) {
    return problem?.fields.includes(name) || undefined;
  }

  function controlAccessibility(name: string) {
    return {
      "aria-invalid": invalidField(name),
      "aria-describedby": invalidField(name) ? problemId : undefined,
    };
  }

  function formValues(form: HTMLFormElement) {
    return Object.fromEntries(Array.from(new FormData(form), ([key, value]) => [key, String(value)]));
  }

  // Empty required fields get one plain-language message under the bar instead of the browser's bubble.
  function missingNow(form: HTMLFormElement) {
    return missingProblem(mode, missingFields(mode, formValues(form), round));
  }

  function report(form: HTMLFormElement, next: SearchProblem) {
    setProblem(next);
    const first = Array.from(form.elements).find((element) => element instanceof HTMLInputElement && next.fields.includes(element.name));
    requestAnimationFrame(() => (first as HTMLInputElement | undefined)?.focus({ preventScroll: false }));
  }

  // A flagged field stops looking wrong as soon as the traveler fills it in.
  function recheck(event: FormEvent<HTMLFormElement>) {
    const target = event.target;
    if (!(target instanceof HTMLInputElement) || !problem?.missing || !problem.fields.includes(target.name) || !target.value.trim()) return;
    setProblem(missingNow(event.currentTarget));
  }

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    const data = normalizeSearch(mode, Object.entries(formValues(form)));
    const next = validateSearch(mode, Object.fromEntries(data), { roundTrip: round, today: localToday() });
    if (next) { report(form, next); return; }
    setProblem(null);
    if (data.toString() === window.location.search.slice(1) && window.location.pathname === `/${mode}`) {
      closeEditor?.();
      return;
    }
    startTransition(() => {
      router.push(`/${mode}?${data}`);
      closeEditor?.();
    });
  }

  const dateProps = (name: "startDate" | "endDate") => ({
    ...controlAccessibility(name),
    ref: name === "startDate" ? startRef : endRef,
    onChange: (event: ChangeEvent<HTMLInputElement>) => { const value = event.currentTarget.value; setDates((current) => ({ ...current, [name]: value })); },
    onMouseDown: (event: MouseEvent<HTMLInputElement>) => {
      if (!window.matchMedia("(pointer: fine)").matches) return;
      event.preventDefault();
      event.currentTarget.focus();
      setCalendar((open) => open ? null : name === "startDate" ? "start" : "end");
    },
    onClick: (event: MouseEvent<HTMLInputElement>) => {
      if (window.matchMedia("(pointer: fine)").matches) return;
      try { event.currentTarget.showPicker?.(); } catch {}
    },
    onKeyDown: (event: KeyboardEvent<HTMLInputElement>) => {
      noteDateTyping(event);
      if (event.key === "ArrowDown" && event.altKey) { event.preventDefault(); setCalendar(name === "startDate" ? "start" : "end"); }
      if (event.key === "Escape") setCalendar(null);
    },
    onBlur: endDateTyping,
  });

  return <>
    <form onSubmit={submit} onInput={recheck} onChange={recheck} noValidate>
      {fields.journey && <div className="trip-type">
        <label className="sr-only" htmlFor={`${id}-journey`}>{tx("Trip type")}</label>
        <NativeSelect id={`${id}-journey`} name="journey" value={journey} onChange={(event) => setJourney(event.target.value)}>
          <NativeSelectOption value="one-way">{tx("One way")}</NativeSelectOption>
          <NativeSelectOption value="round-trip">{tx("Round trip")}</NativeSelectOption>
        </NativeSelect>
      </div>}

      <div key={mode} className={cn("search-bar", airports && "air", airports && !showEnd && "one-way")} data-calendar={calendar ?? undefined}>
        {airports ? <>
          <Field className="search-segment" data-invalid={invalidField("origin")}>
            <FieldLabel htmlFor={`${id}-origin`}><PlaneTakeoff size={13} aria-hidden /> {tx("From")}</FieldLabel>
            <AirportField id={`${id}-origin`} name="origin" placeholder={tx("City or airport")} defaultValue={queryValue(query, "origin")} required autoComplete="off" {...controlAccessibility("origin")} />
            <button className="swap-airports" type="button" aria-label={tx("Swap airports")} onClick={event=>{
            const form=event.currentTarget.form
            const start=form?.elements.namedItem("origin"),end=form?.elements.namedItem("destination")
            if(start instanceof HTMLInputElement && end instanceof HTMLInputElement){
              const previous=start.value
              start.value=end.value
              end.value=previous
              setProblem(null)
            }
          }}><ArrowsLeftRight size={16} aria-hidden/></button>
        </Field>
          <Field className="search-segment" data-invalid={invalidField("destination")}>
            <FieldLabel htmlFor={`${id}-destination`}><PlaneLanding size={13} aria-hidden /> {tx("To")}</FieldLabel>
            <AirportField id={`${id}-destination`} name="destination" placeholder={tx("City or airport")} defaultValue={queryValue(query, "destination")} required autoComplete="off" {...controlAccessibility("destination")} />
          </Field>
        </> : <Field className="search-segment wide" data-invalid={invalidField("destination")}>
          <FieldLabel htmlFor={`${id}-destination`}><MapPin size={13} aria-hidden /> {tx("Destination")}</FieldLabel>
          <Input id={`${id}-destination`} name="destination" placeholder={tx("City or place")} defaultValue={queryValue(query, "destination")} required autoComplete="off" {...controlAccessibility("destination")} />
        </Field>}
        <Field className="search-segment search-departure" data-invalid={invalidField("startDate")}>
          <FieldLabel htmlFor={`${id}-start`}><CalendarDays size={13} aria-hidden /> {tx(fields.start)}</FieldLabel>
          <span className="date-control">
            <Input id={`${id}-start`} type="date" name="startDate" defaultValue={queryValue(query, "startDate")} min={today} required {...dateProps("startDate")} />
            <span className="date-hint" aria-hidden="true">{tx("Add date")}</span>
            {friendlyDate(dates.startDate) && <span className="date-display" aria-hidden="true">{tx(friendlyDate(dates.startDate))}</span>}
          </span>
        </Field>
        {showEnd && <Field className="search-segment" data-invalid={invalidField("endDate")}>
          <FieldLabel htmlFor={`${id}-end`}><CalendarDays size={13} aria-hidden /> {tx(fields.end)}</FieldLabel>
          <span className="date-control">
            <Input id={`${id}-end`} type="date" name="endDate" defaultValue={queryValue(query, "endDate")} min={today} required {...dateProps("endDate")} />
            <span className="date-hint" aria-hidden="true">{tx("Add date")}</span>
            {friendlyDate(dates.endDate) && <span className="date-display" aria-hidden="true">{tx(friendlyDate(dates.endDate))}</span>}
          </span>
        </Field>}
        <Field className={cn("search-segment", !fields.cabin && "search-full")}>
          <FieldLabel htmlFor={`${id}-guests`}><Users size={13} aria-hidden /> {tx(fields.party)}</FieldLabel>
          {mode === "hotels"
            ? <GuestsField id={`${id}-guests`} defaultGuests={queryValue(query, "guests") || fields.defaultParty} defaultChildren={queryValue(query, "children")} />
            : <NativeSelect id={`${id}-guests`} name="guests" defaultValue={queryValue(query, "guests") || fields.defaultParty}
              stepper={{ label: fields.party, hint: fields.partyHint }}>
              {[1, 2, 3, 4, 5, 6].map((count) => <NativeSelectOption key={count} value={count}>{count}</NativeSelectOption>)}
            </NativeSelect>}
        </Field>
        {fields.cabin ? <Field className="search-segment">
          <FieldLabel htmlFor={`${id}-cabin`}><Armchair size={13} aria-hidden /> {tx("Cabin")}</FieldLabel>
          <NativeSelect id={`${id}-cabin`} name="cabin" defaultValue={queryValue(query, "cabin") || "economy"}>
            <NativeSelectOption value="economy">{tx("Economy")}</NativeSelectOption>
            <NativeSelectOption value="premium_economy">{tx("Premium economy")}</NativeSelectOption>
            <NativeSelectOption value="business">{tx("Business")}</NativeSelectOption>
          </NativeSelect>
        </Field> : <input type="hidden" name="rooms" value="1" />}
        {["stops", "refundable", "sort"].map((key) => <input type="hidden" key={key} name={key} value={queryValue(query, key)} />)}
        <DateRangePopover open={calendar !== null} range={showEnd} field={calendar ?? "start"} startRef={startRef} endRef={endRef} onClose={closeCalendar} />
        <Button className="search-submit" variant="accent" type="submit" disabled={pending}
          aria-label={tx(pending ? "Searching…" : product.copy.searchAction)}><Search data-icon="inline-start" aria-hidden /><span className="search-submit-label">{tx(pending ? "Searching…" : product.copy.searchAction)}</span></Button>
      </div>
      <FieldError id={`${id}-search`} message={tx(problem?.message)} />
    </form>
  </>;
}

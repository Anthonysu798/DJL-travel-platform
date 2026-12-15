"use client";

// Car mode of the search desk: pick-up counter, optional drop-off in the same country, pick-up and
// drop-off date and time (each local to its counter), and the driver's age band. The age is a band and
// never a date of birth; nothing personal goes in the URL. Every server rule is checked here first
// (./search-validation) and shown as one message under the bar, like the hotel and flight forms.
import { useCloseEditor } from "@/features/journey/search-dock";
import { useCopy } from "#copy";
import { useCallback, useEffect, useId, useRef, useState, useTransition, type ChangeEvent, type FormEvent, type KeyboardEvent, type MouseEvent } from "react";
import { useRouter } from "next/navigation";
import { CalendarDays, Clock, IdCard, MapPin, Route, Search } from "@/components/icons";
import { Button } from "@/components/ui/button";
import { Field, FieldLabel } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { NativeSelect, NativeSelectOption } from "@/components/ui/native-select";
import { FieldError } from "@/components/form-validation";
import { DateRangePopover } from "@/features/hotels/date-range-popover";
import { endDateTyping, noteDateTyping } from "@/features/hotels/date-typing";
import { localToday, type SearchProblem } from "@/features/hotels/search-validation";
import { searchProduct } from "@/lib/products";
import { counterHours, counterTimes, dropoffCounters, rentalCounter, rentalCounters } from "@/lib/rental-locations";
import { queryValue, searchKeys, searchParams, type SearchQuery } from "@/lib/search";
import { useSearchRefusal } from "./search-refusal";
import { carFilterKeys, carMissingProblem, defaultDriverAge, driverAgeBands, normalizeCarSearch, validateCarSearch } from "./search-validation";

const friendly = new Intl.DateTimeFormat("en-US", { weekday: "short", month: "short", day: "numeric", timeZone: "UTC" });
const defaultTime = "10:00";

function friendlyDate(value: string) {
  return /^\d{4}-\d{2}-\d{2}$/.test(value) ? friendly.format(new Date(value + "T00:00:00Z")) : "";
}

/** Half-hour counter times, plus an off-list value from an old link so validation can explain it. */
function timeChoices(current: string) {
  const times = counterTimes();
  return current && !times.includes(current) ? [current, ...times] : times;
}

export function CarSearchForm({ query }: { query: SearchQuery }) {
  const tx=useCopy();
  const router = useRouter();
  const closeEditor = useCloseEditor();
  const id = useId();
  const product = searchProduct("cars");
  const [pending, startTransition] = useTransition();
  const [problem, setProblem] = useState<SearchProblem | null>(null);
  // A server refusal of this exact search (reported by the results area) marks its input like local
  // validation does, until the traveler changes that input or a local check takes over.
  const refusal = useSearchRefusal(searchParams(query, searchKeys).toString());
  const [refusalDismissed, setRefusalDismissed] = useState(false);
  const shown = problem ?? (refusalDismissed ? null : refusal);
  const [pickup, setPickup] = useState(queryValue(query, "pickup").toUpperCase());
  const [dropoff, setDropoff] = useState(queryValue(query, "dropoff").toUpperCase());
  const [dates, setDates] = useState({ pickupDate: queryValue(query, "pickupDate"), dropoffDate: queryValue(query, "dropoffDate") });
  const [calendar, setCalendar] = useState<"start" | "end" | null>(null);
  const [today, setToday] = useState<string>();
  const startRef = useRef<HTMLInputElement>(null);
  const endRef = useRef<HTMLInputElement>(null);
  const problemId = `${id}-search-error`;
  const rulesId = `${id}-rules`;
  useEffect(() => setToday(localToday()), []);

  // While a new search loads, the results on screen are stale: dim them and block clicks.
  useEffect(() => {
    if (!pending) return;
    document.body.dataset.searching = "";
    return () => { delete document.body.dataset.searching; };
  }, [pending]);

  const closeCalendar = useCallback((refocus: boolean) => {
    setCalendar((field) => {
      if (refocus && field) (field === "start" ? startRef : endRef).current?.focus();
      return null;
    });
  }, []);

  const pickupCounter = rentalCounter(pickup);
  const returnChoices = dropoffCounters(pickup).filter((counter) => counter.code !== pickup);
  // A drop-off from an old link that is not offered for this pick-up stays visible so the message can name it.
  const strayDropoff = dropoff && dropoff !== pickup && !returnChoices.some((counter) => counter.code === dropoff) ? dropoff : "";

  function changePickup(event: ChangeEvent<HTMLSelectElement>) {
    const next = event.target.value;
    setPickup(next);
    // A return counter in another country is never offered: fall back to "same as pick-up".
    if (dropoff && !dropoffCounters(next).some((counter) => counter.code === dropoff && counter.code !== next)) setDropoff("");
  }

  function invalid(name: string) {
    return shown?.fields.includes(name) || undefined;
  }

  function accessibility(name: string, hint?: string) {
    return {
      "aria-invalid": invalid(name),
      "aria-describedby": [invalid(name) ? problemId : undefined, hint].filter(Boolean).join(" ") || undefined,
    };
  }

  function values(form: HTMLFormElement) {
    return Object.fromEntries(Array.from(new FormData(form), ([key, value]) => [key, String(value)]));
  }

  function report(form: HTMLFormElement, next: SearchProblem) {
    setProblem(next);
    const first = Array.from(form.elements).find((element) =>
      (element instanceof HTMLInputElement || element instanceof HTMLSelectElement) && element.type !== "hidden" && next.fields.includes(element.name));
    requestAnimationFrame(() => (first as HTMLElement | undefined)?.focus({ preventScroll: false }));
  }

  // A flagged empty field stops looking wrong as soon as the traveler fills it in.
  function recheck(event: FormEvent<HTMLFormElement>) {
    const target = event.target;
    if (!problem && refusal && !refusalDismissed && (target instanceof HTMLInputElement || target instanceof HTMLSelectElement) && refusal.fields.includes(target.name)) {
      setRefusalDismissed(true);
      return;
    }
    if (!(target instanceof HTMLInputElement || target instanceof HTMLSelectElement) || !problem?.missing || !problem.fields.includes(target.name) || !target.value.trim()) return;
    setProblem(carMissingProblem(values(event.currentTarget)));
  }

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    const data = normalizeCarSearch(Object.entries(values(form)));
    const next = validateCarSearch(Object.fromEntries(data), new Date());
    if (next) { report(form, next); return; }
    setProblem(null);
    if (data.toString() === window.location.search.slice(1) && window.location.pathname === "/cars") {
      closeEditor?.();
      return;
    }
    startTransition(() => {
      router.push(`/cars?${data}`);
      closeEditor?.();
    });
  }

  const dateProps = (name: "pickupDate" | "dropoffDate") => ({
    ...accessibility(name),
    ref: name === "pickupDate" ? startRef : endRef,
    onChange: (event: ChangeEvent<HTMLInputElement>) => { const value = event.currentTarget.value; setDates((current) => ({ ...current, [name]: value })); },
    onMouseDown: (event: MouseEvent<HTMLInputElement>) => {
      if (!window.matchMedia("(pointer: fine)").matches) return;
      event.preventDefault();
      event.currentTarget.focus();
      setCalendar((open) => open ? null : name === "pickupDate" ? "start" : "end");
    },
    onClick: (event: MouseEvent<HTMLInputElement>) => {
      if (window.matchMedia("(pointer: fine)").matches) return;
      try { event.currentTarget.showPicker?.(); } catch {}
    },
    onKeyDown: (event: KeyboardEvent<HTMLInputElement>) => {
      noteDateTyping(event);
      if (event.key === "ArrowDown" && event.altKey) { event.preventDefault(); setCalendar(name === "pickupDate" ? "start" : "end"); }
      if (event.key === "Escape") setCalendar(null);
    },
    onBlur: endDateTyping,
  });

  const pickupTime = queryValue(query, "pickupTime") || defaultTime;
  const dropoffTime = queryValue(query, "dropoffTime") || defaultTime;

  return <form onSubmit={submit} onInput={recheck} onChange={recheck} noValidate>
    <div className="search-bar car" data-calendar={calendar ?? undefined}>
      <Field className="search-segment" data-invalid={invalid("pickup")}>
        <FieldLabel htmlFor={`${id}-pickup`}><MapPin size={13} aria-hidden /> {tx("Pick-up location")}</FieldLabel>
        <NativeSelect id={`${id}-pickup`} name="pickup" value={pickup} onChange={changePickup} {...accessibility("pickup")}>
          <NativeSelectOption value="">{tx("Choose a counter")}</NativeSelectOption>
          {pickup && !pickupCounter && <NativeSelectOption value={pickup}>{tx(pickup)}</NativeSelectOption>}
          {rentalCounters.map((counter) => <NativeSelectOption key={counter.code} value={counter.code}>{tx(counter.city)} · {counter.code}</NativeSelectOption>)}
        </NativeSelect>
      </Field>
      <Field className="search-segment" data-invalid={invalid("dropoff")}>
        <FieldLabel htmlFor={`${id}-dropoff`}><Route size={13} aria-hidden /> {tx("Drop-off")}</FieldLabel>
        <NativeSelect id={`${id}-dropoff`} name="dropoff" value={dropoff === pickup ? "" : dropoff} onChange={(event) => setDropoff(event.target.value)}
          {...accessibility("dropoff", `${rulesId}-return`)}>
          <NativeSelectOption value="">{tx("Same as pick-up")}</NativeSelectOption>
          {strayDropoff && <NativeSelectOption value={strayDropoff}>{tx(rentalCounter(strayDropoff) ? `${rentalCounter(strayDropoff)!.city} · ${strayDropoff}` : strayDropoff)}</NativeSelectOption>}
          {returnChoices.map((counter) => <NativeSelectOption key={counter.code} value={counter.code}>{tx(counter.city)} · {counter.code}</NativeSelectOption>)}
        </NativeSelect>
      </Field>
      <Field className="search-segment search-when" data-invalid={invalid("pickupDate") || invalid("pickupTime")}>
        <FieldLabel htmlFor={`${id}-pickup-date`}><CalendarDays size={13} aria-hidden /> {tx("Pick-up")}<span className="sr-only"> {tx("date")}</span></FieldLabel>
        <span className="when-pair">
          <span className="date-control">
            <Input id={`${id}-pickup-date`} type="date" name="pickupDate" defaultValue={queryValue(query, "pickupDate")} min={today} required {...dateProps("pickupDate")} />
            <span className="date-hint" aria-hidden="true">{tx("Add date")}</span>
            {friendlyDate(dates.pickupDate) && <span className="date-display" aria-hidden="true">{tx(friendlyDate(dates.pickupDate))}</span>}
          </span>
          <span className="time-control">
            <label className="sr-only" htmlFor={`${id}-pickup-time`}>{tx("Pick-up time")}</label>
            <NativeSelect id={`${id}-pickup-time`} name="pickupTime" defaultValue={pickupTime} {...accessibility("pickupTime", `${rulesId}-hours`)}>
              {timeChoices(pickupTime).map((time) => <NativeSelectOption key={time} value={time}>{tx(time)}</NativeSelectOption>)}
            </NativeSelect>
          </span>
        </span>
      </Field>
      <Field className="search-segment search-when" data-invalid={invalid("dropoffDate") || invalid("dropoffTime")}>
        <FieldLabel htmlFor={`${id}-dropoff-date`}><CalendarDays size={13} aria-hidden /> {tx("Drop-off")}<span className="sr-only"> {tx("date")}</span></FieldLabel>
        <span className="when-pair">
          <span className="date-control">
            <Input id={`${id}-dropoff-date`} type="date" name="dropoffDate" defaultValue={queryValue(query, "dropoffDate")} min={today} required {...dateProps("dropoffDate")} />
            <span className="date-hint" aria-hidden="true">{tx("Add date")}</span>
            {friendlyDate(dates.dropoffDate) && <span className="date-display" aria-hidden="true">{tx(friendlyDate(dates.dropoffDate))}</span>}
          </span>
          <span className="time-control">
            <label className="sr-only" htmlFor={`${id}-dropoff-time`}>{tx("Drop-off time")}</label>
            <NativeSelect id={`${id}-dropoff-time`} name="dropoffTime" defaultValue={dropoffTime} {...accessibility("dropoffTime")}>
              {timeChoices(dropoffTime).map((time) => <NativeSelectOption key={time} value={time}>{tx(time)}</NativeSelectOption>)}
            </NativeSelect>
          </span>
        </span>
      </Field>
      <Field className="search-segment search-age" data-invalid={invalid("driverAge")}>
        <FieldLabel htmlFor={`${id}-age`}><IdCard size={13} aria-hidden /> {tx("Driver age")}</FieldLabel>
        <NativeSelect id={`${id}-age`} name="driverAge" defaultValue={queryValue(query, "driverAge") || defaultDriverAge} {...accessibility("driverAge", `${rulesId}-age`)}>
          {queryValue(query, "driverAge") && !driverAgeBands.some((band) => band.value === queryValue(query, "driverAge")) &&
            <NativeSelectOption value={queryValue(query, "driverAge")}>{tx("Not offered")}</NativeSelectOption>}
          {driverAgeBands.map((band) => <NativeSelectOption key={band.value} value={band.value}>{tx(band.label)}</NativeSelectOption>)}
        </NativeSelect>
      </Field>
      {carFilterKeys.map((key) => <input type="hidden" key={key} name={key} value={queryValue(query, key)} />)}
      <DateRangePopover open={calendar !== null} range field={calendar ?? "start"} startRef={startRef} endRef={endRef} onClose={closeCalendar} unit={{ one: "day", many: "days" }} />
      <Button className="search-submit" variant="accent" type="submit" disabled={pending}><Search data-icon="inline-start" aria-hidden /><span className="search-submit-label">{tx(pending ? "Searching…" : product.copy.searchAction)}</span></Button>
    </div>
    <ul className="car-rules" aria-label={tx("Rental rules")}>
      <li id={`${rulesId}-hours`}><Clock size={14} aria-hidden /> {tx("Counters open")} {tx(counterHours.open)}–{tx(counterHours.close)}{tx(", local time")}</li>
      <li id={`${rulesId}-return`}><Route size={14} aria-hidden /> {tx(pickupCounter ? `Return in ${pickupCounter.countryName}` : "Return in the pick-up country")} {tx("· a different counter adds a one-way fee")}</li>
      <li id={`${rulesId}-age`}><IdCard size={14} aria-hidden /> {tx("Drivers 21 and over · we only ask for an age band")}</li>
    </ul>
    <FieldError id={`${id}-search`} message={tx(shown?.message)} />
  </form>;
}

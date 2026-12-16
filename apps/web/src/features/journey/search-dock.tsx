"use client";

import { createContext, useContext, useEffect, useId, useRef, useState, type ReactNode } from "react";
import { createPortal } from "react-dom";
import "./phone-results.css";
import { Dialog } from "radix-ui";
import { useCopy } from "#copy";
import { ArrowsLeftRight, BedDouble, CalendarDays, Car, Edit, Plane, Users } from "@/components/icons";
import { rentalCounter } from "@/lib/rental-locations";
import { queryValue, type SearchKind, type SearchQuery } from "@/lib/search";
import { searchPlace } from "@/features/hotels/search-validation";
import type { Copy } from "../../../../../packages/i18n/translate";

const CloseEditor = createContext<(() => void) | null>(null);
export const useCloseEditor = () => useContext(CloseEditor);

function shortDate(day: string, locale: string) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(day)) return "";
  const date = new Date(day + "T12:00:00Z");
  if (!Number.isFinite(+date) || date.toISOString().slice(0, 10) !== day) return "";
  return date.toLocaleDateString(locale, {
    month: "short",
    day: "numeric",
    timeZone: "UTC",
  });
}

// Use only the committed query here. Unsaved input stays local to each form.
export function itinerarySummary(query: SearchQuery, variant: SearchKind, tx: Copy) {
  const get = (key: string) => queryValue(query, key);
  const car = variant === "cars";
  const air = !car && searchPlace(variant) === "airports";
  const start = shortDate(get(car ? "pickupDate" : "startDate"), tx.locale);
  const round = air && get("journey") === "round-trip";
  const end = air && !round ? "" : shortDate(get(car ? "dropoffDate" : "endDate"), tx.locale);
  const from = get("origin").toUpperCase();
  const to = get("destination").toUpperCase();
  const pickup = get("pickup");
  const place = car
    ? pickup === "TEST"
      ? "Duffel Test Drive"
      : rentalCounter(pickup)?.city
    : get("destination");
  if (!start || ((!air || round) && !end)) return null;
  if (air ? !/^[A-Z]{3}$/.test(from) || !/^[A-Z]{3}$/.test(to) : !place) return null;
  const count = Number(get("guests") || (air ? 1 : 2));
  if (!car && (!Number.isInteger(count) || count < 1 || count > 9)) return null;
  const people = car
    ? ""
    : tx.msg(
        air ? (count === 1 ? "{0} passenger" : "{0} passengers") : count === 1 ? "{0} guest" : "{0} guests",
        count,
      );
  const cabinKey = get("cabin");
  const cabin = air
    ? tx(
        cabinKey === "premium_economy" ? "Premium economy" : cabinKey === "business" ? "Business" : "Economy",
      )
    : "";
  return {
    air,
    car,
    round,
    from,
    to,
    place: tx(place ?? ""),
    dates: [start, end].filter(Boolean).join(" – "),
    people,
    count,
    cabin,
  };
}

export function SearchDock({
  children,
  query,
  variant,
}: {
  children: ReactNode;
  query: SearchQuery;
  variant: SearchKind;
}) {
  const tx = useCopy();
  const desk = useRef<HTMLDivElement>(null);
  const [slot, setSlot] = useState<HTMLElement | null>(null);
  const [open, setOpen] = useState(false);
  const info = itinerarySummary(query, variant, tx);
  const enabled = Boolean(info);
  useEffect(() => {
    const node = desk.current;
    const target = document.getElementById("nav-search-slot");
    if (!enabled || !node || !target || typeof IntersectionObserver === "undefined") return;
    const observer = new IntersectionObserver(
      ([entry]) => {
        // An intersection at the threshold on a slow upward scroll must restore the links.
        const above =
          !entry.isIntersecting && entry.boundingClientRect.bottom <= (entry.rootBounds?.top ?? 76);
        setSlot(above ? target : null);
      },
      { rootMargin: "-76px 0px 0px 0px" },
    );
    observer.observe(node);
    return () => observer.disconnect();
  }, [enabled]);
  const close = () => setOpen(false);
  const formId = useId();
  // On a phone the summary stands in for the form until the traveler asks to change the search.
  const [editing, setEditing] = useState(false);
  useEffect(() => {
    if (editing)
      desk.current?.querySelector<HTMLElement>(".journey-desk-form :is(input, select, button)")?.focus();
  }, [editing]);
  const label = info
    ? [
        tx("Edit search"),
        info.air ? tx.msg("{0} to {1}", info.from, info.to) : info.place,
        info.dates,
        info.people,
        info.cabin,
      ]
        .filter(Boolean)
        .join(", ")
    : "";
  const flags = info
    ? {
        "data-one-way": (info.air && !info.round) || undefined,
        "data-economy": info.cabin === tx("Economy") || undefined,
      }
    : {};
  const summary = info && (
    <>
      <span className="nav-journey">
        {info.air ? (
          <>
            <b>{info.from}</b>
            <span className="nav-trajectory" aria-hidden>
              {info.round ? <ArrowsLeftRight size={17} /> : <Plane size={18} />}
            </span>
            <b>{info.to}</b>
          </>
        ) : (
          <>
            {info.car ? <Car size={20} aria-hidden /> : <BedDouble size={20} aria-hidden />}
            <b>{info.place}</b>
          </>
        )}
      </span>
      <span className="nav-criteria">
        <span>
          <CalendarDays size={17} aria-hidden />
          {info.dates}
        </span>
        {info.people && (
          <span className="nav-party">
            <Users size={17} aria-hidden />
            <span>{info.people}</span>
            <span>{info.count}</span>
          </span>
        )}
        {info.cabin && <span>{info.cabin}</span>}
      </span>
      <span className="nav-edit">
        <Edit size={17} aria-hidden />
        <span>{tx("Edit search")}</span>
      </span>
    </>
  );
  return (
    <Dialog.Root open={open} onOpenChange={setOpen}>
      {/* With a complete search, a phone shows its summary instead of the whole form, so results start higher. */}
      <div
        className="wrap journey-desk"
        ref={desk}
        data-arrival
        data-summary={info ? "" : undefined}
        data-editing={editing || undefined}
      >
        {info && (
          <button
            type="button"
            className="nav-itinerary desk-itinerary"
            aria-expanded={editing}
            aria-controls={formId}
            aria-label={label}
            {...flags}
            onClick={() => setEditing(true)}
          >
            {summary}
          </button>
        )}
        <div className="journey-desk-form" id={formId}>
          {children}
        </div>
      </div>
      {info &&
        slot &&
        createPortal(
          <Dialog.Trigger className="nav-itinerary" {...flags} aria-label={label}>
            {summary}
          </Dialog.Trigger>,
          slot,
        )}
      {info && (
        <Dialog.Portal>
          <Dialog.Overlay className="nav-dim nav-editor-layer">
            <Dialog.Content
              className="nav-editor"
              aria-describedby={undefined}
              onEscapeKeyDown={(event) => {
                if (
                  document.querySelector(
                    ".nav-editor :is(.date-popover, .airport-options, [data-slot=select-menu])",
                  )
                )
                  event.preventDefault();
              }}
            >
              <div className="nav-sheet-top">
                <Dialog.Title>{tx("Edit search")}</Dialog.Title>
                <Dialog.Close className="nav-close" aria-label={tx("Close")}>
                  <span className="nav-bars" aria-hidden>
                    <i />
                    <i />
                  </span>
                </Dialog.Close>
              </div>
              <div className="journey-desk">
                <CloseEditor.Provider value={close}>{children}</CloseEditor.Provider>
              </div>
            </Dialog.Content>
          </Dialog.Overlay>
        </Dialog.Portal>
      )}
    </Dialog.Root>
  );
}

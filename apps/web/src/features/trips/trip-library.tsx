"use client";
import { useCopy } from "#copy";
import { useState, type ReactNode } from "react";
import { Luggage, Search } from "@/components/icons";

type TripEntry = { key: string; closed: boolean; date: string; search: string; content: ReactNode };
const tabs = ["All", "Active", "History"] as const;

export function TripLibrary({ entries }: { entries: TripEntry[] }) {
  const tx = useCopy();
  // Open on the trips still ahead; history is one tap away. With nothing ahead, show everything.
  const [tab, setTab] = useState<(typeof tabs)[number]>(() => (entries.some((entry) => !entry.closed) ? "Active" : "All"));
  const [query, setQuery] = useState("");
  const term = query.trim().toLocaleLowerCase(tx.locale);
  const matches = entries.filter((entry) => entry.search.toLocaleLowerCase(tx.locale).includes(term));
  const visible = matches.filter((row) => tab === "All" || row.closed === (tab === "History"));
  const month = (entry: TripEntry) => entry.date.slice(0, 7);
  return (
    <section className="trip-library" aria-label={tx("Bookings")}>
      <div className="trip-controls">
        <div className="trip-views" role="group" aria-label={tx("Filter trips")}>
          {tabs.map((value) => (
            <button key={value} aria-pressed={tab === value} onClick={() => setTab(value)}>
              {tx(value)}{" "}
              <span>
                {value === "All"
                  ? matches.length
                  : matches.filter((r) => r.closed === (value === "History")).length}
              </span>
            </button>
          ))}
        </div>
        <label className="trip-search">
          <Search size={17} aria-hidden />
          <input
            type="search"
            aria-label={tx("Search bookings")}
            placeholder={tx("Search bookings")}
            value={query}
            onChange={(e) => setQuery(e.target.value)}
          />
        </label>
      </div>
      <div className="booking-stream">
        {visible.map((entry, i) => {
          const showDate = /^\d{4}-\d{2}$/.test(month(entry)) && (!i || month(entry) !== month(visible[i - 1]));
          return (
            <div key={entry.key}>
              {showDate && (
                <h2 className="trip-month">
                  {new Date(month(entry) + "-01T12:00:00Z").toLocaleDateString(tx.locale, {
                    month: "long",
                    year: "numeric",
                    timeZone: "UTC",
                  })}
                </h2>
              )}
              {entry.content}
            </div>
          );
        })}
        {!visible.length && (
          <div className="trip-blank" role="status">
            <Luggage size={28} aria-hidden />
            <p>{tx(term ? "No matching bookings" : "No trips in this view.")}</p>
            <button
              onClick={() => {
                setQuery("");
                setTab("All");
              }}
            >
              {tx("Show all bookings")}
            </button>
          </div>
        )}
      </div>
    </section>
  );
}

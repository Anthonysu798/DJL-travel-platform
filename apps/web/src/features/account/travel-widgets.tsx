"use client";
import { useCopy } from "#copy";
import { useState } from "react";
import Link from "next/link";
import { ArrowUpRight, ChevronLeft, ChevronRight, CalendarDays } from "@/components/icons";
import { Card } from "@/components/ui/card";
import { dateOnly } from "@/lib/format";
import type { Booking } from "./itinerary";

function iso(date: Date) {
  return date.toISOString().slice(0, 10);
}
export function TravelCalendar({ today, rows, initialMonth }: { today: string; rows: Booking[]; initialMonth?: string }) {
  const tx=useCopy();
  const [month, setMonth] = useState(initialMonth ?? today.slice(0, 7));
  const first = new Date(month + "-01T12:00:00Z");
  const [selected, select] = useState("");
  const offset = (first.getUTCDay() + 6) % 7;
  const day = (n: number) => new Date(Date.UTC(first.getUTCFullYear(), first.getUTCMonth(), n));
  const last = iso(day(32)).slice(0, 7);
  const length = new Date(Date.UTC(first.getUTCFullYear(), first.getUTCMonth() + 1, 0)).getUTCDate();
  const trips = rows.filter((r) => r.confirmed && r.date && r.date < last && r.end >= month);
  function move(step: number) {
    select("");
    setMonth(iso(day(step === 1 ? 32 : 0)).slice(0, 7));
  }
  const list = trips.filter((r) => !selected || (r.date <= selected && r.end >= selected));
  return (
    <Card className="ac-card ac-calendar">
      <div className="ac-between">
        <h2 aria-live="polite">
          {tx(first.toLocaleDateString(tx.locale, { month: "long", year: "numeric", timeZone: "UTC" }))}
        </h2>
        <div>
          <button aria-label={tx("Previous month")} onClick={() => move(-1)}>
            <ChevronLeft size={17} />
          </button>
          <button aria-label={tx("Next month")} onClick={() => move(1)}>
            <ChevronRight size={17} />
          </button>
        </div>
      </div>
      <div className="ac-days">
        {["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"].map((d) => (
          <b key={d}>{tx(d)}</b>
        ))}
        {Array.from({ length: Math.ceil((offset + length) / 7) * 7 }, (_, i) => {
          const date = day(i + 1 - offset),
            key = iso(date);
          const active = trips.some((r) => r.date <= key && r.end >= key) && key.startsWith(month);
          const attrs = {
            "aria-current": key === today ? ("date" as const) : undefined,
            children: date.getUTCDate(),
          };
          return active ? (
            <button
              key={key}
              {...attrs}
              aria-label={tx.msg("Trips on {0}",dateOnly(key))}
              aria-pressed={key === selected}
              onClick={() => select(key === selected ? "" : key)}
            />
          ) : (
            <span key={key} {...attrs} data-outside={!key.startsWith(month)} />
          );
        })}
      </div>
      <div className="ac-agenda">
        {list.map((t) => (
          <Link key={t.id} href={t.href} prefetch={false}>
            <CalendarDays size={16} />
            <span>
              {tx(dateOnly(t.date))} · {tx(t.title)}
            </span>
            <ChevronRight size={14} />
          </Link>
        ))}
        {!list.length && (
          <span>
            <CalendarDays size={16} />{tx("No confirmed trips this month")}</span>
        )}
      </div>
    </Card>
  );
}
const cities = [
  ["Tokyo", "Japan", "YVR", "HND"],
  ["Vancouver", "Canada", "YYZ", "YVR"],
  ["London", "United Kingdom", "YYZ", "LHR"],
];
export function Explore() {
  const tx=useCopy();
  return (
    <Card className="ac-card ac-explore">
      <h2>{tx("Explore destinations")}</h2>
      {cities.map(([name, country, from, to]) => (
        <Link key={to} href={"/flights?origin=" + from + "&destination=" + to} prefetch={false}>
          <img src={"/images/destinations/" + name.toLowerCase() + "-160.webp"} alt="" />
          <span>
            {tx(name)}
            <small>{tx(country)}</small>
          </span>
          <ArrowUpRight size={17} />
        </Link>
      ))}
    </Card>
  );
}
export function StatusChart({ rows }: { rows: Booking[] }) {
  const tx=useCopy();
  const groups = [
    ["Confirmed", rows.filter((r) => r.confirmed).length, "var(--desk-active)"],
    ["Unconfirmed", rows.filter((r) => !r.confirmed && !r.closed).length, "var(--desk-gold)"],
    ["Closed", rows.filter((r) => r.closed).length, "var(--desk-slate)"],
  ] as const;
  let start = 0;
  return (
    <Card className="ac-card ac-chart">
      <h2>{tx("Booking status")}</h2>
      <div>
        <div className="ac-ring">
          <svg viewBox="0 0 100 100" aria-hidden>
            <circle cx="50" cy="50" r="43" stroke="var(--desk-track)" />
            {groups.map(([label, count, color]) => {
              const pct = rows.length ? (100 * count) / rows.length : 0;
              const offset = start;
              start += pct;
              return (
                <circle
                  key={label}
                  cx="50"
                  cy="50"
                  r="43"
                  pathLength="100"
                  stroke={color}
                  strokeDasharray={pct + " " + (100 - pct)}
                  strokeDashoffset={-offset}
                />
              );
            })}
          </svg>
          <b>{rows.length}</b>
        </div>
        <div>
          {groups.map(([label, count, color]) => (
            <p key={label}>
              <i style={{ backgroundColor: color }} />
              {tx(label)}
              <b>{count}</b>
            </p>
          ))}
        </div>
      </div>
    </Card>
  );
}

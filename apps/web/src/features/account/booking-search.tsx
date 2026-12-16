"use client";
import { useCopy } from "#copy";
import { useEffect, useId, useMemo, useRef, useState, type ReactNode, type RefObject } from "react";
import { useRouter } from "next/navigation";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import {
  AssistantSpark,
  Close,
  History,
  IdCard,
  Luggage,
  PlaneDeparture,
  ReturnKey,
  Search,
  TicketStub,
} from "@/components/icons";
import { dateOnly } from "@/lib/format";
import { StatusBadge, bookingState } from "./status-badge";
import type { Booking } from "./itinerary";

const recentKey = "djl.account.recent-searches";
const maxRecent = 4;

type Item = {
  id: string;
  group: string;
  label: string;
  hint?: string;
  icon?: ReactNode;
  photo?: string;
  badge?: ReactNode;
  run: () => void;
};

function readRecent(): string[] {
  try {
    const value: unknown = JSON.parse(localStorage.getItem(recentKey) ?? "[]");
    return Array.isArray(value) ? value.filter((v): v is string => typeof v === "string").slice(0, maxRecent) : [];
  } catch {
    return [];
  }
}

function matches(row: Booking, term: string, tx: (s: string) => string) {
  const needle = term.trim().toLowerCase();
  return [row.title, row.product, row.label, dateOnly(row.date), tx(row.product), tx(row.label), tx(dateOnly(row.date))]
    .join(" ")
    .toLowerCase()
    .includes(needle);
}

// The account header search is a combobox: typing filters the booking list on the page, and the menu under it jumps
// straight to a matching booking, a section or a recent search. Arrow keys move, Enter opens, Escape closes.
export function BookingSearch({
  rows,
  term,
  onTerm,
  shortcut,
  inputRef,
}: {
  rows: Booking[];
  term: string;
  onTerm: (value: string) => void;
  shortcut: string;
  inputRef: RefObject<HTMLInputElement | null>;
}) {
  const tx = useCopy();
  const router = useRouter();
  const reduce = useReducedMotion();
  const listId = useId();
  const box = useRef<HTMLDivElement>(null);
  const [open, setOpen] = useState(false);
  const [active, setActive] = useState(0);
  const [recent, setRecent] = useState<string[]>([]);
  useEffect(() => setRecent(readRecent()), []);

  function remember(value: string) {
    const clean = value.trim();
    if (clean.length < 2) return;
    const next = [clean, ...recent.filter((r) => r.toLowerCase() !== clean.toLowerCase())].slice(0, maxRecent);
    setRecent(next);
    try {
      localStorage.setItem(recentKey, JSON.stringify(next));
    } catch {}
  }
  function forget() {
    setRecent([]);
    try {
      localStorage.removeItem(recentKey);
    } catch {}
  }
  function close() {
    setOpen(false);
    inputRef.current?.blur();
  }
  function go(href: string) {
    close();
    if (href.startsWith("#")) location.hash = href;
    else router.push(href);
  }

  const searching = !!term.trim();
  const items = useMemo<Item[]>(() => {
    if (searching) {
      const found = rows.filter((r) => matches(r, term, tx));
      return [
        ...found.slice(0, 6).map((r) => ({
          id: "b-" + r.id,
          group: "Bookings",
          label: tx(r.title),
          hint: tx(r.product) + " · " + tx(dateOnly(r.date)),
          photo: r.photo,
          badge: <StatusBadge state={bookingState(r)} label={tx(r.label)} />,
          run: () => {
            remember(term);
            go(r.href);
          },
        })),
        {
          id: "all",
          group: "Bookings",
          label: found.length
            ? tx.msg(found.length === 1 ? "Show {0} result in the list" : "Show all {0} results in the list", found.length)
            : tx("No bookings match. Ask the support assistant"),
          icon: found.length ? <Search size={18} /> : <AssistantSpark size={18} />,
          run: () => {
            remember(term);
            if (found.length) close();
            else go("/support?ask=" + encodeURIComponent(term.trim()));
          },
        },
      ];
    }
    const jump: Item[] = [
      { id: "upcoming", group: "Jump to", label: tx("Upcoming trips"), icon: <PlaneDeparture size={18} />, hint: String(rows.filter((r) => r.upcoming).length), run: () => go("#upcoming") },
      { id: "bookings", group: "Jump to", label: tx("Booking history"), icon: <TicketStub size={18} />, hint: String(rows.length), run: () => go("#bookings") },
      { id: "details", group: "Jump to", label: tx("Traveler details"), icon: <IdCard size={18} />, run: () => go("#details") },
      { id: "trips", group: "Jump to", label: tx("My trips"), icon: <Luggage size={18} />, run: () => go("/trips") },
      { id: "assistant", group: "Jump to", label: tx("Ask the support assistant"), icon: <AssistantSpark size={18} />, run: () => go("/support?ask=1") },
    ];
    return [
      ...recent.map((r) => ({ id: "r-" + r, group: "Recent searches", label: r, icon: <History size={18} />, run: () => onTerm(r) })),
      ...jump,
    ];
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [rows, term, searching, recent, tx]);

  useEffect(() => setActive(0), [term, open]);
  useEffect(() => {
    function outside(e: PointerEvent) {
      if (!box.current?.contains(e.target as Node)) setOpen(false);
    }
    document.addEventListener("pointerdown", outside);
    return () => document.removeEventListener("pointerdown", outside);
  }, []);
  useEffect(() => {
    document.getElementById(listId + "-" + active)?.scrollIntoView({ block: "nearest" });
  }, [active, listId]);

  const groups = items.reduce<Record<string, { item: Item; index: number }[]>>((all, item, index) => {
    (all[item.group] ??= []).push({ item, index });
    return all;
  }, {});
  const show = open && items.length > 0;

  return (
    <div className="ac-search" ref={box} data-open={show || undefined}>
      <Search size={18} className="ac-search-icon" aria-hidden />
      <input
        ref={inputRef}
        type="search"
        role="combobox"
        aria-label={tx("Search bookings")}
        aria-expanded={show}
        aria-controls={listId}
        aria-autocomplete="list"
        aria-activedescendant={show ? listId + "-" + active : undefined}
        autoComplete="off"
        spellCheck={false}
        placeholder={tx(tx.locale === "en" ? "Search bookings" : "Search")}
        value={term}
        onFocus={() => setOpen(true)}
        onChange={(e) => {
          onTerm(e.target.value);
          setOpen(true);
        }}
        onKeyDown={(e) => {
          if (e.key === "ArrowDown" || e.key === "ArrowUp") {
            e.preventDefault();
            setOpen(true);
            const step = e.key === "ArrowDown" ? 1 : -1;
            setActive((a) => (a + step + items.length) % items.length);
          } else if (e.key === "Home" && show) {
            e.preventDefault();
            setActive(0);
          } else if (e.key === "End" && show) {
            e.preventDefault();
            setActive(items.length - 1);
          } else if (e.key === "Enter" && show) {
            e.preventDefault();
            items[active]?.run();
          } else if (e.key === "Escape") {
            e.preventDefault();
            if (show) setOpen(false);
            else if (term) onTerm("");
            else inputRef.current?.blur();
          } else if (e.key === "Tab") setOpen(false);
        }}
      />
      <AnimatePresence initial={false}>
        {term ? (
          <motion.button
            key="clear"
            type="button"
            className="ac-search-clear"
            aria-label={tx("Clear search box")}
            initial={reduce ? false : { opacity: 0, scale: 0.6, rotate: -90 }}
            animate={{ opacity: 1, scale: 1, rotate: 0 }}
            exit={reduce ? { opacity: 0 } : { opacity: 0, scale: 0.6, rotate: 90 }}
            transition={{ type: "spring", stiffness: 520, damping: 30 }}
            onClick={() => {
              onTerm("");
              inputRef.current?.focus();
            }}
          >
            <Close size={14} strokeWidth={2.2} />
          </motion.button>
        ) : (
          <motion.kbd key="kbd" aria-hidden initial={false} animate={{ opacity: open ? 0 : 1 }}>
            {tx(shortcut)}
          </motion.kbd>
        )}
      </AnimatePresence>
      <AnimatePresence>
        {show && (
          <motion.div
            className="ac-command"
            initial={reduce ? { opacity: 0 } : { opacity: 0, y: -8, scale: 0.98, filter: "blur(6px)" }}
            animate={{ opacity: 1, y: 0, scale: 1, filter: "blur(0px)" }}
            exit={reduce ? { opacity: 0 } : { opacity: 0, y: -6, scale: 0.985, filter: "blur(4px)" }}
            transition={{ duration: 0.22, ease: [0.16, 1, 0.3, 1] }}
          >
            <div role="listbox" id={listId} aria-label={tx("Search suggestions")}>
              {Object.entries(groups).map(([group, list]) => (
                <div role="group" key={group} aria-label={tx(group)}>
                  <div className="ac-command-head" aria-hidden>
                    <span>{tx(group)}</span>
                    {group === "Recent searches" && (
                      <button type="button" tabIndex={-1} onPointerDown={(e) => e.preventDefault()} onClick={forget}>
                        {tx("Clear")}
                      </button>
                    )}
                  </div>
                  {list.map(({ item, index }) => (
                    <div
                      key={item.id}
                      id={listId + "-" + index}
                      role="option"
                      aria-selected={index === active}
                      className="ac-command-item"
                      onPointerMove={() => active !== index && setActive(index)}
                      onPointerDown={(e) => e.preventDefault()}
                      onClick={() => item.run()}
                    >
                      {index === active && (
                        <motion.span
                          layoutId={reduce ? undefined : listId + "-hl"}
                          className="ac-command-hl"
                          transition={{ type: "spring", stiffness: 600, damping: 42 }}
                        />
                      )}
                      {item.photo ? <img src={item.photo} alt="" /> : <i>{item.icon}</i>}
                      <span>
                        <b>{item.label}</b>
                        {item.hint && item.photo && <small>{item.hint}</small>}
                      </span>
                      {item.badge}
                      {item.hint && !item.photo && <em>{item.hint}</em>}
                      <ReturnKey size={15} className="ac-command-enter" aria-hidden />
                    </div>
                  ))}
                </div>
              ))}
            </div>
            <footer aria-hidden>
              <span>
                <kbd>↑</kbd>
                <kbd>↓</kbd> {tx("to move")}
              </span>
              <span>
                <kbd>↵</kbd> {tx("to open")}
              </span>
              <span>
                <kbd>esc</kbd> {tx("to close")}
              </span>
            </footer>
          </motion.div>
        )}
      </AnimatePresence>
    </div>
  );
}

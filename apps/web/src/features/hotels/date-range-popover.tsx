"use client";

import { useCopy } from "#copy";
import { useEffect, useLayoutEffect, useMemo, useRef, useState, type FocusEvent, type KeyboardEvent, type RefObject } from "react";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import { ChevronLeft, ChevronRight } from "@/components/icons";

const weekdays = ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"];
const shortDate = new Intl.DateTimeFormat("en-US", { month: "short", day: "numeric", timeZone: "UTC" });

const inputValueSetter = typeof window === "undefined"
  ? undefined
  : Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value")?.set;

function iso(date: Date) {
  return date.toISOString().slice(0, 10);
}

function parse(value: string) {
  return /^\d{4}-\d{2}-\d{2}$/.test(value) ? new Date(value + "T00:00:00Z") : null;
}

function addDays(value: string, days: number) {
  const date = parse(value)!;
  date.setUTCDate(date.getUTCDate() + days);
  return iso(date);
}

function monthStart(value: string) {
  return value.slice(0, 7) + "-01";
}

function addMonths(first: string, months: number) {
  const date = parse(first)!;
  date.setUTCMonth(date.getUTCMonth() + months);
  return iso(date);
}

function write(input: HTMLInputElement | null, value: string) {
  if (!input || input.value === value) return;
  inputValueSetter?.call(input, value);
  input.dispatchEvent(new Event("input", { bubbles: true }));
  input.dispatchEvent(new Event("change", { bubbles: true }));
}

function nights(start: string, end: string) {
  return Math.round((parse(end)!.getTime() - parse(start)!.getTime()) / 86_400_000);
}

function Month({ first, start, end, hover, today, focusDay, onPick, onHover }: {
  first: string; start: string; end: string; hover: string; today: string; focusDay: string;
  onPick: (day: string) => void; onHover: (day: string) => void;
}) {
  const tx=useCopy();
  const longDate = new Intl.DateTimeFormat(tx.locale, { weekday: "long", month: "long", day: "numeric", year: "numeric", timeZone: "UTC" });
  const monthName = new Intl.DateTimeFormat(tx.locale, { month: "long", year: "numeric", timeZone: "UTC" });
  const date = parse(first)!;
  const leading = date.getUTCDay();
  const days = new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth() + 1, 0)).getUTCDate();
  const rangeEnd = end || (start && hover > start ? hover : "");
  return <div className="cal-month">
    <p className="cal-title">{tx(monthName.format(date))}</p>
    <div className="cal-grid" role="grid" aria-label={tx(monthName.format(date))}>
      {weekdays.map((day) => <span key={day} className="cal-weekday" aria-hidden="true">{tx(day)}</span>)}
      {Array.from({ length: leading }, (_, index) => <span key={"pad" + index} />)}
      {Array.from({ length: days }, (_, index) => {
        const day = first.slice(0, 8) + String(index + 1).padStart(2, "0");
        const disabled = day < today;
        const isStart = day === start;
        const isEnd = day === rangeEnd;
        const inRange = !!start && !!rangeEnd && day > start && day < rangeEnd;
        return <button
          key={day}
          type="button"
          data-day={day}
          disabled={disabled}
          tabIndex={day === focusDay ? 0 : -1}
          aria-label={tx(longDate.format(parse(day)!))}
          aria-pressed={isStart || day === end}
          className="cal-day"
          data-start={isStart || undefined}
          data-end={isEnd || undefined}
          data-range={inRange || undefined}
          data-edge={(isStart && !!rangeEnd) || (isEnd && !!start) ? "" : undefined}
          data-today={day === today || undefined}
          onClick={() => onPick(day)}
          onMouseEnter={() => onHover(day)}
        ><span>{index + 1}</span></button>;
      })}
    </div>
  </div>;
}

export function DateRangePopover({ open, range, field, startRef, endRef, onClose, unit = { one: "night", many: "nights" } }: {
  open: boolean; range: boolean; field: "start" | "end";
  startRef: RefObject<HTMLInputElement | null>; endRef: RefObject<HTMLInputElement | null>;
  onClose: (refocus: boolean) => void;
  /** What one step of the range is called in the summary: nights for a stay, days for a rental. */
  unit?: { one: string; many: string };
}) {
  const tx=useCopy();
  const reduceMotion = useReducedMotion();
  const panel = useRef<HTMLDivElement>(null);
  const today = useMemo(() => iso(new Date(Date.UTC(new Date().getFullYear(), new Date().getMonth(), new Date().getDate()))), []);
  const [start, setStart] = useState("");
  const [end, setEnd] = useState("");
  const [hover, setHover] = useState("");
  const [view, setView] = useState(monthStart(today));
  const [focusDay, setFocusDay] = useState(today);
  const [direction, setDirection] = useState(0);
  // The day arrow keys step from, updated synchronously on every key press and every focus change. Key presses
  // sent back to back (a held key, or a test driver with no pause) can arrive before React renders or the
  // browser moves focus, so neither DOM focus nor rendered state is a safe starting point.
  const focused = useRef(today);
  // Set by an arrow key: after the render that shows the new day, focus moves to it (see the layout effect).
  const moveFocus = useRef(false);
  // The first month on screen, kept in step with `view` synchronously for the same reason.
  const shown = useRef(view);

  useLayoutEffect(() => {
    if (!moveFocus.current) return;
    moveFocus.current = false;
    // While the old months slide out they are still in the DOM: focus the day in the months now shown.
    panel.current?.querySelector<HTMLButtonElement>(`[data-months="${shown.current}"] [data-day="${focused.current}"]`)?.focus();
  });

  useEffect(() => {
    if (!open) return;
    moveFocus.current = false;
    const s = startRef.current?.value ?? "";
    const e = range ? endRef.current?.value ?? "" : "";
    setStart(s);
    setEnd(e);
    setHover("");
    const anchor = (field === "end" && e) || s || today;
    shown.current = monthStart(anchor);
    setView(shown.current);
    focused.current = anchor;
    setFocusDay(anchor);
  }, [open, range, field, startRef, endRef, today]);

  useEffect(() => {
    if (!open) return;
    function outside(event: PointerEvent) {
      const target = event.target as Node;
      if (panel.current?.contains(target) || startRef.current?.contains(target) || endRef.current?.contains(target)) return;
      onClose(false);
    }
    document.addEventListener("pointerdown", outside);
    return () => document.removeEventListener("pointerdown", outside);
  }, [open, onClose, startRef, endRef]);

  function show(first: string) {
    if (first === shown.current) return;
    setDirection(first < shown.current ? -1 : 1);
    shown.current = first;
    setView(first);
  }

  function shift(months: number) {
    show(addMonths(shown.current, months));
  }

  // Two months side by side, or one on a narrow screen (globals.css hides the second, and a hidden day
  // cannot take focus), so arrow keys must page by what is actually on screen.
  function monthsOnScreen() {
    const second = panel.current?.querySelector<HTMLElement>(".cal-months .cal-month + .cal-month");
    return second && window.getComputedStyle(second).display === "none" ? 1 : 2;
  }

  function pick(day: string) {
    focused.current = day;
    setFocusDay(day);
    if (!range) {
      write(startRef.current, day);
      setStart(day);
      onClose(true);
      return;
    }
    if (!start || end || day <= start) {
      setStart(day);
      setEnd("");
      write(startRef.current, day);
      write(endRef.current, "");
      return;
    }
    setEnd(day);
    write(endRef.current, day);
    window.setTimeout(() => onClose(true), reduceMotion ? 0 : 180);
  }

  function clear() {
    setStart("");
    setEnd("");
    write(startRef.current, "");
    if (range) write(endRef.current, "");
  }

  // Focus that lands on a day by pointer, Tab or a screen reader cursor becomes the day keys step from.
  function focusIn(event: FocusEvent<HTMLDivElement>) {
    const day = (event.target as HTMLElement).dataset.day;
    if (day) focused.current = day;
  }

  function keyDown(event: KeyboardEvent<HTMLDivElement>) {
    if (event.key === "Escape") { event.preventDefault(); onClose(true); return; }
    const moves: Record<string, number> = { ArrowLeft: -1, ArrowRight: 1, ArrowUp: -7, ArrowDown: 7 };
    const delta = moves[event.key];
    if (!delta || !(event.target as HTMLElement).dataset.day) return;
    event.preventDefault();
    // Exactly one step per press, from the synchronous ref, never from DOM focus or a pending render.
    const next = addDays(focused.current, delta);
    if (next < today) return;
    focused.current = next;
    moveFocus.current = true;
    setFocusDay(next);
    // Keep the day on screen: the month before or after, or the day's own month after a long held key.
    const first = shown.current;
    const visible = monthsOnScreen();
    if (next < first) show(monthStart(next));
    else if (next >= addMonths(first, visible)) show(addMonths(monthStart(next), 1 - visible));
  }

  const summary = range
    ? start && end ? `${shortDate.format(parse(start)!)} to ${shortDate.format(parse(end)!)} · ${nights(start, end)} ${nights(start, end) === 1 ? unit.one : unit.many}`
      : start ? `${shortDate.format(parse(start)!)} · now choose the end date` : "Choose the start date"
    : start ? shortDate.format(parse(start)!) : "Choose a date";

  return <AnimatePresence>
    {open && <motion.div
      ref={panel}
      className="date-popover"
      role="dialog"
      aria-label={tx(range ? "Choose dates" : "Choose a date")}
      initial={reduceMotion ? { opacity: 0 } : { opacity: 0, y: -8, scale: 0.98 }}
      animate={{ opacity: 1, y: 0, scale: 1 }}
      exit={reduceMotion ? { opacity: 0 } : { opacity: 0, y: -6, scale: 0.98 }}
      transition={{ type: "spring", duration: 0.28, bounce: 0 }}
      onKeyDown={keyDown}
      onFocus={focusIn}
      onMouseLeave={() => setHover("")}
    >
      <div className="date-popover-nav">
        <button type="button" aria-label={tx("Previous month")} onClick={() => shift(-1)} disabled={view <= monthStart(today)}><ChevronLeft size={18} aria-hidden /></button>
        <button type="button" aria-label={tx("Next month")} onClick={() => shift(1)}><ChevronRight size={18} aria-hidden /></button>
      </div>
      <AnimatePresence mode="popLayout" initial={false} custom={direction}>
        <motion.div
          key={view}
          className="cal-months"
          data-months={view}
          initial={reduceMotion ? { opacity: 0 } : { opacity: 0, x: direction * 24 }}
          animate={{ opacity: 1, x: 0 }}
          exit={reduceMotion ? { opacity: 0 } : { opacity: 0, x: direction * -24 }}
          transition={{ type: "spring", duration: 0.3, bounce: 0 }}
        >
          {[view, addMonths(view, 1)].map((first) => <Month key={first} first={first} start={start} end={end} hover={hover}
            today={today} focusDay={focusDay} onPick={pick} onHover={setHover} />)}
        </motion.div>
      </AnimatePresence>
      <div className="date-popover-foot">
        <p aria-live="polite">{tx(summary)}</p>
        <div>
          <button type="button" className="cal-clear" onClick={clear} disabled={!start}>{tx("Clear")}</button>
          <button type="button" className="cal-done" onClick={() => onClose(true)}>{tx("Done")}</button>
        </div>
      </div>
    </motion.div>}
  </AnimatePresence>;
}

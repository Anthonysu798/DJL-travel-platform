"use client";

import { useCopy } from "#copy";
import { useEffect, useId, useRef, useState, type KeyboardEvent } from "react";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import { ChevronDownIcon, Minus, Plus } from "@/components/icons";

/** One room holds up to six people, at least one of them an adult. */
const maxGuests = 6;

function clamp(value: number, min: number, max: number) {
  return Math.min(max, Math.max(min, Number.isFinite(value) ? Math.trunc(value) : min));
}

/**
 * Guests for a hotel search: adults and children counted apart in one room.
 * The search keeps `guests` as the total the API reads, and `children` so the split survives a reload.
 */
export function GuestsField({ id, defaultGuests, defaultChildren }: { id: string; defaultGuests: string; defaultChildren: string }) {
  const tx = useCopy();
  const panelId = useId();
  const reduceMotion = useReducedMotion();
  const wrapper = useRef<HTMLDivElement>(null);
  const trigger = useRef<HTMLButtonElement>(null);
  const [open, setOpen] = useState(false);
  const [party, setParty] = useState(() => {
    const total = clamp(Number(defaultGuests || 2), 1, maxGuests);
    const children = clamp(Number(defaultChildren || 0), 0, total - 1);
    return { adults: total - children, children };
  });
  const total = party.adults + party.children;

  useEffect(() => {
    if (!open) return;
    function outside(event: PointerEvent) {
      if (!wrapper.current?.contains(event.target as Node)) setOpen(false);
    }
    document.addEventListener("pointerdown", outside);
    return () => document.removeEventListener("pointerdown", outside);
  }, [open]);

  function close(refocus: boolean) {
    setOpen(false);
    if (refocus) trigger.current?.focus();
  }

  function keyDown(event: KeyboardEvent<HTMLDivElement>) {
    if (event.key === "Escape" && open) {
      event.preventDefault();
      close(true);
    }
  }

  const summary = [
    party.adults === 1 ? tx("1 adult") : tx.msg("{0} adults", String(party.adults)),
    party.children === 0 ? "" : party.children === 1 ? tx("1 child") : tx.msg("{0} children", String(party.children)),
  ].filter(Boolean).join(", ");

  const rows = [
    { key: "adults" as const, label: "Adults", hint: "Ages 18 or older", min: 1 },
    { key: "children" as const, label: "Children", hint: "Ages 0 to 17", min: 0 },
  ];

  return (
    <div ref={wrapper} className="guests-field group/native-select relative w-full min-w-0" data-slot="native-select-wrapper" data-open={open || undefined}
      onKeyDown={keyDown}
      onBlur={(event) => { if (open && !wrapper.current?.contains(event.relatedTarget as Node | null)) setOpen(false); }}>
      <button ref={trigger} id={id} type="button" data-slot="native-select" className="guests-trigger"
        aria-haspopup="dialog" aria-expanded={open} aria-controls={open ? panelId : undefined}
        onClick={() => setOpen((value) => !value)}>
        {summary}
      </button>
      <ChevronDownIcon
        className="pointer-events-none absolute top-1/2 right-3.5 size-4 -translate-y-1/2 text-secondary select-none transition-transform duration-200 group-data-[open]/native-select:rotate-180"
        aria-hidden="true"
        data-slot="native-select-icon"
      />
      <input type="hidden" name="guests" value={total} />
      <input type="hidden" name="children" value={party.children ? party.children : ""} />
      <AnimatePresence>
        {open && <motion.div
          key="guests"
          id={panelId}
          role="dialog"
          aria-label={tx("Guests")}
          data-slot="select-menu"
          data-stepper=""
          className="guests-panel"
          {...(reduceMotion
            ? { initial: { opacity: 0 }, animate: { opacity: 1 }, exit: { opacity: 0 } }
            : { initial: { opacity: 0, y: -6, scale: 0.97 }, animate: { opacity: 1, y: 0, scale: 1 }, exit: { opacity: 0, y: -4, scale: 0.98 } })}
          transition={{ type: "spring", duration: 0.24, bounce: 0 }}
        >
          {rows.map((row) => {
            const value = party[row.key];
            const room = maxGuests - total;
            const label = tx(row.label);
            return <div key={row.key} className="select-stepper" role="group" aria-label={label}>
              <div>
                <p className="select-stepper-label">{label}</p>
                <p className="select-stepper-hint">{tx(row.hint)}</p>
              </div>
              <div className="select-stepper-controls">
                <button type="button" aria-label={tx.msg("Fewer {0}", label.toLowerCase())} disabled={value <= row.min}
                  onClick={() => setParty((current) => ({ ...current, [row.key]: current[row.key] - 1 }))}><Minus size={16} aria-hidden /></button>
                <motion.output key={value} initial={reduceMotion ? false : { opacity: 0, y: 6 }} animate={{ opacity: 1, y: 0 }} aria-live="polite">{value}</motion.output>
                <button type="button" aria-label={tx.msg("More {0}", label.toLowerCase())} disabled={room <= 0}
                  onClick={() => setParty((current) => ({ ...current, [row.key]: current[row.key] + 1 }))}><Plus size={16} aria-hidden /></button>
              </div>
            </div>;
          })}
          <div className="select-stepper-foot">
            <p className="guests-note">{tx("One room, up to 6 guests")}</p>
            <button type="button" onClick={() => close(true)}>{tx("Done")}</button>
          </div>
        </motion.div>}
      </AnimatePresence>
    </div>
  );
}

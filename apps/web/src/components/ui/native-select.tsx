"use client";

import { useCopy } from "#copy";
import * as React from "react";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import { Check, ChevronDownIcon, Minus, Plus } from "@/components/icons";
import { cn } from "./utils";

type Option = { value: string; label: string; disabled: boolean };
type Stepper = { label: string; hint?: string };

const valueSetter = typeof window === "undefined"
  ? undefined
  : Object.getOwnPropertyDescriptor(HTMLSelectElement.prototype, "value")?.set;

function readOptions(select: HTMLSelectElement): Option[] {
  return Array.from(select.options).map((option) => ({ value: option.value, label: option.textContent ?? option.value, disabled: option.disabled }));
}

/**
 * A native <select> enhanced with a custom menu on fine pointers.
 * The select stays the source of truth: forms, labels, tests and assistive tech keep using it,
 * and touch devices keep the platform picker.
 */
function NativeSelect({
  className,
  size = "default",
  stepper,
  onMouseDown,
  onKeyDown,
  onBlur,
  ...props
}: Omit<React.ComponentProps<"select">, "size"> & { size?: "sm" | "default"; stepper?: Stepper }) {
  const tx=useCopy();
  const selectRef = React.useRef<HTMLSelectElement>(null);
  const menuId = React.useId();
  const reduceMotion = useReducedMotion();
  const [enhanced, setEnhanced] = React.useState(false);
  const [open, setOpen] = React.useState(false);
  const [options, setOptions] = React.useState<Option[]>([]);
  const [current, setCurrent] = React.useState("");
  const [active, setActive] = React.useState(0);

  React.useEffect(() => {
    const query = window.matchMedia("(pointer: fine)");
    const update = () => setEnhanced(query.matches);
    update();
    query.addEventListener("change", update);
    return () => query.removeEventListener("change", update);
  }, []);

  const openMenu = React.useCallback(() => {
    const select = selectRef.current;
    if (!select || select.disabled) return;
    const list = readOptions(select);
    setOptions(list);
    setCurrent(select.value);
    setActive(Math.max(0, list.findIndex((option) => option.value === select.value)));
    setOpen(true);
  }, []);

  const choose = React.useCallback((value: string, close = true) => {
    const select = selectRef.current;
    if (!select) return;
    if (select.value !== value) {
      valueSetter?.call(select, value);
      select.dispatchEvent(new Event("input", { bubbles: true }));
      select.dispatchEvent(new Event("change", { bubbles: true }));
    }
    setCurrent(value);
    if (close) setOpen(false);
  }, []);

  React.useEffect(() => {
    if (!open) return;
    function outside(event: PointerEvent) {
      const wrapper = selectRef.current?.parentElement;
      if (wrapper && !wrapper.contains(event.target as Node)) setOpen(false);
    }
    document.addEventListener("pointerdown", outside);
    return () => document.removeEventListener("pointerdown", outside);
  }, [open]);

  const step = (delta: number) => {
    const index = options.findIndex((option) => option.value === current);
    const next = options[index + delta];
    if (next && !next.disabled) choose(next.value, false);
  };

  function keyDown(event: React.KeyboardEvent<HTMLSelectElement>) {
    onKeyDown?.(event);
    if (!enhanced || event.defaultPrevented) return;
    const key = event.key;
    if (!open) {
      if (["ArrowDown", "ArrowUp", "Enter", " "].includes(key)) { event.preventDefault(); openMenu(); }
      return;
    }
    if (key === "Escape" || key === "Tab") { if (key === "Escape") event.preventDefault(); setOpen(false); return; }
    event.preventDefault();
    if (stepper) {
      if (key === "ArrowUp" || key === "ArrowRight" || key === "+") step(1);
      if (key === "ArrowDown" || key === "ArrowLeft" || key === "-") step(-1);
      if (key === "Enter" || key === " ") setOpen(false);
      return;
    }
    if (key === "ArrowDown") setActive((index) => Math.min(options.length - 1, index + 1));
    if (key === "ArrowUp") setActive((index) => Math.max(0, index - 1));
    if (key === "Home") setActive(0);
    if (key === "End") setActive(options.length - 1);
    if ((key === "Enter" || key === " ") && options[active] && !options[active].disabled) choose(options[active].value);
  }

  const currentIndex = options.findIndex((option) => option.value === current);
  const currentLabel = options[currentIndex]?.label ?? current;
  const motionProps = reduceMotion
    ? { initial: { opacity: 0 }, animate: { opacity: 1 }, exit: { opacity: 0 } }
    : { initial: { opacity: 0, y: -6, scale: 0.97 }, animate: { opacity: 1, y: 0, scale: 1 }, exit: { opacity: 0, y: -4, scale: 0.98 } };

  return (
    <div className="group/native-select relative w-full min-w-0" data-slot="native-select-wrapper" data-open={open || undefined}>
      <select
        ref={selectRef}
        data-slot="native-select"
        data-size={size}
        aria-expanded={enhanced ? open : undefined}
        aria-controls={enhanced && open ? menuId : undefined}
        aria-activedescendant={enhanced && open && !stepper ? `${menuId}-${active}` : undefined}
        className={cn(
          "min-h-11 w-full min-w-0 appearance-none rounded-md border border-input bg-surface px-3 py-2 pr-9 text-sm shadow-xs transition-[color,box-shadow] outline-none selection:bg-primary selection:text-primary-foreground placeholder:text-muted-foreground disabled:pointer-events-none disabled:cursor-not-allowed data-[size=sm]:h-8 data-[size=sm]:py-1",
          "focus-visible:border-ring focus-visible:ring-[3px] focus-visible:ring-ring/50",
          "aria-invalid:border-destructive aria-invalid:ring-destructive/20",
          enhanced && "cursor-pointer",
          className
        )}
        onMouseDown={(event) => {
          onMouseDown?.(event);
          if (!enhanced || event.button !== 0 || event.defaultPrevented) return;
          event.preventDefault();
          event.currentTarget.focus();
          if (open) setOpen(false); else openMenu();
        }}
        onKeyDown={keyDown}
        onBlur={(event) => { onBlur?.(event); setOpen(false); }}
        {...props}
      />
      <ChevronDownIcon
        className="pointer-events-none absolute top-1/2 right-3.5 size-4 -translate-y-1/2 text-secondary select-none transition-transform duration-200 group-data-[open]/native-select:rotate-180"
        aria-hidden="true"
        data-slot="native-select-icon"
      />
      <AnimatePresence>
        {open && <motion.div
          key="menu"
          id={menuId}
          data-slot="select-menu"
          data-stepper={stepper ? "" : undefined}
          role={stepper ? "group" : "listbox"}
          aria-label={tx(stepper?.label)}
          {...motionProps}
          transition={{ type: "spring", duration: 0.24, bounce: 0 }}
          onMouseDown={(event) => event.preventDefault()}
        >
          {stepper ? <>
            <div className="select-stepper">
              <div>
                <p className="select-stepper-label">{tx(stepper.label)}</p>
                {stepper.hint && <p className="select-stepper-hint">{tx(stepper.hint)}</p>}
              </div>
              <div className="select-stepper-controls">
                <button type="button" tabIndex={-1} aria-label={tx.msg("Fewer {0}",stepper.label.toLowerCase())} disabled={currentIndex <= 0} onClick={() => step(-1)}><Minus size={16} aria-hidden /></button>
                <motion.output key={current} initial={reduceMotion ? false : { opacity: 0, y: 6 }} animate={{ opacity: 1, y: 0 }} aria-live="polite">{tx(currentLabel)}</motion.output>
                <button type="button" tabIndex={-1} aria-label={tx.msg("More {0}",stepper.label.toLowerCase())} disabled={currentIndex >= options.length - 1} onClick={() => step(1)}><Plus size={16} aria-hidden /></button>
              </div>
            </div>
            <div className="select-stepper-foot">
              <button type="button" tabIndex={-1} onClick={() => setOpen(false)}>{tx("Done")}</button>
            </div>
          </> : options.map((option, index) => (
            <div
              key={option.value + index}
              id={`${menuId}-${index}`}
              role="option"
              aria-selected={option.value === current}
              aria-disabled={option.disabled || undefined}
              data-active={index === active || undefined}
              data-slot="select-option"
              onMouseEnter={() => setActive(index)}
              onClick={() => !option.disabled && choose(option.value)}
            >
              <span>{tx(option.label)}</span>
              {option.value === current && <Check size={16} aria-hidden />}
            </div>
          ))}
        </motion.div>}
      </AnimatePresence>
    </div>
  );
}

function NativeSelectOption({ ...props }: React.ComponentProps<"option">) {
  return <option data-slot="native-select-option" className="bg-surface text-foreground" {...props} />;
}

function NativeSelectOptGroup({ className, ...props }: React.ComponentProps<"optgroup">) {
  return <optgroup data-slot="native-select-optgroup" className={cn(className)} {...props} />;
}

export { NativeSelect, NativeSelectOptGroup, NativeSelectOption };

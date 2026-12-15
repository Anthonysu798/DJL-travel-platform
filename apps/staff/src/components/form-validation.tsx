"use client";

// Staff console form validation. Controls keep their native constraints
// (required, minLength, maxLength, pattern) as the single source of truth, and
// each form sets noValidate so the browser never shows its own bubble. On
// submit, useFieldErrors reads those constraints, shows a red message under
// each field that fails and moves focus to the first one. Field components
// pass their own wording through validation.control(id, messages).
import { useCopy } from "#copy";
import { createContext, useCallback, useContext, useEffect, useRef, useState, type FormEvent, type ReactNode } from "react";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import { AlertCircle } from "@/components/icons";

type Errors = Record<string, string>;
type Control = HTMLInputElement | HTMLSelectElement | HTMLTextAreaElement | HTMLButtonElement;
export type FieldMessages = { missing?: string; short?: string; format?: string };

const ErrorsContext = createContext<Errors>({});

function isCheckbox(element: Element): element is HTMLButtonElement {
  return element instanceof HTMLButtonElement && element.getAttribute("role") === "checkbox";
}

function checkable(element: Element): element is Control {
  if (!element.id || element.getAttribute("aria-hidden") === "true") return false;
  if (isCheckbox(element)) return !element.disabled;
  if (element instanceof HTMLInputElement) return !element.disabled && element.type !== "hidden";
  return (element instanceof HTMLSelectElement || element instanceof HTMLTextAreaElement) && !element.disabled;
}

function problem(control: Control): string | undefined {
  const messages = control.dataset;
  if (isCheckbox(control)) {
    const missing = control.getAttribute("aria-required") === "true" && control.getAttribute("aria-checked") !== "true";
    return missing ? messages.missing ?? "Tick this box to continue." : undefined;
  }
  const value = control.value.trim();
  if (control.required && !value) {
    return messages.missing ?? (control instanceof HTMLSelectElement ? "Choose an option." : "Fill in this field.");
  }
  if (!value || control instanceof HTMLSelectElement) return undefined;
  if (control.minLength > 0 && value.length < control.minLength) {
    return messages.short ?? `Use at least ${control.minLength} characters.`;
  }
  if (control.maxLength > 0 && control.value.length > control.maxLength) {
    return `Keep this to ${control.maxLength} characters or fewer.`;
  }
  if (control instanceof HTMLInputElement && control.pattern && !new RegExp(`^(?:${control.pattern})$`, "u").test(value)) {
    return messages.format ?? "Check the format of this value.";
  }
  return undefined;
}

export function useFieldErrors() {
  const [errors, setErrors] = useState<Errors>({});
  const focusNext = useRef<Control | undefined>(undefined);
  const latest = useRef(errors);

  useEffect(() => {
    latest.current = errors;
    focusNext.current?.focus();
    focusNext.current = undefined;
  }, [errors]);

  const validate = useCallback((form: HTMLFormElement) => {
    const next: Errors = {};
    let first: Control | undefined;
    for (const element of Array.from(form.elements)) {
      if (!checkable(element) || next[element.id]) continue;
      const message = problem(element);
      if (!message) continue;
      next[element.id] = message;
      first ??= element;
    }
    focusNext.current = first;
    setErrors(next);
    return !first;
  }, []);

  // Re-checks only the fields already showing a message, so a message clears
  // or updates as the person fixes it without new ones appearing mid-typing.
  // It waits a frame so a Radix checkbox has updated aria-checked first.
  const recheck = useCallback((event: FormEvent<HTMLFormElement>) => {
    const form = event.currentTarget;
    if (!Object.keys(latest.current).length) return;
    requestAnimationFrame(() => setErrors((current) => {
      const next: Errors = {};
      for (const id of Object.keys(current)) {
        const element = form.querySelector(`#${CSS.escape(id)}`);
        const message = element && checkable(element) ? problem(element) : undefined;
        if (message) next[id] = message;
      }
      const same = Object.keys(next).length === Object.keys(current).length
        && Object.entries(next).every(([id, message]) => current[id] === message);
      return same ? current : next;
    }));
  }, []);

  const clear = useCallback(() => setErrors({}), []);

  return { errors, validate, recheck, clear };
}

export function ValidationScope({ errors, children }: { errors: Errors; children: ReactNode }) {
  return <ErrorsContext.Provider value={errors}>{children}</ErrorsContext.Provider>;
}

export function useValidation() {
  const errors = useContext(ErrorsContext);
  return {
    invalid: (id: string) => (errors[id] ? true : undefined),
    control: (id: string, messages: FieldMessages = {}) => ({
      id,
      "aria-invalid": errors[id] ? true : undefined,
      "aria-describedby": errors[id] ? `${id}-error` : undefined,
      "data-missing": messages.missing,
      "data-short": messages.short,
      "data-format": messages.format,
    }),
  };
}

export function FieldMessage({ id }: { id: string }) {
  const tx=useCopy();
  const message = useContext(ErrorsContext)[id];
  const reduce = useReducedMotion();
  return <AnimatePresence initial={false}>
    {message && <motion.p
      key="error"
      id={`${id}-error`}
      className="field-message"
      role="alert"
      initial={{ opacity: 0, y: reduce ? 0 : -4, filter: reduce ? "blur(0px)" : "blur(2px)" }}
      animate={{ opacity: 1, y: 0, filter: "blur(0px)" }}
      exit={{ opacity: 0, y: reduce ? 0 : -2, transition: { duration: 0.12, ease: "easeOut" } }}
      transition={{ type: "spring", duration: 0.3, bounce: 0 }}
    >
      <AlertCircle aria-hidden size={15} strokeWidth={2} />
      <span>{tx(message)}</span>
    </motion.p>}
  </AnimatePresence>;
}

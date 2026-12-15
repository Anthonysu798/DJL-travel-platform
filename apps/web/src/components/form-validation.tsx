"use client";

// Traveler-site form validation. Forms keep their native constraints (required, type="email",
// maxLength) so `validity` stays the single source of truth, but set noValidate so the browser
// never shows its own bubble. Errors appear under the field in red, the first invalid field takes
// focus, and an error clears as soon as the value becomes valid.
import { useCopy } from "#copy";
import { useCallback, useEffect, useRef, useState, type FormEvent } from "react";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import { AlertCircle } from "@/components/icons";
import { fieldMessages } from "@/lib/field-messages";

type Control = HTMLInputElement | HTMLSelectElement | HTMLTextAreaElement;

export type FieldRule = {
  missing?: string;
  email?: string;
  tooLong?: string;
  check?: (value: string) => string | undefined;
};
export type FieldRules = Record<string, FieldRule>;

function isControl(element: Element | EventTarget | null): element is Control {
  return element instanceof HTMLInputElement || element instanceof HTMLSelectElement || element instanceof HTMLTextAreaElement;
}

// Whitespace is not an answer: a required text field holding only spaces counts as empty, as it does on the server.
function blankText(control: Control) {
  const textual = control instanceof HTMLTextAreaElement || (control instanceof HTMLInputElement && !["checkbox", "radio", "file"].includes(control.type));
  return textual && control.required && control.value.length > 0 && !control.value.trim();
}

function problem(control: Control, rule: FieldRule = {}) {
  const { validity } = control;
  if (validity.valueMissing || blankText(control)) return rule.missing ?? "Fill in this field.";
  if (validity.typeMismatch) return rule.email ?? fieldMessages.emailShape;
  if (validity.tooLong) return rule.tooLong ?? `Use ${"maxLength" in control ? control.maxLength : ""} characters or fewer.`;
  if (validity.badInput) return "Check this value.";
  if (!validity.valid) return "Check this field.";
  return control.value ? rule.check?.(control.value) : undefined;
}

export function useFieldErrors(rules: FieldRules) {
  const [errors, setErrors] = useState<Record<string, string>>({});
  const rulesRef = useRef(rules);
  const focusNext = useRef<Control | undefined>(undefined);
  useEffect(() => { rulesRef.current = rules; });
  // Focus after the message renders, so assistive tech reads it with the field.
  useEffect(() => { focusNext.current?.focus(); focusNext.current = undefined; }, [errors]);

  /** Checks every named control; shows each problem and focuses the first. Returns true when the form is valid. */
  const validate = useCallback((form: HTMLFormElement) => {
    const next: Record<string, string> = {};
    let first: Control | undefined;
    for (const control of Array.from(form.elements)) {
      if (!isControl(control) || !control.name || control.disabled || control.type === "hidden" || next[control.name]) continue;
      const message = problem(control, rulesRef.current[control.name]);
      if (message) { next[control.name] = message; first ??= control; }
    }
    focusNext.current = first;
    setErrors(next);
    return !first;
  }, []);

  /** Form-level onInput/onChange: re-checks a field that is already showing an error. */
  const recheck = useCallback((event: FormEvent<HTMLFormElement>) => {
    const control = event.target;
    if (!isControl(control) || !control.name) return;
    setErrors((current) => {
      if (!(control.name in current)) return current;
      const message = problem(control, rulesRef.current[control.name]);
      if (message === current[control.name]) return current;
      const next = { ...current };
      if (message) next[control.name] = message; else delete next[control.name];
      return next;
    });
  }, []);

  return { errors, setErrors, validate, recheck };
}

/** Props for a control: marks it invalid and points it at its message, keeping any hint it already has. */
export function invalidProps(id: string, error?: string, hint?: string) {
  return {
    "aria-invalid": error ? true as const : undefined,
    "aria-describedby": [hint, error ? `${id}-error` : undefined].filter(Boolean).join(" ") || undefined,
  };
}

export function FieldError({ id, message }: { id: string; message?: string }) {
  const tx=useCopy();
  const reduce = useReducedMotion();
  return <AnimatePresence initial={false}>
    {message && <motion.p key="error" id={`${id}-error`} className="field-error" role="alert"
      initial={reduce ? { opacity: 0 } : { opacity: 0, y: -4, filter: "blur(2px)" }}
      animate={{ opacity: 1, y: 0, filter: "blur(0px)" }}
      exit={{ opacity: 0, y: reduce ? 0 : -2, transition: { duration: 0.12, ease: "easeOut" } }}
      transition={{ type: "spring", duration: 0.3, bounce: 0 }}>
      <AlertCircle size={16} strokeWidth={2} aria-hidden /><span>{tx(message)}</span>
    </motion.p>}
  </AnimatePresence>;
}

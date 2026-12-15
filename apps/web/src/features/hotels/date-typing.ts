import type { FocusEvent, KeyboardEvent } from "react";

// The search bar shows an "Add date" hint over an empty native date field while the calendar is open. The
// browser still draws its yyyy-mm-dd mask (with the focused segment highlighted) under it, so that mask is
// hidden until the traveler types into the field; from the first edit key on, the native segments show
// again and keyboard entry works as usual (globals.css, .date-control rules with [data-typing]).

/** Keys that edit a segment of a native date field: digits, Backspace/Delete and ArrowUp/Down without Alt. */
export function editsDate(event: Pick<KeyboardEvent, "key" | "altKey" | "ctrlKey" | "metaKey">) {
  if (event.ctrlKey || event.metaKey) return false;
  if (/^\d$/.test(event.key) || event.key === "Backspace" || event.key === "Delete") return true;
  return (event.key === "ArrowUp" || event.key === "ArrowDown") && !event.altKey;
}

/** Call from the date input's keydown: marks the field as being typed into. */
export function noteDateTyping(event: KeyboardEvent<HTMLInputElement>) {
  if (editsDate(event)) event.currentTarget.dataset.typing = "";
}

/** Call from the date input's blur: the hint may show again if the field is still empty. */
export function endDateTyping(event: FocusEvent<HTMLInputElement>) {
  delete event.currentTarget.dataset.typing;
}

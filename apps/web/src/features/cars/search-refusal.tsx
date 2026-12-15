"use client";

// Carries a server refusal of a car search (GET /v1/cars answered 4xx with Error.error.field) from the
// results area, which streams in later, to the search bar above it, so the named input turns red with the
// server's message, like the form's own validation. A refusal belongs to one search string: the form for
// any other search never shows it, and it is withdrawn when the results area for that search unmounts.
import { useEffect, useSyncExternalStore } from "react";
import type { SearchProblem } from "@/features/hotels/search-validation";

type Refusal = { search: string; problem: SearchProblem };

let current: Refusal | null = null;
const listeners = new Set<() => void>();

function publish(next: Refusal | null) {
  current = next;
  listeners.forEach((listener) => listener());
}

function subscribe(listener: () => void) {
  listeners.add(listener);
  return () => { listeners.delete(listener); };
}

/** The refusal for this exact search, if the results area reported one. */
export function useSearchRefusal(search: string): SearchProblem | null {
  return useSyncExternalStore(subscribe, () => current?.search === search ? current.problem : null, () => null);
}

/** Rendered by the results area: reports the refusal while it is on screen. */
export function SearchRefusal({ search, problem }: { search: string; problem: SearchProblem }) {
  const { message } = problem;
  const fields = problem.fields.join(",");
  useEffect(() => {
    const refusal = { search, problem: { message, fields: fields.split(",") } };
    publish(refusal);
    return () => { if (current === refusal) publish(null); };
  }, [search, message, fields]);
  return null;
}

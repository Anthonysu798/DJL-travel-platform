"use client";

import { useEffect, useRef } from "react";
import { travelerGeneration } from "./browser-session";

/** Scope a mounted, owner-keyed form to the session that opened it. */
export function useActiveTraveler() {
  const owner = useRef<number | null>(travelerGeneration());
  useEffect(() => {
    owner.current = travelerGeneration();
    return () => { owner.current = null; };
  }, []);
  return () => owner.current === travelerGeneration();
}

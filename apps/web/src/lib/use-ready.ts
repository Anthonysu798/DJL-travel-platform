"use client";

import { useEffect, useState } from "react";

/** Server-rendered actions need their client handlers before accepting input. */
export function useReady() {
  const [ready, setReady] = useState(false);
  useEffect(() => setReady(true), []);
  return ready;
}

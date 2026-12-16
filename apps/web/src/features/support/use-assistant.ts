"use client";
import { useCallback, useRef, useState } from "react";
import { client, ApiError } from "@/lib/http";

export type Turn = {
  id: string;
  role: "user" | "assistant";
  text: string;
  topic?: string;
  suggestCase?: boolean;
  error?: boolean;
  fresh?: boolean;
};

const maxTurns = 20;
let sequence = 0;
const nextId = () => "t" + ++sequence;

// One conversation shared by the inline desk and the floating launcher. Answers come from the server's assistant
// port (help topics plus the traveler's own booking summary); the browser never holds a provider key.
export function useAssistant() {
  const [turns, setTurns] = useState<Turn[]>([]);
  const [busy, setBusy] = useState(false);
  const live = useRef<Turn[]>([]);
  live.current = turns;

  const ask = useCallback(async (raw: string) => {
    const text = raw.trim().slice(0, 2000);
    if (!text || busy) return;
    const history = [...live.current.filter((t) => !t.error), { id: nextId(), role: "user" as const, text }];
    setTurns(history.map((t) => ({ ...t, fresh: false })));
    setBusy(true);
    let window = history.slice(-maxTurns);
    while (window[0]?.role === "assistant") window = window.slice(1);
    try {
      const reply = await client.supportAssistant({ messages: window.map(({ role, text }) => ({ role, text })) });
      setTurns((current) => [
        ...current,
        { id: nextId(), role: "assistant", text: reply.text, topic: reply.topic, suggestCase: reply.suggestCase, fresh: true },
      ]);
    } catch (error) {
      const message =
        error instanceof ApiError && error.status === 429
          ? "You have asked a lot of questions in a short time. Try again in a few minutes, or open a case."
          : error instanceof ApiError && error.status === 401
            ? "Your session ended. Sign in again to keep chatting."
            : "The assistant is unavailable right now. Try again, or open a case and a person will reply.";
      setTurns((current) => [...current, { id: nextId(), role: "assistant", text: message, error: true, suggestCase: true, fresh: true }]);
    } finally {
      setBusy(false);
    }
  }, [busy]);

  const reset = useCallback(() => setTurns([]), []);
  return { turns, busy, ask, reset };
}

export type Assistant = ReturnType<typeof useAssistant>;

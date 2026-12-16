"use client";
import { useCopy } from "#copy";
import { useEffect, useId, useRef, useState, type CSSProperties } from "react";
import Link from "next/link";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import {
  ArrowRight,
  ArrowUpRight,
  Car,
  CaseFolder,
  Clock,
  CreditCard,
  Plane,
  ReceiptText,
  Send,
  CalendarX,
  RefreshCw,
} from "@/components/icons";
import type { Assistant, Turn } from "./use-assistant";

export const starters = [
  { topic: "refund", label: "Where is my refund?", icon: CreditCard },
  { topic: "cancellation", label: "How do I cancel a booking?", icon: CalendarX },
  { topic: "pending", label: "Why is my booking pending?", icon: Clock },
  { topic: "receipt", label: "Find my receipt", icon: ReceiptText },
  { topic: "checkIn", label: "When can I check in?", icon: Plane },
  { topic: "carReturn", label: "Returning a rental car", icon: Car },
] as const;

/** The assistant's face: an ink disc with the lemon spark, breathing while it is online or thinking. */
export function AssistantAvatar({ size = 40, thinking = false }: { size?: number; thinking?: boolean }) {
  return (
    <span className="sd-avatar" data-thinking={thinking || undefined} style={{ "--s": size + "px" } as CSSProperties} aria-hidden>
      <svg viewBox="0 0 40 40" width={size} height={size}>
        <circle cx="20" cy="20" r="20" fill="currentColor" />
        <path d="M20 9.5c.9 5.2 3.4 7.8 8.6 8.7-5.2.9-7.7 3.5-8.6 8.7-.9-5.2-3.4-7.8-8.6-8.7 5.2-.9 7.7-3.5 8.6-8.7Z" className="sd-avatar-spark" />
        <circle cx="28.5" cy="27.5" r="2.2" className="sd-avatar-spark" />
      </svg>
    </span>
  );
}

/** Words of a fresh answer settle in one after another; a re-render or reduced motion shows the whole text. */
function Reveal({ text, fresh }: { text: string; fresh?: boolean }) {
  const reduce = useReducedMotion();
  if (!fresh || reduce) return <>{text}</>;
  return (
    <>
      {text.split(/(\s+)/).map((part, i) =>
        /\s+/.test(part) ? part : (
          <span key={i} className="sd-word" style={{ "--w": Math.min(i, 120) } as CSSProperties}>
            {part}
          </span>
        ),
      )}
    </>
  );
}

function Bubble({ turn, onCase, name }: { turn: Turn; onCase?: (turn: Turn) => void; name: string }) {
  const tx = useCopy();
  const reduce = useReducedMotion();
  const mine = turn.role === "user";
  return (
    <motion.div
      className="sd-turn"
      data-role={turn.role}
      data-error={turn.error || undefined}
      initial={reduce ? false : { opacity: 0, y: 10, scale: 0.98 }}
      animate={{ opacity: 1, y: 0, scale: 1 }}
      transition={{ duration: 0.35, ease: [0.16, 1, 0.3, 1] }}
    >
      {!mine && <AssistantAvatar size={30} />}
      <div>
        <span className="sr-only">{mine ? name + ":" : tx("Assistant:")}</span>
        <p>{mine ? turn.text : <Reveal text={tx(turn.text)} fresh={turn.fresh} />}</p>
        {!mine && turn.suggestCase && onCase && (
          <div className="sd-turn-actions">
            <button type="button" onClick={() => onCase(turn)}>
              <CaseFolder size={16} aria-hidden />
              {tx("Open a case about this")}
            </button>
            <Link href="/trips">
              {tx("Open my trips")} <ArrowUpRight size={15} aria-hidden />
            </Link>
          </div>
        )}
      </div>
    </motion.div>
  );
}

export function AssistantChat({
  assistant,
  name,
  signedIn,
  onCase,
  compact = false,
  autoFocus = false,
}: {
  assistant: Assistant;
  name: string;
  signedIn: boolean;
  onCase: (question: string, topic?: string) => void;
  compact?: boolean;
  autoFocus?: boolean;
}) {
  const tx = useCopy();
  const reduce = useReducedMotion();
  const inputId = useId();
  const [draft, setDraft] = useState("");
  const log = useRef<HTMLDivElement>(null);
  const field = useRef<HTMLTextAreaElement>(null);
  const { turns, busy, ask, reset } = assistant;
  const first = name.split(" ")[0] || name;

  useEffect(() => {
    const box = log.current;
    if (box) box.scrollTo({ top: box.scrollHeight, behavior: reduce ? "auto" : "smooth" });
  }, [turns.length, busy, reduce]);
  useEffect(() => {
    if (autoFocus) field.current?.focus();
  }, [autoFocus]);
  useEffect(() => {
    const el = field.current;
    if (!el) return;
    el.style.height = "auto";
    el.style.height = Math.min(el.scrollHeight, 168) + "px";
  }, [draft]);

  function send(text = draft) {
    if (!text.trim() || busy) return;
    setDraft("");
    void ask(text);
  }
  function caseFor(turn: Turn) {
    const index = turns.indexOf(turn);
    const question = [...turns.slice(0, index)].reverse().find((t) => t.role === "user")?.text ?? "";
    onCase(question, turn.topic);
  }

  if (!signedIn) {
    return (
      <div className="sd-chat" data-compact={compact || undefined}>
        <div className="sd-locked">
          <AssistantAvatar size={56} />
          <h3>{tx("Sign in to chat about your trips")}</h3>
          <p>{tx("The assistant reads your own bookings to answer, and cases stay with your account.")}</p>
          <Link className="sd-cta" href="/account?next=/support">
            {tx("Sign in")} <ArrowRight size={17} aria-hidden />
          </Link>
        </div>
      </div>
    );
  }

  return (
    <div className="sd-chat" data-compact={compact || undefined}>
      <div className="sd-log" ref={log} role="log" aria-live="polite" aria-label={tx("Conversation with the assistant")}>
        {turns.length === 0 ? (
          <div className="sd-hello">
            <AssistantAvatar size={compact ? 44 : 56} />
            <h3>{tx.msg("Hi {0}, what can we help with?", first)}</h3>
            <p>{tx("Ask about a booking, a refund or a cancellation. Answers come from your trips and our help guide.")}</p>
            <div className="sd-starters">
              {starters.map(({ topic, label, icon: Icon }, i) => (
                <motion.button
                  key={topic}
                  type="button"
                  onClick={() => send(tx(label))}
                  initial={reduce ? false : { opacity: 0, y: 8 }}
                  animate={{ opacity: 1, y: 0 }}
                  transition={{ delay: 0.05 * i + 0.1, duration: 0.4, ease: [0.16, 1, 0.3, 1] }}
                >
                  <Icon size={17} aria-hidden />
                  {tx(label)}
                </motion.button>
              ))}
            </div>
          </div>
        ) : (
          turns.map((turn) => <Bubble key={turn.id} turn={turn} name={name} onCase={caseFor} />)
        )}
        <AnimatePresence>
          {busy && (
            <motion.div
              className="sd-turn sd-typing"
              data-role="assistant"
              initial={reduce ? false : { opacity: 0, y: 6 }}
              animate={{ opacity: 1, y: 0 }}
              exit={{ opacity: 0 }}
            >
              <AssistantAvatar size={30} thinking />
              <div>
                <p aria-label={tx("The assistant is writing")}>
                  <i />
                  <i />
                  <i />
                </p>
              </div>
            </motion.div>
          )}
        </AnimatePresence>
      </div>
      <form
        className="sd-composer"
        onSubmit={(e) => {
          e.preventDefault();
          send();
        }}
      >
        <label htmlFor={inputId} className="sr-only">
          {tx("Message the assistant")}
        </label>
        <textarea
          id={inputId}
          ref={field}
          rows={1}
          maxLength={2000}
          value={draft}
          placeholder={tx("Ask about a trip, refund or cancellation…")}
          onChange={(e) => setDraft(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === "Enter" && !e.shiftKey && !e.nativeEvent.isComposing) {
              e.preventDefault();
              send();
            }
          }}
        />
        <div className="sd-composer-bar">
          <span aria-hidden>{tx("Enter to send · Shift + Enter for a new line")}</span>
          {turns.length > 0 && (
            <button type="button" className="sd-ghost" onClick={reset} disabled={busy}>
              <RefreshCw size={15} aria-hidden />
              {tx("New chat")}
            </button>
          )}
          <button type="submit" className="sd-send" disabled={!draft.trim() || busy} aria-label={tx("Send message")}>
            <Send size={18} />
          </button>
        </div>
      </form>
    </div>
  );
}

"use client";
import { useCopy } from "#copy";
import { useEffect, useId, useState } from "react";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import type { SupportCase } from "@contract";
import { client, ApiError } from "@/lib/http";
import {
  AlertTriangle,
  ArrowLeft,
  Archive,
  CaseFolder,
  CaseOpen,
  CheckCircle,
  ChevronRight,
  MessageChat,
  Send,
} from "@/components/icons";
import { AssistantAvatar } from "./assistant-chat";

export type BookingChoice = { id: string; title: string };
export type CaseDraft = { topic: string; subject: string; message: string; bookingId: string };

export const caseTopics = [
  ["refund", "Refund"],
  ["cancellation", "Cancellation"],
  ["pending", "Pending booking"],
  ["receipt", "Receipt"],
  ["checkIn", "Flight check-in"],
  ["carReturn", "Car return"],
  ["other", "Something else"],
] as const;

const statusLabel: Record<string, string> = {
  open: "Open",
  awaiting_traveler: "Waiting for you",
  resolved: "Resolved",
  closed: "Closed",
};

function when(iso: string, locale: string) {
  const minutes = Math.round((Date.parse(iso) - Date.now()) / 60_000);
  const rtf = new Intl.RelativeTimeFormat(locale, { numeric: "auto" });
  if (Math.abs(minutes) < 60) return rtf.format(minutes, "minute");
  if (Math.abs(minutes) < 1440) return rtf.format(Math.round(minutes / 60), "hour");
  return rtf.format(Math.round(minutes / 1440), "day");
}

function failure(error: unknown) {
  return error instanceof ApiError ? error.message : "This service is temporarily unavailable. Try again.";
}

export function CaseStatus({ status }: { status: string }) {
  const tx = useCopy();
  const Icon = status === "awaiting_traveler" ? AlertTriangle : status === "resolved" ? CheckCircle : status === "closed" ? Archive : MessageChat;
  return (
    <span className="sd-status" data-status={status}>
      <Icon size={13} strokeWidth={2} aria-hidden />
      {tx(statusLabel[status] ?? status)}
    </span>
  );
}

function CaseList({ cases, onOpen, onNew }: { cases: SupportCase[]; onOpen: (id: string) => void; onNew: () => void }) {
  const tx = useCopy();
  if (!cases.length) {
    return (
      <div className="sd-cases-empty">
        <CaseOpen size={28} aria-hidden />
        <h3>{tx("No cases yet")}</h3>
        <p>{tx("The assistant answers most questions straight away. Open a case when you want a person to look at a booking.")}</p>
        <button type="button" className="sd-cta" onClick={onNew}>
          <CaseFolder size={17} aria-hidden />
          {tx("Open a case")}
        </button>
      </div>
    );
  }
  return (
    <ul className="sd-case-list">
      {cases.map((c, i) => (
        <motion.li key={c.id} initial={{ opacity: 0, y: 8 }} animate={{ opacity: 1, y: 0 }} transition={{ delay: i * 0.04 }}>
          <button type="button" onClick={() => onOpen(c.id)}>
            <span className="sd-case-top">
              <CaseStatus status={c.status} />
              <small>{c.reference}</small>
              <small className="sd-case-when">{when(c.updatedAt, tx.locale)}</small>
            </span>
            <b>{c.subject}</b>
            {c.lastMessage && (
              <span className="sd-case-preview">
                {c.lastMessage.author === "traveler" ? tx("You: ") : ""}
                {tx(c.lastMessage.body)}
              </span>
            )}
            {c.bookingTitle && <span className="sd-case-booking">{tx(c.bookingTitle)}</span>}
            <ChevronRight size={18} className="sd-case-go" aria-hidden />
          </button>
        </motion.li>
      ))}
    </ul>
  );
}

function CaseThread({ id, onBack, onChange }: { id: string; onBack: () => void; onChange: (c: SupportCase) => void }) {
  const tx = useCopy();
  const replyId = useId();
  const [item, setItem] = useState<SupportCase | null>(null);
  const [error, setError] = useState("");
  const [reply, setReply] = useState("");
  const [working, setWorking] = useState(false);
  useEffect(() => {
    let live = true;
    client.supportCase(id).then((c) => live && setItem(c), (e) => live && setError(failure(e)));
    return () => {
      live = false;
    };
  }, [id]);
  async function run(action: () => Promise<SupportCase>) {
    setWorking(true);
    setError("");
    try {
      const next = await action();
      setItem(next);
      onChange(next);
      setReply("");
    } catch (e) {
      setError(failure(e));
    } finally {
      setWorking(false);
    }
  }
  return (
    <div className="sd-thread">
      <button type="button" className="sd-back" onClick={onBack}>
        <ArrowLeft size={17} aria-hidden />
        {tx("All cases")}
      </button>
      {!item ? (
        error ? <p role="alert">{tx(error)}</p> : <div className="sd-skeleton" aria-label={tx("Loading the case")} />
      ) : (
        <>
          <header>
            <span className="sd-case-top">
              <CaseStatus status={item.status} />
              <small>{item.reference}</small>
            </span>
            <h3>{item.subject}</h3>
            {item.bookingTitle && <span className="sd-case-booking">{tx(item.bookingTitle)}</span>}
          </header>
          <ol className="sd-messages" aria-label={tx("Case messages")}>
            {(item.messages ?? []).map((m) => (
              <li key={m.id} data-author={m.author}>
                {m.author === "agent" && <AssistantAvatar size={26} />}
                <div>
                  <small>
                    {tx(m.author === "traveler" ? "You" : m.author === "agent" ? "Support team" : "DJL Travel")} · {when(m.createdAt, tx.locale)}
                  </small>
                  <p>{tx(m.body)}</p>
                </div>
              </li>
            ))}
          </ol>
          {error && <p role="alert">{tx(error)}</p>}
          {item.status === "closed" ? (
            <p className="sd-closed-note">{tx("This case is closed. Open a new case if you need more help.")}</p>
          ) : (
            <form
              className="sd-reply"
              onSubmit={(e) => {
                e.preventDefault();
                if (reply.trim()) void run(() => client.replySupportCase(item.id, { message: reply }));
              }}
            >
              <label htmlFor={replyId} className="sr-only">
                {tx("Reply to the case")}
              </label>
              <textarea id={replyId} rows={2} maxLength={2000} value={reply} placeholder={tx("Add details or reply…")} onChange={(e) => setReply(e.target.value)} />
              <div>
                <button type="button" className="sd-ghost" disabled={working} onClick={() => void run(() => client.closeSupportCase(item.id, {}))}>
                  <Archive size={15} aria-hidden />
                  {tx("Close case")}
                </button>
                <button type="submit" className="sd-send" disabled={working || !reply.trim()} aria-label={tx("Send reply")}>
                  <Send size={17} />
                </button>
              </div>
            </form>
          )}
        </>
      )}
    </div>
  );
}

function NewCase({
  bookings,
  draft,
  onBack,
  onCreated,
}: {
  bookings: BookingChoice[];
  draft: CaseDraft;
  onBack: () => void;
  onCreated: (c: SupportCase) => void;
}) {
  const tx = useCopy();
  const ids = useId();
  const [value, setValue] = useState(draft);
  const [urgent, setUrgent] = useState(false);
  const [error, setError] = useState<{ message: string; field?: string } | null>(null);
  const [working, setWorking] = useState(false);
  useEffect(() => setValue(draft), [draft]);
  const set = (key: keyof CaseDraft) => (e: { target: { value: string } }) => setValue((v) => ({ ...v, [key]: e.target.value }));
  async function submit() {
    setWorking(true);
    setError(null);
    try {
      onCreated(
        await client.openSupportCase({
          topic: value.topic as never,
          subject: value.subject.trim(),
          message: value.message.trim(),
          bookingId: value.bookingId || null,
          priority: urgent ? "urgent" : "normal",
        }),
      );
    } catch (e) {
      setError({ message: failure(e), field: e instanceof ApiError ? e.field : undefined });
    } finally {
      setWorking(false);
    }
  }
  const invalid = (field: string) => (error?.field === field ? true : undefined);
  return (
    <form
      className="sd-new"
      onSubmit={(e) => {
        e.preventDefault();
        void submit();
      }}
    >
      <button type="button" className="sd-back" onClick={onBack}>
        <ArrowLeft size={17} aria-hidden />
        {tx("All cases")}
      </button>
      <h3>{tx("Open a case")}</h3>
      <p>{tx("A person from the support team replies in the case thread.")}</p>
      <div className="sd-field-row">
        <label>
          <span>{tx("Topic")}</span>
          <select id={ids + "t"} value={value.topic} onChange={set("topic")} aria-invalid={invalid("topic")}>
            {caseTopics.map(([id, label]) => (
              <option key={id} value={id}>
                {tx(label)}
              </option>
            ))}
          </select>
        </label>
        <label>
          <span>{tx("Booking")}</span>
          <select value={value.bookingId} onChange={set("bookingId")} aria-invalid={invalid("bookingId")}>
            <option value="">{tx("Not about a booking")}</option>
            {bookings.map((b) => (
              <option key={b.id} value={b.id}>
                {tx(b.title)}
              </option>
            ))}
          </select>
        </label>
      </div>
      <label>
        <span>{tx("Subject")}</span>
        <input required minLength={3} maxLength={120} value={value.subject} onChange={set("subject")} aria-invalid={invalid("subject")} placeholder={tx("For example: Refund not received")} />
      </label>
      <label>
        <span>{tx("What happened?")}</span>
        <textarea required rows={5} maxLength={2000} value={value.message} onChange={set("message")} aria-invalid={invalid("message")} placeholder={tx("Tell us what you expected and what you see now.")} />
        <small className="sd-count">{value.message.length} / 2000</small>
      </label>
      <label className="sd-check">
        <input type="checkbox" checked={urgent} onChange={(e) => setUrgent(e.target.checked)} />
        <span>
          <b>{tx("This is urgent")}</b>
          {tx("I travel in the next 48 hours.")}
        </span>
      </label>
      {error && <p role="alert">{tx(error.message)}</p>}
      <button type="submit" className="sd-cta" disabled={working}>
        <CaseFolder size={17} aria-hidden />
        {tx(working ? "Opening…" : "Open case")}
      </button>
    </form>
  );
}

export type CaseView = { kind: "list" } | { kind: "new"; draft: CaseDraft } | { kind: "case"; id: string };

export function CasePanel({
  initial,
  bookings,
  view,
  onView,
}: {
  initial: SupportCase[];
  bookings: BookingChoice[];
  view: CaseView;
  onView: (view: CaseView) => void;
}) {
  const tx = useCopy();
  const reduce = useReducedMotion();
  const [cases, setCases] = useState(initial);
  const upsert = (c: SupportCase) => setCases((all) => [c, ...all.filter((x) => x.id !== c.id)]);
  const blank: CaseDraft = { topic: "other", subject: "", message: "", bookingId: "" };
  const key = view.kind === "case" ? view.id : view.kind;
  const open = cases.filter((c) => c.status !== "closed").length;
  return (
    <section className="sd-cases" aria-labelledby="sd-cases-title">
      <div className="sd-cases-head">
        <div>
          <h2 id="sd-cases-title">{tx("Support cases")}</h2>
          <p>{open ? tx.msg(open === 1 ? "{0} open case" : "{0} open cases", open) : tx("Talk to a person about a booking")}</p>
        </div>
        {view.kind === "list" && cases.length > 0 && (
          <button type="button" className="sd-cta sd-cta-small" onClick={() => onView({ kind: "new", draft: blank })}>
            <CaseFolder size={16} aria-hidden />
            {tx("New case")}
          </button>
        )}
      </div>
      <AnimatePresence mode="wait" initial={false}>
        <motion.div
          key={key}
          initial={reduce ? { opacity: 0 } : { opacity: 0, x: view.kind === "list" ? -24 : 24, filter: "blur(4px)" }}
          animate={{ opacity: 1, x: 0, filter: "blur(0px)" }}
          exit={reduce ? { opacity: 0 } : { opacity: 0, x: view.kind === "list" ? 24 : -24, filter: "blur(4px)" }}
          transition={{ duration: 0.3, ease: [0.16, 1, 0.3, 1] }}
        >
          {view.kind === "list" && <CaseList cases={cases} onOpen={(id) => onView({ kind: "case", id })} onNew={() => onView({ kind: "new", draft: blank })} />}
          {view.kind === "case" && <CaseThread id={view.id} onBack={() => onView({ kind: "list" })} onChange={upsert} />}
          {view.kind === "new" && (
            <NewCase
              bookings={bookings}
              draft={view.draft}
              onBack={() => onView({ kind: "list" })}
              onCreated={(c) => {
                upsert(c);
                onView({ kind: "case", id: c.id });
              }}
            />
          )}
        </motion.div>
      </AnimatePresence>
    </section>
  );
}

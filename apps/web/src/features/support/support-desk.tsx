"use client";
import { useCopy } from "#copy";
import { useEffect, useRef, useState } from "react";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import type { SupportCase } from "@contract";
import { Close } from "@/components/icons";
import { AssistantAvatar, AssistantChat } from "./assistant-chat";
import { CasePanel, caseTopics, type BookingChoice, type CaseView } from "./case-panel";
import { useAssistant } from "./use-assistant";

// The support desk: the assistant on the left, the traveler's cases on the right, and a floating launcher that
// carries the same conversation once the desk scrolls out of view.
export function SupportDesk({
  signedIn,
  name,
  cases,
  bookings,
  ask,
}: {
  signedIn: boolean;
  name: string;
  cases: SupportCase[];
  bookings: BookingChoice[];
  ask?: string;
}) {
  const tx = useCopy();
  const reduce = useReducedMotion();
  const assistant = useAssistant();
  const [view, setView] = useState<CaseView>({ kind: "list" });
  const [docked, setDocked] = useState(true);
  const [floating, setFloating] = useState(false);
  const desk = useRef<HTMLDivElement>(null);
  const casesRef = useRef<HTMLDivElement>(null);
  const asked = useRef(false);

  useEffect(() => {
    if (!signedIn || asked.current || !ask || ask === "1") return;
    asked.current = true;
    void assistant.ask(ask);
  }, [ask, signedIn, assistant]);
  useEffect(() => {
    const el = desk.current;
    if (!el) return;
    const observer = new IntersectionObserver(([entry]) => {
      setDocked(entry.isIntersecting);
      if (entry.isIntersecting) setFloating(false);
    }, { threshold: 0.15 });
    observer.observe(el);
    return () => observer.disconnect();
  }, []);
  useEffect(() => {
    if (!floating) return;
    const close = (e: KeyboardEvent) => e.key === "Escape" && setFloating(false);
    window.addEventListener("keydown", close);
    return () => window.removeEventListener("keydown", close);
  }, [floating]);

  function openCase(question: string, topic?: string) {
    const known = caseTopics.some(([id]) => id === topic) ? (topic as string) : "other";
    const subject = question.length > 80 ? question.slice(0, 77).trimEnd() + "…" : question;
    setView({ kind: "new", draft: { topic: known, subject: subject.length >= 3 ? subject : "", message: question, bookingId: "" } });
    setFloating(false);
    requestAnimationFrame(() => casesRef.current?.scrollIntoView({ behavior: reduce ? "auto" : "smooth", block: "start" }));
  }

  return (
    <>
      <div className="sd-grid" ref={desk}>
        <section className="sd-panel sd-assistant" aria-labelledby="sd-assistant-title">
          <header className="sd-panel-head">
            <AssistantAvatar size={44} thinking={assistant.busy} />
            <div>
              <h2 id="sd-assistant-title">{tx("DJL Assist")}</h2>
              <p>
                <span className="sd-online" aria-hidden />
                {tx("Answers from your trips and our help guide")}
              </p>
            </div>
          </header>
          {docked || !floating ? (
            <AssistantChat assistant={assistant} name={name} signedIn={signedIn} onCase={openCase} autoFocus={ask === "1"} />
          ) : (
            <p className="sd-moved">{tx("The conversation is open in the floating window.")}</p>
          )}
        </section>
        <div className="sd-panel sd-side" ref={casesRef}>
          {signedIn ? (
            <CasePanel initial={cases} bookings={bookings} view={view} onView={setView} />
          ) : (
            <section className="sd-cases" aria-label={tx("Support cases")}>
              <div className="sd-cases-head">
                <div>
                  <h2>{tx("Support cases")}</h2>
                  <p>{tx("Sign in to open a case about a booking and follow the replies.")}</p>
                </div>
              </div>
            </section>
          )}
        </div>
      </div>

      <AnimatePresence>
        {!docked && signedIn && (
          <motion.div
            className="sd-float"
            initial={reduce ? { opacity: 0 } : { opacity: 0, y: 24, scale: 0.9 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={reduce ? { opacity: 0 } : { opacity: 0, y: 24, scale: 0.9 }}
            transition={{ type: "spring", stiffness: 420, damping: 32 }}
          >
            <AnimatePresence>
              {floating && (
                <motion.div
                  className="sd-float-window"
                  role="dialog"
                  aria-label={tx("Chat with DJL Assist")}
                  initial={reduce ? { opacity: 0 } : { opacity: 0, y: 16, scale: 0.94, filter: "blur(8px)" }}
                  animate={{ opacity: 1, y: 0, scale: 1, filter: "blur(0px)" }}
                  exit={reduce ? { opacity: 0 } : { opacity: 0, y: 16, scale: 0.94, filter: "blur(6px)" }}
                  transition={{ duration: 0.32, ease: [0.16, 1, 0.3, 1] }}
                >
                  <header className="sd-panel-head">
                    <AssistantAvatar size={36} thinking={assistant.busy} />
                    <div>
                      <h2>{tx("DJL Assist")}</h2>
                      <p>
                        <span className="sd-online" aria-hidden />
                        {tx("Online")}
                      </p>
                    </div>
                    <button type="button" className="sd-icon" aria-label={tx("Close chat")} onClick={() => setFloating(false)}>
                      <Close size={18} />
                    </button>
                  </header>
                  <AssistantChat assistant={assistant} name={name} signedIn={signedIn} onCase={openCase} compact autoFocus />
                </motion.div>
              )}
            </AnimatePresence>
            <button
              type="button"
              className="sd-launcher"
              aria-expanded={floating}
              aria-label={tx(floating ? "Close chat" : "Chat with DJL Assist")}
              onClick={() => setFloating((f) => !f)}
            >
              <AssistantAvatar size={52} thinking={assistant.busy} />
              <span className="sd-launcher-label" aria-hidden>
                {tx("Ask DJL Assist")}
              </span>
              {!floating && assistant.turns.length > 0 && <span className="sd-launcher-dot" aria-hidden />}
            </button>
          </motion.div>
        )}
      </AnimatePresence>
    </>
  );
}

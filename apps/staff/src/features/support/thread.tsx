"use client";

import { useCopy } from "#copy";
import type { StaffItem } from "@contract";

type Message = { author: string; body: string; time: string };

function messages(item: StaffItem): Message[] {
  const raw = item.fields.messages;
  if (!Array.isArray(raw)) return [];
  return raw.filter((m): m is Message => !!m && typeof m === "object" && typeof (m as Message).body === "string"
    && typeof (m as Message).author === "string" && typeof (m as Message).time === "string");
}

const authors: Record<string, string> = { traveler: "Traveler", agent: "Support team", system: "System" };

// The case conversation as the traveler sees it, oldest first. Text is shown as typed, never as markup.
export function SupportThread({ item }: { item: StaffItem }) {
  const tx = useCopy();
  const list = messages(item);
  if (!list.length) return null;
  const when = new Intl.DateTimeFormat(tx.locale === "en" ? "en-CA" : tx.locale, { dateStyle: "medium", timeStyle: "short", timeZone: "UTC" });
  return <ol className="support-thread" aria-label={tx("Case conversation")}>
    {list.map((m, i) => <li key={i} data-author={m.author}>
      <span className="support-meta">{tx(authors[m.author] ?? "System")} · {Number.isNaN(Date.parse(m.time)) ? "" : when.format(new Date(m.time)) + " UTC"}</span>
      <p>{m.body}</p>
    </li>)}
  </ol>;
}

"use client";
import { useCopy } from "#copy";
import { useState } from "react";
import { ArrowUpRight, ChevronRight, Inbox, Search } from "@/components/icons";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Button } from "@/components/ui/button";
import { StatusChip } from "@/components/status-chip";
import { label, modules, type Module } from "@/lib/modules";

type Preview = { href: string; title: string; status: string; detail: string };
const colors = [
  "var(--desk-active)",
  "var(--desk-gold)",
  "var(--desk-blue)",
  "var(--desk-clay)",
  "var(--desk-iris)",
  "var(--desk-slate)",
  "var(--desk-text)",
];

export function QueueSummary({ module, records, more }: { module: Module; records: Preview[]; more: boolean }) {
  const tx=useCopy();
  const [status, setStatus] = useState("");
  const category = module === "access" || module === "audit" ? "Role" : "Product";
  const [group, setGroup] = useState(module === "access" ? category : "Status");
  const groupOf = (r: Preview) => (group === "Status" ? label(r.status) : r.detail);
  const { icon: Icon, label: title } = modules[module];
  const statuses = Array.from(new Set(records.map(groupOf)))
    .map((s) => ({ s, n: records.filter((r) => groupOf(r) === s).length }))
    .sort((a, b) => b.n - a.n);
  const list = records.filter((r) => !status || groupOf(r) === status);
  let start = 0;
  return (
    <>
      <Card className="ops-breakdown">
        <div className="ops-line">
          <h2>{tx(more ? "First page" : "Breakdown")}</h2>
          <div role="group" aria-label={tx("Group records by")} className="ops-group">
            {[category, "Status"].map((choice) => (
              <button
                key={choice}
                aria-pressed={choice === group}
                onClick={() => {
                  setGroup(choice);
                  setStatus("");
                }}
              >
                {tx(choice)}
              </button>
            ))}
          </div>
        </div>
        <div className="ops-counts">
          <div className="ops-ring">
            <svg viewBox="0 0 110 110" aria-hidden>
              <circle cx="55" cy="55" r="45" stroke="var(--desk-track)" />
              {statuses.map(({ s, n }, index) => {
                const length = (100 * n) / records.length,
                  before = start;
                start += length;
                return (
                  <circle
                    key={s}
                    cx="55"
                    cy="55"
                    r="45"
                    pathLength="100"
                    stroke={colors[index % colors.length]}
                    strokeDasharray={length + " " + (100 - length)}
                    strokeDashoffset={-before}
                    opacity={!status || s === status ? 1 : 0.15}
                  />
                );
              })}
            </svg>
            <div>
              <b>{list.length}</b>
              {tx(status ? "Selected" : more ? "First page" : "Records")}
            </div>
          </div>
          <div className="ops-legend">
            {statuses.length ? (
              statuses.map(({ s, n }, index) => (
                <button key={s} aria-pressed={status === s} onClick={() => setStatus(status === s ? "" : s)}>
                  <span style={{ background: colors[index % colors.length] }} />
                  {tx(s)}
                  <strong>{n}</strong>
                </button>
              ))
            ) : (
              <p>{tx("No records in this queue.")}</p>
            )}
          </div>
        </div>
      </Card>
      <Card className="ops-records">
        <div className="ops-line">
          <h2>{tx(title)}</h2>
          <form action={"/staff/" + module}>
            <Input
              name="q"
              maxLength={100}
              aria-label={tx(module === "audit" ? "Exact event ID or action" : "Exact reference")}
              placeholder={tx(module === "audit" ? "Event ID or action" : "Exact reference")}
              type="search"
            />
            <Button variant="accent" type="submit">
              <Search size={17} aria-hidden />{tx("Search")}</Button>
          </form>
        </div>
        {status && (
          <button className="ops-clear" onClick={() => setStatus("")}>{tx("Clear filter ·")} {tx(status)}
          </button>
        )}
        {!!list.length && (
          <div className="ops-labels">
            <span>{tx("Record")}</span>
            <span className="ops-detail">{tx(category)}</span>
            <span>{tx("Status")}</span>
          </div>
        )}
        {list.map((r) => (
          <a className="ops-link" key={r.href} href={r.href}>
            <span>
              <i>
                <Icon size={18} aria-hidden />
              </i>
              {tx(r.title)}
            </span>
            <span className="ops-detail">{tx(r.detail)}</span>
            <StatusChip status={r.status} />
            <ChevronRight size={17} aria-hidden />
          </a>
        ))}
        {!list.length && (
          <div className="ops-empty">
            <Inbox size={29} aria-hidden />
            <p>{tx("No records to review")}</p>
          </div>
        )}
        {more && (
          <a href={"/staff/" + module} className="ops-more">{tx("Open full queue")} <ArrowUpRight size={16} aria-hidden />
          </a>
        )}
      </Card>
    </>
  );
}

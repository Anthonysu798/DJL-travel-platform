import { useCopy } from "#copy";
import { Card } from "@/components/ui/card";
import { Empty, EmptyHeader, EmptyMedia, EmptyTitle } from "@/components/ui/empty";
import { Inbox, ArrowUpRight, Clock } from "@/components/icons";
import { modules, label, itemHref, type Module } from "@/lib/modules";
import type { StaffPage } from "@contract";
import { QueueSummary } from "./workspace-summary";

export function countLabel(count: number) {
  return count + (count === 1 ? " record" : " records");
}
const scope: Record<Module, string> = {
  cases: "Visible cases",
  risk: "Assigned reviews",
  refunds: "Pending refunds",
  access: "Staff accounts",
  audit: "Team events",
  support: "Open support cases",
};

export function WorkspaceHome({
  permitted,
  counts,
  preview,
}: {
  permitted: Module[];
  counts: Partial<Record<string, unknown>>;
  preview?: StaffPage | null;
}) {
  const tx=useCopy();
  const primary = permitted[0];
  return (
    <div className="staff-page ops-home">
      <div className="ops-line">
        <h1 className="page-title">{tx("Staff workspace")}</h1>
        <span>
          <Clock aria-hidden size={16} />
          {tx(new Date().toLocaleDateString(tx.locale, {
            weekday: "long",
            month: "long",
            day: "numeric",
            year: "numeric",
            timeZone: "America/Toronto",
          }))}
        </span>
      </div>
      {!primary ? (
        <Empty role="status">
          <EmptyHeader>
            <EmptyMedia variant="icon">
              <Inbox aria-hidden />
            </EmptyMedia>
            <EmptyTitle>{tx("There are no modules assigned to this account.")}</EmptyTitle>
          </EmptyHeader>
        </Empty>
      ) : (
        <section className="ops-panels" aria-label={tx("Available modules")}>
          {permitted.map((module) => {
            const { icon: Icon, label: title } = modules[module];
            // Opening the workspace is itself audited. A complete audit list is newer than the count.
            const value =
              module === "audit" && module === primary && preview && !preview.nextCursor
                ? preview.items.length
                : counts[module];
            const count = typeof value === "number" ? value : 0;
            return (
              <Card key={module} className="ops-highlight">
                <h2>
                  <Icon size={22} aria-hidden />
                  {tx(scope[module])}
                </h2>
                <strong>{tx(count.toLocaleString("en-US"))}</strong>
                <a href={"/staff/" + module} aria-label={tx(title + ", " + countLabel(count))}>
                  {tx(title)} <ArrowUpRight size={17} aria-hidden />
                </a>
                <svg className="ops-art" viewBox="0 0 295 240" fill="none" aria-hidden>
                  <g stroke="currentColor" opacity=".25">
                    {Array.from({ length: 28 }, (_, i) => (
                      <path
                        key={i}
                        d={
                          "M" +
                          (280 - i * 9) +
                          " 270C" +
                          (105 - i * 6) +
                          " 130 " +
                          (320 + i * 3) +
                          " 130 " +
                          (120 + i * 10) +
                          " -30"
                        }
                      />
                    ))}
                  </g>
                  <path
                    d="M10 215Q98 213 180 94T310 35"
                    stroke="currentColor"
                    strokeWidth="2"
                    strokeDasharray="5 5"
                  />
                  <circle cx="10" cy="215" r="6" fill="currentColor" />
                  <path
                    d="M0 0 28 9 0 18 4 10 20 9 4 8Z"
                    transform="translate(162 101) rotate(-45) scale(2)"
                    fill="currentColor"
                  />
                </svg>
              </Card>
            );
          })}
          {preview ? (
            <QueueSummary
              module={primary}
              more={!!preview.nextCursor}
              records={preview.items.map((item) => {
                const detail = primary === "audit" || primary === "access" ? item.fields.role : item.fields.kind;
                return {
                  href: itemHref(primary, item),
                  title: primary === "audit" ? label(item.title) : item.title,
                  status: item.status,
                  detail: typeof detail === "string" ? label(detail) : "Other",
                };
              })}
            />
          ) : preview === null ? (
            <p role="alert">{tx("The queue preview is unavailable. Open the queue to try again.")}</p>
          ) : null}
        </section>
      )}
    </div>
  );
}

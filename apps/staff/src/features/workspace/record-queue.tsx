import { useCopy } from "#copy";
import { requestCopy } from "@/i18n/server";
import type { StaffPage } from "@contract";
import { ArrowUpRight, Inbox, Search } from "@/components/icons";
import { StatusChip } from "@/components/status-chip";
import { Button } from "@/components/ui/button";
import { Badge } from "@/components/ui/badge";
import { Card, CardContent } from "@/components/ui/card";
import { Empty, EmptyDescription, EmptyHeader, EmptyMedia, EmptyTitle } from "@/components/ui/empty";
import { ItemGroup, Item, ItemTitle, ItemDescription } from "@/components/ui/item";
import { Pagination, PaginationContent, PaginationItem } from "@/components/ui/pagination";
import { Field, FieldGroup, FieldLabel } from "@/components/ui/field";
import { Input } from "@/components/ui/input";
import { ApiError, message } from "@/lib/http";
import { allowed, itemHref, label, modules, type Module } from "@/lib/modules";
import { getSession, serverClient } from "@/lib/server-http";
import { Unavailable } from "./unavailable";

export async function RecordQueue({ module, search }: {module: Module; search: Record<string, string | string[] | undefined>}) {
  const {tx}=await requestCopy();
  const definition = modules[module];
  const session = await getSession();
  if (!session || !allowed(module, session.role)) return <Unavailable title={tx("Workspace unavailable")} />;
  const q = typeof search.q === "string" ? search.q : "";
  const cursor = typeof search.cursor === "string" ? search.cursor : "";
  try {
    const api = await serverClient();
    const page = await api[definition.list]({ ...(q ? {q} : {}), ...(cursor ? {cursor} : {}) });
    return <QueueView module={module} q={q} page={page} />;
  } catch (error) {
    if (error instanceof ApiError && [401, 403, 404].includes(error.status)) return <Unavailable title={tx("Workspace unavailable")} />;
    return <Unavailable title={tx(definition.label)} message={tx(message(error))} href={`/staff/${module}`} linkText={tx("Try again")} />;
  }
}

// Support inbox order within a page: open cases first, urgent before normal, then the most recently updated.
const supportRank: Record<string, number> = { open: 0, awaiting_traveler: 1, resolved: 2, closed: 3 };
function supportOrder(items: StaffPage["items"]) {
  const rank = (s: string) => supportRank[s] ?? 4;
  return [...items].sort((a, b) => rank(a.status) - rank(b.status)
    || Number(b.fields.priority === "urgent") - Number(a.fields.priority === "urgent")
    || String(b.fields.updatedAt ?? "").localeCompare(String(a.fields.updatedAt ?? "")));
}

// What an empty, unfiltered queue holds. Audit history and staff access are not review queues.
const emptyHints: Record<Module, string> = {
  cases: "Records appear here when they need your review.",
  risk: "Records appear here when they need your review.",
  refunds: "Records appear here when they need your review.",
  access: "Staff accounts and access requests appear here.",
  audit: "Events appear here as staff act on records.",
  support: "Traveler support cases appear here when they are opened.",
};

// Presentational queue: an exact-reference search card, then one row per record. The row link's
// accessible name is the record title only; the status chip and reference sit beside it.
export function QueueView({ module, q, page }: { module: Module; q: string; page: StaffPage }) {
  const tx=useCopy();
  const definition = modules[module];
  const action = `/staff/${module}`;
  const filterId = `filter-${module}`;
  return <div className="staff-page">
    <h1 className="page-title">{tx(definition.label)}</h1>
    <Card className="queue-toolbar">
      <CardContent>
        <form action={action}>
          <FieldGroup className="queue-filter">
            <Field className="queue-query">
              <FieldLabel htmlFor={filterId}>{tx(module === "audit" ? "Exact event ID or action" : "Exact reference")}</FieldLabel>
              <Input id={filterId} name="q" maxLength={100} type="search" defaultValue={q} placeholder={tx(module === "audit" ? "e.g. list_lookup" : "Enter a reference")} />
            </Field>
            <div className="form-buttons">
              <Button type="submit" variant="accent"><Search aria-hidden data-icon="inline-start" size={18} />{tx("Search")}</Button>
              {q && <Button variant="outline" asChild><a href={action}>{tx("Clear")}</a></Button>}
            </div>
          </FieldGroup>
        </form>
      </CardContent>
    </Card>
    {!page.items.length && <Empty role="status" className="queue-empty">
      <EmptyHeader>
        <EmptyMedia variant="icon"><Inbox aria-hidden /></EmptyMedia>
        <EmptyTitle>{tx(q ? "This record is unavailable." : "No records in this queue.")}</EmptyTitle>
        <EmptyDescription className="queue-empty-hint">{tx(q
          ? `Check the ${module === "audit" ? "event ID or action" : "reference"} and search again, or clear the search to see the whole queue.`
          : emptyHints[module])}</EmptyDescription>
      </EmptyHeader>
    </Empty>}
    {page.items.length > 0 && <Card className="queue-results">
      <CardContent className="p-0">
        <ItemGroup>
          {(module === "support" ? supportOrder(page.items) : page.items).map((item) => <Item role="listitem" key={item.id} className="staff-row" data-urgent={module === "support" && item.fields.priority === "urgent" || undefined}>
            <ItemTitle className="staff-row-title"><a href={itemHref(module, item)} className="record-link">
              <span>{tx(module === "audit" ? label(item.title) : item.title)}</span>
              <ArrowUpRight size={16} aria-hidden />
            </a>{module === "support" && item.fields.priority === "urgent" && <Badge className="status support-urgent" data-tone="danger">{tx("Urgent")}</Badge>}</ItemTitle>
            <StatusChip status={item.status} />
            <ItemDescription className="queue-reference" title={item.id}>{module === "support" && typeof item.fields.reference === "string" ? item.fields.reference : item.id}</ItemDescription>
          </Item>)}
        </ItemGroup>
      </CardContent>
    </Card>}
    {page.nextCursor && <Pagination aria-label={tx("Queue pages")}><PaginationContent><PaginationItem><Button className="w-fit" asChild variant="outline">
      <a href={`${action}?${new URLSearchParams({cursor: page.nextCursor, ...(q ? {q} : {})})}`}>{tx("Next records")}</a>
    </Button></PaginationItem></PaginationContent></Pagination>}
  </div>;
}

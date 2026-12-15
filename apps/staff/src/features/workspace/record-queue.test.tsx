import { describe, expect, it, vi } from "vitest";
import { render, screen, within } from "@testing-library/react";
import type { StaffItem } from "@contract";

vi.mock("@/lib/server-http", () => ({ getSession: vi.fn(), serverClient: vi.fn() }));

import { QueueView } from "./record-queue";
import { WorkspaceHome } from "./workspace-home";
import { Unavailable } from "./unavailable";

const row = (id: string, title: string, status: string, fields: StaffItem["fields"] = {}): StaffItem =>
  ({ id, title, status, version: 1, fields, actions: [] });

describe("QueueView", () => {
  it("keeps the search form hooks and labels", () => {
    render(<QueueView module="cases" q="" page={{ items: [], nextCursor: null }} />);
    expect(screen.getByRole("heading", { level: 1, name: "Cases" })).toBeInTheDocument();
    const input = screen.getByLabelText("Exact reference");
    expect(input).toHaveAttribute("name", "q");
    expect(input.closest("form")).toHaveAttribute("action", "/staff/cases");
    expect(screen.getByRole("button", { name: "Search" })).toHaveAttribute("type", "submit");
    expect(screen.queryByRole("link", { name: "Clear" })).toBeNull();
  });

  it("labels the audit filter by event and offers Clear when filtered", () => {
    render(<QueueView module="audit" q="invite_suspend_revoke" page={{ items: [], nextCursor: null }} />);
    expect(screen.getByLabelText("Exact event ID or action")).toHaveValue("invite_suspend_revoke");
    expect(screen.getByRole("link", { name: "Clear" })).toHaveAttribute("href", "/staff/audit");
    expect(screen.getByRole("status")).toHaveTextContent("This record is unavailable.");
  });

  it("shows a real empty state", () => {
    render(<QueueView module="risk" q="" page={{ items: [], nextCursor: null }} />);
    expect(screen.getByRole("status")).toHaveTextContent("No records in this queue.");
    expect(screen.getByRole("status")).toHaveTextContent("Records appear here when they need your review.");
    expect(screen.queryByRole("link", { name: "Clear" })).toBeNull();
  });

  it("does not call audit history or staff access a review queue when empty", () => {
    const { unmount } = render(<QueueView module="audit" q="" page={{ items: [], nextCursor: null }} />);
    expect(screen.getByRole("status")).toHaveTextContent("Events appear here as staff act on records.");
    expect(screen.getByRole("status")).not.toHaveTextContent("need your review");
    unmount();
    render(<QueueView module="access" q="" page={{ items: [], nextCursor: null }} />);
    expect(screen.getByRole("status")).toHaveTextContent("Staff accounts and access requests appear here.");
    expect(screen.getByRole("status")).not.toHaveTextContent("need your review");
  });

  it("tells a searcher what to do next when an exact reference finds nothing", () => {
    const { unmount } = render(<QueueView module="cases" q="no-such-reference" page={{ items: [], nextCursor: null }} />);
    expect(screen.getByRole("status")).toHaveTextContent("Check the reference and search again, or clear the search to see the whole queue.");
    unmount();
    render(<QueueView module="audit" q="no_such_event" page={{ items: [], nextCursor: null }} />);
    expect(screen.getByRole("status")).toHaveTextContent("Check the event ID or action and search again");
  });

  it("renders rows whose link name is the title alone, with status chip and reference", () => {
    render(<QueueView module="refunds" q="" page={{ items: [
      row("11111111-aaaa-4bbb-8ccc-000000000001", "Refund request", "settled"),
      row("11111111-aaaa-4bbb-8ccc-000000000002", "Refund request", "review"),
    ], nextCursor: "next-1" }} />);
    const links = screen.getAllByRole("link", { name: "Refund request" });
    expect(links).toHaveLength(2);
    expect(links[0]).toHaveClass("record-link");
    expect(links[0]).toHaveAttribute("href", "/staff/refunds/11111111-aaaa-4bbb-8ccc-000000000001");
    const rows = screen.getAllByRole("listitem");
    expect(rows[0]).toHaveClass("staff-row");
    expect(within(rows[0]).getByText("Settled")).toHaveAttribute("data-tone", "success");
    expect(within(rows[1]).getByText("Review")).toHaveAttribute("data-tone", "warning");
    expect(within(rows[0]).getByText("11111111-aaaa-4bbb-8ccc-000000000001")).toHaveClass("queue-reference");
    expect(screen.getByRole("link", { name: "Next records" })).toHaveAttribute("href", "/staff/refunds?cursor=next-1");
  });

  it("links access grants to the request route and labels audit titles", () => {
    render(<QueueView module="access" q="" page={{ items: [row("g1", "Access request", "pending", { type: "grant" }), row("invitee", "invitee", "active", { type: "member" })], nextCursor: null }} />);
    expect(screen.getByRole("link", { name: "Access request" })).toHaveAttribute("href", "/staff/access/requests/g1");
    expect(screen.getByRole("link", { name: "invitee" })).toHaveAttribute("href", "/staff/access/invitee");
  });
});

describe("WorkspaceHome", () => {
  it("keeps tile names as label plus count", () => {
    render(<WorkspaceHome permitted={["cases", "refunds"]} counts={{ cases: 1, refunds: 4 }} />);
    expect(screen.getByRole("heading", { level: 1, name: "Staff workspace" })).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "Cases, 1 record" })).toHaveAttribute("href", "/staff/cases");
    expect(screen.getByRole("link", { name: "Refunds, 4 records" })).toHaveAttribute("href", "/staff/refunds");
  });

  it("treats a missing count as zero", () => {
    render(<WorkspaceHome permitted={["audit"]} counts={{ audit: "x" }} />);
    expect(screen.getByRole("link", { name: "Audit history, 0 records" })).toBeInTheDocument();
  });

  it("explains an account with no modules", () => {
    render(<WorkspaceHome permitted={[]} counts={{}} />);
    expect(screen.getByRole("status")).toHaveTextContent("There are no modules assigned to this account.");
  });
});

describe("Unavailable", () => {
  it("keeps the heading, one alert and the way back", () => {
    render(<Unavailable />);
    expect(screen.getByRole("heading", { level: 1, name: "Record unavailable" })).toBeInTheDocument();
    expect(screen.getAllByRole("alert")).toHaveLength(1);
    expect(screen.getByRole("link", { name: "Return to workspace" })).toHaveAttribute("href", "/staff");
  });
});

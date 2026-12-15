// PM decision 130 (7), with decisions 53 and 129 (17): every staff surface that can show a RATE_LIMITED refusal (a
// queue that cannot load, a record that cannot load, a refused decision, a refused refresh) reads the web's wait
// sentence, never the API's own "Too many requests…" text. lib/rate-limited.test.ts pins message() itself; these
// tests pin that each surface shows message(error), with the real lib/http.
import { beforeEach, describe, expect, it, vi } from "vitest";
import { render, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import type { StaffItem } from "@contract";

const mocks = vi.hoisted(() => ({
  getSession: vi.fn(),
  serverClient: vi.fn(),
  client: { actCases: vi.fn(), actRefunds: vi.fn(), getRefunds: vi.fn(), getCases: vi.fn(), stepUp: vi.fn() },
}));
vi.mock("@/lib/server-http", () => ({ getSession: mocks.getSession, serverClient: mocks.serverClient }));
vi.mock("@/lib/http", async (original) => ({ ...(await original<typeof import("@/lib/http")>()), client: mocks.client }));

import { ApiError, rateLimitedMessage } from "@/lib/http";
import { RecordQueue } from "./record-queue";
import { ScopedRecord } from "./scoped-record";
import { RecordDetail } from "./record-detail";

const serverWords = "Too many requests. Try again in 30 seconds.";
const throttled = () => new ApiError(429, "RATE_LIMITED", serverWords);

const caseItem: StaffItem = {
  id: "00000000-0000-4000-8000-000000000001", title: "Lakeside hotel stay", status: "confirmed", version: 3,
  fields: { assignee: "support", team: "north", contact: "Masked", currency: "CAD", amountMinor: 45000, remainingMinor: 45000, notes: 0 },
  actions: ["add_note", "reveal_contact", "request_refund"],
};
const refund: StaffItem = {
  id: "r-1", title: "Refund request", status: "pending", version: 1,
  fields: { amountMinor: 1200, currency: "CAD", beneficiary: "Original tender", bookingId: "b-1", reason: "service_adjustment" },
  actions: ["approve_or_reject"],
};

describe("RATE_LIMITED on the staff surfaces (PM decision 130 (7))", () => {
  beforeEach(() => {
    mocks.getSession.mockReset();
    mocks.serverClient.mockReset();
    for (const mock of Object.values(mocks.client)) mock.mockReset();
  });

  it("a queue that cannot load reads the wait sentence (allowed)", async () => {
    mocks.getSession.mockResolvedValue({ role: "support", audience: "staff" });
    mocks.serverClient.mockResolvedValue({ listCases: vi.fn().mockRejectedValue(throttled()) });
    render(await RecordQueue({ module: "cases", search: {} }));
    expect(screen.getByText(rateLimitedMessage)).toBeInTheDocument();
    expect(screen.queryByText(/Too many requests/)).toBeNull();
    expect(screen.getByRole("link", { name: "Try again" })).toHaveAttribute("href", "/staff/cases");
  });

  it("a record that cannot load reads the wait sentence (allowed)", async () => {
    mocks.getSession.mockResolvedValue({ role: "support", audience: "staff" });
    mocks.serverClient.mockResolvedValue({ getCases: vi.fn().mockRejectedValue(throttled()) });
    render(await ScopedRecord({ module: "cases", id: caseItem.id }));
    expect(screen.getByText(rateLimitedMessage)).toBeInTheDocument();
    expect(screen.queryByText(/Too many requests/)).toBeNull();
    expect(screen.getByRole("link", { name: "Return to queue" })).toHaveAttribute("href", "/staff/cases");
  });

  it("a refused decision reads the wait sentence and keeps the form (allowed)", async () => {
    mocks.client.actRefunds.mockRejectedValue(throttled());
    const user = userEvent.setup();
    const { container } = render(<RecordDetail module="refunds" initial={refund} />);
    await user.click(screen.getByRole("button", { name: "Review refund request" }));
    await user.selectOptions(container.querySelector("form select[name=decision]")!, "approve");
    await user.click(within(container.querySelector("form")!).getByRole("button", { name: "Review refund request" }));
    expect(await screen.findByRole("alert")).toHaveTextContent(rateLimitedMessage);
    expect(screen.queryByText(/Too many requests/)).toBeNull();
    expect(container.querySelector("form")).not.toBeNull();
  });

  it("a refused case note reads the wait sentence (allowed)", async () => {
    mocks.client.actCases.mockRejectedValue(throttled());
    const user = userEvent.setup();
    const { container } = render(<RecordDetail module="cases" initial={caseItem} />);
    await user.click(screen.getByRole("button", { name: "Add case note" }));
    await user.type(screen.getByLabelText("Case note"), "Synthetic follow-up.");
    await user.click(within(container.querySelector("form")!).getByRole("button", { name: "Add case note" }));
    expect(await screen.findByRole("alert")).toHaveTextContent(rateLimitedMessage);
    expect(screen.queryByText(/Too many requests/)).toBeNull();
  });

  it("a refused status refresh reads the wait sentence (allowed)", async () => {
    mocks.client.getRefunds.mockRejectedValue(throttled());
    const user = userEvent.setup();
    render(<RecordDetail module="refunds" initial={refund} />);
    await user.click(screen.getByRole("button", { name: "Refresh status" }));
    expect(await screen.findByRole("alert")).toHaveTextContent(rateLimitedMessage);
    expect(screen.queryByText(/Too many requests/)).toBeNull();
  });

  it("another refusal keeps the server's own words on the same surfaces (denied)", async () => {
    mocks.getSession.mockResolvedValue({ role: "support", audience: "staff" });
    mocks.serverClient.mockResolvedValue({ listCases: vi.fn().mockRejectedValue(new ApiError(409, "VERSION_CONFLICT", "Server words.")) });
    render(await RecordQueue({ module: "cases", search: {} }));
    expect(screen.getByText("Server words.")).toBeInTheDocument();
    expect(screen.queryByText(rateLimitedMessage)).toBeNull();
  });
});

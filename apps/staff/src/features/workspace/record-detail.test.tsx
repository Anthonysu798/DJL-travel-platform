import { beforeEach, describe, expect, it, vi } from "vitest";
import { render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import type { StaffItem } from "@contract";

const mocks = vi.hoisted(() => ({ actCases: vi.fn(), actRefunds: vi.fn(), getRefunds: vi.fn(), stepUp: vi.fn() }));
vi.mock("@/lib/http", () => {
  class ApiError extends Error {
    constructor(readonly status: number, readonly code: string, message: string) { super(message); }
  }
  return {
    ApiError,
    client: mocks,
    message: (error: unknown) => (error instanceof Error ? error.message : "The service could not be reached."),
  };
});
vi.mock("@/lib/passkey", () => ({ passkeyProof: vi.fn(), passkeyError: () => "Passkey failed." }));

import { RecordDetail } from "./record-detail";

const caseItem: StaffItem = {
  id: "00000000-0000-4000-8000-000000000001", title: "Lakeside hotel stay", status: "confirmed", version: 3,
  fields: { assignee: "support", team: "north", contact: "Masked", currency: "CAD", amountMinor: 45000, remainingMinor: 45000, notes: 0 },
  actions: ["add_note", "reveal_contact", "request_refund"],
};

describe("RecordDetail", () => {
  beforeEach(() => { for (const mock of Object.values(mocks)) mock.mockReset(); });

  // The Radix checkbox measures itself; vitest.setup.ts provides the only ResizeObserver stub.
  it("relies on the shared ResizeObserver from vitest.setup.ts", () => {
    expect(typeof globalThis.ResizeObserver).toBe("function");
    expect(() => new ResizeObserver(() => undefined).observe(document.body)).not.toThrow();
  });

  it("keeps the headings, status chip and receipt values", () => {
    render(<RecordDetail module="cases" initial={caseItem} />);
    expect(screen.getByRole("heading", { level: 1, name: "Lakeside hotel stay" })).toBeInTheDocument();
    expect(screen.getByRole("heading", { name: "Record details" })).toBeInTheDocument();
    expect(screen.getByRole("heading", { name: "Available actions" })).toBeInTheDocument();
    expect(screen.getByText("Confirmed")).toHaveAttribute("data-tone", "success");
    expect(screen.getByText(caseItem.id)).toHaveClass("record-reference");
    expect(screen.getAllByText(/CAD\s450\.00/, { selector: "dd" })).toHaveLength(2);
    expect(screen.getByRole("link", { name: "Cases" })).toHaveAttribute("href", "/staff/cases");
  });

  it("keeps option buttons outside the form, marks the choice with aria-pressed and a check", async () => {
    const user = userEvent.setup();
    const { container } = render(<RecordDetail module="cases" initial={caseItem} />);
    expect(container.querySelector("form")).toBeNull();
    const option = screen.getByRole("button", { name: "Reveal contact details" });
    expect(option).toHaveAttribute("aria-pressed", "false");
    await user.click(option);
    expect(option).toHaveAttribute("aria-pressed", "true");
    expect(option.querySelector(".action-option-check")).not.toBeNull();
    const form = container.querySelector("form")!;
    expect(form).toHaveAttribute("novalidate");
    expect(form.contains(option)).toBe(false);
    expect(within(form).getAllByRole("checkbox")).toHaveLength(1);
    expect(within(form).getByRole("button", { name: "Reveal contact details" })).toHaveAttribute("type", "submit");
  });

  it("validates before sending and sends nothing while a field is invalid", async () => {
    const user = userEvent.setup();
    render(<RecordDetail module="cases" initial={caseItem} />);
    await user.click(screen.getByRole("button", { name: "Add case note" }));
    const form = document.querySelector("form")!;
    await user.click(within(form).getByRole("button", { name: "Add case note" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("Write the note before adding it to the case.");
    expect(mocks.actCases).not.toHaveBeenCalled();
  });

  it("after a successful action removes the form and moves focus to the result", async () => {
    mocks.actCases.mockResolvedValue({ ...caseItem, version: 4, fields: { ...caseItem.fields, notes: 1 } });
    const user = userEvent.setup();
    const { container } = render(<RecordDetail module="cases" initial={caseItem} />);
    await user.click(screen.getByRole("button", { name: "Add case note" }));
    await user.type(screen.getByLabelText("Case note"), "Synthetic follow-up.");
    await user.click(within(container.querySelector("form")!).getByRole("button", { name: "Add case note" }));
    const status = await screen.findByRole("status");
    expect(status).toHaveTextContent("Case note added.");
    expect(mocks.actCases).toHaveBeenCalledWith(caseItem.id, { action: "add_note", version: 3, reason: "Synthetic follow-up." });
    expect(container.querySelector("form")).toBeNull();
    await waitFor(() => expect(status).toHaveFocus());
    expect(document.activeElement).not.toBe(document.body);
    expect(screen.getByRole("button", { name: "Add case note" })).toHaveAttribute("aria-pressed", "false");
  });

  it("shows one alert for a server refusal and keeps the form for a retry", async () => {
    const { ApiError } = await import("@/lib/http");
    mocks.actRefunds.mockRejectedValue(new ApiError(409, "STALE", "This record changed. Refresh and try again."));
    const refund: StaffItem = {
      id: "r-1", title: "Refund request", status: "pending", version: 1,
      fields: { amountMinor: 1200, currency: "CAD", beneficiary: "Original tender", bookingId: "b-1", reason: "service_adjustment" },
      actions: ["approve_or_reject"],
    };
    const user = userEvent.setup();
    const { container } = render(<RecordDetail module="refunds" initial={refund} />);
    expect(screen.getByRole("heading", { name: "Refund and settlement" })).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Refresh status" })).toBeInTheDocument();
    await user.click(screen.getByRole("button", { name: "Review refund request" }));
    await user.selectOptions(container.querySelector("form select[name=decision]")!, "approve");
    await user.click(within(container.querySelector("form")!).getByRole("button", { name: "Review refund request" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("This record changed. Refresh and try again.");
    expect(screen.getAllByRole("alert")).toHaveLength(1);
    expect(container.querySelector("form")).not.toBeNull();
  });

  it("uses a single column when the record has no actions", () => {
    const { container } = render(<RecordDetail module="audit" initial={{ ...caseItem, title: "list_lookup", status: "allow", actions: [] }} />);
    expect(screen.getByRole("heading", { level: 1, name: "List lookup" })).toBeInTheDocument();
    expect(screen.queryByRole("heading", { name: "Available actions" })).toBeNull();
    expect(container.querySelector(".work-detail")).toHaveClass("single");
  });
});

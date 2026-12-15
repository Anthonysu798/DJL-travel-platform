import { describe, expect, it, vi } from "vitest";
import { fireEvent, render, screen } from "@testing-library/react";

vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));

import { editsDate } from "./date-typing";
import { SearchForm } from "./search-form";

const key = (key: string, extra: Partial<{ altKey: boolean; ctrlKey: boolean; metaKey: boolean }> = {}) =>
  ({ key, altKey: false, ctrlKey: false, metaKey: false, ...extra });

describe("date field typing marker", () => {
  it("treats digits, Backspace, Delete and plain up/down arrows as edits", () => {
    for (const name of ["0", "9", "Backspace", "Delete", "ArrowUp", "ArrowDown"]) expect(editsDate(key(name))).toBe(true);
  });

  it("does not treat navigation, the calendar shortcut or shortcuts as edits", () => {
    for (const name of ["Tab", "ArrowLeft", "ArrowRight", "Escape", "Enter", "a"]) expect(editsDate(key(name))).toBe(false);
    expect(editsDate(key("ArrowDown", { altKey: true }))).toBe(false);
    expect(editsDate(key("1", { metaKey: true }))).toBe(false);
    expect(editsDate(key("1", { ctrlKey: true }))).toBe(false);
  });

  it.each([["hotels", "Check-in"], ["cars", "Pick-up date"]] as const)("%s: marks the %s field while typing and clears it on blur", (mode, label) => {
    render(<SearchForm initialMode={mode} />);
    const input = screen.getByLabelText(label);
    input.focus();
    fireEvent.keyDown(input, { key: "Tab" });
    expect(input).not.toHaveAttribute("data-typing");
    fireEvent.keyDown(input, { key: "2" });
    expect(input).toHaveAttribute("data-typing");
    fireEvent.blur(input);
    expect(input).not.toHaveAttribute("data-typing");
  });
});

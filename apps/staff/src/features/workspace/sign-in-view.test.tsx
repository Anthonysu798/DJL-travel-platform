import { describe, expect, it, vi } from "vitest";
import { render, screen, within } from "@testing-library/react";

vi.mock("@/lib/passkey", () => ({ passkeyProof: vi.fn(), enrollPasskey: vi.fn(), passkeyError: () => "Passkey failed." }));
vi.mock("@/lib/http", () => ({ client: { signIn: vi.fn(), signOut: vi.fn() } }));

import { SignInView } from "./sign-in-view";

describe("SignInView", () => {
  it("keeps one page title, one noValidate sign-in form and the journey buttons", () => {
    const { container } = render(<SignInView />);
    expect(screen.getByRole("heading", { level: 1, name: "Staff workspace" })).toBeInTheDocument();
    expect(screen.getByRole("heading", { level: 2, name: "Staff sign-in" })).toBeInTheDocument();
    const forms = container.querySelectorAll("form");
    expect(forms).toHaveLength(1);
    expect(forms[0]).toHaveAttribute("novalidate");
    expect(screen.getByLabelText("Staff alias")).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Sign in with passkey" })).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Register or recover a passkey" })).toBeInTheDocument();
  });

  it("exposes the visible access facts to assistive technology and hides only decoration", () => {
    const { container } = render(<SignInView />);
    const panel = container.querySelector(".signin-panel")!;
    expect(panel).not.toHaveAttribute("aria-hidden");
    expect(panel.closest("[aria-hidden='true']")).toBeNull();
    const facts = within(panel as HTMLElement).getAllByRole("listitem").map((item) => item.textContent);
    expect(facts).toEqual([
      "A registered passkey is required to sign in",
      "Sessions close after 15 idle minutes",
      "Every staff action is recorded in the audit history",
    ]);
    for (const decoration of panel.querySelectorAll(".ink-ring, .brand-mark, .signin-fact-icon")) {
      expect(decoration).toHaveAttribute("aria-hidden", "true");
    }
    // The panel holds nothing focusable, so it adds no tab stop before or after the form.
    expect(panel.querySelector("a, button, input, select, textarea, [tabindex]")).toBeNull();
  });
});

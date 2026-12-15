import { afterEach, describe, expect, it, vi } from "vitest";
import { render, screen } from "@testing-library/react";

vi.mock("@/lib/http", () => ({ client: { signOut: vi.fn() } }));

import { StaffHeader } from "./staff-header";

describe("StaffHeader", () => {
  afterEach(() => vi.unstubAllEnvs());

  it.each(["mock", "sandbox"])("labels a %s console before and after login", (profile) => {
    vi.stubEnv("DJL_REQUIRE_PROFILE", profile);
    const { rerender } = render(<StaffHeader session={null} />);
    const explanation = profile === "mock" ? "Internal test · Mock bookings · No charges" : "Supplier sandbox · Test payments only";
    for (const session of [null, {alias: "finance", role: "finance"}]) {
      rerender(<StaffHeader session={session} />);
      expect(screen.getByText("Test mode")).toBeVisible();
      expect(screen.getByRole("link", {name: "DJL Staff home"})).toHaveAccessibleDescription(explanation);
    }
  });

  it("does not assume an unlabelled instance is a test environment", () => {
    vi.stubEnv("DJL_REQUIRE_PROFILE", "");
    render(<StaffHeader session={null} />);
    expect(screen.queryByText("Test mode")).toBeNull();
  });
  it("shows only the home link when signed out", () => {
    const { container } = render(<StaffHeader session={null} />);
    const home = screen.getByRole("link", { name: "DJL Staff home" });
    expect(home).toHaveAttribute("href", "/staff");
    // Label in name (WCAG 2.5.3): the accessible name contains the visible wordmark text.
    const visible = home.textContent!.replace(/\s+/g, " ").trim();
    expect(visible).toBe("DJL Staff");
    expect(home.getAttribute("aria-label")).toContain(visible);
    expect(container.querySelector(".staff-user")).toBeNull();
    expect(screen.queryByRole("button", { name: "Sign out" })).toBeNull();
  });

  it("shows the identity and a visible Sign out button when signed in", () => {
    const { container } = render(<StaffHeader session={{ alias: "risk_analyst", role: "risk_analyst" }} />);
    expect(container.querySelector(".staff-user")).not.toBeNull();
    expect(screen.getByText("risk_analyst")).toBeVisible();
    expect(screen.getByText("Risk analyst")).toHaveClass("staff-role");
    expect(screen.getByRole("button", { name: "Sign out" })).toBeEnabled();
    const avatar = container.querySelector(".staff-avatar");
    expect(avatar).toHaveTextContent("RA");
    expect(avatar).toHaveAttribute("aria-hidden", "true");
  });

  it("adds no form, search button or alert to the shell", () => {
    const { container } = render(<StaffHeader session={{ alias: "support", role: "support" }} />);
    expect(container.querySelector("form")).toBeNull();
    expect(screen.queryByRole("button", { name: /search/i })).toBeNull();
    expect(screen.queryByRole("alert")).toBeNull();
  });
});

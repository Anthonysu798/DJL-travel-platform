import { describe, expect, it, vi } from "vitest";
import { render, screen } from "@testing-library/react";

const getSession = vi.fn();
vi.mock("@/lib/server-http", () => ({ getSession: () => getSession() }));

import { FooterCta } from "./footer-cta";

describe("footer call to action", () => {
  it("invites visitors to create an account", async () => {
    getSession.mockResolvedValueOnce(null);
    render(await FooterCta());
    expect(screen.getByRole("link", { name: "Create a free account" })).toHaveAttribute("href", "/account?mode=create");
  });

  it("never shows 'Create a free account' to a signed-in traveler, and links to their trips instead", async () => {
    getSession.mockResolvedValueOnce({ alias: "traveler_a", role: "traveler" });
    render(await FooterCta());
    expect(screen.queryByText(/Create a free account/)).toBeNull();
    expect(screen.getByRole("link", { name: "My trips" })).toHaveAttribute("href", "/trips");
  });

  it("falls back to the visitor link when the session cannot be read", async () => {
    getSession.mockRejectedValueOnce(new Error("offline"));
    render(await FooterCta());
    expect(screen.getByRole("link", { name: "Create a free account" })).toBeInTheDocument();
  });
});

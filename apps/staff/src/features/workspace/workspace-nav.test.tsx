import { beforeEach, describe, expect, it, vi } from "vitest";
import { render, screen, within } from "@testing-library/react";

const pathname = vi.hoisted(() => ({ value: "/staff" }));
vi.mock("next/navigation", () => ({ usePathname: () => pathname.value }));

import { isCurrent, WorkspaceNav } from "./workspace-nav";

describe("WorkspaceNav", () => {
  beforeEach(() => { pathname.value = "/staff"; });

  it("names the navigation and links each permitted module in order", () => {
    render(<WorkspaceNav permitted={["cases", "refunds"]} />);
    const nav = screen.getByRole("navigation", { name: "Staff modules" });
    const links = within(nav).getAllByRole("link");
    expect(links.map((link) => [link.textContent, link.getAttribute("href")])).toEqual([
      ["Workspace", "/staff"], ["Cases", "/staff/cases"], ["Refunds", "/staff/refunds"],
    ]);
  });

  it("never links a module the role is not permitted", () => {
    render(<WorkspaceNav permitted={["audit"]} />);
    expect(screen.queryByRole("link", { name: "Cases" })).toBeNull();
    expect(screen.getByRole("link", { name: "Audit history" })).toHaveAttribute("href", "/staff/audit");
  });

  it("marks the workspace as current only on /staff", () => {
    render(<WorkspaceNav permitted={["cases"]} />);
    expect(screen.getByRole("link", { name: "Workspace" })).toHaveAttribute("aria-current", "page");
    expect(screen.getByRole("link", { name: "Cases" })).not.toHaveAttribute("aria-current");
  });

  it("marks a module current on its queue and its records, with a non-colour cue", () => {
    pathname.value = "/staff/cases/abc-123";
    render(<WorkspaceNav permitted={["cases", "risk"]} />);
    const cases = screen.getByRole("link", { name: "Cases" });
    expect(cases).toHaveAttribute("aria-current", "page");
    expect(cases.querySelector(".staff-nav-dot")).not.toBeNull();
    expect(screen.getByRole("link", { name: "Workspace" })).not.toHaveAttribute("aria-current");
    expect(screen.getByRole("link", { name: "Risk reviews" }).querySelector(".staff-nav-dot")).toBeNull();
  });

  it("keeps icons out of the accessible tree and adds no form or search control", () => {
    const { container } = render(<WorkspaceNav permitted={["cases", "risk", "refunds", "access", "audit"]} />);
    for (const svg of container.querySelectorAll("svg")) expect(svg).toHaveAttribute("aria-hidden", "true");
    expect(container.querySelector("form")).toBeNull();
    expect(screen.queryByRole("button", { name: /search/i })).toBeNull();
    expect(screen.queryByRole("alert")).toBeNull();
  });

  it("scrolls the narrow strip so the current module is visible", () => {
    pathname.value = "/staff/audit";
    const proto = HTMLElement.prototype;
    const restore = [
      vi.spyOn(proto, "scrollWidth", "get").mockImplementation(function (this: HTMLElement) { return this.matches("nav") ? 900 : 0; }),
      vi.spyOn(proto, "clientWidth", "get").mockImplementation(function (this: HTMLElement) { return this.matches("nav") ? 358 : 0; }),
      vi.spyOn(proto, "offsetWidth", "get").mockReturnValue(140),
      vi.spyOn(proto, "getBoundingClientRect").mockImplementation(function (this: HTMLElement) {
        const left = this.matches("nav") ? 16 : this.getAttribute("aria-current") ? 700 : 0;
        return { left, right: left, top: 0, bottom: 0, width: 0, height: 0, x: left, y: 0, toJSON: () => ({}) } as DOMRect;
      }),
    ];
    render(<WorkspaceNav permitted={["cases", "risk", "refunds", "access", "audit"]} />);
    expect(screen.getByRole("navigation", { name: "Staff modules" }).scrollLeft).toBe(676);
    for (const spy of restore) spy.mockRestore();
  });

  it("matches routes by segment, not by prefix", () => {
    expect(isCurrent("/staff/access/requests/1", "/staff/access")).toBe(true);
    expect(isCurrent("/staff/accessible", "/staff/access")).toBe(false);
    expect(isCurrent("/staff/cases", "/staff")).toBe(false);
  });
});

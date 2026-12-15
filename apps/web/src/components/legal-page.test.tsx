import { describe, expect, it } from "vitest";
import { render, screen, within } from "@testing-library/react";
import TermsPage, { metadata as termsMetadata } from "@/app/terms/page";
import PrivacyPage, { metadata as privacyMetadata } from "@/app/privacy/page";
import NotFound from "@/app/not-found";

describe("legal pages", () => {
  it.each([
    ["terms", TermsPage, "Terms of service", termsMetadata],
    ["privacy", PrivacyPage, "Privacy notice", privacyMetadata],
  ] as const)("%s page is clearly marked as placeholder copy for counsel", (_, Page, title, metadata) => {
    render(<Page />);
    expect(screen.getByRole("heading", { level: 1, name: title })).toBeInTheDocument();
    const banner = screen.getByRole("complementary", { name: "Placeholder text for counsel review" });
    expect(banner).toHaveTextContent(/not in force/);
    expect(banner).toHaveTextContent(/not legal advice/);
    const toc = screen.getByRole("navigation", { name: "On this page" });
    for (const link of within(toc).getAllByRole("link")) {
      const target = document.getElementById(link.getAttribute("href")!.slice(1));
      expect(target, link.textContent ?? "").not.toBeNull();
    }
    expect(metadata.title).toBe(title);
    // Placeholder copy must not be indexed until counsel approves it.
    expect(metadata.robots).toEqual({ index: false, follow: true });
  });
});

describe("not found page", () => {
  it("offers a way back to every live search and home", () => {
    render(<NotFound />);
    expect(screen.getByRole("heading", { level: 1 })).toHaveTextContent("This page took a different route");
    expect(screen.getByRole("link", { name: "Hotels" })).toHaveAttribute("href", "/hotels");
    expect(screen.getByRole("link", { name: "Flights" })).toHaveAttribute("href", "/flights");
    expect(screen.getByRole("link", { name: /Back to home/ })).toHaveAttribute("href", "/");
    expect(screen.getByRole("link", { name: "Cars" })).toHaveAttribute("href", "/cars");
  });
});

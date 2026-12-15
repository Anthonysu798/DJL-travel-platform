import { describe, expect, it, vi } from "vitest";
import { render, screen, within } from "@testing-library/react";
import { CarFilters, CarPrompt, carHeading } from "./car-listing";
import { sampleRentalHref } from "./sample";

// PM decision 27: the real motion module starts a ScrollTrigger interval that outlives jsdom; use the pass-through.
vi.mock("@/features/cars/reveal-motion", () => import("@/test/motion-stub"));

// Radix Checkbox measures itself; jsdom has no ResizeObserver.
const scope = globalThis as { ResizeObserver?: unknown };
scope.ResizeObserver ??= class { observe() {} unobserve() {} disconnect() {} };

describe("car results heading", () => {
  it("names the counter, a same-country one-way trip, and falls back without a known counter", () => {
    expect(carHeading({ pickup: "YYZ" }, "Find a car.")).toBe("Cars at Toronto Pearson Airport");
    expect(carHeading({ pickup: "YYZ", dropoff: "YUL" }, "Find a car.")).toBe("One-way cars from Toronto to Montréal");
    // A cross-country drop-off is refused by the API; the heading never promises it.
    expect(carHeading({ pickup: "YYZ", dropoff: "JFK" }, "Find a car.")).toBe("Cars at Toronto Pearson Airport");
    expect(carHeading({ pickup: "CDG" }, "Find a car.")).toBe("Find a car.");
    expect(carHeading({}, "Find a car.")).toBe("Find a car.");
  });
});

describe("car filters", () => {
  it("offers class, transmission, company, seats and free cancellation, keeping the current choices", () => {
    render(<form><CarFilters query={{ vehicleClass: "suv", transmission: "manual", supplier: "harbour", seats: "7", refundable: "true" }} /></form>);
    expect(screen.getByLabelText("Vehicle class")).toHaveValue("suv");
    expect(within(screen.getByLabelText("Vehicle class")).getAllByRole("option").map((option) => option.textContent)).toEqual(
      ["Any class", "Economy", "Compact", "Midsize", "Full-size", "SUV", "Premium", "Minivan"]);
    expect(screen.getByLabelText("Transmission")).toHaveValue("manual");
    expect(screen.getByLabelText("Rental company")).toHaveValue("harbour");
    expect(screen.getByLabelText("Seats")).toHaveValue("7");
    expect(screen.getByRole("checkbox", { name: "Free cancellation only" })).toHaveAttribute("aria-checked", "true");
  });

  it("defaults to no filter", () => {
    render(<form><CarFilters query={{}} /></form>);
    for (const label of ["Vehicle class", "Transmission", "Rental company", "Seats"]) expect(screen.getByLabelText(label)).toHaveValue("");
    expect(screen.getByRole("checkbox", { name: "Free cancellation only" })).toHaveAttribute("aria-checked", "false");
  });
});

describe("car search prompt", () => {
  it("links every counter to the sample rental with no personal data", () => {
    render(<CarPrompt />);
    const cards = within(screen.getByRole("list", { name: "Rental counters" })).getAllByRole("link");
    expect(cards).toHaveLength(8);
    expect(cards[0]).toHaveAttribute("href", sampleRentalHref({ code: "YYZ" }));
    const url = new URL(cards[0].getAttribute("href")!, "http://localhost");
    expect(Object.fromEntries(url.searchParams)).toEqual({ pickup: "YYZ", pickupDate: "2027-02-06", pickupTime: "10:00", dropoffDate: "2027-02-09", dropoffTime: "10:00", driverAge: "25_69" });
  });
});

import { beforeAll, describe, expect, it, vi } from "vitest";
import { fireEvent, render, screen, waitFor } from "@testing-library/react";

vi.mock("@/lib/server-http", () => ({ serverClient: vi.fn(), getSession: vi.fn() }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));
// PM decision 27: the real motion module starts a ScrollTrigger interval that outlives jsdom; use the pass-through.
vi.mock("@/features/cars/reveal-motion", () => import("@/test/motion-stub"));

import { FilterForm, ResultsError } from "./listings";
import { SearchForm } from "./search-form";
import type { SearchQuery } from "@/lib/search";

// The Radix checkbox measures itself; jsdom has no ResizeObserver.
beforeAll(() => {
  if (!("ResizeObserver" in window)) {
    Object.assign(window, { ResizeObserver: class { observe() {} unobserve() {} disconnect() {} } });
  }
});

const select = (id: string) => document.getElementById(id) as HTMLSelectElement;
const refundable = () => screen.getByRole("checkbox");

const carSearch = { pickup: "YVR", pickupDate: "2027-01-11", pickupTime: "10:00", dropoffDate: "2027-01-14", dropoffTime: "10:00", driverAge: "25_69" };
const hotelSearch = { destination: "Belize City", startDate: "2027-03-13", endDate: "2027-03-15", guests: "2", rooms: "1" };
const flightSearch = { origin: "YYZ", destination: "BZE", startDate: "2027-03-13", guests: "2", cabin: "economy", journey: "one-way" };

describe("filter form: Clear filters resets every field", () => {
  it("cars: vehicle class, transmission, rental company, seats, free cancellation and sort go back to any", () => {
    const filtered: SearchQuery = { ...carSearch, vehicleClass: "suv", transmission: "manual", supplier: "harbour", seats: "7", refundable: "true", sort: "price" };
    const { rerender } = render(<FilterForm kind="cars" query={filtered} />);
    expect([select("filter-class").value, select("filter-transmission").value, select("filter-supplier").value, select("filter-seats").value, select("filter-sort").value])
      .toEqual(["suv", "manual", "harbour", "7", "price"]);
    expect(refundable()).toBeChecked();
    // "Clear filters" links to the search without them: the same form, new query.
    rerender(<FilterForm kind="cars" query={carSearch} />);
    expect([select("filter-class").value, select("filter-transmission").value, select("filter-supplier").value, select("filter-seats").value, select("filter-sort").value])
      .toEqual(["", "", "", "", ""]);
    expect(refundable()).not.toBeChecked();
    // The next Apply sends no stale filter: only the search rides along, as hidden fields.
    const sent = Object.fromEntries(new FormData(document.querySelector("form")!));
    expect(sent).toMatchObject({ pickup: "YVR", transmission: "", seats: "", vehicleClass: "", supplier: "", sort: "" });
    expect(sent).not.toHaveProperty("refundable");
  });

  it("cars: a choice the traveler made but did not apply is dropped when the search changes", () => {
    const { rerender } = render(<FilterForm kind="cars" query={{ ...carSearch, seats: "7" }} />);
    fireEvent.change(select("filter-transmission"), { target: { value: "manual" } });
    rerender(<FilterForm kind="cars" query={carSearch} />);
    expect(select("filter-transmission").value).toBe("");
    expect(select("filter-seats").value).toBe("");
  });

  it("cars: the same search re-rendered keeps an unsent choice (no reset without a new search)", () => {
    const { rerender } = render(<FilterForm kind="cars" query={carSearch} />);
    fireEvent.change(select("filter-seats"), { target: { value: "5" } });
    rerender(<FilterForm kind="cars" query={{ ...carSearch }} />);
    expect(select("filter-seats").value).toBe("5");
  });

  it("hotels: refundable only and sort reset", () => {
    const { rerender } = render(<FilterForm kind="hotels" query={{ ...hotelSearch, refundable: "true", sort: "rating" }} />);
    expect(refundable()).toBeChecked();
    expect(select("filter-sort").value).toBe("rating");
    rerender(<FilterForm kind="hotels" query={hotelSearch} />);
    expect(refundable()).not.toBeChecked();
    expect(select("filter-sort").value).toBe("");
  });

  it("flights: stops and sort reset, including a choice that was never applied", () => {
    const { rerender } = render(<FilterForm kind="flights" query={{ ...flightSearch, stops: "0", sort: "duration" }} />);
    expect(select("filter-stops").value).toBe("0");
    fireEvent.change(select("filter-sort"), { target: { value: "price" } });
    rerender(<FilterForm kind="flights" query={flightSearch} />);
    expect(select("filter-stops").value).toBe("");
    expect(select("filter-sort").value).toBe("");
  });
});

describe("refused car search", () => {
  it("marks the input the server named, in the search bar, with the server's message", async () => {
    const query = { ...carSearch, pickupDate: "2026-01-11", dropoffDate: "2026-01-14" };
    render(<>
      <SearchForm initialMode="cars" query={query} />
      <ResultsError kind="cars" query={query} failure="Choose a date that has not passed." retry={false} field="pickupDate" />
    </>);
    const pickupDate = screen.getByLabelText("Pick-up date");
    expect(pickupDate).toHaveAttribute("aria-invalid", "true");
    expect(pickupDate.closest("[data-slot=field]")).toHaveAttribute("data-invalid", "true");
    expect(screen.getByRole("alert")).toHaveTextContent("Choose a date that has not passed.");
    expect(screen.getByLabelText("Drop-off date")).not.toHaveAttribute("aria-invalid");
    // The results area repeats it quietly (one alert, not two) and offers no retry for a refusal.
    expect(screen.getAllByRole("alert")).toHaveLength(1);
    expect(screen.queryByRole("link", { name: /Try again/ })).toBeNull();
  });

  it.each([
    ["startDate", "Pick-up date"], ["dropoffDate", "Drop-off date"], ["endDate", "Drop-off date"],
    ["pickup", "Pick-up location"], ["dropoff", "Drop-off"], ["driverAge", "Driver age"],
  ])("maps the server field %s to %s", (field, label) => {
    render(<>
      <SearchForm initialMode="cars" query={carSearch} />
      <ResultsError kind="cars" query={carSearch} failure="Refused." retry={false} field={field} />
    </>);
    expect(screen.getByLabelText(label, { exact: true })).toHaveAttribute("aria-invalid", "true");
  });

  it("keeps an unmapped refusal, an outage and other kinds in the results alert only", () => {
    const { unmount } = render(<>
      <SearchForm initialMode="cars" query={carSearch} />
      <ResultsError kind="cars" query={carSearch} failure="Something else." retry={false} field="cursor" />
    </>);
    expect(document.querySelectorAll("[aria-invalid=true]")).toHaveLength(0);
    expect(screen.getByRole("alert")).toHaveTextContent("Something else.");
    unmount();
    render(<>
      <SearchForm initialMode="cars" query={carSearch} />
      <ResultsError kind="cars" query={carSearch} failure="The service is unavailable." retry field="pickupDate" />
    </>);
    expect(document.querySelectorAll("[aria-invalid=true]")).toHaveLength(0);
    expect(screen.getByRole("link", { name: /Try again/ })).toBeInTheDocument();
  });

  it("does not mark a different search, and withdraws the mark when the refusal leaves", () => {
    const other = { ...carSearch, pickup: "YYZ" };
    const { rerender } = render(<>
      <SearchForm initialMode="cars" query={other} />
      <ResultsError kind="cars" query={carSearch} failure="Refused." retry={false} field="pickup" />
    </>);
    expect(document.querySelectorAll("[aria-invalid=true]")).toHaveLength(0);
    rerender(<>
      <SearchForm initialMode="cars" query={carSearch} />
      <ResultsError kind="cars" query={carSearch} failure="Refused." retry={false} field="pickup" />
    </>);
    expect(screen.getByLabelText("Pick-up location")).toHaveAttribute("aria-invalid", "true");
    rerender(<SearchForm initialMode="cars" query={carSearch} />);
    expect(screen.getByLabelText("Pick-up location")).not.toHaveAttribute("aria-invalid");
  });

  it("clears the mark once the traveler changes the named input", async () => {
    render(<>
      <SearchForm initialMode="cars" query={carSearch} />
      <ResultsError kind="cars" query={carSearch} failure="Drivers must be 21 or older." retry={false} field="driverAge" />
    </>);
    const age = screen.getByLabelText("Driver age");
    expect(age).toHaveAttribute("aria-invalid", "true");
    fireEvent.change(age, { target: { value: "70_plus" } });
    expect(age).not.toHaveAttribute("aria-invalid");
    await waitFor(() => expect(screen.queryByRole("alert")).toBeNull());
  });
});

describe("results boundary", () => {
  // Without a per-search key, React keeps the old results on screen and a new search can stall before it
  // commits (QA's car search hang). Guard the key so a refactor cannot silently drop it.
  it("keys the results Suspense boundary and the search bar on the whole search", async () => {
    const { Listings } = await import("./listings");
    const { Suspense, isValidElement } = await import("react");
    const query = { ...carSearch, seats: "7" };
    const found: { suspense?: string | null; form?: string | null } = {};
    const walk = (node: unknown): void => {
      if (Array.isArray(node)) return node.forEach(walk);
      if (!isValidElement(node)) return;
      if (node.type === Suspense) found.suspense = node.key;
      if (node.type === SearchForm) found.form = node.key;
      walk((node.props as { children?: unknown }).children);
    };
    walk(Listings({ kind: "cars", query }));
    const search = new URLSearchParams({ ...carSearch, seats: "7" });
    search.sort();
    const key = (value?: string | null) => { const params = new URLSearchParams(value ?? ""); params.sort(); return params.toString(); };
    expect(key(found.suspense)).toBe(search.toString());
    expect(found.suspense).toBe(found.form);
    // "Clear filters" is a different search, so it gets a new boundary too.
    const filteredKey = found.suspense;
    walk(Listings({ kind: "cars", query: carSearch }));
    expect(found.suspense).toBeTruthy();
    expect(found.suspense).not.toBe(filteredKey);
    expect(key(found.suspense)).not.toContain("seats");
  });
});

describe("flight results after the supplier settles", () => {
  async function settle(flights: () => Promise<unknown>) {
    const { serverClient } = await import("@/lib/server-http");
    const { Results } = await import("./listings");
    vi.mocked(serverClient).mockResolvedValueOnce({ flights } as Awaited<ReturnType<typeof serverClient>>);
    return render(await Results({kind:"flights", query:{...flightSearch, stops:"0"}}));
  }

  it("returns a filter reset instead of any pending fares on an empty response", async () => {
    const {container} = await settle(async () => ({items:[]}));
    expect(screen.getByText("No flights available")).toBeVisible();
    expect(screen.getByRole("link",{name:"Clear filters"}).getAttribute("href")).not.toContain("stops=");
    expect(container.querySelector(".fare-loading, .fare-choices, .result-row")).toBeNull();
  });

  it.each([400,503])("clears pending fares after HTTP %i and only offers retry for an outage", async status => {
    const {ApiError} = await import("@/lib/http");
    const {container} = await settle(async () => {throw new ApiError(status,"UNAVAILABLE","Search failed.")});
    expect(screen.getByRole("alert")).toBeVisible();
    expect(!!screen.queryByRole("link",{name:"Try again"})).toBe(status===503);
    expect(container.querySelector(".fare-loading, .result-row")).toBeNull();
  });
});

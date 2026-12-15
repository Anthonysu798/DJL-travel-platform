import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";

const push = vi.fn();
vi.mock("next/navigation", () => ({ useRouter: () => ({ push }) }));

import { SearchForm } from "./search-form";

beforeEach(() => {
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(new Date(2026, 11, 7, 10, 0));
  push.mockReset();
});
afterEach(() => vi.useRealTimers());

const alertText = () => screen.getByRole("alert").textContent;

describe("SearchForm (hotels)", () => {
  it("shows one inline message for empty required fields and marks them invalid", async () => {
    const user = userEvent.setup();
    render(<SearchForm initialMode="hotels" />);
    const region = screen.getByRole("region", { name: "Hotel search" });
    await user.click(within(region).getByRole("button", { name: "Search hotels" }));
    expect(alertText()).toBe("Enter a destination and choose check-in and check-out dates.");
    const destination = within(region).getByLabelText("Destination");
    expect(destination).toHaveAttribute("aria-invalid", "true");
    expect(destination.getAttribute("aria-describedby")).toMatch(/-search-error$/);
    await waitFor(() => expect(destination).toHaveFocus());
    expect(push).not.toHaveBeenCalled();
  });

  it("clears a flagged field's message as soon as it is filled", async () => {
    const user = userEvent.setup();
    render(<SearchForm initialMode="hotels" query={{ startDate: "2027-02-06", endDate: "2027-02-08" }} />);
    await user.click(screen.getByRole("button", { name: "Search hotels" }));
    expect(alertText()).toBe("Enter a destination.");
    await user.type(screen.getByLabelText("Destination"), "Belize City");
    await waitFor(() => expect(screen.queryByRole("alert")).toBeNull());
  });

  it("rejects a past check-in date before calling the server", async () => {
    const user = userEvent.setup();
    render(<SearchForm initialMode="hotels" query={{ destination: "Banff", startDate: "2026-12-01", endDate: "2026-12-04" }} />);
    await user.click(screen.getByRole("button", { name: "Search hotels" }));
    expect(alertText()).toBe("Choose a check-in date from today onward.");
    expect(screen.getByLabelText("Check-in")).toHaveAttribute("aria-invalid", "true");
    expect(push).not.toHaveBeenCalled();
  });

  it("sets the earliest selectable date to today after mount", async () => {
    render(<SearchForm initialMode="hotels" />);
    await waitFor(() => expect(screen.getByLabelText("Check-in")).toHaveAttribute("min", "2026-12-07"));
    expect(screen.getByLabelText("Check-out")).toHaveAttribute("min", "2026-12-07");
  });

  // PM decision 50: the API's sentence shows on the destination before any search is asked for.
  it("refuses a destination over 100 characters inline with the API's sentence and does not search (denied)", async () => {
    const user = userEvent.setup();
    render(<SearchForm initialMode="hotels" query={{ startDate: "2027-02-06", endDate: "2027-02-08" }} />);
    const destination = screen.getByLabelText("Destination");
    fireEvent.change(destination, { target: { value: "B".repeat(101) } });
    await user.click(screen.getByRole("button", { name: "Search hotels" }));
    expect(alertText()).toBe("Enter a destination of up to 100 characters.");
    expect(destination).toHaveAttribute("aria-invalid", "true");
    expect(destination.getAttribute("aria-describedby")).toMatch(/-search-error$/);
    expect(screen.getByLabelText("Check-in")).not.toHaveAttribute("aria-invalid");
    await waitFor(() => expect(destination).toHaveFocus());
    // Nothing is cut: the traveler sees what they typed and shortens it.
    expect(destination).toHaveValue("B".repeat(101));
    expect(push).not.toHaveBeenCalled();
  });

  // PM decision 55: hidden characters get the API's own sentence, before any search is asked for.
  it("refuses a destination with a hidden character inline with the API's sentence and does not search (denied)", async () => {
    const user = userEvent.setup();
    render(<SearchForm initialMode="hotels" query={{ startDate: "2027-02-06", endDate: "2027-02-08" }} />);
    const destination = screen.getByLabelText("Destination");
    fireEvent.change(destination, { target: { value: "Belize\u200bCity" } });
    await user.click(screen.getByRole("button", { name: "Search hotels" }));
    expect(alertText()).toBe("Remove hidden characters from the destination.");
    expect(destination).toHaveAttribute("aria-invalid", "true");
    await waitFor(() => expect(destination).toHaveFocus());
    expect(destination).toHaveValue("Belize\u200bCity");
    expect(push).not.toHaveBeenCalled();
  });

  it("searches with a destination of exactly 100 characters (allowed), surrounding spaces not counted", async () => {
    const user = userEvent.setup();
    render(<SearchForm initialMode="hotels" query={{ destination: "  " + "B".repeat(100) + "  ", startDate: "2027-02-06", endDate: "2027-02-08" }} />);
    await user.click(screen.getByRole("button", { name: "Search hotels" }));
    await waitFor(() => expect(push).toHaveBeenCalledTimes(1));
    expect(screen.queryByRole("alert")).toBeNull();
    expect(new URL(push.mock.calls[0][0], "http://localhost").searchParams.get("destination")).toBe("B".repeat(100));
  });

  it("navigates with a trimmed query when the search is valid", async () => {
    const user = userEvent.setup();
    render(<SearchForm initialMode="hotels" query={{ destination: "  Belize City ", startDate: "2027-02-06", endDate: "2027-02-08" }} />);
    await user.click(screen.getByRole("button", { name: "Search hotels" }));
    await waitFor(() => expect(push).toHaveBeenCalledTimes(1));
    const url = new URL(push.mock.calls[0][0], "http://localhost");
    expect(url.pathname).toBe("/hotels");
    expect(Object.fromEntries(url.searchParams)).toMatchObject({ destination: "Belize City", startDate: "2027-02-06", endDate: "2027-02-08", guests: "2", rooms: "1" });
  });
});

describe("SearchForm (flights)", () => {
  it("asks for a specific airport and keeps the typed text", async () => {
    const user = userEvent.setup();
    render(<SearchForm initialMode="flights" query={{ origin: "New York", destination: "BZE", startDate: "2027-03-13" }} />);
    const region = screen.getByRole("region", { name: "Flight search" });
    await user.click(within(region).getByRole("button", { name: "Search flights" }));
    expect(alertText()).toBe("Choose a specific airport from the suggestions or enter its three-letter code.");
    expect(within(region).getByLabelText("From")).toHaveAttribute("aria-invalid", "true");
    expect(within(region).getByLabelText("To")).not.toHaveAttribute("aria-invalid");
    expect(within(region).getByLabelText("From")).toHaveValue("New York");
  });

  it("requires a return after departure on a round trip", async () => {
    const user = userEvent.setup();
    render(<SearchForm initialMode="flights" query={{ journey: "round-trip", origin: "JFK", destination: "BZE", startDate: "2027-03-13", endDate: "2027-03-12" }} />);
    await user.click(screen.getByRole("button", { name: "Search flights" }));
    expect(alertText()).toBe("Choose a return date after departure.");
  });

  it("sends airport codes from suggestions", async () => {
    const user = userEvent.setup();
    render(<SearchForm initialMode="flights" query={{ origin: "yyz — Toronto Pearson", destination: "BZE — Belize City", startDate: "2027-03-13" }} />);
    await user.click(screen.getByRole("button", { name: "Search flights" }));
    await waitFor(() => expect(push).toHaveBeenCalledTimes(1));
    const url = new URL(push.mock.calls[0][0], "http://localhost");
    expect(url.pathname).toBe("/flights");
    expect(url.searchParams.get("origin")).toBe("YYZ");
    expect(url.searchParams.get("destination")).toBe("BZE");
    expect(url.searchParams.has("endDate")).toBe(false);
  });
});

describe("SearchForm mode switch", () => {
  it("offers only live kinds and switches the form's labels", async () => {
    const user = userEvent.setup();
    render(<SearchForm initialMode="hotels" allowModeSwitch />);
    const tabs = within(screen.getByRole("group", { name: "Booking type" })).getAllByRole("button");
    expect(tabs.map((tab) => tab.textContent?.trim())).toEqual(["Hotels", "Flights", "Cars"]);
    await user.click(screen.getByRole("button", { name: "Flights" }));
    expect(screen.getByRole("button", { name: "Flights" })).toHaveAttribute("aria-pressed", "true");
    expect(screen.getByRole("region", { name: "Flight search" })).toBeInTheDocument();
    expect(screen.getByLabelText("Departure")).toBeInTheDocument();
    await user.click(screen.getByRole("button", { name: "Cars" }));
    expect(screen.getByRole("region", { name: "Car search" })).toBeInTheDocument();
    expect(screen.getByLabelText("Pick-up location")).toBeInTheDocument();
    expect(screen.queryByLabelText("Departure")).toBeNull();
  });

  it("drops a date picked in the other mode, so no stale date label shows over an empty field", async () => {
    const user = userEvent.setup();
    const { container } = render(<SearchForm initialMode="hotels" allowModeSwitch />);
    fireEvent.change(screen.getByLabelText("Check-in"), { target: { value: "2027-02-06" } });
    expect(container.querySelector(".date-display")?.textContent).toBe("Sat, Feb 6");
    await user.click(screen.getByRole("button", { name: "Flights" }));
    expect(screen.getByLabelText("Departure")).toHaveValue("");
    expect(container.querySelector(".date-display")).toBeNull();
  });
});

describe("SearchForm with a past date from an old link", () => {
  it("keeps the typed date and explains the problem instead of searching", async () => {
    const user = userEvent.setup();
    const { container } = render(<SearchForm initialMode="flights" query={{ origin: "YYZ", destination: "BZE", startDate: "2026-11-30" }} />);
    expect(screen.getByLabelText("Departure")).toHaveValue("2026-11-30");
    expect(container.querySelector(".date-display")?.textContent).toBe("Mon, Nov 30");
    await user.click(screen.getByRole("button", { name: "Search flights" }));
    expect(alertText()).toBe("Choose a departure date from today onward.");
    expect(push).not.toHaveBeenCalled();
  });
});

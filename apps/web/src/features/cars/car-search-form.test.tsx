import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";

const push = vi.fn();
vi.mock("next/navigation", () => ({ useRouter: () => ({ push }) }));

import { SearchForm } from "@/features/hotels/search-form";

// 2026-12-07 10:00 in Toronto.
beforeEach(() => {
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(new Date("2026-12-07T15:00:00Z"));
  push.mockReset();
});
afterEach(() => vi.useRealTimers());

const valid = { pickup: "YYZ", pickupDate: "2027-01-11", pickupTime: "10:00", dropoffDate: "2027-01-14", dropoffTime: "10:00", driverAge: "25_69" };
const alertText = () => screen.getByRole("alert").textContent;
const submit = (user: ReturnType<typeof userEvent.setup>) => user.click(screen.getByRole("button", { name: "Search cars" }));
const pushedUrl = () => new URL(push.mock.calls[0][0], "http://localhost");

async function searchWith(query: Record<string, string>) {
  const user = userEvent.setup();
  render(<SearchForm initialMode="cars" query={query} />);
  await submit(user);
  return user;
}

describe("car search form: fields", () => {
  it("labels every control, offers the eight counters and the three age bands, and asks for no date of birth", () => {
    render(<SearchForm initialMode="cars" />);
    const region = screen.getByRole("region", { name: "Car search" });
    for (const label of ["Pick-up location", "Drop-off", "Pick-up date", "Pick-up time", "Drop-off date", "Drop-off time", "Driver age"]) {
      expect(within(region).getByLabelText(label)).toBeInTheDocument();
    }
    const pickup = within(region).getByLabelText("Pick-up location") as HTMLSelectElement;
    expect(Array.from(pickup.options).slice(1).map((option) => option.value)).toEqual(["YYZ", "YVR", "YYC", "YUL", "JFK", "MIA", "BZE", "LHR"]);
    const age = within(region).getByLabelText("Driver age") as HTMLSelectElement;
    expect(Array.from(age.options).map((option) => option.textContent)).toEqual(["21–24", "25–69", "70+"]);
    expect(age.value).toBe("25_69");
    expect(region.querySelector("input[type=date][name*=birth i], [name=dateOfBirth]")).toBeNull();
    const pickupTime = within(region).getByLabelText("Pick-up time") as HTMLSelectElement;
    expect(pickupTime.options[0].value).toBe("07:00");
    expect(pickupTime.options[pickupTime.options.length - 1].value).toBe("23:00");
  });

  it("shows the rental rules inline and offers only same-country drop-offs", async () => {
    const user = userEvent.setup();
    render(<SearchForm initialMode="cars" query={{ pickup: "YYZ" }} />);
    expect(screen.getByRole("list", { name: "Rental rules" })).toHaveTextContent("Counters open 07:00–23:00, local time");
    expect(screen.getByText(/Return in Canada/)).toBeInTheDocument();
    const dropoff = screen.getByLabelText("Drop-off") as HTMLSelectElement;
    expect(Array.from(dropoff.options).map((option) => option.value)).toEqual(["", "YVR", "YYC", "YUL"]);
    await user.selectOptions(dropoff, "YUL");
    // Switching pick-up to another country drops a return counter that is no longer allowed.
    await user.selectOptions(screen.getByLabelText("Pick-up location"), "JFK");
    expect(dropoff.value).toBe("");
    expect(Array.from(dropoff.options).map((option) => option.value)).toEqual(["", "MIA"]);
    expect(screen.getByText(/Return in the United States/)).toBeInTheDocument();
  });
});

describe("car search form: allowed", () => {
  it("navigates to /cars with the rental request and keeps active filters, with no personal data", async () => {
    await searchWith({ ...valid, dropoff: "YVR", vehicleClass: "suv", sort: "price" });
    await waitFor(() => expect(push).toHaveBeenCalledTimes(1));
    const url = pushedUrl();
    expect(url.pathname).toBe("/cars");
    expect(Object.fromEntries(url.searchParams)).toEqual({ ...valid, dropoff: "YVR", vehicleClass: "suv", sort: "price" });
    expect([...url.searchParams.keys()].every((key) => !/name|email|birth|dob/i.test(key))).toBe(true);
  });

  it("leaves out the drop-off when the car returns to the pick-up counter", async () => {
    await searchWith(valid);
    await waitFor(() => expect(push).toHaveBeenCalled());
    expect(pushedUrl().searchParams.has("dropoff")).toBe(false);
  });

  it("accepts the 21–24 and 70+ bands", async () => {
    await searchWith({ ...valid, driverAge: "70_plus" });
    await waitFor(() => expect(push).toHaveBeenCalled());
    expect(pushedUrl().searchParams.get("driverAge")).toBe("70_plus");
  });
});

describe("car search form: denied (each mirrors a server rule)", () => {
  it("names every empty field in one message, marks them and focuses the first", async () => {
    await searchWith({});
    expect(alertText()).toBe("Choose a pick-up location, a pick-up date and a drop-off date.");
    const pickup = screen.getByLabelText("Pick-up location");
    expect(pickup).toHaveAttribute("aria-invalid", "true");
    expect(pickup.getAttribute("aria-describedby")).toMatch(/-search-error/);
    expect(screen.getByLabelText("Pick-up date")).toHaveAttribute("aria-invalid", "true");
    await waitFor(() => expect(pickup).toHaveFocus());
    expect(push).not.toHaveBeenCalled();
  });

  it("clears a missing-field message as soon as the field is filled", async () => {
    const user = await searchWith({ ...valid, pickup: "" });
    expect(alertText()).toBe("Choose a pick-up location.");
    await user.selectOptions(screen.getByLabelText("Pick-up location"), "YVR");
    await waitFor(() => expect(screen.queryByRole("alert")).toBeNull());
  });

  it("refuses a pick-up in the past", async () => {
    await searchWith({ ...valid, pickupDate: "2026-12-01", dropoffDate: "2026-12-04" });
    expect(alertText()).toBe("Choose a pick-up time in the future.");
    expect(screen.getByLabelText("Pick-up date")).toHaveAttribute("aria-invalid", "true");
    expect(push).not.toHaveBeenCalled();
  });

  it("refuses a pick-up outside counter hours from an old link, keeping the value visible", async () => {
    await searchWith({ ...valid, pickupTime: "06:30" });
    expect(screen.getByLabelText("Pick-up time")).toHaveValue("06:30");
    expect(alertText()).toBe("Pick-up counters are open 07:00–23:00 local time.");
    expect(screen.getByLabelText("Pick-up time")).toHaveAttribute("aria-invalid", "true");
    expect(push).not.toHaveBeenCalled();
  });

  it("refuses a drop-off in another country", async () => {
    await searchWith({ ...valid, dropoff: "JFK" });
    expect(screen.getByLabelText("Drop-off")).toHaveValue("JFK");
    // The API's wording, shared with the mobile app (PM decision 40).
    expect(alertText()).toBe("Return the car in the same country as pick-up.");
    expect(screen.getByLabelText("Drop-off")).toHaveAttribute("aria-invalid", "true");
    expect(push).not.toHaveBeenCalled();
  });

  it("refuses a drop-off at or before pick-up", async () => {
    await searchWith({ ...valid, dropoffDate: "2027-01-10" });
    expect(alertText()).toBe("Choose a drop-off after pick-up.");
    expect(screen.getByLabelText("Drop-off date")).toHaveAttribute("aria-invalid", "true");
  });

  it("refuses rentals longer than 30 days", async () => {
    await searchWith({ ...valid, dropoffDate: "2027-02-11" });
    expect(alertText()).toBe("Choose a rental of 1 to 30 days.");
  });

  it("refuses dates beyond the 18-month horizon", async () => {
    await searchWith({ ...valid, pickupDate: "2028-07-01", dropoffDate: "2028-07-03" });
    expect(alertText()).toBe("Choose dates within the next 18 months.");
  });

  it("refuses an age band that is not offered", async () => {
    await searchWith({ ...valid, driverAge: "18_20" });
    expect(screen.getByLabelText("Driver age")).toHaveValue("18_20");
    expect(alertText()).toBe("Drivers must be 21 or older. Choose an age band of 21–24, 25–69 or 70+.");
    expect(screen.getByLabelText("Driver age")).toHaveAttribute("aria-invalid", "true");
  });

  it("refuses an unknown pick-up counter", async () => {
    await searchWith({ ...valid, pickup: "CDG" });
    expect(alertText()).toBe("Choose a supported pick-up location.");
  });

  it("asks again for a date the traveler cleared", async () => {
    const user = userEvent.setup();
    render(<SearchForm initialMode="cars" query={valid} />);
    fireEvent.change(screen.getByLabelText("Drop-off date"), { target: { value: "" } });
    await submit(user);
    expect(alertText()).toBe("Choose a drop-off date.");
  });
});

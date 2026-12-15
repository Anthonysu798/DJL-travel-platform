// Contract v1.2.6: checkout asks for the traveler details a supplier needs only when the quote says so
// (Quote.travelerRequirements). Mock quotes carry none, so checkout stays as it was.
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { render, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";

const quote = vi.fn();
const purchase = vi.fn();
vi.mock("@/lib/http", async (original) => ({
  ...(await original<typeof import("@/lib/http")>()),
  client: { quote: (...args: unknown[]) => quote(...args), purchase: (...args: unknown[]) => purchase(...args) },
}));

import type { Quote, TravelerRequirements } from "@contract";
import { ApiError } from "@/lib/http";
import { offer } from "@/test/fixtures";
import { CheckoutForm } from "./checkout-form";
import { bornOnProblem, nameProblem, normalizePhone, phoneProblem, splitName, travelerDetailMessages as messages } from "./passenger-details";

const scope = globalThis as { ResizeObserver?: unknown };
scope.ResizeObserver ??= class { observe() {} unobserve() {} disconnect() {} };

const flight = offer("flight");
const hotel = offer("hotel");
const flightRequirements: TravelerRequirements = { travelers: 2, fields: ["title", "givenName", "familyName", "gender", "bornOn"],
  contact: ["contactEmail", "contactPhone"], bornOnEarliest: "1907-02-07", bornOnLatest: "2009-02-07" };
const hotelRequirements: TravelerRequirements = { travelers: 1, fields: ["givenName", "familyName"], contact: ["contactEmail", "contactPhone"] };
const quoteFor = (selected: typeof flight, travelerRequirements?: TravelerRequirements): Quote => ({
  id: "quote-1", offerId: selected.id, currency: "USD", totalMinor: selected.totalMinor, expiresAt: "2099-01-01T00:00:00Z", terms: selected.terms,
  ...(travelerRequirements ? { travelerRequirements } : {}),
});
const assign = vi.fn();
const errorFor = (id: string) => document.getElementById(`${id}-error`)?.textContent ?? null;

beforeEach(() => {
  sessionStorage.clear();
  quote.mockReset();
  purchase.mockReset().mockResolvedValue({ id: "6f1c2a7e-1111-4222-8333-944455556666" });
  vi.stubGlobal("location", { ...window.location, assign, search: "", pathname: "/checkout" });
});
afterEach(() => vi.unstubAllGlobals());

function renderCheckout(selected: typeof flight, account: { name?: string; email?: string } = { name: "Ada Byron Lovelace", email: "ada@example.com" }) {
  render(<CheckoutForm offer={selected} quoteRequest={{ offerId: selected.id, startDate: "2027-02-07", quantity: 2 }}
    account={{ saved: true, ...account }} storageKey="djl.checkout.passengers" back="/flights" />);
}

async function reachPayment(user: ReturnType<typeof userEvent.setup>) {
  await user.click(screen.getByRole("button", { name: "Check final price" }));
  await screen.findByRole("heading", { name: "Review final price" });
}
const pay = async (user: ReturnType<typeof userEvent.setup>) => {
  await user.click(screen.getByRole("checkbox", { name: /I accept the total/ }));
  await user.click(screen.getByRole("button", { name: /^Pay / }));
};

describe("checkout asks for supplier traveler details only when the quote needs them", () => {
  it("a quote without requirements keeps today's fields and sends no travelers", async () => {
    quote.mockResolvedValue(quoteFor(flight));
    const user = userEvent.setup();
    renderCheckout(flight);
    await reachPayment(user);
    expect(screen.queryByRole("heading", { name: "Passenger details" })).toBeNull();
    expect(screen.queryByLabelText("Date of birth")).toBeNull();
    expect(screen.queryByLabelText("Phone number")).toBeNull();
    expect(screen.getByLabelText("Traveler name (optional)")).toBeInTheDocument();
    expect(screen.getByLabelText("Contact email (optional)")).toBeInTheDocument();
    await pay(user);
    const body = purchase.mock.calls[0][0];
    expect(body).not.toHaveProperty("travelers");
    expect(body).not.toHaveProperty("contactPhone");
  });

  it("a flight asks every passenger for title, names, gender and date of birth, plus a phone, and sends them", async () => {
    quote.mockResolvedValue(quoteFor(flight, flightRequirements));
    const user = userEvent.setup();
    renderCheckout(flight);
    await reachPayment(user);
    expect(screen.getByRole("heading", { name: "Passenger details" })).toBeInTheDocument();
    expect(screen.queryByLabelText("Traveler name (optional)")).toBeNull();
    expect(screen.getByLabelText("Contact email")).toHaveValue("ada@example.com");
    const first = screen.getByRole("group", { name: "Passenger 1" });
    const second = screen.getByRole("group", { name: "Passenger 2" });
    // Saved details prefill the lead passenger only.
    expect(within(first).getByLabelText("Given names")).toHaveValue("Ada Byron");
    expect(within(first).getByLabelText("Family name")).toHaveValue("Lovelace");
    expect(within(second).getByLabelText("Given names")).toHaveValue("");
    expect(within(first).getAllByRole("option").map((option) => option.textContent)).toEqual(
      ["Select", "Mr", "Ms", "Mrs", "Miss", "Dr", "Select", "Male", "Female"]);

    // Client validation with the API's sentences; nothing is sent.
    await pay(user);
    expect(purchase).not.toHaveBeenCalled();
    expect(errorFor("checkout-travelers-0-title")).toBe(messages.titleMissing);
    expect(errorFor("checkout-travelers-1-givenName")).toBe(messages.givenNameMissing);
    expect(errorFor("checkout-travelers-0-bornOn")).toBe(messages.bornOnInvalid);
    expect(errorFor("checkout-phone")).toBe(messages.phoneInvalid);

    const fill = async (group: HTMLElement, title: string, given: string, family: string, gender: string, bornOn: string) => {
      await user.selectOptions(within(group).getByLabelText("Title"), title);
      const givenInput = within(group).getByLabelText("Given names");
      await user.clear(givenInput); await user.type(givenInput, given);
      const familyInput = within(group).getByLabelText("Family name");
      await user.clear(familyInput); await user.type(familyInput, family);
      await user.selectOptions(within(group).getByLabelText("Gender"), gender);
      await user.type(within(group).getByLabelText("Date of birth"), bornOn);
    };
    await fill(first, "Ms", "Ada", "Lovelace", "Female", "1990-05-01");
    await fill(second, "Mr", "Alan", "Turing", "Male", "2015-06-23");
    await user.type(screen.getByLabelText("Phone number"), "+1 (416) 555-0100");
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    expect(purchase).not.toHaveBeenCalled();
    expect(errorFor("checkout-travelers-1-bornOn")).toBe(messages.bornOnTooLate);
    const born = within(second).getByLabelText("Date of birth");
    await user.clear(born); await user.type(born, "1985-06-23");
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    expect(purchase).toHaveBeenCalledTimes(1);
    const [body] = purchase.mock.calls[0];
    expect(body.travelers).toEqual([
      { title: "ms", givenName: "Ada", familyName: "Lovelace", gender: "f", bornOn: "1990-05-01" },
      { title: "mr", givenName: "Alan", familyName: "Turing", gender: "m", bornOn: "1985-06-23" },
    ]);
    expect(body.contactPhone).toBe("+14165550100");
    expect(body.contactEmail).toBe("ada@example.com");
    expect(body).not.toHaveProperty("passengerName");
  }, 30_000);

  it("a hotel asks the lead guest's names and a phone, never a date of birth or title", async () => {
    quote.mockResolvedValue(quoteFor(hotel, hotelRequirements));
    const user = userEvent.setup();
    renderCheckout(hotel, { name: "Ada Lovelace", email: "" });
    await reachPayment(user);
    const lead = screen.getByRole("group", { name: "Lead guest" });
    expect(within(lead).queryByLabelText("Date of birth")).toBeNull();
    expect(within(lead).queryByLabelText("Title")).toBeNull();
    expect(within(lead).queryByLabelText("Gender")).toBeNull();
    expect(screen.queryByRole("group", { name: "Passenger 2" })).toBeNull();
    await pay(user);
    expect(errorFor("checkout-email")).toBe(messages.contactEmailMissing);
    await user.type(screen.getByLabelText("Contact email"), "ada@example.com");
    await user.type(screen.getByLabelText("Phone number"), "+44 20 7946 0000");
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    expect(purchase.mock.calls[0][0].travelers).toEqual([{ givenName: "Ada", familyName: "Lovelace" }]);
    expect(purchase.mock.calls[0][0].contactPhone).toBe("+442079460000");
  });

  it("a server refusal that names a traveler field lands on that input and focuses it", async () => {
    quote.mockResolvedValue(quoteFor(hotel, hotelRequirements));
    purchase.mockRejectedValueOnce(new ApiError(400, "INVALID_TRAVELER", messages.nameHidden, { field: "travelers[0].familyName" }));
    const user = userEvent.setup();
    renderCheckout(hotel);
    await reachPayment(user);
    await user.type(screen.getByLabelText("Phone number"), "+14165550100");
    await pay(user);
    expect(errorFor("checkout-travelers-0-familyName")).toBe(messages.nameHidden);
    expect(document.activeElement).toBe(screen.getByLabelText("Family name"));
    purchase.mockRejectedValueOnce(new ApiError(400, "INVALID_TRAVELER", messages.phoneInvalid, { field: "contactPhone" }));
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    expect(errorFor("checkout-phone")).toBe(messages.phoneInvalid);
    expect(document.activeElement).toBe(screen.getByLabelText("Phone number"));
  });
});

describe("passenger detail rules mirror the API", () => {
  it("names, dates, phones and the saved-name split", () => {
    expect(nameProblem("  ", messages.givenNameMissing)).toBe(messages.givenNameMissing);
    expect(nameProblem("Ada​Lovelace", messages.givenNameMissing)).toBe(messages.nameHidden);
    expect(nameProblem("x".repeat(61), messages.givenNameMissing)).toBe(messages.nameLong);
    expect(nameProblem(" " + "x".repeat(60) + " ", messages.givenNameMissing)).toBeUndefined();
    const range = { bornOnEarliest: "1907-02-07", bornOnLatest: "2009-02-07" };
    expect(bornOnProblem("2009-02-07", range)).toBeUndefined();
    expect(bornOnProblem("2009-02-08", range)).toBe(messages.bornOnTooLate);
    expect(bornOnProblem("1907-02-06", range)).toBe(messages.bornOnInvalid);
    expect(bornOnProblem("1990-02-30", range)).toBe(messages.bornOnInvalid);
    expect(normalizePhone("+1 (416) 555-01.00")).toBe("+14165550100");
    expect(phoneProblem("416 555 0100")).toBe(messages.phoneInvalid);
    expect(phoneProblem("+1 416 555 0100")).toBeUndefined();
    expect(splitName("Ada Byron  Lovelace")).toEqual({ givenName: "Ada Byron", familyName: "Lovelace" });
    expect(splitName("Cher")).toEqual({ givenName: "Cher", familyName: "" });
  });
});

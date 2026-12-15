import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { act, cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";

const quote = vi.fn();
const purchase = vi.fn();
vi.mock("@/lib/http", async (original) => ({
  ...(await original<typeof import("@/lib/http")>()),
  client: { quote: (...args: unknown[]) => quote(...args), purchase: (...args: unknown[]) => purchase(...args) },
}));

import type { Quote } from "@contract";
import { ApiError } from "@/lib/http";
import { carTraveler, carView } from "@/features/products/car-view";
import { offer } from "@/test/fixtures";
import { checkoutRules, checkoutTarget, CheckoutForm, conflictRefusal, contactEmailPattern, dateLabel, optionalTraveler, quoteExpiryLabel, terminalRefusal, travelerNameProblem, watchedExpiry } from "./checkout-form";

// Radix Checkbox measures itself; jsdom has no ResizeObserver.
const scope = globalThis as { ResizeObserver?: unknown };
scope.ResizeObserver ??= class { observe() {} unobserve() {} disconnect() {} };

const car = offer("car");
const quoteRequest = { offerId: car.id, startDate: "2027-01-11", endDate: "2027-01-14", quantity: 1, ...carView.quoteFields!(car.details, {}) };
const freshQuote = (overrides: Partial<Quote> = {}): Quote => ({
  id: "quote-1", offerId: car.id, currency: "USD", totalMinor: car.totalMinor, expiresAt: "2027-01-01T00:00:00Z", terms: car.terms, ...overrides,
});
const assign = vi.fn();
const plain = (value: string | null | undefined) => (value ?? "").replace(/[  ]/g, " ").trim();
const errorFor = (id: string) => document.getElementById(`${id}-error`)?.textContent ?? null;

beforeEach(() => {
  sessionStorage.clear();
  quote.mockReset().mockResolvedValue(freshQuote());
  purchase.mockReset().mockResolvedValue({ id: "6f1c2a7e-1111-4222-8333-944455556666" });
  vi.stubGlobal("location", { ...window.location, assign, search: "", pathname: "/checkout" });
});
afterEach(() => { vi.unstubAllGlobals(); vi.useRealTimers(); });

function renderCar(account = {} as { name?: string; email?: string }) {
  render(<CheckoutForm offer={car} quoteRequest={quoteRequest} account={{ saved: false, ...account }} storageKey="djl.checkout.test" back="/cars?pickup=YYZ"
    traveler={carTraveler} note={carView.checkoutNote!(car)} />);
}

async function reachPayment(user: ReturnType<typeof userEvent.setup>) {
  await user.click(screen.getByRole("button", { name: "Check final price" }));
  await screen.findByRole("heading", { name: "Review final price" });
}

async function accept(user: ReturnType<typeof userEvent.setup>) {
  await user.click(screen.getByRole("checkbox", { name: /I accept the total/ }));
}

describe("changing the mock payment during verification", () => {
  const challenge = "Confirm the mock payment verification below.";
  const refusal = "Complete the mock payment verification and retry.";
  async function requestVerification() {
    purchase.mockRejectedValueOnce(new ApiError(402, "PAYMENT_STEP_UP_REQUIRED", refusal));
    const user = userEvent.setup();
    renderCar({ name: "Test Driver" });
    await reachPayment(user);
    const select = screen.getByLabelText("Mock payment method");
    await user.selectOptions(select, "tok_mock_step_up");
    await accept(user);
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    expect(await screen.findByRole("button", { name: "Verify and pay" })).toBeDisabled();
    expect(purchase.mock.calls[0][0].paymentToken).toBe("tok_mock_step_up");
    return { user, select };
  }

  it("shows the challenged selection, one instruction and a fresh consent gate", async () => {
    const { user, select } = await requestVerification();
    expect(select).toHaveValue("tok_mock_step_up");
    expect(screen.getByText(challenge)).toBeVisible();
    expect(screen.queryByText(refusal)).toBeNull();
    expect(screen.getByRole("checkbox", { name: /I accept/ })).not.toBeChecked();
    await accept(user);
    await user.click(screen.getByRole("button", { name: "Verify and pay" }));
    expect(purchase.mock.calls[1][0].paymentToken).toBe("tok_mock_step_up_complete");
    expect(purchase.mock.calls[1][1]).toBe(purchase.mock.calls[0][1]);
  });

  it("clears the abandoned challenge and never applies its completion to another method", async () => {
    const { user, select } = await requestVerification();
    await user.selectOptions(select, "tok_mock_success");
    expect(screen.queryByText(challenge)).toBeNull();
    expect(screen.queryByText(refusal)).toBeNull();
    expect(screen.queryByRole("button", { name: "Verify and pay" })).toBeNull();
    expect(screen.getByRole("button", { name: /^Pay / })).toBeDisabled();
    expect(purchase).toHaveBeenCalledTimes(1);
    await accept(user);
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    expect(purchase.mock.calls[1][0].paymentToken).toBe("tok_mock_success");
  });

  it("does not carry a verification into a new quote after server expiry", async () => {
    const { user } = await requestVerification();
    purchase.mockRejectedValueOnce(new ApiError(409, "QUOTE_EXPIRED", "Request a new quote."));
    await accept(user);
    await user.click(screen.getByRole("button", { name: "Verify and pay" }));
    await user.click(await screen.findByRole("button", { name: "Check again" }));
    await screen.findByRole("heading", { name: "Review final price" });
    expect(screen.queryByRole("button", { name: "Verify and pay" })).toBeNull();
    expect(screen.getByRole("button", { name: /^Pay / })).toBeDisabled();
    expect(screen.queryByText(challenge)).toBeNull();
  });
});

describe("car checkout: quote", () => {
  it("sends the car fields the server rebuilds the offer from, and no price", async () => {
    const user = userEvent.setup();
    renderCar();
    await reachPayment(user);
    expect(quote).toHaveBeenCalledWith({
      offerId: "car-refundable", startDate: "2027-01-11", endDate: "2027-01-14", quantity: 1,
      pickup: "YYZ", dropoff: "YYZ", pickupDate: "2027-01-11", pickupTime: "10:00", dropoffDate: "2027-01-14", dropoffTime: "10:00", driverAge: "25_69",
    });
    expect(JSON.stringify(quote.mock.calls[0][0])).not.toMatch(/Minor/);
    expect(plain(screen.getByText(/deposit is held on a card at the counter/).textContent)).toMatch(/^A CAD 200\.00 deposit/);
  });

  it("shows a repriced total and asks for acceptance (car-reprice)", async () => {
    quote.mockResolvedValueOnce(freshQuote({ totalMinor: 17133 }));
    const user = userEvent.setup();
    renderCar();
    await reachPayment(user);
    expect(plain(screen.getByRole("status").textContent)).toBe("The price changed from USD 132.21 to USD 171.33. Review and accept the updated total to continue.");
  });

  it("offers a different option when the vehicle class sold out (car-sold-out)", async () => {
    quote.mockRejectedValueOnce(new ApiError(409, "SOLD_OUT", "This vehicle class is no longer available."));
    const user = userEvent.setup();
    renderCar();
    await user.click(screen.getByRole("button", { name: "Check final price" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("This vehicle class is no longer available.");
    expect(screen.getByRole("link", { name: "Choose a different option" })).toHaveAttribute("href", "/cars?pickup=YYZ");
  });

  it("lets the traveler retry when the supplier is unavailable (car-unavailable)", async () => {
    quote.mockRejectedValueOnce(new ApiError(503, "SUPPLIER_UNAVAILABLE", "The supplier is unavailable. Try again."));
    const user = userEvent.setup();
    renderCar();
    await user.click(screen.getByRole("button", { name: "Check final price" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("The supplier is unavailable.");
    await user.click(screen.getByRole("button", { name: "Check again" }));
    await screen.findByRole("heading", { name: "Review final price" });
  });
});

describe("car checkout: lead driver", () => {
  it("labels the field as the name on the licence, required, capped at 80 characters", async () => {
    const user = userEvent.setup();
    renderCar();
    await reachPayment(user);
    const name = screen.getByLabelText("Lead driver's name") as HTMLInputElement;
    expect(name.required).toBe(true);
    expect(name.maxLength).toBe(80);
    expect(name.getAttribute("aria-describedby")).toContain("checkout-name-hint");
    expect(screen.getByText("Exactly as written on their driving licence")).toBeInTheDocument();
  });

  it("refuses an empty or whitespace-only name before paying", async () => {
    const user = userEvent.setup();
    renderCar();
    await reachPayment(user);
    await accept(user);
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    expect(errorFor("checkout-name")).toBe("Enter the lead driver's name as it appears on their licence.");
    await user.type(screen.getByLabelText("Lead driver's name"), "   ");
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    expect(errorFor("checkout-name")).toBe("Enter the lead driver's name as it appears on their licence.");
    expect(purchase).not.toHaveBeenCalled();
  });

  it("refuses hidden characters the booking API rejects", async () => {
    const user = userEvent.setup();
    renderCar();
    await reachPayment(user);
    await accept(user);
    await user.type(screen.getByLabelText("Lead driver's name"), "Avery​Driver");
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    expect(errorFor("checkout-name")).toBe("Enter the lead driver's name as it appears on their licence (up to 80 characters).");
    expect(purchase).not.toHaveBeenCalled();
  });

  it("refuses a contact email the server would refuse, and allows leaving it blank", async () => {
    expect(contactEmailPattern.test("avery@example")).toBe(false);
    const user = userEvent.setup();
    renderCar();
    await reachPayment(user);
    await accept(user);
    await user.type(screen.getByLabelText("Lead driver's name"), "Avery Driver");
    await user.type(screen.getByLabelText("Contact email (optional)"), "avery@example");
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    expect(errorFor("checkout-email")).toBe("Enter a contact email like name@example.com, or leave it blank.");
    expect(purchase).not.toHaveBeenCalled();
    await user.clear(screen.getByLabelText("Contact email (optional)"));
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    await waitFor(() => expect(purchase).toHaveBeenCalledTimes(1));
    expect(purchase.mock.calls[0][0]).toEqual({ quoteId: "quote-1", acceptedTotalMinor: 13221, paymentToken: "tok_mock_success", passengerName: "Avery Driver" });
    expect(assign).toHaveBeenCalledWith("/trips/6f1c2a7e-1111-4222-8333-944455556666");
  });

  it("sends the trimmed name and email and shows a server refusal on the name field", async () => {
    purchase.mockRejectedValueOnce(new ApiError(400, "INVALID_TRAVELER", "Enter the lead driver's name as it appears on their licence (up to 80 characters)."));
    const user = userEvent.setup();
    renderCar();
    await reachPayment(user);
    await accept(user);
    await user.type(screen.getByLabelText("Lead driver's name"), "  Avery Driver ");
    await user.type(screen.getByLabelText("Contact email (optional)"), "avery@example.test");
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    await waitFor(() => expect(purchase).toHaveBeenCalled());
    expect(purchase.mock.calls[0][0]).toMatchObject({ passengerName: "Avery Driver", contactEmail: "avery@example.test" });
    await waitFor(() => expect(errorFor("checkout-name")).toBe("Enter the lead driver's name as it appears on their licence (up to 80 characters)."));
    expect(screen.getByLabelText("Lead driver's name")).toHaveAttribute("aria-invalid", "true");
  });
});

describe("hotel and flight checkout keep an optional name", () => {
  it("does not require a traveler name without a kind rule", async () => {
    const hotel = offer("hotel");
    const user = userEvent.setup();
    render(<CheckoutForm offer={hotel} quoteRequest={{ offerId: hotel.id, startDate: "2027-02-06", endDate: "2027-02-08", quantity: 2 }} account={{ saved: false }}
      storageKey="djl.checkout.hotel" back="/hotels" />);
    await user.click(screen.getByRole("button", { name: "Check final price" }));
    await screen.findByRole("heading", { name: "Review final price" });
    const name = screen.getByLabelText("Traveler name (optional)") as HTMLInputElement;
    expect(name.required).toBe(false);
    expect(name.maxLength).toBe(90);
    await accept(user);
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    await waitFor(() => expect(purchase).toHaveBeenCalled());
    expect(purchase.mock.calls[0][0]).not.toHaveProperty("passengerName");
  });
});

// PM decision 40: the hotel and flight traveler name gets the mobile app's rules and wording (no line breaks or
// hidden characters, 2 to 90 characters when given); the car lead driver keeps the API's wording for every refusal.
describe("traveler name rules and wording match the mobile app (PM decision 40)", () => {
  const kinds = [
    ["hotel", { offerId: offer("hotel").id, startDate: "2027-02-06", endDate: "2027-02-08", quantity: 2 }],
    ["flight", { offerId: offer("flight").id, startDate: "2027-03-13", quantity: 2 }],
  ] as const;

  async function payWithName(kind: "hotel" | "flight", request: object, name: string | null, account: { name?: string } = {}) {
    const item = offer(kind);
    const user = userEvent.setup();
    render(<CheckoutForm offer={item} quoteRequest={request as never} account={{ saved: false, ...account }} storageKey={`djl.checkout.${kind}`} back={`/${kind}s`} />);
    await user.click(screen.getByRole("button", { name: "Check final price" }));
    await screen.findByRole("heading", { name: "Review final price" });
    const field = screen.getByLabelText("Traveler name (optional)");
    if (name !== null) fireEvent.change(field, { target: { value: name } });
    await accept(user);
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    return field;
  }

  for (const [kind, request] of kinds) {
    it(`${kind}: refuses line breaks and hidden characters with the mobile wording, before paying`, async () => {
      // A text input drops line feeds itself; a tab, a zero-width space and a bidi override reach the rule.
      for (const name of ["Avery\u200bTraveler", "Avery\tTraveler", "Avery\u202eTraveler"]) {
        cleanup();
        const field = await payWithName(kind, request, name);
        expect(errorFor("checkout-name")).toBe("Remove line breaks and hidden characters from the name.");
        expect(field).toHaveAttribute("aria-invalid", "true");
        await waitFor(() => expect(field).toHaveFocus());
      }
      expect(purchase).not.toHaveBeenCalled();
    });

    it(`${kind}: refuses a one-character name (after trimming) with the mobile wording, before paying`, async () => {
      for (const name of ["A", "  A  "]) {
        cleanup();
        await payWithName(kind, request, name);
        expect(errorFor("checkout-name")).toBe("Enter at least 2 characters for the traveler name.");
      }
      expect(purchase).not.toHaveBeenCalled();
    });

    it(`${kind}: a saved name over 90 characters filled in gets the mobile wording, before paying`, async () => {
      await payWithName(kind, request, null, { name: "A".repeat(91) });
      expect(errorFor("checkout-name")).toBe("Use 90 characters or fewer.");
      expect(purchase).not.toHaveBeenCalled();
    });

    it(`${kind}: allows a blank name and a 2-character name, and sends the trimmed name`, async () => {
      await payWithName(kind, request, "  Al ");
      await waitFor(() => expect(purchase).toHaveBeenCalledTimes(1));
      expect(errorFor("checkout-name")).toBeNull();
      expect(purchase.mock.calls[0][0]).toMatchObject({ passengerName: "Al" });
      cleanup();
      await payWithName(kind, request, "");
      await waitFor(() => expect(purchase).toHaveBeenCalledTimes(2));
      expect(purchase.mock.calls[1][0]).not.toHaveProperty("passengerName");
    });

    it(`${kind}: a server name refusal the client rules did not find keeps the server's message`, async () => {
      purchase.mockRejectedValueOnce(new ApiError(400, "INVALID_TRAVELER", "Enter a valid passenger name.", { field: "passengerName" }));
      await payWithName(kind, request, "Avery Traveler");
      await waitFor(() => expect(errorFor("checkout-name")).toBe("Enter a valid passenger name."));
    });
  }

  it("the rules read names in the mobile order: hidden characters, then too short, then too long", () => {
    expect(travelerNameProblem(optionalTraveler, "A\u200b")).toBe("Remove line breaks and hidden characters from the name.");
    expect(travelerNameProblem(optionalTraveler, "A")).toBe("Enter at least 2 characters for the traveler name.");
    expect(travelerNameProblem(optionalTraveler, "A".repeat(91))).toBe("Use 90 characters or fewer.");
    expect(travelerNameProblem(optionalTraveler, "A".repeat(90))).toBeUndefined();
    expect(travelerNameProblem(optionalTraveler, "Al")).toBeUndefined();
    expect(checkoutRules(optionalTraveler).name.tooLong).toBe("Use 90 characters or fewer.");
  });

  it("car lead driver: the API's wording for missing, hidden characters and too long (a typed or a filled-in name)", () => {
    const invalid = "Enter the lead driver's name as it appears on their licence (up to 80 characters).";
    expect(carTraveler.missing).toBe("Enter the lead driver's name as it appears on their licence.");
    expect(checkoutRules(carTraveler).name.missing).toBe(carTraveler.missing);
    expect(checkoutRules(carTraveler).name.tooLong).toBe(invalid);
    expect(travelerNameProblem(carTraveler, "A".repeat(81))).toBe(invalid);
    expect(travelerNameProblem(carTraveler, "Avery\u200bDriver")).toBe(invalid);
    expect(travelerNameProblem(carTraveler, "A")).toBeUndefined();
    expect(travelerNameProblem(carTraveler, "A".repeat(80))).toBeUndefined();
  });

  it("car lead driver: a saved name over 80 characters filled in is refused with the API's wording, before paying", async () => {
    const user = userEvent.setup();
    renderCar({ name: "A".repeat(85) });
    await reachPayment(user);
    await accept(user);
    await user.click(screen.getByRole("button", { name: /^Pay USD/ }));
    expect(errorFor("checkout-name")).toBe("Enter the lead driver's name as it appears on their licence (up to 80 characters).");
    expect(purchase).not.toHaveBeenCalled();
  });
});

describe("server field errors (Error.error.field, contract v1.2)", () => {
  it("maps each named field to its input, with car dates per the pickupDate|startDate / dropoffDate|endDate rule", () => {
    expect(checkoutTarget("passengerName")).toBe("name");
    expect(checkoutTarget("contactEmail")).toBe("email");
    for (const field of ["pickupDate", "startDate", "pickupTime"]) expect(checkoutTarget(field)).toBe("startDate");
    for (const field of ["dropoffDate", "endDate", "dropoffTime"]) expect(checkoutTarget(field)).toBe("endDate");
    for (const field of ["quantity", "acceptedTotalMinor", "", undefined, "__proto__"]) expect(checkoutTarget(field)).toBeUndefined();
    expect([dateLabel("car", "startDate"), dateLabel("car", "endDate")]).toEqual(["pick-up date", "drop-off date"]);
    expect([dateLabel("hotel", "startDate"), dateLabel("flight", "endDate"), dateLabel("cruise", "startDate")]).toEqual(["check-in date", "return date", "start date"]);
  });

  it("puts a passengerName refusal on the lead driver input whatever the message", async () => {
    purchase.mockRejectedValueOnce(new ApiError(400, "INVALID_TRAVELER", "Use 80 characters or fewer.", { field: "passengerName" }));
    const user = userEvent.setup();
    renderCar();
    await reachPayment(user);
    await accept(user);
    await user.type(screen.getByLabelText("Lead driver's name"), "Avery Driver");
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    await waitFor(() => expect(screen.getByLabelText("Lead driver's name")).toHaveAttribute("aria-invalid", "true"));
    expect(screen.getByLabelText("Lead driver's name")).toHaveFocus();
    expect(screen.queryByRole("alert", { name: /passengerName/ })).toBeNull();
    expect(document.body.textContent).not.toContain("passengerName");
  });

  it("puts a contactEmail refusal on the email input even when the message differs", async () => {
    purchase.mockRejectedValueOnce(new ApiError(400, "INVALID_TRAVELER", "That email cannot be used.", { field: "contactEmail" }));
    const user = userEvent.setup();
    renderCar();
    await reachPayment(user);
    await accept(user);
    await user.type(screen.getByLabelText("Lead driver's name"), "Avery Driver");
    await user.type(screen.getByLabelText("Contact email (optional)"), "avery@example.test");
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    await waitFor(() => expect(errorFor("checkout-email")).toBe("Enter a contact email like name@example.com, or leave it blank."));
    expect(screen.getByLabelText("Contact email (optional)")).toHaveFocus();
    expect(errorFor("checkout-name")).toBeNull();
  });

  it("links a pickupDate refusal on purchase back to the search to change the pick-up date, never printing the field", async () => {
    purchase.mockRejectedValueOnce(new ApiError(409, "INVALID_DATES", "Pick-up has already started. Choose new dates.", { field: "pickupDate" }));
    const user = userEvent.setup();
    renderCar();
    await reachPayment(user);
    await accept(user);
    await user.type(screen.getByLabelText("Lead driver's name"), "Avery Driver");
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    const alert = await screen.findByRole("alert");
    expect(alert).toHaveTextContent("Pick-up has already started. Choose new dates.");
    expect(within(alert).getByRole("link", { name: "Change the pick-up date" })).toHaveAttribute("href", "/cars?pickup=YYZ");
    expect(document.body.textContent).not.toContain("pickupDate");
    expect(assign).not.toHaveBeenCalled();
  });

  it("links an endDate quote refusal to the drop-off date (the startDate/endDate aliases follow the same rule)", async () => {
    quote.mockRejectedValueOnce(new ApiError(400, "INVALID_DATES", "A rental is at most 30 days.", { field: "endDate" }));
    const user = userEvent.setup();
    renderCar();
    await user.click(screen.getByRole("button", { name: "Check final price" }));
    const alert = await screen.findByRole("alert");
    expect(within(alert).getByRole("link", { name: "Change the drop-off date" })).toHaveAttribute("href", "/cars?pickup=YYZ");
    expect(document.body.textContent).not.toContain("endDate");
  });

  it("keeps a refusal naming another field as a plain notice with no date link", async () => {
    quote.mockRejectedValueOnce(new ApiError(400, "INVALID_QUANTITY", "A car rental has one driver.", { field: "quantity" }));
    const user = userEvent.setup();
    renderCar();
    await user.click(screen.getByRole("button", { name: "Check final price" }));
    const alert = await screen.findByRole("alert");
    expect(alert).toHaveTextContent("A car rental has one driver.");
    expect(within(alert).queryByRole("link")).toBeNull();
    expect(document.body.textContent).not.toContain("quantity");
  });
});

describe("Retry-After on 429 and 503", () => {
  const advance = async (ms: number) => { await act(async () => { await vi.advanceTimersByTimeAsync(ms); }); };

  it("disables Pay with a visible countdown after a 429, then re-enables it", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    purchase.mockRejectedValueOnce(new ApiError(429, "RATE_LIMITED", "Too many requests. Try again shortly.", { retryAfter: 3 }));
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    renderCar();
    await reachPayment(user);
    await accept(user);
    await user.type(screen.getByLabelText("Lead driver's name"), "Avery Driver");
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    await screen.findByText("Try again in 3 seconds.");
    const pay = screen.getByRole("button", { name: /^Pay / });
    expect(pay).toBeDisabled();
    expect(pay).toHaveAttribute("aria-describedby", "checkout-retry");
    // PM decision 53: the notice says only "Too many attempts."; the countdown gives the time.
    expect(screen.getByRole("alert")).toHaveTextContent(/^Too many attempts\.$/);
    await advance(1000);
    expect(screen.getByText("Try again in 2 seconds.")).toBeInTheDocument();
    await advance(2000);
    expect(screen.queryByText(/Try again in/)).toBeNull();
    expect(screen.getByRole("button", { name: /^Pay / })).toBeEnabled();
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    await waitFor(() => expect(purchase).toHaveBeenCalledTimes(2));
  });

  it("disables Check again during a 503 Retry-After on the quote", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    quote.mockRejectedValueOnce(new ApiError(503, "SUPPLIER_UNAVAILABLE", "The supplier is unavailable. Try again.", { retryAfter: 5 }));
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    renderCar();
    await user.click(screen.getByRole("button", { name: "Check final price" }));
    await screen.findByText("Try again in 5 seconds.");
    expect(screen.getByRole("button", { name: "Check again" })).toBeDisabled();
    await advance(5000);
    expect(screen.getByRole("button", { name: "Check again" })).toBeEnabled();
    expect(screen.queryByText(/Try again in/)).toBeNull();
  });

  it("does not hold the button when a 429 carries no Retry-After, or for other statuses", async () => {
    quote.mockRejectedValueOnce(new ApiError(429, "RATE_LIMITED", "Too many requests."));
    const user = userEvent.setup();
    renderCar();
    await user.click(screen.getByRole("button", { name: "Check final price" }));
    // PM decision 53: without Retry-After the notice asks the traveler to wait (no countdown to give the time).
    expect(await screen.findByRole("alert")).toHaveTextContent(/^Too many attempts\. Wait a few minutes, then try again\.$/);
    expect(screen.getByRole("button", { name: "Check again" })).toBeEnabled();
    expect(screen.queryByText(/Try again in/)).toBeNull();
  });

  // PM decision 54: PROVIDER_UNAVAILABLE has its own traveler sentence, with its Retry-After countdown when one is sent.
  it("words PROVIDER_UNAVAILABLE as the travel partner not answering", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    quote.mockRejectedValueOnce(new ApiError(503, "PROVIDER_UNAVAILABLE", "The provider is temporarily unavailable.", { retryAfter: 4 }));
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    renderCar();
    await user.click(screen.getByRole("button", { name: "Check final price" }));
    expect(await screen.findByRole("alert")).toHaveTextContent(/^Our travel partner is not answering\. Try again in a moment\.$/);
    expect(screen.getByText("Try again in 4 seconds.")).toBeInTheDocument();
    expect(document.body.textContent).not.toContain("The provider is temporarily unavailable.");
  });
});

describe("car checkout: cancellation terms and quote expiry (v1.2.2)", () => {
  beforeEach(() => {
    vi.useFakeTimers({ toFake: ["Date"], shouldAdvanceTime: true });
    vi.setSystemTime(new Date("2027-01-10T20:00:00Z"));
  });

  it("inside the late window states the quote's tier with the currency code, never a passed free deadline", async () => {
    quote.mockResolvedValueOnce({ ...freshQuote({ expiresAt: "2027-01-10T20:05:00Z" }), details: { cancellation: { tier: "late", feeMinor: 1500, deadlineAt: "2027-01-11T15:00:00.000Z", lateFeeMinor: 1500 } } } as Quote);
    const user = userEvent.setup();
    renderCar();
    await reachPayment(user);
    const line = document.querySelector(".cancel-tier")!;
    expect(line).toHaveAttribute("data-tier", "late");
    expect(plain(line.textContent)).toBe("Free cancellation ended. Cancelling before pick-up costs USD 15.00.");
    expect(document.body.textContent).not.toMatch(/Free cancellation until (Sun|Sat|Mon)/);
  });

  it("free tier before the deadline: the deadline by place and the late fee in USD", async () => {
    vi.setSystemTime(new Date("2027-01-05T12:00:00Z"));
    quote.mockResolvedValueOnce({ ...freshQuote({ expiresAt: "2027-01-05T12:05:00Z" }), details: { cancellation: { tier: "free", feeMinor: 0, deadlineAt: "2027-01-10T15:00:00.000Z", lateFeeMinor: 1500 } } } as Quote);
    const user = userEvent.setup();
    renderCar();
    await reachPayment(user);
    expect(plain(document.querySelector(".cancel-tier")?.textContent)).toBe("Free cancellation until Sun, Jan 10, 2027 · 10:00 (Toronto time). After that, cancelling before pick-up costs USD 15.00.");
  });

  it("without the field on the quote or the offer, once the booked deadline has passed: the ended line, no generic free promise", async () => {
    const user = userEvent.setup();
    renderCar();
    await reachPayment(user);
    expect(document.querySelector(".cancel-tier")).toHaveAttribute("data-tier", "ended");
    expect(screen.queryByText(/^Free cancellation until 24 hours before pickup/)).toBeNull();
  });

  it("words the quote expiry like a deadline, with the offer's place (PM decision 13)", async () => {
    quote.mockResolvedValueOnce(freshQuote({ expiresAt: "2027-01-10T20:15:00Z" }));
    const user = userEvent.setup();
    renderCar();
    await reachPayment(user);
    const expiry = screen.getByText(/^Quote expires/);
    expect(plain(expiry.textContent)).toBe("Quote expires Sun, Jan 10, 2027 · 15:15 (Toronto time)");
    expect(expiry.textContent).not.toMatch(/UTC|a\.m\.|p\.m\./);
  });

  it("an offer with no place reads the quote expiry as (local time), never UTC", () => {
    const noZone = offer("hotel", { details: { ...offer("hotel").details } });
    const label = quoteExpiryLabel({ expiresAt: "2027-01-10T20:15:00Z" }, noZone);
    expect(label).toMatch(/^Quote expires \w{3}, \w{3} \d{1,2}, 2027 · \d{2}:\d{2} \(local time\)$/);
    expect(label).not.toMatch(/UTC/);
    const belize = offer("hotel", { details: { ...offer("hotel").details, timeZone: "America/Belize" } });
    expect(plain(quoteExpiryLabel({ expiresAt: "2027-01-10T20:15:00Z" }, belize))).toBe("Quote expires Sun, Jan 10, 2027 · 14:15 (Belize time)");
    const flight = offer("flight", { details: { ...offer("flight").details, segments: [{ departureTimeZone: "America/Toronto" }] } });
    expect(plain(quoteExpiryLabel({ expiresAt: "2027-03-14T07:00:00Z" }, flight))).toBe("Quote expires Sun, Mar 14, 2027 · 03:00 (Toronto time)");
  });

  it("announces a Retry-After pause once, in a polite region that exists before the wait", async () => {
    vi.useRealTimers();
    vi.useFakeTimers({ shouldAdvanceTime: true });
    quote.mockRejectedValueOnce(new ApiError(503, "SUPPLIER_UNAVAILABLE", "The supplier is unavailable. Try again.", { retryAfter: 5 }));
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    renderCar();
    const live = document.querySelector<HTMLElement>("[data-slot='retry-announcement']")!;
    expect(live).toHaveAttribute("aria-live", "polite");
    await user.click(screen.getByRole("button", { name: "Check final price" }));
    await screen.findByText("Try again in 5 seconds.");
    expect(live.textContent).toBe("Retry paused. Try again in 5 seconds.");
    await act(async () => { await vi.advanceTimersByTimeAsync(2000); });
    expect(screen.getByText("Try again in 3 seconds.")).toBeInTheDocument();
    expect(live.textContent).toBe("Retry paused. Try again in 5 seconds.");
    await act(async () => { await vi.advanceTimersByTimeAsync(3000); });
    expect(live.textContent).toBe("");
  });
});

// PM decisions 1 and 2: the server bounds Quote.expiresAt at the free (or fee) deadline, so a checkout left open
// reaches the expired-quote state at that instant and needs a fresh quote before payment; the fresh quote's late
// tier then renders alone, without the generic terms that would promise a free window.
describe("car checkout left open past the free deadline (PM decisions 1 and 2)", () => {
  const deadlineAt = "2027-01-10T15:00:00.000Z";
  const deadline = Date.parse(deadlineAt);
  const freeQuote = () => ({ ...freshQuote({ expiresAt: deadlineAt }), details: { cancellation: { tier: "free" as const, feeMinor: 0, deadlineAt, lateFeeMinor: 1500 } } });
  const lateQuote = () => ({ ...freshQuote({ id: "quote-2", expiresAt: "2027-01-10T15:05:00.000Z" }),
    details: { cancellation: { tier: "late" as const, feeMinor: 1500, deadlineAt: "2027-01-11T15:00:00.000Z", lateFeeMinor: 1500 } } });
  const advance = (ms: number) => act(async () => { await vi.advanceTimersByTimeAsync(ms); });

  beforeEach(() => {
    vi.useFakeTimers({ shouldAdvanceTime: false });
    vi.setSystemTime(deadline - 120_000);
  });

  async function quoted() {
    renderCar();
    await advance(0);
    fireEvent.click(screen.getByRole("button", { name: "Check final price" }));
    await advance(0);
    expect(screen.getByRole("heading", { name: "Review final price" })).toBeInTheDocument();
  }

  it("shows the expired-quote state exactly at the deadline (not 1 ms before) and asks for a fresh quote before payment", async () => {
    quote.mockResolvedValueOnce(freeQuote());
    await quoted();
    expect(document.querySelector(".cancel-tier")).toHaveAttribute("data-tier", "free");
    expect(screen.getByRole("button", { name: /^Pay USD/ })).toBeInTheDocument();
    await advance(deadline - Date.now() - 1);
    expect(screen.getByRole("button", { name: /^Pay USD/ })).toBeInTheDocument();
    expect(screen.queryByRole("alert")).toBeNull();
    await advance(1);
    expect(screen.getByRole("alert")).toHaveTextContent("This quote expired. Request a new total.");
    expect(screen.queryByRole("button", { name: /^Pay USD/ })).toBeNull();
    expect(screen.queryByRole("heading", { name: "Review final price" })).toBeNull();
    expect(document.body.textContent).not.toMatch(/Free cancellation until (Sun|Sat|Mon)/);
    expect(sessionStorage.getItem("djl.checkout.test")).toBeNull();
    expect(purchase).not.toHaveBeenCalled();

    // The fresh quote carries the late tier: it renders alone, without the generic terms.
    quote.mockResolvedValueOnce(lateQuote());
    fireEvent.click(screen.getByRole("button", { name: "Check again" }));
    await advance(0);
    expect(screen.getByRole("heading", { name: "Review final price" })).toBeInTheDocument();
    const line = document.querySelector(".cancel-tier")!;
    expect(line).toHaveAttribute("data-tier", "late");
    expect(plain(line.textContent)).toBe("Free cancellation ended. Cancelling before pick-up costs USD 15.00.");
    expect(screen.queryByText(/^Free cancellation until 24 hours before pickup/)).toBeNull();
    expect(quote).toHaveBeenCalledTimes(2);
  });

  it("clears the expiry timer on unmount", async () => {
    quote.mockResolvedValueOnce(freeQuote());
    await quoted();
    expect(vi.getTimerCount()).toBeGreaterThan(0);
    cleanup();
    // Only a same-tick task may remain; the expiry timer (two minutes out) is gone.
    await advance(1);
    expect(vi.getTimerCount()).toBe(0);
  });

  it("a quote whose tier is none hides the generic terms; one with no status keeps them", async () => {
    quote.mockResolvedValueOnce({ ...freshQuote({ expiresAt: "2027-01-10T14:59:00.000Z" }), details: { cancellation: { tier: "none" } } });
    await quoted();
    expect(document.querySelector(".cancel-tier")).toHaveAttribute("data-tier", "none");
    expect(screen.queryByText(/^Free cancellation until 24 hours before pickup/)).toBeNull();
    cleanup();
    quote.mockResolvedValueOnce(freshQuote({ expiresAt: "2027-01-10T14:59:00.000Z" }));
    await quoted();
    expect(screen.getByText(/^Free cancellation until 24 hours before pickup/)).toBeInTheDocument();
  });

  it("a quote that already reads as expired on this device is left to the server (a fast device clock never blocks payment)", async () => {
    quote.mockResolvedValueOnce(freshQuote({ expiresAt: new Date(deadline - 180_000).toISOString() }));
    await quoted();
    await advance(60_000);
    expect(screen.getByRole("button", { name: /^Pay USD/ })).toBeInTheDocument();
    expect(screen.queryByRole("alert")).toBeNull();
    expect(watchedExpiry({ expiresAt: deadlineAt }, deadline - 1)).toBe(deadlineAt);
    expect(watchedExpiry({ expiresAt: deadlineAt }, deadline)).toBeUndefined();
  });

  it("a restored checkout (a purchase that may have reached us) keeps its key past the expiry, so a retry replays it", async () => {
    const key = "a".repeat(32);
    sessionStorage.setItem("djl.checkout.test", JSON.stringify({ quote: freeQuote(), key }));
    renderCar();
    await advance(0);
    expect(screen.getByText(/may already have reached us/)).toBeInTheDocument();
    await advance(deadline - Date.now() + 1_000);
    // The client never discards a key a purchase may already have used: the server replays that booking (or answers
    // QUOTE_EXPIRED), so the traveler is not pushed to a fresh quote and a second booking.
    expect(screen.queryByRole("alert")).toBeNull();
    expect(screen.getByRole("button", { name: /^Pay USD/ })).toBeInTheDocument();
    expect(JSON.parse(sessionStorage.getItem("djl.checkout.test")!).key).toBe(key);
    // The tier line still never promises the passed free deadline.
    expect(document.body.textContent).not.toMatch(/Free cancellation until (Sun|Sat|Mon)/);

    // The server's QUOTE_EXPIRED answer (nothing was booked with this key) then shows the expired state and My Trips.
    purchase.mockRejectedValueOnce(new ApiError(409, "QUOTE_EXPIRED", "This quote expired. Request a new total."));
    fireEvent.change(screen.getByLabelText("Lead driver's name"), { target: { value: "Avery Driver" } });
    fireEvent.click(screen.getByRole("checkbox", { name: /I accept the total/ }));
    fireEvent.click(screen.getByRole("button", { name: /^Pay USD/ }));
    await advance(0);
    expect(purchase).toHaveBeenCalledTimes(1);
    expect(purchase.mock.calls[0][1]).toBe(key);
    expect(screen.getByRole("alert")).toHaveTextContent("This quote expired. Request a new total.");
    expect(screen.getByRole("link", { name: "Check My Trips" })).toHaveAttribute("href", "/trips");
  });

  it("a purchase whose answer never arrived keeps its key past the expiry: the retry reuses it instead of booking twice", async () => {
    quote.mockResolvedValueOnce(freeQuote());
    await quoted();
    fireEvent.change(screen.getByLabelText("Lead driver's name"), { target: { value: "Avery Driver" } });
    fireEvent.click(screen.getByRole("checkbox", { name: /I accept the total/ }));
    purchase.mockRejectedValueOnce(new TypeError("Failed to fetch"));
    fireEvent.click(screen.getByRole("button", { name: /^Pay USD/ }));
    await advance(0);
    expect(purchase).toHaveBeenCalledTimes(1);
    const key = purchase.mock.calls[0][1];
    expect(screen.getByRole("alert")).toHaveTextContent("The service could not be reached.");

    await advance(deadline - Date.now() + 1_000);
    expect(screen.getByRole("button", { name: /^Pay USD/ })).toBeInTheDocument();
    expect(JSON.parse(sessionStorage.getItem("djl.checkout.test")!).key).toBe(key);
    fireEvent.click(screen.getByRole("button", { name: /^Pay USD/ }));
    await advance(0);
    expect(purchase).toHaveBeenCalledTimes(2);
    expect(purchase.mock.calls[1][1]).toBe(key);
    expect(quote).toHaveBeenCalledTimes(1);
  });

  it("a purchase the server refused for good (a decline) does not hold the expiry back", async () => {
    quote.mockResolvedValueOnce(freeQuote());
    await quoted();
    fireEvent.change(screen.getByLabelText("Lead driver's name"), { target: { value: "Avery Driver" } });
    fireEvent.click(screen.getByRole("checkbox", { name: /I accept the total/ }));
    purchase.mockRejectedValueOnce(new ApiError(402, "PAYMENT_DECLINED", "The mock payment was declined."));
    fireEvent.click(screen.getByRole("button", { name: /^Pay USD/ }));
    await advance(0);
    expect(sessionStorage.getItem("djl.checkout.test")).toBeNull();
    await advance(deadline - Date.now());
    expect(screen.getByRole("alert")).toHaveTextContent("This quote expired. Request a new total.");
    expect(screen.queryByRole("button", { name: /^Pay USD/ })).toBeNull();
  });
});

// PM decision 14 (web half): after a terminal purchase failure without an expiry code, a quote whose expiresAt has
// passed shows the expired-quote state (no Pay button); a purchase that may have reached the server keeps its key.
describe("terminal purchase failure after the quote expired (PM decision 14)", () => {
  const deadlineAt = "2027-01-10T15:00:00.000Z";
  const deadline = Date.parse(deadlineAt);
  const freeQuote = () => ({ ...freshQuote({ expiresAt: deadlineAt }), details: { cancellation: { tier: "free" as const, feeMinor: 0, deadlineAt, lateFeeMinor: 1500 } } });
  const advance = (ms: number) => act(async () => { await vi.advanceTimersByTimeAsync(ms); });

  beforeEach(() => {
    vi.useFakeTimers({ shouldAdvanceTime: false });
    vi.setSystemTime(deadline - 120_000);
  });

  async function payOnce() {
    fireEvent.change(screen.getByLabelText("Lead driver's name"), { target: { value: "Avery Driver" } });
    fireEvent.click(screen.getByRole("checkbox", { name: /I accept the total/ }));
    fireEvent.click(screen.getByRole("button", { name: /^Pay USD/ }));
    await advance(0);
  }

  async function heldPastExpiry() {
    quote.mockResolvedValueOnce(freeQuote());
    renderCar();
    await advance(0);
    fireEvent.click(screen.getByRole("button", { name: "Check final price" }));
    await advance(0);
    // A purchase with no answer: its key is held past the expiry.
    purchase.mockRejectedValueOnce(new TypeError("Failed to fetch"));
    await payOnce();
    await advance(deadline - Date.now() + 1_000);
    expect(screen.getByRole("button", { name: /^Pay USD/ })).toBeInTheDocument();
  }

  it("a decline on the same-key retry after expiresAt shows the expired state, with no Pay button", async () => {
    await heldPastExpiry();
    purchase.mockRejectedValueOnce(new ApiError(402, "PAYMENT_DECLINED", "The mock payment was declined."));
    fireEvent.click(screen.getByRole("button", { name: /^Pay USD/ }));
    await advance(0);
    expect(purchase).toHaveBeenCalledTimes(2);
    expect(screen.getByRole("alert")).toHaveTextContent("This quote expired. Request a new total.");
    expect(screen.queryByRole("button", { name: /^Pay USD/ })).toBeNull();
    expect(screen.getByRole("button", { name: "Check again" })).toBeInTheDocument();
    expect(sessionStorage.getItem("djl.checkout.test")).toBeNull();
  });

  it("another terminal refusal (a 400 with no field) after expiresAt does the same", async () => {
    await heldPastExpiry();
    purchase.mockRejectedValueOnce(new ApiError(400, "INVALID_REQUEST", "The request could not be processed."));
    fireEvent.click(screen.getByRole("button", { name: /^Pay USD/ }));
    await advance(0);
    expect(screen.getByRole("alert")).toHaveTextContent("This quote expired. Request a new total.");
    expect(screen.queryByRole("button", { name: /^Pay USD/ })).toBeNull();
  });

  it("a network failure or a 5xx after expiresAt is not terminal: the key and the Pay button stay for a same-key retry", async () => {
    await heldPastExpiry();
    const key = purchase.mock.calls[0][1];
    purchase.mockRejectedValueOnce(new TypeError("Failed to fetch"));
    fireEvent.click(screen.getByRole("button", { name: /^Pay USD/ }));
    await advance(0);
    purchase.mockRejectedValueOnce(new ApiError(502, "SUPPLIER_UNAVAILABLE", "The supplier is unavailable. Try again."));
    fireEvent.click(screen.getByRole("button", { name: /^Pay USD/ }));
    await advance(0);
    expect(screen.getByRole("button", { name: /^Pay USD/ })).toBeInTheDocument();
    expect(purchase.mock.calls.map((call) => call[1])).toEqual([key, key, key]);
    expect(JSON.parse(sessionStorage.getItem("djl.checkout.test")!).key).toBe(key);
  });

  it("a terminal refusal before expiresAt keeps the quote (the deadline still expires it later)", async () => {
    quote.mockResolvedValueOnce(freeQuote());
    renderCar();
    await advance(0);
    fireEvent.click(screen.getByRole("button", { name: "Check final price" }));
    await advance(0);
    purchase.mockRejectedValueOnce(new ApiError(402, "PAYMENT_DECLINED", "The mock payment was declined."));
    await payOnce();
    expect(screen.getByRole("alert")).toHaveTextContent("The mock payment was declined.");
    expect(screen.getByRole("button", { name: /^Pay USD/ })).toBeInTheDocument();
    await advance(deadline - Date.now() - 1);
    expect(screen.getByRole("button", { name: /^Pay USD/ })).toBeInTheDocument();
    await advance(1);
    expect(screen.getByRole("alert")).toHaveTextContent("This quote expired. Request a new total.");
    expect(screen.queryByRole("button", { name: /^Pay USD/ })).toBeNull();
  });

  it("a 400 refusal before expiresAt releases the key too, so the deadline expires the quote", async () => {
    quote.mockResolvedValueOnce(freeQuote());
    renderCar();
    await advance(0);
    fireEvent.click(screen.getByRole("button", { name: "Check final price" }));
    await advance(0);
    purchase.mockRejectedValueOnce(new ApiError(400, "INVALID_REQUEST", "The request could not be processed."));
    await payOnce();
    expect(sessionStorage.getItem("djl.checkout.test")).toBeNull();
    await advance(deadline - Date.now());
    expect(screen.getByRole("alert")).toHaveTextContent("This quote expired. Request a new total.");
    expect(screen.queryByRole("button", { name: /^Pay USD/ })).toBeNull();
  });

  // Reviewer regressions. A session refusal (401) comes before the server looks for an earlier booking with this key,
  // so it does not prove that nothing was booked with it; releasing the key would let a fresh quote book a second time.
  // A traveler-field refusal comes after that lookup (PM decision 23: a key with a booking gets the replay or 409
  // IDEMPOTENCY_CONFLICT instead), and the key is still kept, so a request with it that lands later cannot book twice.
  it("a session refusal (401) on the same-key retry after expiresAt keeps the key and the Pay button (reviewer)", async () => {
    await heldPastExpiry();
    const key = purchase.mock.calls[0][1];
    purchase.mockRejectedValueOnce(new ApiError(401, "UNAUTHENTICATED", "Your session ended. Sign in again."));
    fireEvent.click(screen.getByRole("button", { name: /^Pay USD/ }));
    await advance(0);
    expect(screen.getByRole("alert")).toHaveTextContent("Your session ended. Sign in again.");
    expect(screen.getByRole("button", { name: /^Pay USD/ })).toBeInTheDocument();
    expect(JSON.parse(sessionStorage.getItem("djl.checkout.test")!).key).toBe(key);
  });

  it("a traveler-field refusal on the same-key retry after expiresAt keeps the key: corrected fields go out under it (reviewer)", async () => {
    await heldPastExpiry();
    const key = purchase.mock.calls[0][1];
    purchase.mockRejectedValueOnce(new ApiError(400, "INVALID_TRAVELER", "Use 80 characters or fewer.", { field: "passengerName" }));
    fireEvent.click(screen.getByRole("button", { name: /^Pay USD/ }));
    await advance(0);
    expect(screen.getByRole("button", { name: /^Pay USD/ })).toBeInTheDocument();
    expect(JSON.parse(sessionStorage.getItem("djl.checkout.test")!).key).toBe(key);
    purchase.mockResolvedValueOnce({ id: "6f1c2a7e-1111-4222-8333-944455556666" });
    fireEvent.click(screen.getByRole("button", { name: /^Pay USD/ }));
    await advance(0);
    expect(purchase.mock.calls.at(-1)![1]).toBe(key);
  });

  it("QUOTE_USED after expiresAt keeps its own notice and My Trips link", async () => {
    await heldPastExpiry();
    purchase.mockRejectedValueOnce(new ApiError(409, "QUOTE_USED", "This quote was already used."));
    fireEvent.click(screen.getByRole("button", { name: /^Pay USD/ }));
    await advance(0);
    expect(screen.getByRole("alert")).toHaveTextContent("This quote was already used.");
    expect(screen.getByRole("link", { name: "Check My Trips" })).toBeInTheDocument();
  });

  it("classifies refusals", () => {
    expect(terminalRefusal(new ApiError(402, "PAYMENT_DECLINED", "x"))).toBe(true);
    expect(terminalRefusal(new ApiError(400, "INVALID_REQUEST", "x"))).toBe(true);
    expect(terminalRefusal(new ApiError(429, "RATE_LIMITED", "x"))).toBe(false);
    expect(terminalRefusal(new ApiError(401, "UNAUTHENTICATED", "x"))).toBe(false);
    expect(terminalRefusal(new ApiError(403, "FORBIDDEN", "x"))).toBe(false);
    expect(terminalRefusal(new ApiError(404, "OFFER_UNAVAILABLE", "x"))).toBe(true);
    expect(terminalRefusal(new ApiError(503, "SUPPLIER_UNAVAILABLE", "x"))).toBe(false);
    expect(terminalRefusal(new ApiError(409, "QUOTE_USED", "x"))).toBe(false);
    expect(terminalRefusal(new ApiError(409, "NOT_SUPPORTED", "Wrong test environment"))).toBe(false);
    expect(terminalRefusal(new ApiError(409, "IDEMPOTENCY_CONFLICT", "x"))).toBe(false);
    expect(terminalRefusal(new TypeError("Failed to fetch"))).toBe(false);
  });
});

// PM decisions 29 (web parity) and 44. Web stores its purchase attempt per tab AND per checkout (sessionStorage,
// keyed by the account alias and the checkout's own query, which names the offer: app/checkout/page.tsx), so a 409
// for one offer never reached the checkout for another. Decision 44 aligns the rest with mobile: a 409
// IDEMPOTENCY_CONFLICT (the key already has a booking) or QUOTE_USED (the quote belongs to one), on the first attempt
// or on a same-key retry, removes the stored attempt, so reopening the same checkout starts fresh instead of
// restoring the refused key, and ends the screen in a terminal state: the message and "Check My Trips", with no
// priced quote, no Pay and no fresh quote. Uncertain outcomes (network loss, 5xx) and denials (401, 403) keep the
// stored attempt exactly as before.
describe("a 409 conflict ends this checkout and releases its stored attempt (PM decisions 29 and 44, web)", () => {
  const hotel = offer("hotel");
  const flight = offer("flight");
  const keyA = `djl.checkout.qa-traveler.kind=hotel&offer=${hotel.id}`;
  const keyB = `djl.checkout.qa-traveler.kind=flight&offer=${flight.id}`;
  const quoteA = freshQuote({ id: "quote-hotel", offerId: hotel.id, totalMinor: hotel.totalMinor, terms: hotel.terms });
  const quoteB = freshQuote({ id: "quote-flight", offerId: flight.id, totalMinor: flight.totalMinor, terms: flight.terms });
  const heldKey = "a".repeat(32);
  // The booking API's own wording (services/api/src/modules/bookings/service.mjs).
  const conflictMessage = {
    IDEMPOTENCY_CONFLICT: "This purchase key already belongs to a different request.",
    QUOTE_USED: "This quote already belongs to a booking. Check My Trips.",
  } as const;
  type Code = keyof typeof conflictMessage;

  function renderOffer(which: "A" | "B") {
    const [item, storageKey, request] = which === "A"
      ? [hotel, keyA, { offerId: hotel.id, startDate: "2027-02-06", endDate: "2027-02-08", quantity: 2 }]
      : [flight, keyB, { offerId: flight.id, startDate: "2027-03-13", quantity: 2 }];
    return render(<CheckoutForm offer={item} quoteRequest={request} account={{ saved: false }} storageKey={storageKey} back={`/${item.kind}s`} />);
  }

  async function pay(user: ReturnType<typeof userEvent.setup>) {
    await accept(user);
    await user.click(screen.getByRole("button", { name: /^Pay / }));
  }

  /** The terminal state: the message and the way to My Trips, nothing to pay or re-quote, and no stored attempt. */
  function expectTerminal(code: Code) {
    const alert = screen.getByRole("alert");
    expect(alert).toHaveTextContent(conflictMessage[code]);
    expect(document.activeElement).toBe(alert);
    expect(screen.getByRole("link", { name: "Check My Trips" })).toHaveAttribute("href", "/trips");
    expect(screen.queryByRole("button", { name: /^Pay |Verify and pay/ })).toBeNull();
    expect(screen.queryByRole("button", { name: /Check final price|Check again/ })).toBeNull();
    expect(screen.queryByRole("heading", { name: "Review final price" })).toBeNull();
    expect(screen.queryByText("Pay now")).toBeNull();
    expect(screen.queryByRole("checkbox", { name: /I accept the total/ })).toBeNull();
    expect(screen.queryByText(/This checkout may already have reached us/)).toBeNull();
    expect(sessionStorage.getItem(keyA)).toBeNull();
  }

  /** Offer A refused with a 409, either on its first purchase or on a same-key retry restored after a reload. */
  async function conflictOnA(user: ReturnType<typeof userEvent.setup>, code: Code, retry: boolean) {
    if (retry) {
      sessionStorage.setItem(keyA, JSON.stringify({ quote: quoteA, key: heldKey }));
      renderOffer("A");
      expect(await screen.findByText(/This checkout may already have reached us/)).toBeInTheDocument();
    } else {
      quote.mockResolvedValueOnce(quoteA);
      renderOffer("A");
      await user.click(screen.getByRole("button", { name: "Check final price" }));
      await screen.findByRole("heading", { name: "Review final price" });
    }
    purchase.mockRejectedValueOnce(new ApiError(409, code, conflictMessage[code]));
    await pay(user);
    await screen.findByRole("alert");
    const refusedKey = purchase.mock.calls.at(-1)![1] as string;
    expect(purchase.mock.calls.at(-1)![0]).toMatchObject({ quoteId: "quote-hotel" });
    expect(refusedKey).toMatch(/^[0-9a-f]{32}$/);
    if (retry) expect(refusedKey).toBe(heldKey);
    return refusedKey;
  }

  /** In the same tab (same sessionStorage), a checkout for offer B starts from scratch and pays with a fresh key. */
  async function payForB(user: ReturnType<typeof userEvent.setup>, refusedKey: string) {
    cleanup();
    quote.mockResolvedValueOnce(quoteB);
    renderOffer("B");
    expect(screen.queryByText(/This checkout may already have reached us/)).toBeNull();
    expect(screen.queryByRole("link", { name: "Check My Trips" })).toBeNull();
    await user.click(await screen.findByRole("button", { name: "Check final price" }));
    await screen.findByRole("heading", { name: "Review final price" });
    purchase.mockResolvedValueOnce({ id: "7a2d3b8f-2222-4333-8444-a55566667777" });
    await pay(user);
    await waitFor(() => expect(assign).toHaveBeenCalledWith("/trips/7a2d3b8f-2222-4333-8444-a55566667777"));
    const [body, key] = purchase.mock.calls.at(-1)!;
    expect(body).toMatchObject({ quoteId: "quote-flight", acceptedTotalMinor: flight.totalMinor });
    expect(key).toMatch(/^[0-9a-f]{32}$/);
    expect(key).not.toBe(refusedKey);
    expect(sessionStorage.getItem(keyB)).toBeNull();
  }

  for (const code of ["IDEMPOTENCY_CONFLICT", "QUOTE_USED"] as const) {
    for (const retry of [false, true]) {
      const when = retry ? "on a same-key retry (restored after a reload)" : "on the first attempt";

      it(`${code} ${when}: removes the stored attempt and ends in the terminal state (no priced quote, no Pay)`, async () => {
        const user = userEvent.setup();
        await conflictOnA(user, code, retry);
        expectTerminal(code);
        expect(purchase).toHaveBeenCalledTimes(1);
        expect(quote).toHaveBeenCalledTimes(retry ? 0 : 1);
        expect(assign).not.toHaveBeenCalled();
      });

      it(`${code} ${when}: reopening the same checkout starts fresh and never restores the refused key`, async () => {
        const user = userEvent.setup();
        const refused = await conflictOnA(user, code, retry);
        cleanup();
        renderOffer("A");
        // Nothing restored: no "may already have reached us", no quote, no Pay, no terminal state.
        const check = await screen.findByRole("button", { name: "Check final price" });
        expect(screen.queryByText(/This checkout may already have reached us/)).toBeNull();
        expect(screen.queryByRole("link", { name: "Check My Trips" })).toBeNull();
        expect(screen.queryByRole("button", { name: /^Pay / })).toBeNull();
        expect(screen.queryByRole("alert")).toBeNull();
        quote.mockResolvedValueOnce(freshQuote({ id: "quote-hotel-2", offerId: hotel.id, totalMinor: hotel.totalMinor, terms: hotel.terms }));
        await user.click(check);
        await screen.findByRole("heading", { name: "Review final price" });
        purchase.mockResolvedValueOnce({ id: "8b3e4c90-3333-4444-8555-b66677778888" });
        await pay(user);
        await waitFor(() => expect(assign).toHaveBeenCalledWith("/trips/8b3e4c90-3333-4444-8555-b66677778888"));
        const [body, key] = purchase.mock.calls.at(-1)!;
        expect(body).toMatchObject({ quoteId: "quote-hotel-2" });
        expect(key).toMatch(/^[0-9a-f]{32}$/);
        expect(key).not.toBe(refused);
      });
    }

    it(`${code} (PM decision 29 parity): the same tab then starts and pays for a different offer`, async () => {
      const user = userEvent.setup();
      const refused = await conflictOnA(user, code, false);
      await payForB(user, refused);
    });
  }

  it("the terminal state holds: no expiry timer brings back a quote or a Pay button", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    vi.setSystemTime(Date.parse(quoteA.expiresAt) - 60_000);
    await conflictOnA(user, "QUOTE_USED", true);
    await act(async () => { await vi.advanceTimersByTimeAsync(120_000); });
    expectTerminal("QUOTE_USED");
    expect(screen.getByRole("alert")).not.toHaveTextContent("This quote expired");
  });

  it("classifies conflicts: only IDEMPOTENCY_CONFLICT and QUOTE_USED end checkout; other refusals and uncertain outcomes do not", () => {
    expect(conflictRefusal(new ApiError(409, "IDEMPOTENCY_CONFLICT", "x"))).toBe(true);
    expect(conflictRefusal(new ApiError(409, "QUOTE_USED", "x"))).toBe(true);
    expect(conflictRefusal(new ApiError(409, "QUOTE_EXPIRED", "x"))).toBe(false);
    expect(conflictRefusal(new ApiError(409, "PRICE_CHANGED", "x"))).toBe(false);
    expect(conflictRefusal(new ApiError(401, "UNAUTHENTICATED", "x"))).toBe(false);
    expect(conflictRefusal(new ApiError(403, "FORBIDDEN", "x"))).toBe(false);
    expect(conflictRefusal(new ApiError(502, "SUPPLIER_UNAVAILABLE", "x"))).toBe(false);
    expect(conflictRefusal(new TypeError("Failed to fetch"))).toBe(false);
  });

  it("an uncertain outcome (network loss, then a 5xx) keeps the stored attempt: reopening restores it and retries with the same key", async () => {
    const user = userEvent.setup();
    quote.mockResolvedValueOnce(quoteA);
    renderOffer("A");
    await user.click(screen.getByRole("button", { name: "Check final price" }));
    await screen.findByRole("heading", { name: "Review final price" });
    purchase.mockRejectedValueOnce(new TypeError("Failed to fetch"));
    await pay(user);
    expect(await screen.findByRole("alert")).toBeInTheDocument();
    expect(screen.queryByRole("link", { name: "Check My Trips" })).toBeNull();
    const key = purchase.mock.calls[0][1] as string;
    expect(JSON.parse(sessionStorage.getItem(keyA)!)).toEqual({ quote: quoteA, key });
    purchase.mockRejectedValueOnce(new ApiError(502, "SUPPLIER_UNAVAILABLE", "The supplier is unavailable. Try again."));
    await user.click(screen.getByRole("button", { name: /^Pay / }));
    await waitFor(() => expect(purchase).toHaveBeenCalledTimes(2));
    expect(purchase.mock.calls[1][1]).toBe(key);
    expect(JSON.parse(sessionStorage.getItem(keyA)!).key).toBe(key);
    // Reopening the same checkout restores the attempt: the notice, the same quote and Pay, and the same key.
    cleanup();
    renderOffer("A");
    expect(await screen.findByText(/This checkout may already have reached us/)).toBeInTheDocument();
    expect(screen.getByRole("heading", { name: "Review final price" })).toBeInTheDocument();
    purchase.mockResolvedValueOnce({ id: "9c4f5da1-4444-4555-8666-c77788889999" });
    await pay(user);
    await waitFor(() => expect(assign).toHaveBeenCalledWith("/trips/9c4f5da1-4444-4555-8666-c77788889999"));
    expect(purchase.mock.calls[2]).toEqual([expect.objectContaining({ quoteId: "quote-hotel" }), key]);
    expect(quote).toHaveBeenCalledTimes(1);
  });

  it("an uncertain outcome for one offer leaves another offer free to check out, and its held key untouched", async () => {
    const user = userEvent.setup();
    quote.mockResolvedValueOnce(quoteA);
    renderOffer("A");
    await user.click(screen.getByRole("button", { name: "Check final price" }));
    await screen.findByRole("heading", { name: "Review final price" });
    purchase.mockRejectedValueOnce(new ApiError(502, "SUPPLIER_UNAVAILABLE", "The supplier is unavailable. Try again."));
    await pay(user);
    expect(await screen.findByRole("alert")).toBeInTheDocument();
    const key = purchase.mock.calls[0][1] as string;
    await payForB(user, key);
    expect(JSON.parse(sessionStorage.getItem(keyA)!).key).toBe(key);
  });

  it("a denied purchase (401, 403) keeps the stored attempt and the Pay button exactly as before", async () => {
    for (const status of [401, 403]) {
      cleanup();
      sessionStorage.clear();
      purchase.mockReset();
      const user = userEvent.setup();
      quote.mockResolvedValueOnce(quoteA);
      renderOffer("A");
      await user.click(screen.getByRole("button", { name: "Check final price" }));
      await screen.findByRole("heading", { name: "Review final price" });
      purchase.mockRejectedValueOnce(new ApiError(status, status === 401 ? "UNAUTHENTICATED" : "FORBIDDEN", "Sign in again."));
      await pay(user);
      expect(await screen.findByRole("alert")).toBeInTheDocument();
      expect(JSON.parse(sessionStorage.getItem(keyA)!).key).toBe(purchase.mock.calls[0][1]);
      expect(screen.getByRole("button", { name: /^Pay / })).toBeInTheDocument();
      expect(screen.queryByRole("link", { name: "Check My Trips" })).toBeNull();
    }
  });
});

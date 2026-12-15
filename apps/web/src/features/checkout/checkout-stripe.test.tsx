import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { act, cleanup, render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import type { ReactNode } from "react";

// Stripe card entry (GET /v1/payment-config provider "stripe"). Stripe.js and its React bindings are replaced by fakes:
// no network, no Stripe account; pk_test_x is a placeholder. The Payment Element renders only in stripe mode; mock mode
// keeps the mock choices and never loads Stripe.
const quote = vi.fn();
const purchase = vi.fn();
vi.mock("@/lib/http", async (original) => ({
  ...(await original<typeof import("@/lib/http")>()),
  client: { quote: (...args: unknown[]) => quote(...args), purchase: (...args: unknown[]) => purchase(...args) },
}));

const createConfirmationToken = vi.fn();
const handleNextAction = vi.fn();
const submit = vi.fn();
const fakeStripe = { createConfirmationToken: (...args: unknown[]) => createConfirmationToken(...args), handleNextAction: (...args: unknown[]) => handleNextAction(...args) };
const fakeElements = { submit: () => submit() };
const loadStripe = vi.fn();
const elementsOptions: unknown[] = [];
vi.mock("@stripe/stripe-js/pure", () => ({ loadStripe: (...args: unknown[]) => loadStripe(...args) }));
vi.mock("@stripe/react-stripe-js", () => ({
  Elements: ({ children, options }: { children: ReactNode; options: unknown }) => { elementsOptions.push(options); return <>{children}</>; },
  PaymentElement: ({ options }: { options: unknown }) => <div data-testid="payment-element" data-options={JSON.stringify(options)} />,
  useStripe: () => fakeStripe,
  useElements: () => fakeElements,
}));

import type { Quote } from "@contract";
import tokens from "../../../../../packages/design-tokens/traveler-colors.json";
import { ApiError } from "@/lib/http";
import { clearTravelerDrafts } from "@/lib/browser-session";
import { offer } from "@/test/fixtures";
import { CheckoutForm } from "./checkout-form";
import type { PaymentSetup } from "./payment-setup";

const scope = globalThis as { ResizeObserver?: unknown };
scope.ResizeObserver ??= class { observe() {} unobserve() {} disconnect() {} };

const hotel = offer("hotel");
const quoteRequest = { offerId: hotel.id, startDate: "2027-02-06", endDate: "2027-02-08", quantity: 2 };
const freshQuote = (): Quote => ({ id: "quote-1", offerId: hotel.id, currency: "USD", totalMinor: hotel.totalMinor, expiresAt: "2099-01-01T00:00:00Z", terms: hotel.terms });
const assign = vi.fn();
const stripe: PaymentSetup = { provider: "stripe", publishableKey: "pk_test_x" };

beforeEach(() => {
  sessionStorage.clear();
  elementsOptions.length = 0;
  quote.mockReset().mockResolvedValue(freshQuote());
  purchase.mockReset().mockResolvedValue({ id: "6f1c2a7e-1111-4222-8333-944455556666" });
  loadStripe.mockReset().mockResolvedValue(fakeStripe);
  submit.mockReset().mockResolvedValue({});
  createConfirmationToken.mockReset().mockResolvedValue({ confirmationToken: { id: "ctoken_test_1" } });
  handleNextAction.mockReset().mockResolvedValue({ paymentIntent: { status: "requires_capture" } });
  vi.stubGlobal("location", { ...window.location, assign, search: "", pathname: "/checkout" });
});
afterEach(() => { cleanup(); vi.unstubAllGlobals(); });

function renderCheckout(payment?: PaymentSetup) {
  render(<CheckoutForm offer={hotel} quoteRequest={quoteRequest} account={{ saved: false }} storageKey="djl.checkout.stripe" back="/hotels"
    {...(payment ? { payment } : {})} />);
}

async function toPayment(user: ReturnType<typeof userEvent.setup>) {
  await user.click(screen.getByRole("button", { name: "Check final price" }));
  await screen.findByRole("heading", { name: "Review final price" });
}

async function acceptAndPay(user: ReturnType<typeof userEvent.setup>) {
  await user.click(screen.getByRole("checkbox", { name: /I accept the total/ }));
  await user.click(screen.getByRole("button", { name: /^Pay / }));
}

describe("payment step by provider", () => {
  it("mock mode (the default) keeps the mock choices and never loads Stripe", async () => {
    const user = userEvent.setup();
    renderCheckout();
    await toPayment(user);
    expect(screen.getByLabelText("Mock payment method")).toBeInTheDocument();
    expect(screen.queryByTestId("payment-element")).toBeNull();
    expect(loadStripe).not.toHaveBeenCalled();
    await acceptAndPay(user);
    await waitFor(() => expect(purchase).toHaveBeenCalledTimes(1));
    expect(purchase.mock.calls[0][0].paymentToken).toBe("tok_mock_success");
  });

  it("stripe mode shows the Payment Element (card only, manual capture, deferred intent, design-token appearance) and no mock choices", async () => {
    const user = userEvent.setup();
    renderCheckout(stripe);
    await toPayment(user);
    expect(await screen.findByTestId("payment-element")).toBeInTheDocument();
    expect(screen.queryByLabelText("Mock payment method")).toBeNull();
    expect(screen.queryByText(/Mock payment/)).toBeNull();
    expect(loadStripe).toHaveBeenCalledWith("pk_test_x");
    expect(elementsOptions.at(-1)).toMatchObject({
      mode: "payment", amount: hotel.totalMinor, currency: "usd", captureMethod: "manual", allowedPaymentMethodTypes: ["card"],
      appearance: { variables: { colorPrimary: tokens.accent, colorText: tokens.ink, colorDanger: tokens.error, colorBackground: tokens.surface } },
    });
    const appearance = (elementsOptions.at(-1) as { appearance: Record<string, unknown> }).appearance;
    expect(Object.keys(appearance).sort()).toEqual(["theme", "variables"]);
    const element = JSON.parse(screen.getByTestId("payment-element").dataset.options ?? "{}");
    expect(element).toMatchObject({ wallets: { applePay: "never", googlePay: "never" } });
  });

  it("stripe mode pays with a ConfirmationToken id and never sends card data", async () => {
    const user = userEvent.setup();
    renderCheckout(stripe);
    await toPayment(user);
    await acceptAndPay(user);
    await waitFor(() => expect(purchase).toHaveBeenCalledTimes(1));
    expect(submit).toHaveBeenCalledTimes(1);
    expect(createConfirmationToken).toHaveBeenCalledWith({ elements: fakeElements });
    const [body, key] = purchase.mock.calls[0];
    expect(body).toEqual({ quoteId: "quote-1", acceptedTotalMinor: hotel.totalMinor, paymentToken: "ctoken_test_1" });
    expect(key).toMatch(/^[0-9a-f]{32}$/);
    await waitFor(() => expect(assign).toHaveBeenCalledWith("/trips/6f1c2a7e-1111-4222-8333-944455556666"));
  });

  it("a 3-D Secure step-up runs handleNextAction with the client secret, then resubmits the same purchase under the same key", async () => {
    purchase.mockRejectedValueOnce(new ApiError(402, "PAYMENT_STEP_UP_REQUIRED", "Complete the card verification and retry.",
      { clientSecret: "pi_123_secret_456" }));
    const user = userEvent.setup();
    renderCheckout(stripe);
    await toPayment(user);
    await acceptAndPay(user);
    await waitFor(() => expect(purchase).toHaveBeenCalledTimes(2));
    expect(handleNextAction).toHaveBeenCalledWith({ clientSecret: "pi_123_secret_456" });
    expect(purchase.mock.calls[1]).toEqual(purchase.mock.calls[0]);
    expect(createConfirmationToken).toHaveBeenCalledTimes(1);
    await waitFor(() => expect(assign).toHaveBeenCalled());
    expect(document.body.textContent).not.toContain("pi_123_secret_456");
  });

  it("a step-up the bank refuses ends with a notice, books nothing and asks for the card again", async () => {
    purchase.mockRejectedValueOnce(new ApiError(402, "PAYMENT_STEP_UP_REQUIRED", "Complete the card verification and retry.",
      { clientSecret: "pi_123_secret_456" }));
    handleNextAction.mockResolvedValueOnce({ error: { type: "card_error", message: "We are unable to authenticate your payment method." } });
    const user = userEvent.setup();
    renderCheckout(stripe);
    await toPayment(user);
    await acceptAndPay(user);
    expect(await screen.findByRole("alert")).toHaveTextContent("Your bank did not verify this card. Try again or use another card.");
    expect(purchase).toHaveBeenCalledTimes(1);
    expect(assign).not.toHaveBeenCalled();
  });

  it("a card the Payment Element refuses is never sent", async () => {
    submit.mockResolvedValueOnce({ error: { type: "validation_error", message: "Your card number is incomplete." } });
    const user = userEvent.setup();
    renderCheckout(stripe);
    await toPayment(user);
    await acceptAndPay(user);
    expect(await screen.findByRole("alert")).toHaveTextContent("Your card number is incomplete.");
    expect(createConfirmationToken).not.toHaveBeenCalled();
    expect(purchase).not.toHaveBeenCalled();
  });

  it("an unavailable payments provider shows a notice and offers no Pay", async () => {
    const user = userEvent.setup();
    renderCheckout({ provider: "unavailable" });
    await toPayment(user);
    expect(screen.getByText("Card payment is unavailable right now. Try again later.")).toBeInTheDocument();
    expect(screen.queryByLabelText("Mock payment method")).toBeNull();
    expect(screen.queryByTestId("payment-element")).toBeNull();
    expect(screen.getByRole("button", { name: /^Pay / })).toBeDisabled();
  });

  for (const phase of ["token", "step-up", "receipt", "unmount"] as const) {
    it(`a late ${phase} cannot cross account teardown or redirect the next traveler`, async () => {
      const user = userEvent.setup();
      let complete!: (value: unknown) => void;
      const pending = new Promise(resolve => { complete = resolve; });
      if (phase === "token" || phase === "unmount") createConfirmationToken.mockReturnValueOnce(pending);
      if (phase === "step-up") {
        purchase.mockRejectedValueOnce(new ApiError(402, "PAYMENT_STEP_UP_REQUIRED", "Verify", {clientSecret:"pi_123_secret_456"}));
        handleNextAction.mockReturnValueOnce(pending);
      }
      if (phase === "receipt") purchase.mockReturnValueOnce(pending);
      renderCheckout(stripe);
      await toPayment(user);
      await acceptAndPay(user);
      await waitFor(() => expect(phase === "receipt" ? purchase : phase === "step-up" ? handleNextAction : createConfirmationToken).toHaveBeenCalledOnce());
      if (phase === "unmount") cleanup();
      else clearTravelerDrafts();
      await act(async () => {
        complete({ confirmationToken:{ id:"ctoken_test_1" }, paymentIntent:{status:"requires_capture"}, id:"example" });
        await pending;
      });
      expect(purchase).toHaveBeenCalledTimes(phase === "token" || phase === "unmount" ? 0 : 1);
      expect(sessionStorage.getItem("djl.checkout.stripe")).toBeNull();
      expect(assign).not.toHaveBeenCalled();
    });
  }
});

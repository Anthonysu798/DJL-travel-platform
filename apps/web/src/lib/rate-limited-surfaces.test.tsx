// PM decision 129 (17), with decision 53: a 429 RATE_LIMITED refusal reads "Too many attempts. Wait a few minutes, then
// try again." on every web surface that shows no Retry-After countdown, as mobile does, never the API's own "Too many
// requests. Try again later.". The countdown surfaces (checkout Pay and quote, sign-in, create account) keep "Too many
// attempts." beside the countdown (decision 62); their own tests pin that. Each surface here renders through its real
// component with a refused API call.
import { afterEach, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import { cleanup, render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { isValidElement, type ReactNode } from "react";

const getSession = vi.fn();
const serverClient = vi.fn();
vi.mock("@/lib/server-http", () => ({ serverClient: () => serverClient(), getSession: () => getSession() }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn(), refresh: vi.fn() }), usePathname: () => "/", useSearchParams: () => new URLSearchParams() }));
vi.mock("@/features/cars/reveal-motion", () => import("@/test/motion-stub"));
const cancellationQuote = vi.fn();
const cancel = vi.fn();
const saveAccount = vi.fn();
const signIn = vi.fn();
vi.mock("@/lib/http", async (original) => ({
  ...(await original<typeof import("@/lib/http")>()),
  client: {
    cancellationQuote: (...args: unknown[]) => cancellationQuote(...args),
    cancel: (...args: unknown[]) => cancel(...args),
    trip: vi.fn(),
    saveAccount: (...args: unknown[]) => saveAccount(...args),
    signIn: (...args: unknown[]) => signIn(...args),
  },
}));

import { ApiError, decodeResponse, failureMessages } from "./http";
import { trip } from "@/test/fixtures";
import TripsPage from "@/app/trips/page";
import TripPage from "@/app/trips/[id]/page";
import CheckoutPage from "@/app/checkout/page";
import AccountPage from "@/app/account/page";
import { OfferDetail } from "@/features/hotels/offer-detail";
import { Listings } from "@/features/hotels/listings";
import { TripReceipt } from "@/features/trips/trip-receipt";
import { AuthScreen, TravelerDetailsForm } from "@/features/account/account-panel";

const sentence = "Too many attempts. Wait a few minutes, then try again.";
const apiWords = "Too many requests. Try again later.";
const session = { alias: "traveler_A", audience: "traveler", role: "traveler" };

const throttled = (retryAfter?: number) => new ApiError(429, "RATE_LIMITED", apiWords, retryAfter ? { retryAfter } : {});
// Refusals that must keep their own wording (denied): another 429 code and a 503 outage.
const others = [
  [new ApiError(429, "TOO_MANY_ATTEMPTS", "Too many attempts. Wait 15 minutes, then try again."), "Too many attempts. Wait 15 minutes, then try again."],
  [new ApiError(503, "SERVICE_BUSY", "Server words."), "Server words."],
] as const;

/** A server API whose every call is refused with `error`; `ok` answers the named calls instead. */
function refusingApi(error: unknown, ok: Record<string, unknown> = {}) {
  return new Proxy({}, {
    get: (_target, name: string) => name === "then" ? undefined
      : async () => { if (name in ok) return ok[name]; throw error; },
  });
}

const alertText = () => screen.getByRole("alert").textContent?.trim();

beforeAll(() => {
  // Radix measures itself and the account dashboard watches its sections; jsdom has neither observer.
  const scope = globalThis as { ResizeObserver?: unknown; IntersectionObserver?: unknown };
  scope.ResizeObserver ??= class { observe() {} unobserve() {} disconnect() {} };
  scope.IntersectionObserver ??= class { observe() {} unobserve() {} disconnect() {} takeRecords() { return []; } };
});
beforeEach(() => {
  getSession.mockReset().mockResolvedValue(session);
  serverClient.mockReset();
  cancellationQuote.mockReset();
  cancel.mockReset();
  saveAccount.mockReset();
  signIn.mockReset();
});
afterEach(cleanup);

/** The async Results boundary inside Listings, called as the server would render it. */
async function renderResults(query: Record<string, string>) {
  let results: ReactNode;
  const walk = (node: unknown): void => {
    if (Array.isArray(node)) return node.forEach(walk);
    if (!isValidElement(node)) return;
    if (typeof node.type === "function" && node.type.name === "Results") {
      results = (node.type as (props: unknown) => Promise<ReactNode>)(node.props) as unknown as ReactNode;
    }
    walk((node.props as { children?: unknown }).children);
  };
  walk(Listings({ kind: "hotels", query }));
  return render(<>{await results}</>);
}

const hotelSearch = { destination: "Belize City", startDate: "2027-03-13", endDate: "2027-03-15", guests: "2", rooms: "1" };

// Each server surface, rendered with every API call refused by `error`. Returns the notice it shows.
const serverSurfaces: Record<string, (error: unknown) => Promise<string | undefined>> = {
  "hotel results (listings.tsx)": async (error) => {
    serverClient.mockResolvedValue(refusingApi(error));
    await renderResults(hotelSearch);
    return alertText();
  },
  "offer detail (offer-detail.tsx)": async (error) => {
    serverClient.mockResolvedValue(refusingApi(error));
    render(await OfferDetail({ id: `hotel-${Math.random()}`, kind: "hotels", query: hotelSearch }));
    return alertText();
  },
  "My Trips (trips/page.tsx)": async (error) => {
    serverClient.mockResolvedValue(refusingApi(error));
    render(await TripsPage({ searchParams: Promise.resolve({}) }));
    return alertText();
  },
  "trip detail (trips/[id]/page.tsx)": async (error) => {
    serverClient.mockResolvedValue(refusingApi(error));
    render(await TripPage({ params: Promise.resolve({ id: "trip-1" }) }));
    return alertText();
  },
  "checkout page load (checkout/page.tsx)": async (error) => {
    serverClient.mockResolvedValue(refusingApi(error));
    render(await CheckoutPage({ searchParams: Promise.resolve({ kind: "hotels", offer: `hotel-${Math.random()}`, ...hotelSearch }) }));
    return alertText();
  },
  "account trips list (account/page.tsx)": async (error) => {
    serverClient.mockResolvedValue(refusingApi(error, { account: { saved: false } }));
    render(await AccountPage({ searchParams: Promise.resolve({}) }));
    return alertText();
  },
};

describe("server-rendered surfaces without a countdown (PM decision 129 (17))", () => {
  for (const [surface, show] of Object.entries(serverSurfaces)) {
    it(`${surface}: a 429 without Retry-After reads the wait sentence, not the API's text (allowed)`, async () => {
      const shown = await show(throttled());
      expect(shown).toBe(sentence);
      expect(shown).not.toContain("Too many requests");
    });

    it(`${surface}: a 429 with Retry-After also asks to wait, since no countdown gives the time (allowed)`, async () => {
      expect(await show(throttled(30))).toBe(sentence);
    });

    it(`${surface}: other refusals keep their own words (denied)`, async () => {
      for (const [error, words] of others) {
        expect(await show(error)).toBe(words);
        cleanup();
      }
    });
  }

  it("a 429 whose body names no code is the throttle, on a page as on mobile (allowed)", async () => {
    const bare = await decodeResponse(new Response("{}", { status: 429 })).catch((error: unknown) => error);
    expect(await serverSurfaces["My Trips (trips/page.tsx)"](bare)).toBe(sentence);
  });
});

describe("client surfaces without a countdown (PM decision 129 (17))", () => {
  const receipt = () => screen.getByRole("heading", { name: "Receipt" }).parentElement!;
  beforeEach(() => {
    vi.useFakeTimers({ toFake: ["Date"], shouldAdvanceTime: true });
    vi.setSystemTime(new Date("2026-12-01T12:00:00Z"));
  });
  afterEach(() => vi.useRealTimers());

  async function reviewCancellation(error: unknown) {
    cancellationQuote.mockRejectedValueOnce(error);
    const user = userEvent.setup();
    render(<TripReceipt initial={trip("car", { totalMinor: 13221 })} />);
    await user.click(within(receipt()).getByRole("button", { name: "Review cancellation" }));
    return (await screen.findByRole("alert")).textContent?.trim();
  }

  it("the receipt's cancellation quote: a 429 reads the wait sentence, with or without Retry-After (allowed)", async () => {
    expect(await reviewCancellation(throttled())).toBe(sentence);
    cleanup();
    expect(await reviewCancellation(throttled(12))).toBe(sentence);
  });

  it("the receipt's confirmed cancellation: a 429 reads the wait sentence (allowed)", async () => {
    cancellationQuote.mockResolvedValueOnce({ id: "cq-1", tripId: trip("car").id, currency: "USD", feeMinor: 0, refundMinor: 13221,
      expiresAt: "2027-01-01T00:00:00Z", tier: "free", deadlineAt: "2027-01-10T15:00:00.000Z", lateFeeMinor: 1500 });
    cancel.mockRejectedValueOnce(throttled());
    const user = userEvent.setup();
    render(<TripReceipt initial={trip("car", { totalMinor: 13221 })} />);
    await user.click(within(receipt()).getByRole("button", { name: "Review cancellation" }));
    await user.click(await within(receipt()).findByRole("button", { name: "Confirm cancellation" }));
    expect((await screen.findByRole("alert")).textContent?.trim()).toBe(sentence);
  });

  it("the receipt's cancellation: other refusals keep their own words (denied)", async () => {
    for (const [error, words] of others) {
      expect(await reviewCancellation(error)).toBe(words);
      cleanup();
    }
  });

  async function saveDetails(error: unknown) {
    saveAccount.mockRejectedValueOnce(error);
    const user = userEvent.setup();
    render(<TravelerDetailsForm saved={{ saved: true, name: "Avery Driver", email: "avery@example.test" } as never} />);
    await user.click(screen.getByRole("button", { name: "Save changes" }));
    await waitFor(() => expect(saveAccount).toHaveBeenCalled());
    return (await screen.findByRole("alert")).textContent?.trim();
  }

  it("saved traveler details: a 429 reads the wait sentence (allowed); other refusals keep their words (denied)", async () => {
    expect(await saveDetails(throttled())).toBe(sentence);
    cleanup();
    for (const [error, words] of others) {
      expect(await saveDetails(error)).toBe(words);
      cleanup();
    }
  });

  // POST /v1/session is throttled per source, so the test-traveler form can be refused; it shows no countdown.
  async function syntheticSignIn(error: unknown) {
    signIn.mockRejectedValueOnce(error);
    const user = userEvent.setup();
    render(<AuthScreen next={null} initialMode="signin" allowFixtures />);
    const submit = screen.getByRole("button", { name: "Sign in" });
    await waitFor(() => expect(submit).toBeEnabled());
    await user.click(submit);
    await waitFor(() => expect(signIn).toHaveBeenCalledWith({ alias: "traveler_A", audience: "traveler" }));
    return (await screen.findByRole("alert")).textContent?.trim();
  }

  it("the test-traveler sign-in: a 429 reads the wait sentence, with or without Retry-After (allowed); other refusals keep their words (denied)", async () => {
    expect(await syntheticSignIn(throttled())).toBe(sentence);
    cleanup();
    expect(await syntheticSignIn(throttled(30))).toBe(sentence);
    cleanup();
    for (const [error, words] of others) {
      expect(await syntheticSignIn(error)).toBe(words);
      cleanup();
    }
  });

  it("the sentence is the shared constant mobile pins (limits-parity)", () => {
    expect(sentence).toBe(failureMessages.rateLimited);
  });
});

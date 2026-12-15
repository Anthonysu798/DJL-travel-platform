import { afterAll, afterEach, expect, it, vi } from "vitest";
import { render, screen } from "@testing-library/react";
import type { RentalRate } from "@contract";
import { SupplierRates } from "./supplier-rates";

const rates: RentalRate[] = [{
  supplier:"Synthetic", vehicle:"Test compact", category:"compact", transmission:"automatic",
  seats:5, currency:"CAD", totalMinor:12500, paymentType:"postpaid", rateKey:"test-only",
}];
// The build mode is common to the suite. Resolve the real component graph
// once, before the individual checks, and change only the injected response.
const api = vi.hoisted(() => {
  vi.stubEnv("NEXT_PUBLIC_DJL_SANDBOX", "1");
  vi.stubEnv("NEXT_PUBLIC_DJL_DUFFEL", "flights");
  vi.stubEnv("DJL_REQUIRE_PROFILE", "sandbox");
  return { travelCapabilities:vi.fn(), carRates:vi.fn() };
});
vi.mock("@/lib/server-http", () => ({
  getSession: async () => ({ alias:"synthetic", role:"traveler", audience:"traveler" }),
  serverClient: async (anonymous: boolean) => {
    expect(anonymous).toBe(true);
    return api;
  },
}));
vi.mock("@/i18n/server", () => ({ requestCopy:async () => ({ tx:(text:string) => text }) }));
vi.mock("@/features/journey/journey-hero", () => ({
  JourneyHero: ({description}:{description:string}) => <p>{description}</p>,
}));
vi.mock("./rental-search", () => ({ RentalSearch: () => null }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ refresh:vi.fn() }) }));

afterEach(() => { vi.resetAllMocks(); });
afterAll(() => { vi.unstubAllEnvs(); });

const enabled = {profile:"sandbox", counterRentals:true, flights:true, stays:false, cars:false};
for (const [scenario, capability, allowed] of [
  ["verified counter access", enabled, true],
  ["adapter without reservations", {...enabled, counterRentals:false}, false],
  ["catalog instead of counter", {...enabled, cars:true}, false],
  ["different provider profile", {...enabled, profile:"mock"}, false],
  ["unavailable capability check", undefined, false],
  ["incorrect flag type", {...enabled, counterRentals:"true"}, false],
] as const) {
  it(`supplier comparison respects ${scenario} even if a stale rate has a handle`, async () => {
    if (capability) api.travelCapabilities.mockResolvedValue(capability);
    else api.travelCapabilities.mockRejectedValue(new Error("temporarily unavailable"));
    api.carRates.mockResolvedValue({ items:rates, testLocation:false });
    render(await SupplierRates({ query:{ pickup:"YYZ" } }));
    expect(screen.getByText("CAD 125.00")).toBeVisible();
    expect(!!screen.queryByRole("button", { name:"Check final price" })).toBe(allowed);
    expect(!!screen.queryByText("Reservable only")).toBe(allowed);
    expect(!!screen.queryByText(/reserve a car you can pay/i)).toBe(allowed);
    expect(!!screen.queryByText("Comparison only")).toBe(!allowed);
  });
}

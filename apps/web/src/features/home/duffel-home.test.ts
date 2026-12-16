import { afterEach, expect, it, vi } from "vitest";
const flights = vi.fn();
const hotels = vi.fn();
vi.mock("@/lib/server-http", () => ({ serverClient: () => ({ flights, hotels }) }));
afterEach(() => { vi.unstubAllEnvs(); vi.resetModules(); vi.clearAllMocks(); });

it("uses anonymous supplier fares and rolling dates without requesting mock stays or re-running every search", { timeout: 30_000 }, async () => {
  vi.stubEnv("NEXT_PUBLIC_DJL_DUFFEL", "flights");
  const { loadHome } = await import("./home-data");
  const { enabledProducts } = await import("@/lib/products");
  const segment = { durationMinutes: 93, departureLocal: "2027-02-06T11:30", arrivalLocal: "2027-02-06T13:03", stops: 0 };
  flights.mockResolvedValue({ items: [{ capabilities: ["book"], currency: "GBP", totalMinor: 5345,
    details: { carrier: "Supplier airline", carrierCode: "ZZ", segments: [segment] } }] });
  const cards = await loadHome();
  expect(enabledProducts().map(item => item.route)).toEqual(["flights"]);
  expect(hotels).not.toHaveBeenCalled();
  expect(cards.countries).toEqual(["Canada", "United Kingdom", "France", "Japan", "United States"]);
  expect(cards.destinations[0].flight).toMatchObject({ carrier:"Supplier airline", carrierCode:"ZZ", price:5345, currency:"GBP", minutes:93 });
  expect(cards.flights[0].href).toContain(new Date(Date.now() + 35 * 86400000).toISOString().slice(0, 10));
  await loadHome();
  expect(flights).toHaveBeenCalledTimes(6);
});

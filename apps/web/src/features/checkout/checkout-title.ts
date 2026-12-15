// The checkout page's document title names the product kind, never the offer, so the tab and history
// say which checkout this is without exposing the trip. The root layout appends " | DJL Travel".
const kindTitles: Record<string, string> = { hotels: "Hotel", flights: "Flight", cars: "Car rental" };

/** "Checkout · Car rental" for a live collection route; plain "Checkout" for anything else. */
export function checkoutTitle(route: unknown) {
  const kind = typeof route === "string" && Object.hasOwn(kindTitles, route) ? kindTitles[route] : undefined;
  return kind ? `Checkout · ${kind}` : "Checkout";
}

import { duffel } from "@/lib/products";
import { serverClient } from "@/lib/server-http";

/** A build flag alone never grants access to counter reservations. */
export async function counterReservationsAvailable(): Promise<boolean> {
  if (!duffel || process.env.NEXT_PUBLIC_DJL_SANDBOX !== "1" ||
      process.env.DJL_REQUIRE_PROFILE !== "sandbox") return false;
  try {
    const flags = await (await serverClient(true)).travelCapabilities();
    return flags.profile === "sandbox" && flags.cars === false && flags.counterRentals === true;
  } catch {
    // Rates remain comparable if the reservation capability cannot be verified.
    return false;
  }
}

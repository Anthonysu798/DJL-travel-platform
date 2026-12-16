import { expect, it } from "vitest";
import { dateIn, validTimeZone } from "./traveler-today";

it("uses the traveler's calendar day, not UTC's, in the evening in the Americas", () => {
  const evening = new Date("2026-12-16T02:30:00Z"); // 21:30 on Dec 15 in Toronto
  expect(dateIn("America/Toronto", evening)).toBe("2026-12-15");
  expect(dateIn("UTC", evening)).toBe("2026-12-16");
  expect(dateIn("Asia/Shanghai", evening)).toBe("2026-12-16");
});

it("accepts real IANA zones and refuses anything else", () => {
  expect(validTimeZone("Europe/Paris")).toBe("Europe/Paris");
  expect(validTimeZone("Not/AZone")).toBeUndefined();
  expect(validTimeZone(undefined)).toBeUndefined();
  expect(validTimeZone("x".repeat(80))).toBeUndefined();
});

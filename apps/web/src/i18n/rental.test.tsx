import { render } from "@testing-library/react";
import { it, expect, vi } from "vitest";
import { offer, carDetails, trip } from "@/test/fixtures";
import { carView } from "@/features/products/car-view";
import { OfferTermsLine, TermsSteps } from "@/features/products/offer-cancellation";
import { CopyProvider } from "./client";
import { catalog, createCopy, type Locale } from "../../../../packages/i18n/translate";

vi.mock("next/navigation", () => ({ usePathname: () => "/cars" }));

const check = (language: Locale) => async () => {
  const messages = await catalog(language);
  const tx = createCopy(language, messages);
  const deadline = "2027-01-10T15:00:00Z";
  const late = { tier: "late", deadlineAt: "2027-01-11T15:00:00Z", feeMinor: 1500 };
  const before = { tier: "free", feeMinor: 0, lateFeeMinor: 1500, deadlineAt: deadline };
  const rental = offer("car", {details: {...carDetails, cancellation: late}});
  const stale = offer("car", {details: {...carDetails, cancellation: before}});
  const now = Date.parse(deadline) + 1000;
  const Extra = carView.TripExtra!;
  const { container } = render(
    <CopyProvider locale={language} messages={messages}>
      <OfferTermsLine offer={rental} now={now} />
      <OfferTermsLine offer={stale} now={now} />
      <ol><TermsSteps offer={rental} now={now} /></ol>
      <Extra trip={trip("car")} />
    </CopyProvider>
  );
  const message = container.textContent!;
  expect(message).not.toMatch(/Free cancellation|Cancelling before|Get a fresh quote|Return the car/);
  expect(message).toContain(tx("USD 15.00"));
  expect(message).toContain(tx("CAD 200.00"));
  expect(message).toContain(tx("Get a fresh quote to see the current terms."));
  expect(message).toContain(tx("Return the car with a full tank at the drop-off location and local time shown above."));
  expect(message).toContain("10:00");
  expect(tx(carView.checkoutNote!(rental)!)).not.toContain("deposit is held");
  expect(tx(carView.detailAssurance!(rental)!)).not.toContain("deposit is held");
};

for (const language of ["fr","es","zh-Hans","zh-Hant"] as const) {
  it("preserves the separate deposit currency and expired cancellation terms in " + language, check(language));
}

import { render, screen } from "@testing-library/react";
import { it, expect, vi } from "vitest";
import { offer } from "@/test/fixtures";
import { hotelView } from "@/features/products/hotel-view";
import { CopyProvider } from "./client";
import { catalog } from "../../../../packages/i18n/translate";
vi.mock("next/navigation", () => ({ usePathname: () => "/hotels" }));
it("keeps the hotel name and translates the stay dates and room", async () => {
  const Body = hotelView.ResultBody;
  const { container } = render(
    <CopyProvider locale="zh-Hans" messages={await catalog("zh-Hans")}>
      <Body offer={offer("hotel")} />
    </CopyProvider>,
  );
  expect(screen.getByText("Harbour House")).toBeVisible();
  expect(container.textContent).toContain("特大床房");
  expect(container.textContent).toContain("2027年2月6日 至 2027年2月8日");
});

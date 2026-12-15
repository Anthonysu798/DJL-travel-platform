import {renderToString} from "react-dom/server";
import {render, screen} from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import {expect, it, vi} from "vitest";
import {AccountDashboard} from "./account-dashboard";

vi.mock("next/navigation", () => ({useRouter: () => ({refresh: vi.fn()})}));

it("offers the dashboard menu only when it can open and accepts the first activation", async () => {
  const dashboard = <AccountDashboard rows={[]} refunds={[]} name="Traveler A" today="2027-01-01"
    welcome={false} warning="" saved={false} test>Test details</AccountDashboard>;
  const initial = new DOMParser().parseFromString(renderToString(dashboard), "text/html");
  expect(initial.querySelector(".ac-top .ac-avatar")?.hasAttribute("disabled")).toBe(true);
  expect(initial.querySelector(".ac-top .ac-toggle")?.hasAttribute("disabled")).toBe(true);
  expect(initial.querySelector(".ac-top .language-picker")?.hasAttribute("disabled")).toBe(true);
  const user = userEvent.setup();
  render(dashboard);
  const trigger = screen.getByRole("button", {name: "Account menu, Traveler A"});
  expect(trigger).toBeEnabled();
  expect(screen.getByRole("button", {name:"Language"})).toBeEnabled();
  await user.click(trigger);
  expect(await screen.findByRole("menuitem", {name:"Traveler details"})).toBeVisible();
  expect(screen.getByRole("menuitem", {name:"Sign out"})).toBeVisible();
  await user.keyboard("{Escape}");
  expect(trigger).toHaveFocus();
});

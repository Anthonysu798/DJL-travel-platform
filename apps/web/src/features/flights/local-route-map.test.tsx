import { render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { expect, it, vi } from "vitest";
import { contentSecurityPolicy } from "../../../next.config";
import { LocalRouteMap } from "./local-route-map";

it("draws the synthetic flight with the bundled atlas and local zoom controls", async () => {
  const user = userEvent.setup();
  const {container} = render(<LocalRouteMap
    from={{ code:"YYZ",lat:43.68,lon:-79.63 }} to={{code:"YVR",lat:49.19,lon:-123.18}} />);
  expect(screen.getByText("YYZ")).toBeVisible();
  expect(screen.getByText("YVR")).toBeVisible();
  const sources = [...container.querySelectorAll("image")].map(svg=>svg.getAttribute("href"));
  expect(sources.length).toBeGreaterThan(0);
  expect(new Set(sources)).toEqual(new Set(["/images/journey/atlas.svg"]));
  const out = screen.getByRole("button",{name:"Zoom out"});
  expect(out).toBeDisabled();
  await user.click(screen.getByRole("button",{name:"Zoom in"}));
  expect(out).toBeEnabled();
  await user.click(out);
  expect(out).toBeDisabled();
});

it("blocks external map origins in the loopback build", () => {
  vi.stubEnv("DJL_REQUIRE_PROFILE","mock");
  try { expect(contentSecurityPolicy(false,false)).not.toMatch(/openstreetmap/); }
  finally { vi.unstubAllEnvs(); }
});

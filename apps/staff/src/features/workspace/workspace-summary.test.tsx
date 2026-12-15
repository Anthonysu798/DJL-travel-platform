import { render, screen } from "@testing-library/react";
import { it, expect } from "vitest";
import userEvent from "@testing-library/user-event";
import { WorkspaceHome } from "./workspace-home";

it("filters only the visible queue and clears selection when changing the chart", async () => {
  const user = userEvent.setup();
  const items = ["support", "manager"].map((role, i) => ({
    id: "staff" + i,
    title: "Member " + i,
    status: "active",
    fields: { role },
    version: 1,
    actions: [],
  }));
  render(<WorkspaceHome permitted={["access"]} counts={{ access: 54 }} preview={{ items, nextCursor: "next" }} />);
  expect(screen.getByRole("link", { name: "Staff access, 54 records" })).toBeVisible();
  expect(screen.getByText("First page", { selector: "h2" })).toBeVisible();
  await user.click(screen.getByRole("button", { name: /Manager/ }));
  expect(screen.queryByText("Member 0")).toBeNull();
  await user.click(screen.getByRole("button", { name: "Status" }));
  expect(screen.getByText("Member 0")).toBeVisible();
});
it("uses the later complete audit snapshot for both counts", () => {
  render(
    <WorkspaceHome
      permitted={["audit"]}
      counts={{ audit: 0 }}
      preview={{
        items: [{ id: "event", title: "open_workspace", status: "allow", fields: {}, version: 1, actions: [] }],
        nextCursor: null,
      }}
    />,
  );
  expect(screen.getByRole("link", { name: "Audit history, 1 record" })).toBeVisible();
});

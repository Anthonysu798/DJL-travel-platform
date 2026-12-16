// The staff selector contract (PM decision 38, V11-STAFF-UI.2). tests/browser/lib/staff-selectors.mjs is the one
// manifest of every accessible name, label, heading, link, feedback text, inline message and CSS hook the staff
// browser journeys locate. This file renders the staff components and asserts that each manifest entry resolves on
// the screen its `where` names, by role and exact accessible name (a substring of the source is not enough). It
// also fails when an entry has no screen, when a screen is unknown, and when a journey spells a selector inline
// instead of importing it from the manifest, so the contract stays frozen from now on.
import { existsSync, readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { act, cleanup, render, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import type { StaffItem } from "@contract";
// @ts-expect-error -- plain ESM shared with the Playwright journeys (no .d.ts); typed by Manifest below.
import * as manifest from "../../../tests/browser/lib/staff-selectors.mjs";

const mocks = vi.hoisted(() => ({
  client: {
    signIn: vi.fn(), signOut: vi.fn(), stepUp: vi.fn(), inviteStaff: vi.fn(),
    actCases: vi.fn(), actRisk: vi.fn(), actRefunds: vi.fn(), actAccess: vi.fn(),
    getCases: vi.fn(), getRisk: vi.fn(), getRefunds: vi.fn(), getAccess: vi.fn(), getAudit: vi.fn(),
  },
  passkey: { passkeyProof: vi.fn(), enrollPasskey: vi.fn() },
  session: { getSession: vi.fn() },
}));
vi.mock("@/lib/http", () => {
  class ApiError extends Error {
    constructor(readonly status: number, readonly code: string, message: string) { super(message); }
  }
  return { ApiError, client: mocks.client, message: (error: unknown) => (error instanceof Error ? error.message : "Unavailable.") };
});
vi.mock("@/lib/passkey", () => ({ ...mocks.passkey, passkeyError: () => "Passkey failed." }));
vi.mock("@/lib/server-http", () => ({ getSession: mocks.session.getSession, serverClient: vi.fn() }));
vi.mock("next/navigation", () => ({ usePathname: () => "/staff/cases" }));

import StaffLayout from "@/app/staff/layout";
import { InviteStaff } from "@/features/access/invite-staff";
import { RecordDetail } from "@/features/workspace/record-detail";
import { RecordFields } from "@/features/workspace/record-fields";
import { QueueView } from "@/features/workspace/record-queue";
import { SignInView } from "@/features/workspace/sign-in-view";
import { StaffHeader } from "@/features/workspace/staff-header";
import { StaffSessionCover } from "@/features/workspace/session-controls";
import { SessionGuard } from "@/features/workspace/session-guard";
import { Unavailable } from "@/features/workspace/unavailable";
import { WorkspaceNav } from "@/features/workspace/workspace-nav";
import { itemHref, modules, type Module } from "@/lib/modules";

// ---------------------------------------------------------------------------------------------------------------
// The manifest (plain ESM shared with the Playwright journeys), typed here.
type Names = Readonly<Record<string, string>>;
type Manifest = {
  buttons: Names; labels: Names; headings: Readonly<Record<string, string | RegExp>>; links: Names; records: Names;
  messages: Names; validation: Names; actionForms: Readonly<Record<string, readonly string[]>>; statuses: Names;
  recordFields: Names; fieldValues: Names; forbiddenLabels: Names; hooks: Names; modules: readonly Module[];
  where: Readonly<Record<string, Readonly<Record<string, readonly string[]>>>>;
  linkTo: (path: string) => string; moduleLink: (module: string) => string; inForm: (selector: string) => string;
  referencePattern: RegExp; paintHidden: Names;
};
const root = resolve(dirname(fileURLToPath(import.meta.url)), "../../..");
const repo = (path: string) => resolve(root, path);
const ui = manifest as Manifest;
const journeys = ["tests/browser/staff-live.mjs", "tests/browser/staff.mjs", "tests/browser/staff-cars.mjs", "tests/browser/lib/staff-session.mjs",
  // PM decision 51(f): the clean-check refund recovery and the Computer Use profile and viewer scripts.
  "tests/browser/staff-refund-recovery.mjs", "tests/browser/staff-view.mjs", "tests/browser/staff-profiles.mjs",
  "tests/browser/session-return.mjs"];
// Groups checked entry by entry through `where`. actionForms is checked form by form below.
const groups = ["buttons", "labels", "headings", "links", "records", "messages", "validation", "statuses", "recordFields", "fieldValues", "hooks"] as const;
type Group = typeof groups[number];

// ---------------------------------------------------------------------------------------------------------------
// Synthetic staff records (no customer data).
const id = (n: number) => `00000000-0000-4000-8000-${String(n).padStart(12, "0")}`;
const items = {
  cases: { id: id(1), title: "Lakeside hotel stay", status: "confirmed", version: 3,
    fields: { kind: "hotel", assignee: "qa_support", team: "north", contact: "Masked", currency: "CAD", amountMinor: 45000, remainingMinor: 45000, notes: 0 },
    actions: ["assign", "add_note", "reveal_contact", "request_refund"] },
  risk: { id: id(2), title: "Booking review", status: "held", version: 1,
    fields: { kind: "car", amountMinor: 13221, currency: "USD", signal: "manual_review" }, actions: ["hold_release_or_decline"] },
  refunds: { id: id(3), title: "Refund request", status: "pending", version: 1,
    fields: { kind: "hotel", amountMinor: 1100, currency: "CAD", beneficiary: "Original tender", bookingId: id(1), reason: "service_adjustment" },
    actions: ["approve_or_reject"] },
  member: { id: "invitee", title: "invitee", status: "active", version: 2,
    fields: { type: "member", role: "support", team: "north", target: "invitee" }, actions: ["invite_suspend_revoke", "request_or_approve_grant"] },
  grant: { id: id(5), title: "Access request", status: "pending", version: 1,
    fields: { type: "grant", role: "auditor", target: "invitee" }, actions: ["request_or_approve_grant"] },
  support: { id: id(6), title: "Refund not received", status: "open", version: 1,
    fields: { reference: "DJL-A1B2C3", topic: "refund", priority: "urgent", kind: "hotel", booking: "Lakeside hotel stay", messageCount: 2, lastAuthor: "system" },
    actions: ["reply_support_case", "resolve_support_case"] },
  audit: { id: "41", title: "add_note", status: "allow", version: 1, fields: { actor: "qa_support", role: "support", objectId: id(1), reason: "case_note" }, actions: [] },
} satisfies Record<string, StaffItem>;
const carFacts = { kind: "car", pickup: "YYZ · Mon, Jan 11, 2027 · 10:00 (Toronto time)", dropoff: "YYZ · Thu, Jan 14, 2027 · 10:00 (Toronto time)",
  vehicleClass: "compact", supplier: "Harbour Car Hire" };

/** The record, module and (for access) kind whose form an action opens, and valid values for its fields. */
const actionHome: Record<string, { module: Module; item: StaffItem; act: keyof typeof mocks.client; fill?: (user: User, form: HTMLElement) => Promise<void> }> = {
  assign: { module: "cases", item: items.cases, act: "actCases", fill: (user, form) => user.type(within(form).getByLabelText(ui.labels.teamMemberAlias), "qa_peer") },
  add_note: { module: "cases", item: items.cases, act: "actCases", fill: (user, form) => user.type(within(form).getByLabelText(ui.labels.caseNote), "Synthetic follow-up.") },
  reveal_contact: { module: "cases", item: items.cases, act: "actCases", fill: (user, form) => user.click(within(form).getByRole("checkbox")) },
  request_refund: { module: "cases", item: items.cases, act: "actCases", fill: async (user, form) => {
    await user.type(within(form).getByLabelText(ui.labels.refundAmount), "11.00");
    await user.type(within(form).getByLabelText(ui.labels.refundReason), "service_adjustment");
  } },
  hold_release_or_decline: { module: "risk", item: items.risk, act: "actRisk", fill: async (user, form) => {
    await user.selectOptions(form.querySelector<HTMLSelectElement>(ui.hooks.decisionSelect)!, "release");
    await user.type(within(form).getByLabelText(ui.labels.decisionReason), "payment_verified");
  } },
  approve_or_reject: { module: "refunds", item: items.refunds, act: "actRefunds",
    fill: (user, form) => user.selectOptions(form.querySelector<HTMLSelectElement>(ui.hooks.decisionSelect)!, "approve").then(() => undefined) },
  invite_suspend_revoke: { module: "access", item: items.member, act: "actAccess",
    fill: (user, form) => user.selectOptions(form.querySelector<HTMLSelectElement>(ui.hooks.decisionSelect)!, "suspend").then(() => undefined) },
  "request_or_approve_grant:member": { module: "access", item: items.member, act: "actAccess",
    fill: (user, form) => user.selectOptions(form.querySelector<HTMLSelectElement>(ui.hooks.roleSelect)!, "auditor").then(() => undefined) },
  request_or_approve_grant: { module: "access", item: items.grant, act: "actAccess", fill: (user, form) => user.click(within(form).getByRole("checkbox")) },
};
/** The action behind each action form's submit name (the journeys key forms by that name, "<name>:<kind>" for access). */
const formAction: Record<string, string> = {
  [ui.buttons.reassignCase]: "assign", [ui.buttons.addCaseNote]: "add_note", [ui.buttons.requestRefund]: "request_refund",
  [ui.buttons.revealContact]: "reveal_contact", [ui.buttons.resolveHold]: "hold_release_or_decline", [ui.buttons.reviewRefund]: "approve_or_reject",
  [ui.buttons.manageStaffAccount]: "invite_suspend_revoke", [`${ui.buttons.reviewAccessGrant}:member`]: "request_or_approve_grant:member",
  [`${ui.buttons.reviewAccessGrant}:grant`]: "request_or_approve_grant",
};
const optionName = (action: string) => Object.entries(formAction).find(([, value]) => value === action)![0].replace(/:(member|grant)$/, "");

// ---------------------------------------------------------------------------------------------------------------
// Screens: each renders one state of the staff console and returns the element to search.
type User = ReturnType<typeof userEvent.setup>;
let user: User;

async function openForm(action: string) {
  const home = actionHome[action];
  const { container } = render(<RecordDetail module={home.module} initial={home.item} />);
  await user.click(screen.getByRole("button", { name: optionName(action) }));
  return { container, form: container.querySelector<HTMLFormElement>(ui.hooks.form)! };
}

async function submitForm(form: HTMLElement, name: string) {
  await user.click(within(form).getByRole("button", { name }));
}

async function enrol() {
  const view = render(<SignInView />);
  await user.click(screen.getByRole("button", { name: ui.buttons.registerOrRecover }));
  return view.container;
}

async function revealed() {
  mocks.client.actCases.mockResolvedValue({ ...items.cases, fields: { ...items.cases.fields, contact: "qa-contact@example.invalid" } });
  const { form, container } = await openForm("reveal_contact");
  await user.click(within(form).getByRole("checkbox"));
  await submitForm(form, ui.buttons.revealContact);
  await screen.findByRole("button", { name: ui.buttons.maskContact });
  return container;
}

const screens: Record<string, () => Promise<HTMLElement>> = {
  "session:verified": async () => {
    const session = { alias: "qa_support", audience: "staff", role: "support" };
    vi.stubGlobal("fetch", vi.fn().mockResolvedValue(Response.json(session)));
    const view = render(<SessionGuard session={session}><p>Verified content</p></SessionGuard>);
    await screen.findByText("Verified content");
    return view.container;
  },
  "session:ending": async () => {
    vi.useFakeTimers();
    const view = render(<StaffSessionCover />);
    window.dispatchEvent(new StorageEvent("storage", { key: "djl.staff.session-change", newValue: "ending" }));
    expect(document.body.dataset.travelSession).toBe("ending");
    return view.container;
  },
  "sign-in": async () => render(<SignInView />).container,
  "sign-in:empty": async () => {
    const { container } = render(<SignInView />);
    await user.click(screen.getByRole("button", { name: ui.buttons.signIn }));
    return container;
  },
  enrol,
  "enrol:empty": async () => {
    const container = await enrol();
    await user.click(screen.getByRole("button", { name: ui.buttons.registerPasskey }));
    return container;
  },
  "enrol:registered": async () => {
    mocks.passkey.enrollPasskey.mockResolvedValue(undefined);
    const container = await enrol();
    await user.type(screen.getByLabelText(ui.labels.staffAlias), "qa_support");
    await user.type(screen.getByLabelText(ui.labels.recoveryCode), "synthetic-recovery");
    await user.click(screen.getByRole("button", { name: ui.buttons.registerPasskey }));
    await screen.findByRole("status");
    return container;
  },
  header: async () => render(<StaffHeader session={{ alias: "qa_support", role: "support" }} />).container,
  layout: async () => {
    mocks.session.getSession.mockResolvedValue(null);
    return render(await StaffLayout({ children: <p>Synthetic page</p> })).container;
  },
  ...Object.fromEntries((["cases", "support", "risk", "refunds", "access", "audit"] as const).map((module) => [`queue:${module}`, async () => {
    const rows: StaffItem[] = module === "audit" ? [items.audit, { ...items.audit, id: "42", title: "invite_suspend_revoke" }]
      : [module === "access" ? items.member : items[module]];
    return render(<QueueView module={module} q="" page={{ items: rows, nextCursor: null }} />).container;
  }])),
  "queue:empty": async () => render(<QueueView module="cases" q="" page={{ items: [], nextCursor: null }} />).container,
  "record:cases": async () => render(<RecordDetail module="cases" initial={items.cases} />).container,
  "record:cases:verified": async () => {
    mocks.passkey.passkeyProof.mockResolvedValue({ challengeId: "c" });
    mocks.client.stepUp.mockResolvedValue({});
    const { container } = render(<RecordDetail module="cases" initial={items.cases} />);
    await user.click(screen.getByRole("button", { name: ui.buttons.verifyPasskey }));
    await screen.findByRole("status");
    return container;
  },
  "record:cases:revealed": revealed,
  "record:cases:masked": async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    const container = await revealed();
    await act(async () => { await vi.advanceTimersByTimeAsync(12_000); });
    return container;
  },
  "record:risk": async () => render(<RecordDetail module="risk" initial={items.risk} />).container,
  "record:refunds": async () => render(<RecordDetail module="refunds" initial={items.refunds} />).container,
  "record:refunds:settled": async () => render(<RecordDetail module="refunds" initial={{ ...items.refunds, status: "settled", actions: [] }} />).container,
  "record:access:member": async () => render(<RecordDetail module="access" initial={items.member} />).container,
  "record:access:grant": async () => render(<RecordDetail module="access" initial={items.grant} />).container,
  "record:access:requested": async () => {
    mocks.client.actAccess.mockResolvedValue({ ...items.grant, id: id(6) });
    const { form, container } = await openForm("request_or_approve_grant:member");
    await actionHome["request_or_approve_grant:member"].fill!(user, form);
    await submitForm(form, ui.buttons.reviewAccessGrant);
    await screen.findByRole("status");
    return container;
  },
  "record:audit": async () => render(<RecordDetail module="audit" initial={items.audit} />).container,
  unavailable: async () => render(<Unavailable />).container,
  "unavailable:workspace": async () => render(<Unavailable title="Workspace unavailable" />).container,
  invite: async () => render(<InviteStaff />).container,
  "invite:empty": async () => {
    const { container } = render(<InviteStaff />);
    await user.click(screen.getByRole("button", { name: ui.buttons.verifyAndInvite }));
    return container;
  },
  "invite:bad-alias": async () => {
    const { container } = render(<InviteStaff />);
    await user.type(screen.getByLabelText(ui.labels.staffAlias), "9x");
    await user.click(screen.getByRole("button", { name: ui.buttons.verifyAndInvite }));
    return container;
  },
  "invite:sent": async () => {
    mocks.passkey.passkeyProof.mockResolvedValue({ challengeId: "c" });
    mocks.client.stepUp.mockResolvedValue({});
    mocks.client.inviteStaff.mockResolvedValue({});
    const { container } = render(<InviteStaff />);
    await user.type(screen.getByLabelText(ui.labels.staffAlias), "qa_invitee");
    await user.click(screen.getByRole("button", { name: ui.buttons.verifyAndInvite }));
    await screen.findByRole("status");
    return container;
  },
  "form:request_refund:bad-amount": async () => {
    const { form, container } = await openForm("request_refund");
    await user.type(within(form).getByLabelText(ui.labels.refundAmount), "12.345");
    await user.type(within(form).getByLabelText(ui.labels.refundReason), "service_adjustment");
    await submitForm(form, ui.buttons.requestRefund);
    return container;
  },
  ...Object.fromEntries(Object.keys(actionHome).map((action) => [`form:${action}`, async () => (await openForm(action)).container])),
  ...Object.fromEntries(Object.keys(actionHome).map((action) => [`done:${action}`, async () => {
    const home = actionHome[action];
    mocks.client[home.act].mockResolvedValue({ ...home.item, version: home.item.version + 1, actions: [] });
    const { form, container } = await openForm(action);
    await home.fill?.(user, form);
    await submitForm(form, optionName(action));
    await screen.findByRole("status");
    return container;
  }])),
  "fields:car-case": async () => render(<RecordFields module="cases" item={{ ...items.cases, fields: { ...items.cases.fields, ...carFacts } }} />).container,
  "fields:hotel-case": async () => render(<RecordFields module="cases" item={items.cases} />).container,
  "fields:car-refund": async () => render(<RecordFields module="refunds"
    item={{ ...items.refunds, fields: { ...items.refunds.fields, ...carFacts, execution: "review", attempts: 2 } }} />).container,
};
/** Framework-provided hooks: mounted by Next.js on every page, not by the staff console, so no component renders them. */
const frameworkScreens = new Set(["next.js"]);

// ---------------------------------------------------------------------------------------------------------------
// One assertion per group: the entry resolves on the screen with its role and exact accessible name.
const normal = (text: string | null) => (text ?? "").replace(/\s+/g, " ").trim();
const escape = (text: string) => text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
const feedback = (scope: HTMLElement) => [...within(scope).queryAllByRole("status"), ...within(scope).queryAllByRole("alert")];

function expectResolves(group: Group, key: string, scope: HTMLElement, screenName: string) {
  const value = (ui[group] as Record<string, string | RegExp>)[key];
  const where = `${group}.${key} on ${screenName}`;
  switch (group) {
    case "buttons":
      expect(within(scope).queryAllByRole("button", { name: value }), where).not.toHaveLength(0);
      return;
    case "labels": {
      const controls = within(scope).getAllByLabelText(value as string, { exact: true });
      expect(controls, where).toHaveLength(1);
      expect(controls[0], where).toHaveAccessibleName(value as string);
      expect(controls[0].matches("input, textarea, select"), where).toBe(true);
      // Playwright's getByLabel matches a case-insensitive substring and is strict: it must find this control only.
      expect(within(scope).getAllByLabelText(new RegExp(escape(value as string), "i")), where).toEqual(controls);
      return;
    }
    case "headings":
      expect(within(scope).queryAllByRole("heading", { name: value }), where).not.toHaveLength(0);
      return;
    case "links":
      expect(within(scope).queryAllByRole("link", { name: value }), where).not.toHaveLength(0);
      return;
    case "records":
      expect(within(scope).queryAllByRole(screenName.startsWith("queue:") ? "link" : "heading", { name: value }), where).not.toHaveLength(0);
      return;
    case "messages": {
      // The text of a status or alert region, or of one element inside it (the empty queue's title sits above its
      // hint). "Passkey verified." is followed by the five-minute window; the journeys match it as a prefix.
      const texts = feedback(scope).flatMap((region) => [region, ...region.querySelectorAll("*")]).map((element) => normal(element.textContent));
      const found = key === "passkeyVerified" ? texts.some((text) => text.startsWith(value as string)) : texts.includes(value as string);
      expect(found, `${where}: ${JSON.stringify(texts)}`).toBe(true);
      return;
    }
    case "validation": {
      const texts = within(scope).queryAllByRole("alert").map((element) => normal(element.textContent));
      expect(texts, where).toContain(value);
      return;
    }
    case "statuses":
      expect(within(scope).getByText(value as string, { exact: true }), where).toHaveClass("status");
      return;
    case "recordFields":
      expect(within(scope).queryAllByRole("term").map((element) => normal(element.textContent)), where).toContain(value);
      return;
    case "fieldValues":
      expect(within(scope).queryAllByRole("definition").map((element) => normal(element.textContent)), where).toContain(value);
      return;
    case "hooks":
      expect((key === "body" ? document : scope).querySelector(value as string), where).not.toBeNull();
      return;
  }
}

beforeEach(() => {
  for (const mock of [...Object.values(mocks.client), ...Object.values(mocks.passkey), ...Object.values(mocks.session)]) mock.mockReset();
  user = userEvent.setup();
});
afterEach(() => {
  cleanup();
  delete document.body.dataset.travelSession;
  vi.unstubAllGlobals();
  vi.useRealTimers();
});

describe("the staff selector manifest is complete", () => {
  it("names a screen for every entry, and only entries that exist", () => {
    for (const group of groups) {
      const entries = Object.keys(ui[group] as object).sort();
      expect(Object.keys(ui.where[group] ?? {}).sort(), `where.${group}`).toEqual(entries);
      for (const key of entries) expect(ui.where[group][key].length, `where.${group}.${key}`).toBeGreaterThan(0);
    }
  });

  it("knows every screen it names", () => {
    const named = new Set(groups.flatMap((group) => Object.values(ui.where[group]).flat()));
    for (const name of named) expect(name in screens || frameworkScreens.has(name), name).toBe(true);
    expect(Object.entries(ui.where.hooks).filter(([, at]) => at.some((name) => frameworkScreens.has(name))).map(([key]) => key)).toEqual(["routeAnnouncerId"]);
  });

  it("keys the action forms by the submit names the manifest lists", () => {
    expect(Object.keys(ui.actionForms).sort()).toEqual(Object.keys(formAction).sort());
  });
});

describe("every manifest entry resolves by role and exact accessible name (PM decision 38)", () => {
  const cases = groups.flatMap((group) => Object.entries(ui.where[group]).flatMap(([key, at]) =>
    at.filter((name) => !frameworkScreens.has(name)).map((name) => [`${group}.${key}`, name, group, key] as const)));

  it.each(cases)("%s on %s", async (_label, name, group, key) => {
    const scope = await screens[name]();
    expectResolves(group, key, scope, name);
  });
});

describe("record actions: option, form and inline messages", () => {
  it.each(Object.entries(ui.actionForms))("%s: an aria-pressed option opens a noValidate form whose submit has the same name, and an empty submit shows exactly these messages", async (formKey, expected) => {
    const name = formKey.replace(/:(member|grant)$/, "");
    const action = formAction[formKey];
    const home = actionHome[action];
    const { container } = render(<RecordDetail module={home.module} initial={home.item} />);
    const options = [...container.querySelectorAll<HTMLButtonElement>(ui.hooks.actionOption)];
    expect(options.map((option) => normal(option.textContent))).toContain(name);
    await user.click(screen.getByRole("button", { name }));
    const form = container.querySelector<HTMLFormElement>(ui.hooks.form)!;
    expect(form.noValidate).toBe(true);
    expect(within(form).getByRole("button", { name })).toHaveAttribute("type", "submit");
    await submitForm(form, name);
    const shown = within(form).getAllByRole("alert").map((element) => normal(element.textContent));
    expect([...shown].sort()).toEqual([...expected].sort());
    expect(mocks.client[home.act]).not.toHaveBeenCalled();
  });
});

describe("link hooks", () => {
  it("moduleLink: each workspace module is a link to /staff/<module> named after the module", () => {
    const { container } = render(<WorkspaceNav permitted={[...ui.modules]} />);
    expect([...ui.modules].sort()).toEqual(Object.keys(modules).sort());
    for (const module of ui.modules) {
      const link = container.querySelector(ui.moduleLink(module));
      expect(link, module).not.toBeNull();
      expect(link).toHaveAccessibleName(modules[module].label);
    }
  });

  it("linkTo: each queue row links to its record path, named by the record title", () => {
    for (const [module, item] of [["cases", items.cases], ["risk", items.risk], ["refunds", items.refunds], ["access", items.member], ["access", items.grant]] as const) {
      const { container } = render(<QueueView module={module} q="" page={{ items: [item], nextCursor: null }} />);
      const link = container.querySelector(ui.linkTo(itemHref(module, item)));
      expect(link, `${module} ${item.id}`).toHaveClass("record-link");
      expect(link).toHaveAccessibleName(item.title);
      cleanup();
    }
  });

  it("the record-title names the journeys use come from the API (services/api/src/security/staff.mjs)", () => {
    const api = readFileSync(repo("services/api/src/security/staff.mjs"), "utf8");
    for (const title of [ui.records.refundRequest, ui.records.bookingReview]) expect(api).toContain(`'${title}'`);
  });

  it("the paint-hidden styles and the reference mask hide the hooks the queue and record render", async () => {
    expect(ui.paintHidden.session).toContain(ui.hooks.passwordInput);
    for (const hook of [ui.hooks.queueReference, ui.hooks.recordReference, ui.hooks.queryInput]) {
      expect(ui.paintHidden.session).toContain(hook);
      expect(ui.paintHidden.cleanCheck).toContain(hook);
    }
    const { container } = render(<QueueView module="cases" q="" page={{ items: [items.cases], nextCursor: null }} />);
    expect(container.querySelector(ui.hooks.queueReference)?.textContent).toMatch(ui.referencePattern);
  });
});

// The journeys must locate the staff console only through the manifest, so a renamed control fails here first.
describe("the staff journeys import their selectors from the manifest", () => {
  // A quoted, regex or interpolation-free template literal in a selector position: an accessible name or label,
  // a text match, a CSS hook, a heading for openRecord, or an action name for chooseAction or submit.
  const inline = new RegExp([
    String.raw`getByRole\(\s*['"\x60][a-z]+['"\x60]\s*,\s*\{[^}]*\bname\s*:\s*['"/\x60]`,
    String.raw`getBy(?:Label|Text|Placeholder|Title|AltText|TestId)\(\s*['"/\x60]`,
    String.raw`\bhasText\s*:\s*['"/\x60]`,
    String.raw`\b(?:yes|submit|button|chooseAction)\(\s*[\w.]+\s*,\s*['"/\x60]`,
    String.raw`\.locator\(\s*['"]`,
    String.raw`\.locator\(\s*\x60[^$\x60]*\x60`,
    String.raw`\bopenRecord\(\s*[\w.]+\s*,\s*[^,()]+(?:\(\))?\s*,\s*['"\x60]`,
    String.raw`\bsubmit\s*:\s*['"\x60]`,
    String.raw`\bmessages\s*:\s*\[\s*['"\x60]`,
  ].join("|"));

  it.each(journeys)("%s imports staff-selectors.mjs and spells no selector inline", (path) => {
    const file = repo(path);
    expect(existsSync(file), path).toBe(true);
    const source = readFileSync(file, "utf8");
    expect(source).toMatch(/import \* as ui from '\.{1,2}\/(?:lib\/)?staff-selectors\.mjs';/);
    const offending = source.split("\n").map((line, index) => [index + 1, line] as const)
      .filter(([, line]) => !line.trimStart().startsWith("//") && inline.test(line))
      .map(([number, line]) => `${path}:${number}: ${line.trim().slice(0, 140)}`);
    expect(offending, "Move these selectors into tests/browser/lib/staff-selectors.mjs").toEqual([]);
  });

  it("the scan catches a selector spelled inline (allowed and denied)", () => {
    for (const denied of [
      "await page.getByRole('heading', { name: 'Cases', exact: true }).waitFor();",
      "await page.getByLabel('Staff alias').fill(alias);",
      "await page.getByText('Case reassigned.').waitFor();",
      "await yes(p,'Sign out').waitFor();",
      "await page.locator('dl.details').count();",
      "await page.locator(`a[href=\"/staff/cases\"]`).waitFor();",
      "await openRecord(page, path(), 'Refund and settlement');",
      "await expectInlineValidation(page, form, { submit: 'Search', messages: ['x'] });",
      "await page.getByRole('heading', { name: /unavailable/i }).waitFor();",
      // Reviewer: double-quoted roles, text filters and the other text locators are inline selectors too.
      "await page.getByRole(\"button\", { name: \"Sign out\" }).click();",
      "await page.getByRole('alert').filter({ hasText: 'Case reassigned.' }).waitFor();",
      "await page.getByPlaceholder('Exact event ID or action').fill(id);",
    ]) expect(inline.test(denied), denied).toBe(true);
    for (const allowed of [
      "await page.getByRole('heading', { name: ui.headings.cases, exact: true }).waitFor();",
      "await page.getByLabel(ui.labels.staffAlias).fill(alias);",
      "await page.locator(ui.linkTo(hotel)).waitFor();",
      "await form.getByRole('checkbox').check();",
      "return scope.getByRole('alert').and(scope.locator(`:not(#${ROUTE_ANNOUNCER_ID})`));",
      "await openRecord(page, refundPath(), ui.headings.refundAndSettlement);",
      "await page.getByRole(\"alert\").filter({ hasText: ui.messages.caseReassigned }).waitFor();",
    ]) expect(inline.test(allowed), allowed).toBe(false);
  });
});

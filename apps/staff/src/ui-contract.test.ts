// Guards the hooks that tests/browser/staff*.mjs rely on. These journeys need a passkey and a
// database, so this source-level check runs in every vitest run instead. If a change here is
// intended, update the browser journeys in the same change.
import { readFileSync, readdirSync, statSync } from "node:fs";
import { join, relative } from "node:path";
import { describe, expect, it } from "vitest";

const src = join(__dirname);
const read = (path: string) => readFileSync(join(src, path), "utf8");
function sources(dir = src): string[] {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) return name === "backend" ? [] : sources(path);
    return /\.(tsx?|css)$/.test(name) && !/\.test\.tsx?$/.test(name) ? [path] : [];
  });
}
function readdirTests(dir: string): string[] {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name);
    return statSync(path).isDirectory() ? readdirTests(path) : /\.test\.tsx?$/.test(name) ? [path] : [];
  });
}
const all = sources().map((path) => ({ path: relative(src, path), text: readFileSync(path, "utf8") }));
const everything = all.map((file) => file.text).join("\n");

describe("staff UI contract", () => {
  it.each([
    // Sign-in and session
    "Register or recover a passkey", "Register passkey", "Sign in with passkey", "Return to sign-in",
    "Staff alias", "Local recovery code", "Passkey registered. Sign in to continue.", "Sign out",
    "Staff sign-in", "Register a staff passkey", "Checking staff access…",
    // Record actions and results
    "Verify passkey", "Passkey verified.", "Reveal contact details", "Mask contact details", "Contact details masked.",
    "Request refund", "Refund amount", "Reason for the refund", "Refund request sent for review.",
    "Review refund request", "Refund decision recorded.", "Refresh status", "Resolve hold", "Decision reason",
    "Risk decision recorded.", "Add case note", "Case note", "Reassign case", "Team member alias", "Case reassigned.",
    "Review access grant", "Access decision recorded.", "Manage staff account", "Staff account updated.",
    "Open access request", "Case note added.", "Staff invitation created.", "Record details", "Available actions", "Refund and settlement",
    // Queues, access and states
    "Exact reference", "Exact event ID or action", "Next records", "Invite staff", "Verify and invite",
    "Record unavailable", "Workspace unavailable", "Return to workspace", "Staff workspace", "Staff modules",
    "There are no modules assigned to this account.", "No records in this queue.", "This record is unavailable.",
  ])("keeps the text %j", (text) => {
    expect(everything).toContain(text);
  });

  it.each(["staff-user", "staff-row", "record-link", "queue-reference", "record-reference", "data-staff-protected", 'name="q"', 'id="staff-main"'])(
    "keeps the hook %s", (hook) => { expect(everything).toContain(hook); },
  );

  it("adds no form, alert or search control to the shell", () => {
    for (const path of ["app/staff/layout.tsx", "features/workspace/workspace-nav.tsx", "features/workspace/staff-header.tsx"]) {
      const text = read(path);
      expect(text, path).not.toMatch(/<form|role="alert"|>Search</);
    }
  });

  it("keeps the record decision selects named decision and role", () => {
    const actions = ["features/access/actions.tsx", "features/refunds/actions.tsx", "features/risk/actions.tsx"].map(read).join("\n");
    expect(actions).toContain('name="decision"');
    expect(actions).toContain('name="role"');
  });

  it("routes every icon through the local wrapper", () => {
    for (const file of all) {
      expect(file.text, file.path).not.toContain("lucide-react");
      if (file.path !== "components/icons.tsx") expect(file.text, file.path).not.toContain("@hugeicons/");
    }
  });

  it("uses Geist only and no literal colours", () => {
    for (const file of all) {
      expect(file.text, file.path).not.toMatch(/font-editorial|newsreader|public-sans/i);
      expect(file.text, file.path).not.toMatch(/#[\da-fA-F]{3,8}(?![\w-])/);
    }
  });

  it("runs the server-side route, gateway and session tests in the node environment", () => {
    for (const file of ["app/backend/[...path]/route.test.ts", "app/healthz/route.test.ts", "lib/server-http.test.ts", "lib/gateway.test.ts"]) {
      expect(read(file).startsWith("// @vitest-environment node\n"), file).toBe(true);
    }
    expect(readFileSync(join(src, "..", "vitest.setup.ts"), "utf8")).toMatch(/if \(typeof window !== "undefined"\)/);
  });

  it("keeps jsdom stubs in vitest.setup.ts instead of individual test files", () => {
    const tests = readdirTests(src);
    for (const file of tests) expect(readFileSync(file, "utf8"), relative(src, file)).not.toMatch(/globalThis\.ResizeObserver\s*=/);
  });

  it("imports the traveler theme in the same order as the traveler site", () => {
    const css = read("app/globals.css");
    const order = ["theme.css", "states.css", "components.css", "traveler-theme.css", "surface.css"].map((name) => css.indexOf(`design-tokens/${name}`));
    expect(order.every((index) => index >= 0)).toBe(true);
    expect([...order].sort((a, b) => a - b)).toEqual(order);
  });
});

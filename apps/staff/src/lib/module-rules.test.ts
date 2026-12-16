import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { allowed, initials, isModule, itemHref, label, moduleOrder, money, safeCodeLabels, unknownSafeCodeLabel, type Module } from "./module-rules";

const roles = ["support", "manager", "risk_analyst", "finance", "admin", "auditor"] as const;

// The client-side mirror of the server permission matrix. The API stays authoritative.
const matrix: Record<Module, readonly string[]> = {
  cases: ["support", "manager"],
  support: ["support", "manager"],
  risk: ["risk_analyst"],
  refunds: ["finance"],
  access: ["admin"],
  audit: ["auditor"],
};

describe("module rules", () => {
  it("lists the six modules in navigation order", () => {
    expect(moduleOrder).toEqual(["cases", "support", "risk", "refunds", "access", "audit"]);
  });

  for (const module of moduleOrder) {
    for (const role of roles) {
      const expected = matrix[module].includes(role);
      it(`${expected ? "allows" : "denies"} ${role} on ${module}`, () => {
        expect(allowed(module, role)).toBe(expected);
      });
    }
  }

  it("denies unknown and empty roles everywhere", () => {
    for (const module of moduleOrder) {
      expect(allowed(module, "")).toBe(false);
      expect(allowed(module, "unassigned")).toBe(false);
      expect(allowed(module, "ADMIN")).toBe(false);
    }
  });

  it("recognises only real module keys", () => {
    expect(isModule("cases")).toBe(true);
    expect(isModule("audit")).toBe(true);
    expect(isModule("toString")).toBe(false);
    expect(isModule("__proto__")).toBe(false);
    expect(isModule("car")).toBe(false);
  });

  it("links access grants to the request route and everything else to its module", () => {
    expect(itemHref("access", { id: "g-1", fields: { type: "grant" } })).toBe("/staff/access/requests/g-1");
    expect(itemHref("access", { id: "invitee", fields: { type: "member" } })).toBe("/staff/access/invitee");
    expect(itemHref("cases", { id: "c-1", fields: { type: "grant" } })).toBe("/staff/cases/c-1");
    expect(itemHref("refunds", { id: "a/b?c", fields: {} })).toBe("/staff/refunds/a%2Fb%3Fc");
  });

  it("turns codes into sentence-case labels", () => {
    expect(label("cancellation_pending")).toBe("Cancellation pending");
    expect(label("invite_suspend_revoke")).toBe("Invite suspend revoke");
    expect(label("settled")).toBe("Settled");
    expect(label("")).toBe("");
  });

  it("labels the car kind and every vehicle class in human words", () => {
    expect(label("car")).toBe("Car rental");
    expect(label("hotel")).toBe("Hotel");
    expect(label("flight")).toBe("Flight");
    const classes = { economy: "Economy", compact: "Compact", midsize: "Midsize", fullsize: "Full-size", suv: "SUV", premium: "Premium", minivan: "Minivan" };
    for (const [code, text] of Object.entries(classes)) expect(label(code)).toBe(text);
  });

  it("falls back to sentence case for unknown codes and ignores inherited keys", () => {
    expect(label("electric_midsize")).toBe("Electric midsize");
    expect(label("SUV")).toBe("SUV");
    expect(label("Car")).toBe("Car");
    expect(label("toString")).toBe("ToString");
    expect(label("__proto__")).toBe("  proto  ");
  });

  it("formats money from minor units using the currency's own precision", () => {
    expect(money(1100, "CAD")).toMatch(/^CAD\s11\.00$/);
    expect(money(123456, "USD")).toMatch(/^USD\s1,234\.56$/);
    expect(money(1200, "JPY")).toMatch(/^JPY\s1,200$/);
    expect(money(1234, "KWD")).toMatch(/^KWD\s1\.234$/);
  });

  it("derives two-letter avatar initials from aliases", () => {
    expect(initials("risk_analyst")).toBe("RA");
    expect(initials("admin_A")).toBe("AA");
    expect(initials("support")).toBe("SU");
    expect(initials("x")).toBe("X");
  });

  describe("internal safe codes", () => {
    it.each([
      ["PAYMENT_BINDING_CHANGED", "Payment amount or currency changed; needs review"],
      ["PAYMENT_OUTCOME_UNKNOWN", "Payment result unknown; reconciling"],
      ["PAYMENT_METHOD_UNVERIFIED", "No verified payment method; needs a new payment"],
      ["WORKER_RETRY_EXHAUSTED", "Automatic retries used up; needs manual follow-up"],
    ])("labels %s in human words", (code, text) => {
      expect(label(code)).toBe(text);
    });

    it("never prints any known safe code verbatim or with underscores swapped for spaces", () => {
      for (const [code, text] of Object.entries(safeCodeLabels)) {
        expect(label(code)).toBe(text);
        expect(text).not.toContain(code);
        expect(text).not.toContain(code.replaceAll("_", " "));
        expect(text).not.toMatch(/[A-Z]{2,}_/);
      }
    });

    // Every upper-case reason code the API audit allowlist accepts can reach the audit view (staff
    // actions refused by deeper services, sign-in denials). Each needs its own words so an auditor can
    // tell them apart; none may fall through to the generic "needs review" sentence.
    it("has its own label for every upper-case reason code the API audit allowlist accepts", () => {
      const core = readFileSync(join(__dirname, "../../../../services/api/src/security/core.mjs"), "utf8");
      const block = /const auditReasons = new Set\(\[([\s\S]*?)\]\);/.exec(core);
      expect(block).not.toBeNull();
      const codes = [...block![1].matchAll(/'([^']+)'/g)].map((m) => m[1]).filter((code) => /^[A-Z][A-Z0-9_]+$/.test(code));
      expect(codes.length).toBeGreaterThan(20);
      const missing = codes.filter((code) => !Object.prototype.hasOwnProperty.call(safeCodeLabels, code));
      expect(missing).toEqual([]);
      for (const code of codes) expect(label(code)).not.toBe(unknownSafeCodeLabel);
    });

    it("falls back to a generic sentence for an unknown safe code without echoing it", () => {
      for (const code of ["PAYMENT_SOMETHING_NEW", "X_Y", "LEDGER_V2_DRIFT"]) {
        const text = label(code);
        expect(text).toBe(unknownSafeCodeLabel);
        expect(text).not.toContain(code);
        expect(text).not.toContain(code.replaceAll("_", " "));
      }
    });

    it("keeps lowercase codes, single upper words and inherited keys on the readable rule", () => {
      expect(label("manual_review")).toBe("Manual review");
      expect(label("SUV")).toBe("SUV");
      expect(label("payment_outcome_unknown")).toBe("Payment outcome unknown");
      expect(label("Payment_Binding_Changed")).toBe("Payment Binding Changed");
      expect(label("constructor")).toBe("Constructor");
      expect(label("hasOwnProperty")).toBe("HasOwnProperty");
    });
  });
});

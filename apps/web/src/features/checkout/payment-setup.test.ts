import { describe, expect, it, vi } from "vitest";
import { ApiError } from "@/lib/http";
import { contentSecurityPolicy } from "../../../next.config";
import { loadPaymentSetup, paymentSetupFrom } from "./payment-setup";

describe("payment setup (GET /v1/payment-config, contract v1.2.5)", () => {
  it("reads mock, stripe with a publishable key, and anything else as unavailable", () => {
    expect(paymentSetupFrom({ provider: "mock" })).toEqual({ provider: "mock" });
    expect(paymentSetupFrom({ provider: "stripe", publishableKey: "pk_test_x" })).toEqual({ provider: "stripe", publishableKey: "pk_test_x" });
    expect(paymentSetupFrom({ provider: "stripe", publishableKey: "pk_live_x" })).toEqual({ provider: "stripe", publishableKey: "pk_live_x" });
    for (const config of [{ provider: "stripe" }, { provider: "stripe", publishableKey: "sk_test_x" }, { provider: "unavailable" },
      { provider: "other" }, null, undefined] as const) {
      expect(paymentSetupFrom(config as never)).toEqual({ provider: "unavailable" });
    }
  });

  it("a missing configuration route and all other failures hold payment", async () => {
    expect(await loadPaymentSetup({ paymentConfig: async () => ({ provider: "mock" }) })).toEqual({ provider: "mock" });
    expect(await loadPaymentSetup({ paymentConfig: async () => { throw new ApiError(404, "NOT_FOUND", "x"); } })).toEqual({ provider: "unavailable" });
    expect(await loadPaymentSetup({ paymentConfig: async () => { throw new ApiError(503, "UNAVAILABLE", "x"); } })).toEqual({ provider: "unavailable" });
    expect(await loadPaymentSetup({ paymentConfig: async () => { throw new TypeError("fetch failed"); } })).toEqual({ provider: "unavailable" });
  });
});

describe("content security policy", () => {
  it("is unchanged without DJL_WEB_STRIPE and allows only Stripe's documented origins with it", () => {
    const mock = contentSecurityPolicy(false, false);
    expect(mock).not.toMatch(/stripe/);
    expect(mock).toContain("frame-src 'none'");
    const stripe = contentSecurityPolicy(false, true);
    expect(stripe).toContain("script-src 'self' 'unsafe-inline' https://js.stripe.com https://*.js.stripe.com;");
    expect(stripe).toContain("frame-src https://js.stripe.com https://*.js.stripe.com https://hooks.stripe.com;");
    expect(stripe).toContain("connect-src 'self' https://api.stripe.com;");
    expect(stripe.replace(/ https:\/\/[^ ;]*stripe\.com/g, "").replace("frame-src;", "frame-src 'none';")).toBe(mock);
  });
});

it("refuses mock, missing or production payment config on a sandbox website", async () => {
  const before = process.env.NEXT_PUBLIC_DJL_SANDBOX;
  process.env.NEXT_PUBLIC_DJL_SANDBOX = "1";
  try {
    expect(await loadPaymentSetup({ paymentConfig: async () => ({ provider: "mock" }) })).toEqual({ provider: "unavailable" });
    expect(await loadPaymentSetup({ paymentConfig: async () => { throw new ApiError(404, "NOT_FOUND", "x"); } })).toEqual({ provider: "unavailable" });
    expect(await loadPaymentSetup({ paymentConfig: async () => ({ provider: "stripe", publishableKey: "pk_live_example" }) })).toEqual({ provider: "unavailable" });
  } finally {
    if (before === undefined) delete process.env.NEXT_PUBLIC_DJL_SANDBOX;
    else process.env.NEXT_PUBLIC_DJL_SANDBOX = before;
  }
});


it("a mock website rejects a mismatched payment backend and production rejects test modes", async () => {
  const setup = (provider: "mock" | "stripe", publishableKey?: string) =>
    loadPaymentSetup({ paymentConfig: async () => ({ provider, publishableKey }) });
  try {
    vi.stubEnv("DJL_REQUIRE_PROFILE","mock");
    expect(await setup("stripe","pk_test_x")).toEqual({provider:"unavailable"});
    vi.stubEnv("DJL_REQUIRE_PROFILE","");
    vi.stubEnv("DJL_ENVIRONMENT","production");
    expect(await setup("mock")).toEqual({provider:"unavailable"});
    expect(await setup("stripe","pk_test_x")).toEqual({provider:"unavailable"});
  } finally { vi.unstubAllEnvs(); }
});

import type { DjlClient, PaymentConfig } from "@contract";

/**
 * How checkout takes a payment (GET /v1/payment-config, contract v1.2.5). mock: the mock choices, exactly as before.
 * stripe: Stripe's Payment Element with the deployment's publishable key (pk_test_ in a sandbox, pk_live_ in live).
 * unavailable: no payment can be taken now (an unknown provider, or the config could not be read).
 */
export type PaymentSetup = { provider: "mock" } | { provider: "stripe"; publishableKey: string } | { provider: "unavailable" };

const publishableKeyPattern = /^pk_(?:test|live)_[A-Za-z0-9_]{1,250}$/;

/** The setup a PaymentConfig response describes. Anything this client does not know is unavailable. */
export function paymentSetupFrom(config: Partial<PaymentConfig> | null | undefined): PaymentSetup {
  if (config?.provider === "mock") return { provider: "mock" };
  if (config?.provider === "stripe" && typeof config.publishableKey === "string" && publishableKeyPattern.test(config.publishableKey)) {
    return { provider: "stripe", publishableKey: config.publishableKey };
  }
  return { provider: "unavailable" };
}

/** A missing endpoint never proves this is a synthetic session. */
export async function loadPaymentSetup(client: Pick<DjlClient, "paymentConfig">): Promise<PaymentSetup> {
  try {
    const setup = paymentSetupFrom(await client.paymentConfig());
    if (process.env.DJL_REQUIRE_PROFILE === "mock" && setup.provider !== "mock") return { provider: "unavailable" };
    if (process.env.DJL_ENVIRONMENT === "production" && (setup.provider !== "stripe" || !setup.publishableKey.startsWith("pk_live_"))) {
      return { provider: "unavailable" };
    }
    if ((process.env.DJL_REQUIRE_PROFILE === "sandbox" || process.env.NEXT_PUBLIC_DJL_SANDBOX === "1") && (setup.provider !== "stripe" || !setup.publishableKey.startsWith("pk_test_"))) {
      return { provider: "unavailable" };
    }
    return setup;
  } catch {
    return { provider: "unavailable" };
  }
}

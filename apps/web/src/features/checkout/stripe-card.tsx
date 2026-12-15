"use client";

import {useCopy} from "#copy";
import { useEffect, useMemo, type MutableRefObject } from "react";
// The default entry injects a third-party script on import, even in mock checkout.
import { loadStripe } from "@stripe/stripe-js/pure";
import type { Appearance, StripeElementsOptions, Stripe } from "@stripe/stripe-js";
import { Elements, PaymentElement, useElements, useStripe } from "@stripe/react-stripe-js";
import tokens from "../../../../../packages/design-tokens/traveler-colors.json";

// Stripe card entry for checkout in stripe mode (GET /v1/payment-config). The Payment Element collects the card inside
// Stripe's own frames: card data never reaches DJL. Checkout sends only the ConfirmationToken id (ctoken_) it creates.
// Deferred intent: the Elements group is created from the quoted amount, without a PaymentIntent; the server creates
// and confirms a manual-capture PaymentIntent with the token (services/api/src/integrations/payments/stripe.mjs).

/**
 * The traveler theme's own roles, through the Appearance API variables only (no rules, no new colours or fonts). The
 * frame cannot read the page's self-hosted Geist, so the stack falls back to the system sans the page falls back to.
 */
export const stripeAppearance: Appearance = {
  theme: "stripe",
  variables: {
    colorPrimary: tokens.accent,
    colorBackground: tokens.surface,
    colorText: tokens.ink,
    colorTextSecondary: tokens.secondaryText,
    colorTextPlaceholder: tokens.secondaryText,
    colorDanger: tokens.error,
    colorSuccess: tokens.success,
    colorWarning: tokens.warning,
    iconColor: tokens.secondaryText,
    fontFamily: "Geist, ui-sans-serif, system-ui, sans-serif",
    borderRadius: "14px",
    focusOutline: `2px solid ${tokens.focus}`,
    focusBoxShadow: "none",
  },
};

/** What checkout asks of the card entry. Set while the Payment Element is mounted and Stripe has loaded. */
export type CardEntry = {
  /** Validates the Payment Element and creates a ConfirmationToken: its id, or the sentence to show. */
  tokenize(): Promise<{ token: string } | { error: string }>;
  /** Completes a 3-D Secure step-up with the PaymentIntent client secret; true once the intent needs no action. */
  completeStepUp(clientSecret: string): Promise<boolean>;
};

export const cardUnreadable = "We could not read this card. Check the details and try again.";

// One Stripe.js instance per publishable key for the page's lifetime (loadStripe injects js.stripe.com once).
const instances = new Map<string, Promise<Stripe | null>>();
function stripeFor(publishableKey: string) {
  let instance = instances.get(publishableKey);
  if (!instance) {
    instance = loadStripe(publishableKey);
    instances.set(publishableKey, instance);
  }
  return instance;
}

export function StripeCardField({ publishableKey, amountMinor, currency, entry, disabled }: {
  publishableKey: string; amountMinor: number; currency: string; entry: MutableRefObject<CardEntry | null>; disabled?: boolean;
}) {
  const {locale}=useCopy();
  const stripe = useMemo(() => stripeFor(publishableKey), [publishableKey]);
  const options: StripeElementsOptions = {
    locale: locale==="zh-Hans"?"zh":locale==="zh-Hant"?"zh-TW":locale,
    mode: "payment" as const, amount: amountMinor, currency: currency.toLowerCase(), captureMethod: "manual" as const,
    allowedPaymentMethodTypes: ["card"], appearance: stripeAppearance,
  };
  return <Elements stripe={stripe} options={options}><CardEntryBridge entry={entry} disabled={disabled} /></Elements>;
}

function CardEntryBridge({ entry, disabled }: { entry: MutableRefObject<CardEntry | null>; disabled?: boolean }) {
  const stripe = useStripe();
  const elements = useElements();
  useEffect(() => {
    if (!stripe || !elements) return;
    entry.current = {
      async tokenize() {
        const checked = await elements.submit();
        if (checked.error) return { error: checked.error.message || cardUnreadable };
        const created = await stripe.createConfirmationToken({ elements });
        if (created.error || !created.confirmationToken?.id) {
          return { error: created.error?.type === "validation_error" && created.error.message ? created.error.message : cardUnreadable };
        }
        return { token: created.confirmationToken.id };
      },
      async completeStepUp(clientSecret) {
        const result = await stripe.handleNextAction({ clientSecret });
        const status = result.paymentIntent?.status;
        return !result.error && status !== undefined && !["requires_action", "requires_payment_method", "canceled"].includes(status);
      },
    };
    return () => { entry.current = null; };
  }, [stripe, elements, entry]);
  return <PaymentElement options={{ layout: "tabs", wallets: { applePay: "never", googlePay: "never" }, readOnly: disabled }} />;
}

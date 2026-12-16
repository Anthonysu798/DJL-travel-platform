import type { NextConfig } from "next";
import { resolve } from "node:path";

// Security headers. The helper below is identical in apps/web and apps/staff.
//
// CSP: every script, style, font and image is self-hosted. Next's App Router streams its flight
// payload through inline <script> tags and the staff layout ships an inline history guard, so
// script-src keeps 'unsafe-inline' until a nonce middleware lands (see
// docs/operations/production-runbook.md). 'unsafe-eval' and ws: are added only for `next dev`.
// DJL_CSP_MODE=report-only at build time switches to Content-Security-Policy-Report-Only.
// DJL_WEB_STRIPE=1 at build time (an API in Stripe payment mode, GET /v1/payment-config) adds the origins Stripe.js and
// the Payment Element need, as Stripe documents them (https://docs.stripe.com/security/guide, Stripe.js): the script
// from js.stripe.com, its frames (and hooks.stripe.com for 3-D Secure) and its API calls. Without it the policy is
// unchanged and Stripe cannot load (checkout then takes no card).
//
// HSTS is sent only from a production build and never for loopback or *.localhost hosts, so the
// local http stack is unaffected; browsers ignore HSTS received over plain http anyway.
const development = process.env.NODE_ENV === "development";
const PERMISSIONS = "camera=(), microphone=(), geolocation=(), payment=(), usb=(), serial=(), hid=(), bluetooth=(), " +
  "magnetometer=(), gyroscope=(), accelerometer=(), publickey-credentials-create=(), publickey-credentials-get=(), browsing-topics=()";
const loopbackHost = "(?:localhost|127\\.0\\.0\\.1|\\[|0\\.0\\.0\\.0|10\\.0\\.2\\.2|.+\\.localhost)";

export const stripeOrigins = {
  script: "https://js.stripe.com https://*.js.stripe.com",
  frame: "https://js.stripe.com https://*.js.stripe.com https://hooks.stripe.com",
  connect: "https://api.stripe.com",
} as const;

export function contentSecurityPolicy(dev = development, stripe = process.env.DJL_WEB_STRIPE === "1"): string {
  return [
    "default-src 'self'",
    "script-src 'self' 'unsafe-inline'" + (dev ? " 'unsafe-eval'" : "") + (stripe ? " " + stripeOrigins.script : ""),
    "style-src 'self' 'unsafe-inline'",
    "img-src 'self' data: blob:" + (process.env.DJL_REQUIRE_PROFILE === "mock" ? "" : " https://tile.openstreetmap.org"),
    "font-src 'self' data:",
    "connect-src 'self'" + (dev ? " ws: wss:" : "") + (stripe ? " " + stripeOrigins.connect : ""),
    "media-src 'self'",
    "worker-src 'self' blob:",
    "manifest-src 'self'",
    stripe ? "frame-src " + stripeOrigins.frame : "frame-src 'none'",
    "object-src 'none'",
    "base-uri 'self'",
    "form-action 'self'",
    "frame-ancestors 'none'",
  ].join("; ");
}

export function securityHeaders({ dev = development, cspMode = process.env.DJL_CSP_MODE } = {}) {
  const csp = cspMode === "report-only" ? "Content-Security-Policy-Report-Only" : "Content-Security-Policy";
  const rules: Array<{ source: string; headers: Array<{ key: string; value: string }>; missing?: Array<{ type: "host"; value: string }> }> = [{
    source: "/:path*",
    headers: [
      { key: csp, value: contentSecurityPolicy(dev) },
      { key: "X-Content-Type-Options", value: "nosniff" },
      { key: "Referrer-Policy", value: "same-origin" },
      { key: "X-Frame-Options", value: "DENY" },
      { key: "Cross-Origin-Opener-Policy", value: "same-origin" },
      { key: "Permissions-Policy", value: PERMISSIONS },
    ],
  }];
  if (!dev) {
    rules.push({
      source: "/:path*",
      missing: [{ type: "host", value: loopbackHost }],
      headers: [{ key: "Strict-Transport-Security", value: "max-age=63072000; includeSubDomains" }],
    });
  }
  return rules;
}

const config: NextConfig = {
  poweredByHeader: false,
  output: "standalone",
  outputFileTracingRoot: resolve(process.cwd(), "../.."),
  devIndicators: false,
  // Inline the CSS into each page's HTML: on a first visit (what search engines and new travellers
  // see) this removes three render-blocking requests before the hero can paint. CSP already
  // allows inline styles.
  experimental: { inlineCss: true },
  async redirects() {
    const mode = process.env.NEXT_PUBLIC_DJL_DUFFEL;
    const disabled = mode === "flights" ? ["hotels"] : [];
    // Language folders (/fr/hotels, src/lib/locale-path.ts) redirect the same way, to their own home.
    const folder = "/:lang(fr|es|zh-hans|zh-hant)";
    return [...disabled.flatMap(route => [
        { source: `/${route}/:path*`, destination: "/", permanent: false },
        { source: `${folder}/${route}/:path*`, destination: "/:lang", permanent: false },
      ]),
      ...(mode ? [{ source: "/cars/:id", destination: "/cars", permanent: false },
        { source: `${folder}/cars/:id`, destination: "/:lang/cars", permanent: false }] : [])];
  },
  async headers() {
    return [...securityHeaders(), ...["/account", "/checkout", "/trips/:path*"].map((source) => ({
      source, headers: [{ key: "Cache-Control", value: "private, no-store, max-age=0" }],
    }))];
  },
};
export default config;

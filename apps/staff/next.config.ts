import type { NextConfig } from "next";
import { resolve } from "node:path";

// Security headers. The helper below is identical in apps/web and apps/staff.
//
// CSP: every script, style, font and image is self-hosted. Next's App Router streams its flight
// payload through inline <script> tags and the staff layout ships an inline history guard, so
// script-src keeps 'unsafe-inline' until a nonce middleware lands (see
// docs/operations/production-runbook.md). 'unsafe-eval' and ws: are added only for `next dev`.
// DJL_CSP_MODE=report-only at build time switches to Content-Security-Policy-Report-Only.
//
// HSTS is sent only from a production build and never for loopback or *.localhost hosts, so the
// local http stack is unaffected; browsers ignore HSTS received over plain http anyway.
const development = process.env.NODE_ENV === "development";
// Staff sign-in and step-up use passkeys on this origin only.
const PERMISSIONS = "camera=(), microphone=(), geolocation=(), payment=(), usb=(), serial=(), hid=(), bluetooth=(), " +
  "magnetometer=(), gyroscope=(), accelerometer=(), publickey-credentials-create=(self), publickey-credentials-get=(self), browsing-topics=()";
const loopbackHost = "(?:localhost|127\\.0\\.0\\.1|\\[|0\\.0\\.0\\.0|10\\.0\\.2\\.2|.+\\.localhost)";

export function contentSecurityPolicy(dev = development): string {
  return [
    "default-src 'self'",
    "script-src 'self' 'unsafe-inline'" + (dev ? " 'unsafe-eval'" : ""),
    "style-src 'self' 'unsafe-inline'",
    "img-src 'self' data: blob:",
    "font-src 'self' data:",
    "connect-src 'self'" + (dev ? " ws: wss:" : ""),
    "media-src 'self'",
    "worker-src 'self' blob:",
    "manifest-src 'self'",
    "frame-src 'none'",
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
  async headers() {
    return [...securityHeaders(), { source: "/staff/:path*", headers: [{ key: "Cache-Control", value: "private, no-store, max-age=0" }] }];
  },
};
export default config;

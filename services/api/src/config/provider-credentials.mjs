// Provider credentials and the mode guard. A provider's catalog entry (config/providers.mjs LIVE_PROVIDERS) names
// the variables and secrets its adapter needs and, for the travel and payment ports, how to tell its test
// credentials from its live ones:
//
//   duffel: { variables: [...], secrets: ['DJL_DUFFEL_ACCESS_TOKEN'], optionalSecrets: ['DJL_DUFFEL_WEBHOOK_SECRET'],
//             keyVariable: 'DJL_DUFFEL_ACCESS_TOKEN',          // optional; defaults to the first secret
//             testKeyPattern: /^duffel_test_/, liveKeyPattern: /^duffel_live_/ }
//
// A pattern is a RegExp or a string prefix. An entry may instead list `keyPatterns: { NAME: { test, live } }` to
// guard more than one credential (for example a secret key and a publishable key with different prefixes).
//
// Sandbox mode refuses a credential that matches the live pattern and anything that does not match the test pattern;
// live mode does the reverse. A value that matches both patterns is refused as ambiguous. Problems are reported by
// variable name only: values never reach a message, a log line or the check output.
import { readSecret } from './secrets.mjs';

/** Ports whose provider must declare test and live key patterns (enforced at runtime in sandbox and live mode). */
export const GUARDED_PORTS = Object.freeze(['travel', 'payments']);

const isPattern = pattern => pattern instanceof RegExp || (typeof pattern === 'string' && pattern.length > 0);

/** True when `value` matches `pattern` (a RegExp, or a string the value must start with). */
export function matchesKeyPattern(pattern, value) {
  if (typeof value !== 'string' || !value) return false;
  if (pattern instanceof RegExp) {
    pattern.lastIndex = 0;
    return pattern.test(value);
  }
  return typeof pattern === 'string' && pattern.length > 0 && value.startsWith(pattern);
}

/**
 * The credential checks an entry declares: [{variable, test, live}]. Empty when it declares none.
 * @param {import('./providers.mjs').LiveProviderEntry} entry
 */
export function credentialChecks(entry) {
  if (!entry || typeof entry !== 'object') return [];
  if (entry.keyPatterns && typeof entry.keyPatterns === 'object') {
    return Object.entries(entry.keyPatterns).map(([variable, rule]) => ({ variable, test: rule?.test, live: rule?.live }));
  }
  const variable = entry.keyVariable ?? entry.secrets?.[0] ?? entry.variables?.[0];
  if (entry.testKeyPattern === undefined && entry.liveKeyPattern === undefined) return [];
  return [{ variable, test: entry.testKeyPattern, live: entry.liveKeyPattern }];
}

/**
 * Mode problems for the settings a provider was configured with: [{variable, issue}].
 * @param {{port: string, mode: 'sandbox'|'live', entry: object, settings: Record<string, string>, selector: string}} input
 *   selector: the variable that chose the provider (DJL_TRAVEL_MODE, DJL_PAYMENT_MODE), named when the entry itself
 *   cannot be checked.
 */
export function credentialProblems({ port, mode, entry, settings, selector }) {
  if (mode !== 'sandbox' && mode !== 'live') return [];
  const checks = credentialChecks(entry);
  const problems = [];
  if (!checks.length) {
    // A travel or payment provider must prove which mode its credential belongs to: sandbox must not hold a live
    // credential and live must not hold a test one, so an entry without patterns runs in neither mode.
    // tests/unit/integrations/provider-modes.test.mjs also requires every registered entry to declare both patterns.
    if (GUARDED_PORTS.includes(port)) {
      problems.push({ variable: selector, issue: 'the selected ' + port + ' provider declares no test and live key patterns, so ' + mode + ' mode cannot be confirmed' });
    }
    return problems;
  }
  for (const { variable, test, live } of checks) {
    if (typeof variable !== 'string' || !isPattern(test) || !isPattern(live)) {
      problems.push({ variable: selector, issue: 'the selected ' + port + ' provider declares an incomplete key pattern' });
      continue;
    }
    const value = settings?.[variable];
    if (value === undefined) continue; // reported as missing by the caller
    const isTest = matchesKeyPattern(test, value);
    const isLive = matchesKeyPattern(live, value);
    if (isTest && isLive) problems.push({ variable, issue: 'matches both the test and the live key pattern; the mode cannot be confirmed' });
    else if (mode === 'sandbox' && isLive) problems.push({ variable, issue: 'a live credential is refused in sandbox mode; use the provider\'s test credential' });
    else if (mode === 'sandbox' && !isTest) problems.push({ variable, issue: 'is not a test credential for the selected provider (sandbox mode)' });
    else if (mode === 'live' && isTest) problems.push({ variable, issue: 'a test credential is refused in live mode; use the provider\'s live credential' });
    else if (mode === 'live' && !isLive) problems.push({ variable, issue: 'is not a live credential for the selected provider (live mode)' });
  }
  return problems;
}

/**
 * Read a selected provider's variables and secrets (NAME, or NAME_FILE for secrets), report any missing one by name,
 * and apply the mode guard. Returns the settings keyed by variable name (only the names the entry lists).
 * @param {Record<string, string|undefined>} env
 * @param {{port: string, mode: 'sandbox'|'live', entry: object, selector: string,
 *   collector: {missing: Function, invalid: Function}, readFile?: (path: string) => string|Buffer}} input
 * @returns {Record<string, string>}
 */
export function readProviderSettings(env, { port, mode, entry, selector, collector, readFile }) {
  const settings = {};
  for (const name of entry.variables ?? []) {
    const value = env[name];
    if (value === undefined || value === '') collector.missing(name, 'required by the ' + port + ' provider');
    else settings[name] = value;
  }
  for (const name of entry.secrets ?? []) {
    const value = readSecret(env, name, collector, readFile ? { readFile } : {});
    if (value === undefined) collector.missing(name, 'required by the ' + port + ' provider (or ' + name + '_FILE)');
    else settings[name] = value;
  }
  // Optional secrets (for example a webhook secret that only adds a capability) are read when set, never reported missing.
  for (const name of entry.optionalSecrets ?? []) {
    const value = readSecret(env, name, collector, readFile ? { readFile } : {});
    if (value !== undefined) settings[name] = value;
  }
  // Optional plain variables (for example a feature switch) are read when set, never reported missing.
  for (const name of entry.optionalVariables ?? []) {
    const value = env[name];
    if (value !== undefined && value !== '') settings[name] = value;
  }
  for (const problem of credentialProblems({ port, mode, entry, settings, selector })) collector.invalid(problem.variable, problem.issue);
  return settings;
}

/**
 * Attach the provider settings to a config object without making them enumerable, so a config that is logged,
 * spread or serialised never carries credentials. Returns the same object.
 * @template T
 * @param {T} config
 * @param {Record<string, Record<string, string>>} settings by port
 * @returns {T}
 */
export function withProviderSettings(config, settings) {
  const frozen = Object.freeze(Object.fromEntries(Object.entries(settings).map(([port, values]) => [port, Object.freeze({ ...values })])));
  Object.defineProperty(config, 'providerSettings', { value: frozen, enumerable: false });
  return config;
}

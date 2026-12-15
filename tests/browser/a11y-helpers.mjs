// Pure helpers for the accessibility suite: axe configuration, structural probes, the reviewed
// baseline and classification of findings. No browser or file access except loadBaseline.
import { readFileSync } from 'node:fs';

export const AXE_TAGS = Object.freeze(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa']);
export const FAILING_IMPACTS = Object.freeze(['serious', 'critical']);
export const PROBE_RULES = Object.freeze({
  'probe-title': 'Document has a non-empty title (WCAG 2.4.2)',
  'probe-title-unique': 'Each route has a distinct title (WCAG 2.4.2)',
  'probe-single-h1': 'Exactly one level-one heading (WCAG 1.3.1 best practice)',
  'probe-reflow': 'No horizontal scrolling at this width (WCAG 1.4.10)',
  'probe-cls': 'Cumulative layout shift stays below 0.1 while the page loads (Core Web Vitals, WCAG 2.2.2 / 3.2 predictability)',
  'probe-reveal-tab': 'Every link or control inside a scroll-reveal [data-reveal] item is reached by Tab and shown when focused (WCAG 2.1.1, 2.4.7)',
  'probe-focus-ring': 'The focus indicator on the dark CTA band is the lemon ring, at least 2px with 3:1 contrast against the band (WCAG 2.4.7, 1.4.11)',
  'probe-text-spacing-reflow': 'No horizontal scrolling at 320px with WCAG 1.4.12 text-spacing overrides (WCAG 1.4.10, 1.4.12)',
});
export const CLS_LIMIT = 0.1;
const datePattern = /^\d{4}-\d{2}-\d{2}$/;

// A baseline entry accepts a known finding only after a person reviewed it and wrote why.
export function validateBaseline(data) {
  if (!data || data.version !== 1 || !Array.isArray(data.entries)) throw new Error('a11y baseline must be {"version":1,"entries":[...]}');
  data.entries.forEach((entry, index) => {
    const where = `a11y baseline entry ${index}`;
    for (const field of ['route', 'rule', 'reason', 'reviewedBy', 'reviewedOn']) {
      if (typeof entry[field] !== 'string' || !entry[field].trim()) throw new Error(`${where}: ${field} is required`);
    }
    if (!datePattern.test(entry.reviewedOn)) throw new Error(`${where}: reviewedOn must be YYYY-MM-DD`);
    if (entry.viewport !== undefined && !Number.isInteger(entry.viewport)) throw new Error(`${where}: viewport must be an integer width`);
    if (entry.expires !== undefined && !datePattern.test(entry.expires)) throw new Error(`${where}: expires must be YYYY-MM-DD`);
    if (entry.target !== undefined && typeof entry.target !== 'string') throw new Error(`${where}: target must be a CSS selector string`);
  });
  return data;
}

export function loadBaseline(path) {
  return validateBaseline(JSON.parse(readFileSync(path, 'utf8')));
}

export function baselineMatch(entries, finding, today = new Date().toISOString().slice(0, 10)) {
  return entries.find(entry => (entry.route === '*' || entry.route === finding.route)
    && entry.rule === finding.rule
    && (entry.viewport === undefined || entry.viewport === finding.viewport)
    && (entry.target === undefined || finding.targets.includes(entry.target))
    && (entry.expires === undefined || entry.expires >= today));
}

// Flatten axe output into one finding per rule per scanned page.
export function axeFindings(violations, { route, viewport, motion }) {
  return violations.map(violation => ({
    route, viewport, motion, source: 'axe', rule: violation.id, impact: violation.impact ?? 'minor',
    help: violation.help, helpUrl: violation.helpUrl, count: violation.nodes.length,
    targets: violation.nodes.slice(0, 5).map(node => node.target.flat().join(' ')),
  }));
}

// Runs in the page: values the probes need.
export function pageFacts() {
  return {
    title: document.title.trim(),
    h1: document.querySelectorAll('h1').length,
    scrollWidth: document.documentElement.scrollWidth,
    innerWidth: window.innerWidth,
  };
}

export function probeFindings(facts, { route, viewport, motion }) {
  const findings = [];
  const add = (rule, detail) => findings.push({ route, viewport, motion, source: 'probe', rule, impact: 'serious',
    help: PROBE_RULES[rule] + (detail ? ` (${detail})` : ''), count: 1, targets: [] });
  if (!facts.title) add('probe-title');
  if (facts.h1 !== 1) add('probe-single-h1', `found ${facts.h1}`);
  if (facts.scrollWidth > facts.innerWidth + 1) add('probe-reflow', `${facts.scrollWidth}px content in ${facts.innerWidth}px`);
  return findings;
}

// Routes sharing one title at the same viewport each get a finding. A page's identity is its
// titleKey when it has one (staff pages use the route template, so the same template scanned by
// two roles, or signed in and signed out, counts once), otherwise its route id.
export function duplicateTitleFindings(pages) {
  const byTitle = new Map();
  const identity = page => page.titleKey ?? page.route;
  for (const page of pages) {
    if (!page.title) continue;
    const key = page.viewport + '\u0000' + page.title;
    byTitle.set(key, [...(byTitle.get(key) ?? []), page]);
  }
  return [...byTitle.values()].filter(group => new Set(group.map(identity)).size > 1).flatMap(group => {
    const firstByIdentity = new Map();
    for (const page of group) if (!firstByIdentity.has(identity(page))) firstByIdentity.set(identity(page), page.route);
    const routes = [...firstByIdentity.values()];
    return routes.map(route => ({ route, viewport: group[0].viewport, motion: group[0].motion, source: 'probe',
      rule: 'probe-title-unique', impact: 'serious', count: 1, targets: [],
      help: `${PROBE_RULES['probe-title-unique']} (shared with ${routes.filter(r => r !== route).join(', ')})` }));
  });
}

function probe(rule, { route, viewport, motion }, detail, targets = []) {
  return { route, viewport, motion, source: 'probe', rule, impact: 'serious', count: Math.max(1, targets.length),
    help: PROBE_RULES[rule] + (detail ? ` (${detail})` : ''), targets: targets.slice(0, 5) };
}

// CLS as Chrome reports it: the largest session window of layout shifts without recent input,
// where a window ends after a 1 s gap or 5 s in total.
export function cumulativeLayoutShift(entries) {
  let best = 0, current = 0, windowStart = -Infinity, last = -Infinity;
  const shifts = (entries ?? []).filter(entry => !entry.hadRecentInput && Number.isFinite(entry.value))
    .sort((a, b) => a.startTime - b.startTime);
  for (const entry of shifts) {
    if (entry.startTime - last > 1000 || entry.startTime - windowStart > 5000) {
      current = 0;
      windowStart = entry.startTime;
    }
    current += entry.value;
    last = entry.startTime;
    best = Math.max(best, current);
  }
  return Math.round(best * 10_000) / 10_000;
}

export function clsFindings(entries, context, limit = CLS_LIMIT) {
  const value = cumulativeLayoutShift(entries);
  if (value < limit) return [];
  const sources = [...new Set((entries ?? []).filter(e => !e.hadRecentInput).sort((a, b) => b.value - a.value)
    .flatMap(entry => entry.sources ?? []).filter(Boolean))];
  return [probe('probe-cls', context, `CLS ${value} ≥ ${limit}`, sources)];
}

// Colours as Chromium serialises computed values: rgb(), rgba(), the space syntax with a slash,
// or #rgb/#rrggbb. Anything else (for example oklch) returns null so the caller can say so.
export function parseColor(text) {
  const value = String(text ?? '').trim().toLowerCase();
  const hex = /^#([0-9a-f]{3}|[0-9a-f]{6})$/.exec(value);
  if (hex) {
    const digits = hex[1].length === 3 ? [...hex[1]].map(d => d + d) : hex[1].match(/../g);
    const [r, g, b] = digits.map(d => parseInt(d, 16));
    return { r, g, b, a: 1 };
  }
  const rgb = /^rgba?\(\s*([\d.]+)[\s,]+([\d.]+)[\s,]+([\d.]+)(?:\s*[,/]\s*([\d.]+%?))?\s*\)$/.exec(value);
  if (!rgb) return null;
  const alpha = rgb[4] === undefined ? 1 : rgb[4].endsWith('%') ? Number(rgb[4].slice(0, -1)) / 100 : Number(rgb[4]);
  return { r: Number(rgb[1]), g: Number(rgb[2]), b: Number(rgb[3]), a: alpha };
}

// Alpha-composite a colour over an opaque background.
export function composite(color, background) {
  const a = color.a ?? 1;
  return { r: color.r * a + background.r * (1 - a), g: color.g * a + background.g * (1 - a), b: color.b * a + background.b * (1 - a), a: 1 };
}

function luminance({ r, g, b }) {
  const channel = value => {
    const c = value / 255;
    return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  };
  return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b);
}

export function contrastRatio(foreground, background) {
  const front = composite(foreground, background);
  const [light, dark] = [luminance(front), luminance(background)].sort((a, b) => b - a);
  return Math.round(((light + 0.05) / (dark + 0.05)) * 100) / 100;
}

const sameColor = (a, b, tolerance = 3) => ['r', 'g', 'b'].every(k => Math.abs(a[k] - b[k]) <= tolerance);

// Runs in the page on the focused element: what its focus indicator looks like and what it sits on.
export function focusRingFacts() {
  const element = document.activeElement;
  const band = element?.closest?.('.cta-band');
  const opaque = node => {
    for (let current = node; current; current = current.parentElement) {
      const color = getComputedStyle(current).backgroundColor;
      if (color && color !== 'transparent' && !/rgba\(.*,\s*0\)$/.test(color)) return color;
    }
    return 'rgb(255, 255, 255)';
  };
  if (!element || element === document.body) return { focused: false };
  const style = getComputedStyle(element);
  return {
    focused: true, inBand: Boolean(band), name: (element.textContent ?? '').trim().replace(/\s+/g, ' ').slice(0, 60),
    focusVisible: element.matches(':focus-visible'),
    outlineStyle: style.outlineStyle, outlineWidth: parseFloat(style.outlineWidth) || 0, outlineColor: style.outlineColor,
    outlineOffset: parseFloat(style.outlineOffset) || 0, boxShadow: style.boxShadow,
    bandBackground: band ? opaque(band) : null, ownBackground: opaque(element),
  };
}

// Pure verdict on focusRingFacts for a control on the dark CTA band.
export function focusRingFindings(facts, context, { lemon }) {
  const target = facts?.name ? [`.cta-band "${facts.name}"`] : [];
  if (!facts?.focused || !facts.inBand) return [probe('probe-focus-ring', context, 'keyboard focus did not land on a CTA band control', target)];
  const problems = [];
  if (!facts.focusVisible) problems.push('control does not match :focus-visible after Tab');
  let ring = null, width = 0;
  if (facts.outlineStyle && facts.outlineStyle !== 'none' && facts.outlineWidth > 0) {
    ring = parseColor(facts.outlineColor);
    width = facts.outlineWidth;
  } else if (facts.boxShadow && facts.boxShadow !== 'none') {
    const shadow = /(rgba?\([^)]*\))\s+0px\s+0px\s+0px\s+([\d.]+)px/.exec(facts.boxShadow);
    if (shadow) { ring = parseColor(shadow[1]); width = Number(shadow[2]); }
  }
  const band = parseColor(facts.bandBackground);
  const lemonColor = parseColor(lemon);
  if (!ring) problems.push(facts.outlineStyle === 'none' && (!facts.boxShadow || facts.boxShadow === 'none')
    ? 'no outline or ring' : `unreadable ring colour ${facts.outlineColor}`);
  else {
    if (width < 2) problems.push(`ring is ${width}px`);
    if (band) {
      const ratio = contrastRatio(ring, band);
      if (ratio < 3) problems.push(`ring contrast ${ratio}:1 against the band`);
    } else problems.push(`unreadable band colour ${facts.bandBackground}`);
    if (lemonColor && !sameColor(composite(ring, band ?? { r: 0, g: 0, b: 0 }), lemonColor)) {
      problems.push(`ring is ${facts.outlineColor}, not the lemon focus token ${lemon}`);
    }
  }
  return problems.length ? [probe('probe-focus-ring', context, problems.join('; '), target)] : [];
}

// Pure verdict on a Tab walk: expected and reached are lists of element descriptions; hidden lists
// reveal items still transparent after focus.
export function revealTabFindings({ expected = [], reached = [], hidden = [] }, context) {
  const findings = [];
  if (!expected.length) findings.push(probe('probe-reveal-tab', context, 'no focusable [data-reveal] content found on the page'));
  const seen = new Set(reached);
  const missed = expected.filter(item => !seen.has(item));
  if (missed.length) findings.push(probe('probe-reveal-tab', context, `${missed.length} of ${expected.length} not reached by Tab`, missed));
  if (hidden.length) findings.push(probe('probe-reveal-tab', context, `${hidden.length} focused item(s) stayed hidden`, hidden));
  return findings;
}

export function textSpacingFindings(problem, context) {
  return problem ? [probe('probe-text-spacing-reflow', context, problem)] : [];
}

export function classify(findings, baseline) {
  const result = { failing: [], baselined: [], advisory: [] };
  for (const finding of findings) {
    if (!FAILING_IMPACTS.includes(finding.impact)) result.advisory.push(finding);
    else if (baselineMatch(baseline.entries, finding)) result.baselined.push(finding);
    else result.failing.push(finding);
  }
  return result;
}

// Draft entries for a reviewer. They are never applied automatically.
export function baselineCandidates(failing) {
  const seen = new Set();
  return failing.filter(finding => {
    const key = finding.route + '|' + finding.viewport + '|' + finding.rule;
    if (seen.has(key)) return false;
    seen.add(key);
    return true;
  }).map(finding => ({ route: finding.route, viewport: finding.viewport, rule: finding.rule,
    reason: 'TODO: why this is acceptable for now, and the owning task', reviewedBy: 'TODO', reviewedOn: 'YYYY-MM-DD' }));
}

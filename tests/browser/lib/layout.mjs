// Layout probes shared by browser suites: horizontal overflow facts gathered in the page, a pure
// verdict on them, the WCAG 1.4.12 text-spacing override, and responsive captures that assert no
// horizontal scroll at each width.

// WCAG 1.4.12 Text Spacing: line height 1.5, paragraph spacing 2em, letter spacing 0.12em and
// word spacing 0.16em, applied with !important the way the W3C bookmarklet does.
export const TEXT_SPACING_CSS = [
  '*, *::before, *::after { line-height: 1.5 !important; letter-spacing: 0.12em !important; word-spacing: 0.16em !important; }',
  'p { margin-bottom: 2em !important; }',
].join('\n');

// Runs in the page. Reports the document width and up to `limit` of the deepest visible elements
// whose right edge passes the viewport, so a failure names the element that overflows.
export function overflowFacts(limit = 5) {
  const innerWidth = document.documentElement.clientWidth || window.innerWidth;
  const describe = element => {
    const id = element.id ? '#' + element.id : '';
    const classes = typeof element.className === 'string'
      ? element.className.trim().split(/\s+/).filter(Boolean).slice(0, 2).map(name => '.' + name).join('') : '';
    return element.tagName.toLowerCase() + id + classes;
  };
  const clipped = element => {
    for (let node = element.parentElement; node && node !== document.body; node = node.parentElement) {
      const style = getComputedStyle(node);
      if (/(hidden|clip|auto|scroll)/.test(style.overflowX)) return true;
    }
    return false;
  };
  const offenders = [];
  for (const element of document.body.querySelectorAll('*')) {
    const rect = element.getBoundingClientRect();
    if (!rect.width || rect.right <= innerWidth + 1 || clipped(element)) continue;
    if (getComputedStyle(element).position === 'fixed') continue;
    // Keep the deepest offender: drop any ancestor already recorded.
    for (let i = offenders.length - 1; i >= 0; i--) if (offenders[i].element.contains(element)) offenders.splice(i, 1);
    offenders.push({ element, right: Math.round(rect.right) });
  }
  return {
    scrollWidth: document.documentElement.scrollWidth,
    innerWidth,
    offenders: offenders.slice(0, limit).map(({ element, right }) => ({ selector: describe(element), right })),
  };
}

// Pure verdict: null when the page fits, otherwise a one-line description.
export function overflowProblem(facts, tolerance = 1) {
  if (!facts || !Number.isFinite(facts.scrollWidth) || !Number.isFinite(facts.innerWidth)) return 'no layout facts';
  if (facts.scrollWidth <= facts.innerWidth + tolerance) return null;
  const who = (facts.offenders ?? []).map(item => `${item.selector}→${item.right}px`).join(', ');
  return `${facts.scrollWidth}px content in ${facts.innerWidth}px` + (who ? ` (${who})` : '');
}

export const RESPONSIVE_WIDTHS = Object.freeze([
  { width: 390, height: 844 },
  { width: 768, height: 1024 },
]);

// Resize, let the layout settle, assert no horizontal scroll and capture `<name>-<width>.png`
// through the caller's screenshot function. The original viewport is restored afterwards.
export async function captureWidths(page, { name, shoot, widths = RESPONSIVE_WIDTHS, settle = 250 }) {
  const original = page.viewportSize();
  const problems = [];
  try {
    for (const size of widths) {
      await page.setViewportSize(size);
      await page.waitForTimeout(settle);
      const problem = overflowProblem(await page.evaluate(overflowFacts));
      if (problem) problems.push(`${name}@${size.width}: ${problem}`);
      await shoot(`${name}-${size.width}`);
    }
  } finally {
    if (original) await page.setViewportSize(original);
  }
  if (problems.length) throw new Error('Horizontal overflow: ' + problems.join('; '));
}

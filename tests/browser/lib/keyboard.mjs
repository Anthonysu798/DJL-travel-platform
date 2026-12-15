// Keyboard-only navigation for browser suites: move focus with Tab until a matching control has it,
// and prove afterwards that no pointer event reached the page during a keyboard-only segment.

// Runs in the page: a plain description of the focused element.
export function focusFacts() {
  const element = document.activeElement;
  if (!element || element === document.body) return { tag: 'BODY', name: '', label: '', text: '', day: '', role: '', visibleFocus: false };
  const labelled = element.getAttribute('aria-labelledby');
  const label = element.getAttribute('aria-label')
    ?? (labelled ? labelled.split(/\s+/).map(id => document.getElementById(id)?.textContent ?? '').join(' ') : null)
    ?? element.labels?.[0]?.textContent ?? '';
  // The indicator may sit on the control, on a wrapper (a search segment outlined with :has(:focus-visible),
  // four levels above a time select) or on an inner span (calendar days). Raw styles are collected here and
  // judged by hasVisibleFocus. The control's own shadow is compared with an unfocused shallow clone, so a
  // resting button shadow is not mistaken for a focus indicator.
  const outlined = node => { const style = getComputedStyle(node); return style.outlineStyle !== 'none' && parseFloat(style.outlineWidth) > 0; };
  let restShadow = 'none';
  try {
    const clone = element.cloneNode(false);
    clone.removeAttribute('id');
    clone.setAttribute('aria-hidden', 'true');
    clone.style.setProperty('position', 'absolute');
    clone.style.setProperty('visibility', 'hidden');
    clone.style.setProperty('pointer-events', 'none');
    element.parentNode.insertBefore(clone, element.nextSibling);
    restShadow = getComputedStyle(clone).boxShadow;
    clone.remove();
  } catch { /* keep 'none' */ }
  const ancestors = [];
  for (let node = element.parentElement; node && node !== document.body && ancestors.length < 4; node = node.parentElement) ancestors.push(node);
  const ring = {
    self: { outline: outlined(element), shadow: getComputedStyle(element).boxShadow, restShadow },
    children: [...element.children].map(node => ({ outline: outlined(node), shadow: getComputedStyle(node).boxShadow })),
    ancestors: ancestors.map(node => ({ outline: outlined(node) })),
  };
  return {
    tag: element.tagName,
    name: element.getAttribute('name') ?? '',
    label: label.replace(/\s+/g, ' ').trim(),
    text: (element.innerText ?? '').replace(/\s+/g, ' ').trim().slice(0, 80),
    day: element.dataset?.day ?? '',
    role: element.getAttribute('role') ?? '',
    ring,
  };
}

// Pure: does the collected style data show a focus indicator? An outline on the control, a child or one of
// four ancestors counts; a shadow counts on a child, or on the control only when it differs from its resting
// (unfocused clone) shadow.
export function hasVisibleFocus(ring) {
  if (!ring?.self) return false;
  const { self, children = [], ancestors = [] } = ring;
  if (self.outline) return true;
  if (self.shadow && self.shadow !== 'none' && self.shadow !== self.restShadow) return true;
  if (children.some(child => child.outline || (child.shadow && child.shadow !== 'none'))) return true;
  return ancestors.some(node => node.outline);
}

// Runs focusFacts in the page and adds the visibleFocus verdict.
export async function readFocus(page) {
  const facts = await page.evaluate(focusFacts);
  return { ...facts, visibleFocus: hasVisibleFocus(facts.ring) };
}

// Pure: does a focus description match? A matcher is {name}, {text}, {label}, {day: true} or {role},
// where text and label accept a string (exact, whitespace-normalised) or a RegExp.
export function matchesFocus(facts, matcher) {
  const same = (value, expected) => expected instanceof RegExp ? expected.test(value ?? '') : (value ?? '') === expected;
  if (!facts) return false;
  if (matcher.name !== undefined && facts.name !== matcher.name) return false;
  if (matcher.text !== undefined && !same(facts.text, matcher.text)) return false;
  if (matcher.label !== undefined && !same(facts.label, matcher.label)) return false;
  if (matcher.role !== undefined && facts.role !== matcher.role) return false;
  if (matcher.tag !== undefined && facts.tag !== matcher.tag) return false;
  if (matcher.day === true && !facts.day) return false;
  if (matcher.textOrLabel !== undefined && !(same(facts.text, matcher.textOrLabel) || same(facts.label, matcher.textOrLabel))) return false;
  return true;
}

export function describeMatcher(matcher) {
  return Object.entries(matcher).map(([key, value]) => `${key}=${value}`).join(',');
}

// Press Tab (or Shift+Tab) until the focused element matches; returns its description.
export async function tabTo(page, matcher, { max = 80, backwards = false, stops } = {}) {
  for (let step = 0; step < max; step++) {
    await page.keyboard.press(backwards ? 'Shift+Tab' : 'Tab');
    const facts = await readFocus(page);
    stops?.push(facts);
    if (matchesFocus(facts, matcher)) return facts;
  }
  throw new Error(`Keyboard focus never reached ${describeMatcher(matcher)} within ${max} Tab presses.`);
}

// Press a key several times. No pause by default: a control must handle keys as fast as they arrive (the date
// popover steps one day per press however fast keys come), so pacing would hide a dropped key. `pause` is for
// callers that deliberately model a human typing rhythm.
export async function pressRepeated(page, key, times, pause = 0) {
  for (let i = 0; i < times; i++) {
    await page.keyboard.press(key);
    if (pause > 0) await page.waitForTimeout(pause);
  }
}

// Counts pointer events on every document of a context in sessionStorage (it survives navigations).
export const POINTER_COUNTER_SCRIPT = `(() => {
  const bump = () => { try { sessionStorage.setItem('__djlPointer', String(Number(sessionStorage.getItem('__djlPointer') || 0) + 1)); } catch {} };
  for (const type of ['pointerdown', 'mousedown', 'touchstart']) addEventListener(type, event => { if (event.isTrusted) bump(); }, true);
})();`;

export async function resetPointerCount(page) {
  await page.evaluate(() => sessionStorage.setItem('__djlPointer', '0'));
}

export async function pointerCount(page) {
  return page.evaluate(() => Number(sessionStorage.getItem('__djlPointer') || 0));
}

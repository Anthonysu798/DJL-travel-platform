import test from 'node:test';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { PROBE_RULES, axeFindings, baselineCandidates, baselineMatch, classify, clsFindings, contrastRatio, cumulativeLayoutShift, duplicateTitleFindings,
  focusRingFindings, loadBaseline, parseColor, probeFindings, revealTabFindings, textSpacingFindings, validateBaseline } from '../a11y-helpers.mjs';

const entry = { route: 'home', rule: 'color-contrast', reason: 'TASK-1 tokens', reviewedBy: 'qa', reviewedOn: '2026-12-07' };
const finding = (overrides = {}) => ({ route: 'home', viewport: 1440, rule: 'color-contrast', impact: 'serious', targets: ['.cta'], count: 1, ...overrides });

test('the checked-in baseline is valid', () => {
  const baseline = loadBaseline(fileURLToPath(new URL('../a11y-baseline.json', import.meta.url)));
  assert.equal(baseline.version, 1);
});

test('baseline entries need a reason, reviewer and review date', () => {
  assert.throws(() => validateBaseline({ version: 2, entries: [] }), /version/);
  assert.throws(() => validateBaseline({ version: 1, entries: [{ ...entry, reason: ' ' }] }), /reason is required/);
  assert.throws(() => validateBaseline({ version: 1, entries: [{ ...entry, reviewedOn: '7/12/2026' }] }), /YYYY-MM-DD/);
  assert.throws(() => validateBaseline({ version: 1, entries: [{ ...entry, viewport: '1440' }] }), /viewport/);
  assert.throws(() => validateBaseline({ version: 1, entries: [{ ...entry, expires: 'soon' }] }), /expires/);
  assert.equal(validateBaseline({ version: 1, entries: [entry] }).entries.length, 1);
});

test('baseline matching honours route wildcard, viewport, target and expiry', () => {
  assert.ok(baselineMatch([entry], finding()));
  assert.ok(baselineMatch([{ ...entry, route: '*' }], finding({ route: 'support' })));
  assert.equal(baselineMatch([entry], finding({ route: 'support' })), undefined);
  assert.equal(baselineMatch([{ ...entry, viewport: 390 }], finding()), undefined);
  assert.ok(baselineMatch([{ ...entry, target: '.cta' }], finding()));
  assert.equal(baselineMatch([{ ...entry, target: '.other' }], finding()), undefined);
  assert.equal(baselineMatch([{ ...entry, expires: '2026-12-01' }], finding(), '2026-12-07'), undefined);
  assert.ok(baselineMatch([{ ...entry, expires: '2026-12-07' }], finding(), '2026-12-07'));
});

test('only unbaselined serious and critical findings fail', () => {
  const result = classify([finding(), finding({ rule: 'image-alt', impact: 'critical' }), finding({ rule: 'region', impact: 'moderate' })],
    { entries: [entry] });
  assert.deepEqual(result.failing.map(f => f.rule), ['image-alt']);
  assert.deepEqual(result.baselined.map(f => f.rule), ['color-contrast']);
  assert.deepEqual(result.advisory.map(f => f.rule), ['region']);
});

test('axe output is flattened per rule with at most five targets', () => {
  const nodes = Array.from({ length: 7 }, (_, i) => ({ target: [['#n' + i]] }));
  const [flat] = axeFindings([{ id: 'button-name', impact: 'critical', help: 'Buttons need names', helpUrl: 'u', nodes }],
    { route: 'home', viewport: 390, motion: 'reduce' });
  assert.equal(flat.count, 7);
  assert.deepEqual(flat.targets, ['#n0', '#n1', '#n2', '#n3', '#n4']);
  assert.equal(axeFindings([{ id: 'x', nodes: [], help: '' }], {})[0].impact, 'minor');
});

test('probes flag missing titles, heading count and horizontal scroll', () => {
  const ctx = { route: 'home', viewport: 390, motion: 'reduce' };
  assert.deepEqual(probeFindings({ title: 'Home', h1: 1, scrollWidth: 391, innerWidth: 390 }, ctx), []);
  const rules = probeFindings({ title: '', h1: 2, scrollWidth: 420, innerWidth: 390 }, ctx).map(f => f.rule);
  assert.deepEqual(rules, ['probe-title', 'probe-single-h1', 'probe-reflow']);
});

test('routes sharing a title at one viewport are each reported', () => {
  const pages = [
    { route: 'home', viewport: 1440, motion: 'reduce', title: 'DJL' },
    { route: 'hotels', viewport: 1440, motion: 'reduce', title: 'DJL' },
    { route: 'flights', viewport: 1440, motion: 'reduce', title: 'Flights' },
    { route: 'home', viewport: 390, motion: 'reduce', title: 'DJL' },
  ];
  const found = duplicateTitleFindings(pages);
  assert.deepEqual(found.map(f => f.route + '@' + f.viewport), ['home@1440', 'hotels@1440']);
  assert.match(found[0].help, /shared with hotels/);
});

test('baseline candidates are drafts that need review', () => {
  const drafts = baselineCandidates([finding(), finding(), finding({ viewport: 390 })]);
  assert.equal(drafts.length, 2);
  assert.throws(() => validateBaseline({ version: 1, entries: drafts }), /YYYY-MM-DD/);
});

test('staff pages are identified by their route template, so one template scanned twice is not a clash', () => {
  const pages = [
    { route: 'staff-sign-in', titleKey: '/staff', viewport: 390, motion: 'reduce', title: 'Staff workspace | DJL Travel Staff' },
    { route: 'staff-workspace', titleKey: '/staff', viewport: 390, motion: 'reduce', title: 'Staff workspace | DJL Travel Staff' },
    { route: 'staff-cases', titleKey: '/staff/cases', viewport: 390, motion: 'reduce', title: 'Cases | DJL Travel Staff' },
    { route: 'staff-cases-empty', titleKey: '/staff/cases', viewport: 390, motion: 'reduce', title: 'Cases | DJL Travel Staff' },
  ];
  assert.deepEqual(duplicateTitleFindings(pages), []);
  const clash = duplicateTitleFindings([...pages, { route: 'staff-risk', titleKey: '/staff/risk', viewport: 390, motion: 'reduce', title: 'Cases | DJL Travel Staff' }]);
  assert.deepEqual(clash.map(f => f.route), ['staff-cases', 'staff-risk']);
  assert.match(clash[0].help, /shared with staff-risk/);
});

const ctx = { route: 'home', viewport: 1440, motion: 'no-preference' };

test('CLS is the largest session window of shifts without recent input', () => {
  assert.equal(cumulativeLayoutShift([]), 0);
  assert.equal(cumulativeLayoutShift(undefined), 0);
  // Two shifts 500 ms apart share a window; one after a 1.5 s gap starts a new one.
  assert.equal(cumulativeLayoutShift([{ value: 0.05, startTime: 100 }, { value: 0.04, startTime: 600 }, { value: 0.06, startTime: 2100 }]), 0.09);
  // Input-driven shifts never count.
  assert.equal(cumulativeLayoutShift([{ value: 0.5, startTime: 100, hadRecentInput: true }, { value: 0.01, startTime: 200 }]), 0.01);
  // A window closes after 5 s even without a 1 s gap.
  const steady = Array.from({ length: 12 }, (_, i) => ({ value: 0.01, startTime: i * 900 }));
  assert.equal(cumulativeLayoutShift(steady), 0.06);
  // Order of entries does not matter.
  assert.equal(cumulativeLayoutShift([{ value: 0.04, startTime: 600 }, { value: 0.05, startTime: 100 }]), 0.09);
});

test('CLS of 0.1 or more fails and names the elements that moved', () => {
  assert.deepEqual(clsFindings([{ value: 0.099, startTime: 0, sources: ['main'] }], ctx), []);
  const [finding] = clsFindings([{ value: 0.08, startTime: 0, sources: ['main.page'] }, { value: 0.04, startTime: 100, sources: ['footer.foot', 'main.page'] }], ctx);
  assert.equal(finding.rule, 'probe-cls');
  assert.equal(finding.impact, 'serious');
  assert.match(finding.help, /CLS 0.12/);
  assert.deepEqual(finding.targets, ['main.page', 'footer.foot']);
});

test('computed colours parse and contrast follows WCAG', () => {
  assert.deepEqual(parseColor('rgb(243, 239, 107)'), { r: 243, g: 239, b: 107, a: 1 });
  assert.deepEqual(parseColor('rgba(14, 14, 16, 0.5)'), { r: 14, g: 14, b: 16, a: 0.5 });
  assert.deepEqual(parseColor('rgb(14 14 16 / 50%)'), { r: 14, g: 14, b: 16, a: 0.5 });
  assert.deepEqual(parseColor('#F3EF6B'), { r: 243, g: 239, b: 107, a: 1 });
  assert.deepEqual(parseColor('#fff'), { r: 255, g: 255, b: 255, a: 1 });
  assert.equal(parseColor('oklch(0.9 0.1 100)'), null);
  assert.equal(contrastRatio(parseColor('#000'), parseColor('#fff')), 21);
  assert.equal(contrastRatio(parseColor('#0E0E10'), parseColor('#0E0E10')), 1);
  assert.ok(contrastRatio(parseColor('#F3EF6B'), parseColor('#0E0E10')) > 14);
  // A translucent ring is judged as it is painted over the band.
  assert.ok(contrastRatio(parseColor('rgba(243, 239, 107, 0.1)'), parseColor('#0E0E10')) < 3);
});

const band = { focused: true, inBand: true, name: 'Create free account', focusVisible: true, outlineStyle: 'solid', outlineWidth: 2,
  outlineColor: 'rgb(243, 239, 107)', outlineOffset: 2, boxShadow: 'none', bandBackground: 'rgb(14, 14, 16)', ownBackground: 'rgb(243, 239, 107)' };
const lemon = '#F3EF6B';

test('the lemon 2px ring on the dark band passes', () => {
  assert.deepEqual(focusRingFindings(band, ctx, { lemon }), []);
  // A Tailwind-style box-shadow ring counts as well.
  assert.deepEqual(focusRingFindings({ ...band, outlineStyle: 'none', outlineWidth: 0, boxShadow: 'rgb(243, 239, 107) 0px 0px 0px 3px' }, ctx, { lemon }), []);
});

test('a dark, thin, missing or non-lemon ring on the band fails with the reason', () => {
  const help = facts => focusRingFindings({ ...band, ...facts }, ctx, { lemon }).map(f => f.help).join(' ');
  assert.match(help({ outlineColor: 'rgb(14, 14, 16)' }), /contrast 1:1 against the band.*not the lemon focus token/);
  assert.match(help({ outlineWidth: 1 }), /ring is 1px/);
  assert.match(help({ outlineStyle: 'none', outlineWidth: 0 }), /no outline or ring/);
  assert.match(help({ outlineColor: 'rgb(255, 255, 255)' }), /not the lemon focus token/);
  assert.match(help({ focusVisible: false }), /:focus-visible/);
  assert.match(help({ outlineColor: 'oklch(1 0 0)' }), /unreadable ring colour/);
  assert.match(focusRingFindings({ focused: false }, ctx, { lemon })[0].help, /did not land/);
  assert.match(focusRingFindings({ ...band, inBand: false }, ctx, { lemon })[0].help, /did not land/);
  assert.equal(focusRingFindings({ ...band, outlineWidth: 1 }, ctx, { lemon })[0].rule, 'probe-focus-ring');
});

test('a Tab walk reports reveal items it skipped or left hidden', () => {
  const expected = ['#0 a "Belize"', '#1 a "Toronto"', '#2 a "Miami"'];
  assert.deepEqual(revealTabFindings({ expected, reached: expected, hidden: [] }, ctx), []);
  const [missed] = revealTabFindings({ expected, reached: expected.slice(0, 1), hidden: [] }, ctx);
  assert.match(missed.help, /2 of 3 not reached by Tab/);
  assert.deepEqual(missed.targets, expected.slice(1));
  assert.match(revealTabFindings({ expected, reached: expected, hidden: [expected[0]] }, ctx)[0].help, /1 focused item\(s\) stayed hidden/);
  assert.match(revealTabFindings({ expected: [], reached: [] }, ctx)[0].help, /no focusable \[data-reveal\] content/);
});

test('text-spacing reflow findings carry the overflow description', () => {
  assert.deepEqual(textSpacingFindings(null, { ...ctx, viewport: 320 }), []);
  const [finding] = textSpacingFindings('384px content in 320px (header.top→384px)', { ...ctx, viewport: 320 });
  assert.equal(finding.rule, 'probe-text-spacing-reflow');
  assert.match(finding.help, /384px content in 320px/);
  for (const rule of ['probe-cls', 'probe-reveal-tab', 'probe-focus-ring', 'probe-text-spacing-reflow']) assert.ok(PROBE_RULES[rule], rule);
});

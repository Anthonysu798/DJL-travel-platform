import test from 'node:test';
import assert from 'node:assert/strict';
import { RESPONSIVE_WIDTHS, TEXT_SPACING_CSS, captureWidths, overflowProblem } from './layout.mjs';

test('overflow verdict allows one pixel of rounding and names the offenders', () => {
  assert.equal(overflowProblem({ scrollWidth: 391, innerWidth: 390, offenders: [] }), null);
  assert.equal(overflowProblem({ scrollWidth: 384, innerWidth: 320, offenders: [{ selector: 'header.top', right: 384 }] }),
    '384px content in 320px (header.top→384px)');
  assert.equal(overflowProblem({ scrollWidth: 400, innerWidth: 320 }), '400px content in 320px');
  assert.equal(overflowProblem(undefined), 'no layout facts');
  assert.equal(overflowProblem({ scrollWidth: NaN, innerWidth: 320 }), 'no layout facts');
});

test('the text-spacing override is the WCAG 1.4.12 set', () => {
  for (const rule of ['line-height: 1.5', 'letter-spacing: 0.12em', 'word-spacing: 0.16em', 'margin-bottom: 2em']) assert.ok(TEXT_SPACING_CSS.includes(rule), rule);
  assert.equal((TEXT_SPACING_CSS.match(/!important/g) ?? []).length, 4);
});

function fakePage(widths) {
  let viewport = { width: 1280, height: 900 };
  const sizes = [];
  return {
    sizes,
    viewportSize: () => viewport,
    setViewportSize: async size => { viewport = size; sizes.push(size.width); },
    waitForTimeout: async () => {},
    evaluate: async () => ({ scrollWidth: widths[viewport.width] ?? viewport.width, innerWidth: viewport.width, offenders: [] }),
  };
}

test('responsive captures shoot each width, restore the viewport and pass when nothing overflows', async () => {
  const page = fakePage({});
  const shots = [];
  await captureWidths(page, { name: 'cases', shoot: async name => { shots.push(name); } });
  assert.deepEqual(shots, ['cases-390', 'cases-768']);
  assert.deepEqual(page.sizes, [390, 768, 1280]);
  assert.deepEqual(RESPONSIVE_WIDTHS.map(w => w.width), [390, 768]);
});

test('responsive captures still shoot every width, then fail naming each overflowing width', async () => {
  const page = fakePage({ 390: 452 });
  const shots = [];
  await assert.rejects(captureWidths(page, { name: 'queue', shoot: async name => { shots.push(name); } }),
    /Horizontal overflow: queue@390: 452px content in 390px/);
  assert.deepEqual(shots, ['queue-390', 'queue-768']);
  assert.equal(page.viewportSize().width, 1280);
});

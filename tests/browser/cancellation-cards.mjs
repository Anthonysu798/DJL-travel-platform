// Hotel and flight result cards across a fee deadline, and a nonrefundable flight's policy, on the RUNNING local stack
// (web :3000, API :4300), at 1440 and 390 px. Wave 2g, PM decisions 18 and 19.
//
// Per width, with a Playwright page clock installed before the page loads (real time at load):
//   - a refundable hotel (Grand Resort & Residences, fee tier, check-in two days ahead in Belize) and a refundable
//     flight (North Atlantic Air, fee tier, departing two days ahead from YYZ): the results load with the Refundable chip
//     and the generic "Cancel before the deadline for a refund …" terms and no hydration error; View room / View flight;
//     the page clock moves to 1 s BEFORE the server's deadlineAt; Back: the card is unchanged (no early switch); View
//     again; the clock moves to 1 s AFTER the deadline; Back: the card shown again from the router cache reads "The
//     cancellation deadline has passed." with no date, never "Free cancellation has ended.", no chip and no generic
//     terms (tests/browser/lib/terms.mjs feeCardProblems)
//   - /flights/flight-direct?origin=YYZ&destination=BZE (Coastal Airways, nonrefundable): the section
//     [aria-labelledby=policy-heading] says "No refund after booking." and promises no refund
//   - copy rules (no "$" amount, IANA zone, UTC or ISO date), no 12-hour time (reviewer) and no horizontal scroll on
//     every capture
// Reads only: no account, no quote, no booking.
//
//   node tests/browser/cancellation-cards.mjs [--width 1440|390]
// Screenshots and summary.json go to the run folder (tests/browser/lib/output.mjs), never docs/qa.
import { writeFileSync } from 'node:fs';
import { parseArgs } from 'node:util';
import { launchChromium } from './lib/browser.mjs';
import { output } from './lib/output.mjs';
import { apiOrigin, webOrigin } from './lib/origins.mjs';
import { overflowFacts, overflowProblem } from './lib/layout.mjs';
import { copyProblems } from './lib/cars.mjs';
import { addDays, daysFromToday } from './lib/dates.mjs';
import { feeCardProblems, nonrefundablePolicyProblems, twelveHourProblem } from './lib/terms.mjs';

const { values: options } = parseArgs({ options: { width: { type: 'string' } } });
const origin = webOrigin();
const out = output();
const summaryDir = out.dir('cancellation-cards');
const widths = [1440, 390].filter(width => !options.width || String(width) === options.width);
if (!widths.length) throw new Error('--width is 1440 or 390');

const results = [];
const row = (width, name, ok, detail = '') => {
  results.push({ width, name, result: ok ? 'pass' : 'fail', ...(ok ? {} : { detail: String(detail).slice(0, 240) }) });
  console.log(`${ok ? 'PASS' : 'FAIL'} ${width} px: ${name}${ok ? '' : ' — ' + String(detail).slice(0, 240)}`);
};
const plain = text => String(text ?? '').replace(/[  ]/g, ' ');

// Two days ahead in the product's own zone: the fee deadline (hotel 15:00 the day before check-in, flight 24 h before
// departure) is always ahead of now and within two days.
const now = new Date();
const products = [
  {
    kind: 'hotel', title: 'Grand Resort & Residences', offerId: 'hotel-refund', link: 'View room', detailPath: /^\/hotels\/hotel-refund$/,
    query: () => {
      const startDate = daysFromToday(2, { now, zone: 'America/Belize' });
      return `destination=Belize%20City&startDate=${startDate}&endDate=${addDays(startDate, 1)}&guests=2`;
    },
    list: 'hotels', path: 'hotels',
  },
  {
    kind: 'flight', title: 'North Atlantic Air', offerId: 'flight-risk', link: 'View flight', detailPath: /^\/flights\/flight-risk$/,
    query: () => `origin=YYZ&destination=BZE&startDate=${daysFromToday(2, { now, zone: 'America/Toronto' })}&guests=1&journey=one-way&cabin=economy`,
    list: 'flights', path: 'flights',
  },
];

// The server's fee deadline for the product's search (the same query the web page sends).
async function serverDeadline(product) {
  const response = await fetch(`${apiOrigin()}/v1/${product.list}?${product.query()}`);
  if (response.status !== 200) throw new Error(`GET /v1/${product.list} answered HTTP ${response.status}`);
  const offer = (await response.json()).items?.find(item => item.id === product.offerId);
  const status = offer?.details?.cancellation;
  if (status?.tier !== 'fee' || !status.deadlineAt) throw new Error(`${product.offerId} is not in the fee tier for this search (${status?.tier ?? 'no status'})`);
  const at = Date.parse(status.deadlineAt);
  if (!(at > Date.now() + 60_000)) throw new Error(`${product.offerId}'s fee deadline is not ahead`);
  return at;
}

async function capture(page, width, name) {
  const facts = await page.evaluate(overflowFacts);
  const overflow = overflowProblem(facts);
  row(width, `${name}: no horizontal scroll`, !overflow, overflow);
  const copy = copyProblems(await page.locator('main').innerText());
  row(width, `${name}: copy rules (no "$" amount, IANA zone, UTC or ISO date)`, !copy.length, copy.join('; '));
  const clock = twelveHourProblem(await page.locator('body').innerText());
  row(width, `${name}: 24-hour times only (no 12-hour time)`, !clock, clock);
  await page.screenshot({ path: out.file(summaryDir, `${width}-${name}.png`), animations: 'disabled' });
}

async function hydrated(page) {
  await page.waitForFunction(() => [...document.querySelectorAll('main *')]
    .some(element => Object.keys(element).some(key => key.startsWith('__reactFiber'))));
}

async function feeCard(browser, width, product) {
  const context = await browser.newContext({ viewport: { width, height: width < 768 ? 844 : 900 }, reducedMotion: 'reduce',
    timezoneId: 'America/Toronto', locale: 'en-US', ...(width < 768 ? { isMobile: true, hasTouch: true } : {}) });
  const page = await context.newPage();
  page.setDefaultTimeout(20_000);
  const hydration = [];
  page.on('console', message => { if (/hydrat/i.test(message.text())) hydration.push(message.type() + ': ' + message.text().split('\n')[0]); });
  page.on('pageerror', error => { if (/hydrat|#418|#423|#425/i.test(String(error?.message))) hydration.push('pageerror: ' + String(error.message).split('\n')[0]); });
  const card = () => page.getByRole('article').filter({ has: page.getByRole('heading', { name: product.title, exact: true }) }).first();
  async function visibleTerms() {
    // Flights summarize the actual fee. The complete terms are in the
    // accessible disclosure, which can remain open in the history cache.
    if (product.kind === 'flight') {
      const policy = card().locator('details.fare-policy');
      if (await policy.getAttribute('open') === null) {
        await policy.locator('summary').click();
      }
      await policy.locator('.fare-more').waitFor();
    }
    return plain(await card().innerText());
  }
  const label = `${product.kind} fee card`;
  try {
    const deadline = await serverDeadline(product);
    await page.clock.install();
    await page.goto(`${origin}/${product.path}?${product.query()}`);
    await card().waitFor();
    await hydrated(page);
    await page.waitForTimeout(500);
    const open = feeCardProblems(await visibleTerms(), { expect: 'open' });
    row(width, `${label} before the deadline shows the Refundable chip and the generic terms, no ended line`, !open.length, open.join(', '));
    row(width, `${label}: the results render with no hydration warning before the deadline (PM decision 18)`, !hydration.length, hydration.join(' | '));
    await capture(page, width, `${product.kind}-results-open`);

    // 1 s before the deadline: shown again from the router cache, the card must not switch early.
    await card().getByRole('link', { name: product.link }).click();
    await page.waitForURL(url => product.detailPath.test(new URL(url).pathname));
    await page.getByRole('heading', { level: 1 }).first().waitFor();
    await page.clock.setSystemTime(deadline - 1000);
    await page.goBack();
    await page.waitForURL(url => new URL(url).pathname === '/' + product.path);
    await card().waitFor();
    await page.waitForTimeout(800);
    const early = feeCardProblems(await visibleTerms(), { expect: 'open' });
    row(width, `${label} shown again 1 s before the deadline is unchanged (chip and generic terms)`, !early.length, early.join(', '));

    // 1 s after the deadline: the same cached card reads the brief fee-tier ended line (PM decisions 18 and 19).
    await card().getByRole('link', { name: product.link }).click();
    await page.waitForURL(url => product.detailPath.test(new URL(url).pathname));
    await page.getByRole('heading', { level: 1 }).first().waitFor();
    await page.clock.setSystemTime(deadline + 1000);
    await page.goBack();
    await page.waitForURL(url => new URL(url).pathname === '/' + product.path);
    await card().waitFor();
    await page.waitForTimeout(800);
    const ended = feeCardProblems(await visibleTerms(), { expect: 'ended' });
    row(width, `${label} shown again after the deadline reads "The cancellation deadline has passed." with no date, chip or generic terms`,
      !ended.length, ended.join(', '));
    await capture(page, width, `${product.kind}-results-ended`);
  } catch (error) {
    row(width, `${label}: unexpected`, false, String(error?.message ?? error).split('\n')[0]);
  } finally { await context.close(); }
}

async function flightPolicy(browser, width) {
  const context = await browser.newContext({ viewport: { width, height: width < 768 ? 844 : 900 }, reducedMotion: 'reduce',
    timezoneId: 'America/Toronto', locale: 'en-US', ...(width < 768 ? { isMobile: true, hasTouch: true } : {}) });
  const page = await context.newPage();
  page.setDefaultTimeout(20_000);
  try {
    await page.goto(`${origin}/flights/flight-direct?origin=YYZ&destination=BZE`);
    await page.getByRole('heading', { level: 1 }).first().waitFor();
    const section = page.locator('section[aria-labelledby="policy-heading"]');
    const text = await section.count() ? plain(await section.first().innerText()) : null;
    const problems = nonrefundablePolicyProblems(text);
    row(width, 'flight-direct (YYZ to BZE) policy section says "No refund after booking." and promises no refund', !problems.length, problems.join(', '));
    await capture(page, width, 'flight-direct-policy');
  } catch (error) {
    row(width, 'flight-direct policy: unexpected', false, String(error?.message ?? error).split('\n')[0]);
  } finally { await context.close(); }
}

const browser = await launchChromium();
try {
  for (const width of widths) {
    for (const product of products) await feeCard(browser, width, product);
    await flightPolicy(browser, width);
  }
} finally {
  await browser.close();
  const failed = results.filter(r => r.result === 'fail');
  writeFileSync(out.file(summaryDir, 'summary.json'), JSON.stringify({ suite: 'cancellation-cards', passed: results.length - failed.length,
    failed: failed.length, steps: results }, null, 2) + '\n', { mode: 0o600 });
  console.log(`${failed.length ? 'FAIL' : 'PASS'} cancellation-cards: ${results.length - failed.length}/${results.length} checks passed at ${widths.map(w => w + ' px').join(' and ')}. Output: ${out.root}`);
  process.exitCode = failed.length ? 1 : 0;
}

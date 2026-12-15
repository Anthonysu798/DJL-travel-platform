// Car checkout and detail left open across a REAL free-cancellation deadline, on the RUNNING local stack (web :3000,
// API :4300), at 1440 and 390 px side by side. Manual: it waits for the next counter slot whose free deadline is 4 to
// 34 minutes away during opening hours, longer overnight (tests/browser/lib/cars.mjs nextDeadlineSlot), so it is not part of test-all.py.
//
// PM decisions 1 and 2 (contract v1.2.2 wave), with real timers and the server's own clock (no Playwright clock):
//   - before the deadline: the detail dates the free step and shows the Refundable chip; a checkout quote is free tier
//   - at the deadline (no reload): the detail says "Free cancellation ended at … (Toronto time). Get a fresh quote to see
//     the current terms."; the checkout quote expires (the server bounds expiresAt at the deadline): the expired-quote
//     alert takes focus and Pay is gone
//   - the fresh quote is in the server's late tier (USD 15.00), and the WHOLE checkout (quote review and summary)
//     follows it: no "Free cancellation until" text, no Refundable chip and no request for another fresh quote
// Wave 2f (PM decisions 8, 9, 10, 11 and 13):
//   - ended counts as late: at the deadline the detail and the expired checkout also drop the Refundable chip and the
//     generic terms sentence; the detail's steps are in a polite live region before and after the change
//   - a results tab read before the deadline (View car, then back after it) shows the Kia Rio card as "Free
//     cancellation has ended." with no chip and no generic terms; reloaded (fresh server data) it shows the late line
//   - the checkout summary (aside) follows the fresh late quote, and the quote expiry reads "Quote expires <date ·
//     HH:MM> (Toronto time)"; no page says UTC (copy rules)
// Copy rules and no horizontal scroll on every captured page. Quotes only: nothing is booked.
//
//   node tests/browser/cars-deadline.mjs
// Synthetic traveler qa-deadline-<hex>@example.invalid per width. Screenshots and summary.json go to the run folder.
import { randomBytes } from 'node:crypto';
import { writeFileSync } from 'node:fs';
import { launchChromium } from './lib/browser.mjs';
import { output } from './lib/output.mjs';
import { apiOrigin, webOrigin } from './lib/origins.mjs';
import { overflowFacts, overflowProblem } from './lib/layout.mjs';
import { cancellationPromise, cardCancellation, carQuery, copyProblems, endedCardProblems, freeCancellationEnded, genericCarTerms, nextDeadlineSlot, quoteExpiry, refundableChip } from './lib/cars.mjs';

const origin = webOrigin();
const out = output();
const summaryDir = out.dir('cars-deadline');
const plain = text => String(text).replace(/[  ]/g, ' ');
const twelveHour = /\b\d{1,2}:\d{2}\s?(?:AM|PM)\b/i;
const sleep = ms => new Promise(done => setTimeout(done, ms));
const results = [];
const row = (width, step, ok, reason) => {
  results.push({ width, step, result: ok ? 'pass' : 'fail', ...(ok ? {} : { reason: String(reason).slice(0, 240) }) });
  console.log(`${ok ? 'PASS' : 'FAIL'} ${width}: ${step}${ok ? '' : ': ' + String(reason).slice(0, 240)}`);
};

// Keep the browser in Toronto so the YVR case also catches an accidental
// use of browser time in place of the rental counter's clock.
const pickup=process.env.DJL_DEADLINE_PICKUP || 'YYZ';
if(!['YYZ','YVR'].includes(pickup))throw new Error('Use YYZ or YVR');
const place=pickup==='YVR'?'Vancouver':'Toronto';
const profile=await fetch(apiOrigin()+'/v1/capabilities',{headers:{'X-DJL-Require-Profile':'mock'},redirect:'error'});
if(!profile.ok || (await profile.json()).profile!=='mock')throw new Error('A local mock service is required');
const slot = nextDeadlineSlot(new Date(), { zone: 'America/'+place, minLeadMs: 4 * 60_000 });
const query = carQuery({ pickup, ...slot, driverAge: '25_69' });
const openAt = slot.deadline - 3.5 * 60_000;
console.log(`Free deadline in ${Math.round((slot.deadline - Date.now()) / 1000)} s; pages open ${Math.max(0, Math.round((openAt - Date.now()) / 1000))} s from now.`);
if (openAt > Date.now()) await sleep(openAt - Date.now());

async function journey(browser, width) {
  const dir = out.dir(width < 768 ? 'mobile_web' : 'desktop_web', 'cars-deadline-' + width);
  const options = { viewport: { width, height: width < 768 ? 844 : 900 }, timezoneId: 'America/Toronto', locale: 'en-US',
    ...(width < 768 ? { isMobile: true, hasTouch: true } : {}) };
  const context = await browser.newContext(options);
  try {
    await context.route('**/*',route=>new URL(route.request().url()).origin===origin ? route.continue() : route.abort());
    const page = await context.newPage();
    page.setDefaultTimeout(20_000);
    await page.goto(origin + '/account?mode=create');
    await page.getByLabel('Email').fill(`qa-deadline-${randomBytes(4).toString('hex')}@example.invalid`);
    await page.getByLabel('Password', { exact: true }).fill(`${randomBytes(6).toString('hex')} harbour lantern`);
    await page.getByRole('button', { name: 'Create account' }).click();
    await page.getByRole('heading', { name: 'Your account is ready' }).waitFor();
    const detail = await context.newPage();
    detail.setDefaultTimeout(20_000);
    const results = await context.newPage();
    results.setDefaultTimeout(20_000);
    await detail.goto(`${origin}/cars/car-refundable?${query}`);
    await page.goto(`${origin}/checkout?kind=cars&offer=car-refundable&${query}`);
    await results.goto(`${origin}/cars?${query}`);
    const kia = () => results.getByRole('article').filter({ has: results.getByRole('heading', { name: 'Kia Rio or similar', exact: true }) }).first();
    await kia().waitFor();
    for (const p of [detail, page, results]) await p.waitForFunction(() => [...document.querySelectorAll('main *')].some(e => Object.keys(e).some(k => k.startsWith('__reactFiber'))));
    // PM decision 10: the detail's tier step sits in a polite live region inside the Cancellation terms section.
    const liveRegion = tier => detail.evaluate(tier => {
      const step = document.querySelector(`main [data-tier="${tier}"]`);
      const live = step?.closest('[aria-live="polite"], [role="status"]');
      if (live && tier === 'free') live.dataset.qaLiveRegion = 'before';
      return { step: !!step, live: !!live, same: live?.dataset.qaLiveRegion === 'before', terms: live?.closest('section')?.querySelector('h2')?.textContent?.trim() ?? null };
    }, tier);
    // The ended step must sit in the SAME region that held the free step (review): a new region is not announced.
    const liveOk = facts => facts.step && facts.live && facts.terms === 'Cancellation terms' && facts.same;
    await page.getByRole('button', { name: 'Check final price' }).click();
    await page.getByRole('heading', { name: 'Review final price' }).waitFor();
    const main = async p => plain(await p.locator('main').innerText());
    const capture = async (p, name) => {
      const text = await main(p);
      const problems = [...copyProblems(text), ...(twelveHour.test(text) ? ['12-hour time: ' + twelveHour.exec(text)[0]] : [])];
      row(width, `${name}: copy rules and no 12-hour time`, !problems.length, problems.join('; '));
      const overflow = overflowProblem(await p.evaluate(overflowFacts));
      row(width, `${name}: no horizontal scroll`, overflow === null, overflow);
      await p.screenshot({ path: out.file(dir, name + '.png'), fullPage: true, mask: [p.locator('input:not([type=checkbox]),.account-trigger,.ac-avatar'),p.getByRole('button',{name:/^Account menu,/})] });
    };

    const detailBefore = await main(detail);
    row(width, 'before the deadline the detail dates the free step and shows the Refundable chip',
      !!cancellationPromise(detailBefore) && refundableChip(detailBefore), detailBefore.slice(0, 200));
    const quoteFree = (await page.locator('main .cancel-tier[data-tier="free"]').allInnerTexts()).map(plain);
    row(width, 'before the deadline the checkout quote is in the free tier', quoteFree.length > 0, 'no free tier line');
    row(width, 'before the deadline the detail\'s free step is in a polite live region', liveOk(await liveRegion('free')), JSON.stringify(await liveRegion('free')));
    const cardBefore = cardCancellation(plain(await kia().innerText()));
    row(width, 'before the deadline the result card shows the Refundable chip and the generic terms', cardBefore.chip && cardBefore.generic && !cardBefore.ended, JSON.stringify(cardBefore));
    await capture(detail, 'detail-free');
    await capture(page, 'checkout-free');
    await capture(results, 'results-free');
    // View car from the results (a client navigation); the results come back after the deadline.
    await kia().getByRole('link', { name: /View car/ }).click();
    await results.waitForURL(/\/cars\/car-refundable\?/);
    await results.getByRole('heading', { name: 'Kia Rio or similar', level: 1 }).waitFor();

    const wait = slot.deadline + 3000 - Date.now();
    if (wait > 0) await sleep(wait);
    const detailAfter = await main(detail);
    row(width, 'at the deadline the detail drops the promise and says free cancellation ended (no reload)',
      !cancellationPromise(detailAfter) && !!freeCancellationEnded(detailAfter, place), cancellationPromise(detailAfter) ?? 'no ended sentence');
    const expired = page.getByRole('alert').filter({ hasText: 'This quote expired. Request a new total.' });
    const focused = await expired.evaluate(element => element === document.activeElement).catch(() => false);
    row(width, 'at the deadline the checkout quote expires: alert focused, no Pay button',
      focused && (await page.getByRole('button', { name: /^Pay USD/ }).count()) === 0, focused ? 'Pay still offered' : 'expired alert missing or not focused');
    row(width, 'at the deadline the detail drops the Refundable chip and the generic terms (ended counts as late)',
      !refundableChip(detailAfter) && !genericCarTerms(detailAfter), `${refundableChip(detailAfter) ? 'chip ' : ''}${genericCarTerms(detailAfter) ? 'generic terms' : ''}`);
    row(width, 'at the deadline the detail\'s ended step is in a polite live region', liveOk(await liveRegion('ended')), JSON.stringify(await liveRegion('ended')));
    const expiredText = await main(page);
    const expiredSummary = plain(await page.locator('aside[aria-labelledby="summary-heading"]').innerText());
    row(width, 'at the deadline the expired checkout says free cancellation ended, with no chip and no generic terms',
      !!freeCancellationEnded(expiredText, place) && !refundableChip(expiredSummary) && !genericCarTerms(expiredText) && !cancellationPromise(expiredText),
      `ended sentence ${freeCancellationEnded(expiredText, place) ? 'shown' : 'missing'}; summary chip ${refundableChip(expiredSummary)}; generic ${!!genericCarTerms(expiredText)}`);
    await capture(detail, 'detail-ended');
    await capture(page, 'checkout-expired');
    // Back to the results read before the deadline (no fresh data yet): the card must say it ended (PM decision 8).
    await results.goBack();
    await results.waitForURL(url => new URL(url).pathname === '/cars');
    await kia().waitFor();
    await results.waitForTimeout(800);
    const stale = endedCardProblems(plain(await kia().innerText()), { expect: 'stale' });
    row(width, 'after the deadline the result card shown again says "Free cancellation has ended." with no chip and no generic terms', !stale.length, stale.join(', '));
    await capture(results, 'results-back-after-deadline');
    // Reloaded: fresh server data, the late tier.
    await results.reload();
    await kia().waitFor();
    const reloaded = endedCardProblems(plain(await kia().innerText()), { expect: 'fresh' });
    row(width, 'after the deadline the reloaded result card shows the late line with no chip and no generic terms', !reloaded.length, reloaded.join(', '));
    await capture(results, 'results-fresh-late');

    await page.getByRole('button', { name: /Check again|Check final price/ }).click();
    await page.getByRole('heading', { name: 'Review final price' }).waitFor();
    await page.getByRole('button', { name: /^Pay USD/ }).waitFor();
    const fresh = await main(page);
    const late = (await page.locator('main .cancel-tier[data-tier="late"]').allInnerTexts()).map(line => plain(line).trim());
    row(width, 'the fresh quote is in the late tier with the USD 15.00 fee',
      late.includes('Free cancellation ended. Cancelling before pick-up costs USD 15.00.'), JSON.stringify(late));
    const promise = cancellationPromise(fresh, { lateTier: true });
    row(width, 'after the fresh late quote the checkout (review and summary) shows no "Free cancellation until" text', !promise, promise);
    row(width, 'after the fresh late quote the checkout shows no Refundable chip', !refundableChip(fresh), 'the summary still shows "Refundable"');
    row(width, 'after the fresh late quote the checkout no longer asks for a fresh quote', !/Get a fresh quote to see the current terms\./.test(fresh),
      'the summary still says "Get a fresh quote to see the current terms."');
    // PM decision 9, read on the summary (aside) alone: its tier line, chip and terms come from the fresh late quote.
    const summary = plain(await page.locator('aside[aria-labelledby="summary-heading"]').innerText()).replace(/\s+/g, ' ');
    const summaryLate = /Free cancellation ended\. Cancelling before pick-up costs USD 15\.00\./.test(summary);
    row(width, 'the checkout summary follows the fresh late quote: late line, no chip, no generic terms, no fresh-quote request',
      summaryLate && !refundableChip(summary) && !genericCarTerms(summary) && !/Get a fresh quote/.test(summary) && !cancellationPromise(summary, { lateTier: true }),
      summary.slice(0, 240));
    // PM decision 13: the fresh quote's expiry (capped at pick-up) carries the place label.
    row(width, 'the fresh quote expiry names the local counter city, date and clock', !!quoteExpiry(fresh, place),
      /Quote (?:expires|valid until)[^\n]*/.exec(fresh)?.[0] ?? 'no quote expiry line');
    await capture(page, 'checkout-fresh-late');
  } catch (error) {
    row(width, 'unexpected', false, String(error?.message ?? error).split('\n')[0]);
  } finally { await context.close(); }
}

const browser = await launchChromium();
try {
  await Promise.all([1440, 390].map(width => journey(browser, width)));
} finally {
  await browser.close();
  const failed = results.filter(r => r.result === 'fail');
  writeFileSync(out.file(summaryDir, 'summary.json'), JSON.stringify({ suite: 'cars-deadline', pickup: `${slot.pickupDate} ${slot.pickupTime} ${place}`,
    passed: results.length - failed.length, failed: failed.length, steps: results }, null, 2) + '\n', { mode: 0o600 });
  console.log(`${failed.length ? 'FAIL' : 'PASS'} cars-deadline: ${results.length - failed.length}/${results.length} checks passed at 1440 px and 390 px. Output: ${out.root}`);
  process.exitCode = failed.length ? 1 : 0;
}

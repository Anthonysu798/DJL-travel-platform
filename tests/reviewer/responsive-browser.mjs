import assert from 'node:assert/strict';
import { launchChromium } from '../browser/lib/browser.mjs';
import { output } from '../browser/lib/output.mjs';
import { webOrigin } from '../browser/lib/origins.mjs';
import { addDays, dstEve, shortDate, travelPlan } from '../browser/lib/dates.mjs';

// Screenshots go to the run folder (tests/browser/lib/output.mjs), never docs/qa by default.
const browser = await launchChromium();
const origin = webOrigin();
const out = output();
// Dates relative to today (tests/browser/lib/dates.mjs), so the server never refuses them as past. The overnight
// flight departs the Toronto day before the next spring-forward change and lands the next day
// (America/Toronto: the Saturday before the second Sunday in March).
const { stay } = travelPlan();
const departure = dstEve({ zone: 'America/Toronto' });
const departureText = shortDate(departure);
const arrivalText = shortDate(addDays(departure, 1));
const textPattern = value => value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
// The local stack usually runs next dev, which compiles routes on first visit; allow for that.

async function capture(page, name) {
  const surface = page.viewportSize().width === 1440 ? 'desktop_web' : 'mobile_web';
  await page.screenshot({ path: out.file(out.dir(surface, 'CU11'), name + '.png'), fullPage: true });
}
async function assertViewport(page, width) {
  assert.deepEqual(await page.evaluate(() => ({
    width: innerWidth, overflows: document.documentElement.scrollWidth > innerWidth,
  })), { width, overflows: false });
}
async function waitPath(page, route) {
  await page.waitForURL(url => url.pathname === route, { timeout: 30_000 });
}

const widths = process.argv.length > 2 ? process.argv.slice(2).map(Number) : [390, 768, 1440];
assert.ok(widths.every(width => [390, 768, 1440].includes(width)));

try {
  for (const width of widths) {
    const page = await browser.newPage({ viewport: { width, height: 900 }, reducedMotion: 'reduce' });
    page.setDefaultTimeout(30_000);
    await page.goto(origin + '/hotels');
    const search = page.getByRole('region', { name: 'Hotel search' });
    await search.getByLabel('Destination').fill('Belize City');
    await search.getByLabel('Check-in').fill(stay.startDate);
    await search.getByLabel('Check-out').fill(stay.endDate);
    await search.getByRole('combobox', { name: 'Guests' }).selectOption('2');
    await search.getByRole('button', { name: 'Search hotels' }).press('Enter');
    await page.waitForURL(url => url.searchParams.get('guests') === '2');
    await page.getByText('Total for 2 nights').first().waitFor();
    assert.ok(await page.getByText('Photo unavailable', { exact: true }).count());
    const allHotels = await page.locator('article').count();
    await page.getByRole('checkbox', { name: 'Refundable only' }).check();
    await page.getByRole('combobox', { name: 'Sort by' }).selectOption('price');
    await page.getByRole('button', { name: 'Apply' }).press('Enter');
    await page.waitForURL(url => url.searchParams.get('refundable') === 'true');
    assert.ok(await page.locator('article').count() < allHotels);
    assert.equal(await page.getByRole('combobox', { name: 'Sort by' }).inputValue(), 'price');
    assert.equal(await search.getByLabel('Check-in').inputValue(), stay.startDate);
    await assertViewport(page, width);
    await capture(page, 'filtered-hotel-' + width);
    // Each result link is named after its visible label plus what tells it apart ('View room: <room> at <hotel>, <total>').
    const result = page.getByRole('link', { name: /^View room: .+ at .+, USD \d[\d,]*\.\d{2}$/ }).first();
    const href = await result.getAttribute('href');
    const detailPath = new URL(href, origin).pathname;
    await result.press('Enter');
    await waitPath(page, detailPath);
    await page.goBack();
    await waitPath(page, '/hotels');
    await page.waitForFunction(expected => document.activeElement?.getAttribute('href') === expected, href);
    assert.equal(await search.getByLabel('Check-out').inputValue(), stay.endDate);
    assert.equal(await search.getByRole('combobox', { name: 'Guests' }).inputValue(), '2');
    await search.getByLabel('Destination').fill('Bridgetown');
    await search.getByRole('button', { name: 'Search hotels' }).press('Enter');
    await page.getByRole('heading', { name: 'No stays available' }).waitFor();
    assert.equal(await search.getByLabel('Check-in').inputValue(), stay.startDate);
    await assertViewport(page, width);
    await capture(page, 'empty-hotels-' + width);

    const menu = page.getByRole('button', {name:'Toggle navigation'});
    if (await menu.isVisible()) await menu.click();
    await page.getByRole('navigation', { name: 'Main navigation' }).getByRole('link', { name: 'Flights', exact: true }).click();
    const flight = page.getByRole('region', { name: 'Flight search' });
    await flight.getByRole('combobox', { name: 'From', exact: true }).fill('YYZ');
    await flight.getByRole('combobox', { name: 'To', exact: true }).fill('BZE');
    await flight.getByLabel('Departure').fill(departure);
    await flight.getByRole('combobox', { name: 'Passengers' }).selectOption('2');
    await flight.getByRole('button', { name: 'Search flights' }).press('Enter');
    await page.waitForURL(url => url.searchParams.get('startDate') === departure);
    const overnight = page.locator('article').filter({ hasText: 'Next day (+1)' });
    const ends = overnight.locator('.fare-endpoint');
    await ends.first().waitFor({state:'visible'});
    assert.equal(await ends.count(), 2);
    for (const [point, day, clock] of [[ends.first(), departureText, '22:30'], [ends.last(), arrivalText, '06:15']]) {
      assert.match(await point.innerText(), new RegExp(textPattern(day)));
      assert.equal(await point.locator('time').innerText(), clock);
    }
    await overnight.locator('.fare-policy summary').click();
    await overnight.locator('.fare-more').waitFor();
    assert.match(await overnight.innerText(), /Layover in MIA · 1h 35m/);
    assert.match(await overnight.innerText(), /USD\s+877\.00/);
    await assertViewport(page, width);
    await capture(page, 'dst-flights-' + width);
    console.log('PASS ' + width + 'px: missing-photo and empty results; dates, occupancy, filtering, sort and browser Back focus; local DST dates and fare, no overflow.');
    await page.close();
  }
} finally {
  await browser.close();
}

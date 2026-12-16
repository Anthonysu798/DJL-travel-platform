import assert from 'node:assert/strict';
import { launchChromium } from './lib/browser.mjs';
import { output } from './lib/output.mjs';
import { webOrigin } from './lib/origins.mjs';
import { travelPlan } from './lib/dates.mjs';

const origin = webOrigin();
const out = output();
// Dates relative to today (lib/dates.mjs), so the server never refuses them as past.
const plan = travelPlan();

const hotel = {
  kind: 'hotels', dates: {destination:'Belize City',startDate:plan.stay.startDate,endDate:plan.stay.endDate,guests:'3'},
  choice: {sort:'price'}, action:'View room', title:'Harbour House', detail:'Price details',
};
const flight = {
  kind: 'flights', dates: {origin:'YYZ',destination:'BZE',startDate:plan.flight.startDate,guests:'2',journey:'one-way',cabin:'economy'},
  choice: {sort:'duration', stops:'0'}, action:'View flight', detail:'Your itinerary',
};

const browser = await launchChromium({ ignoreDefaultArgs:['--disable-back-forward-cache'] });

try {
  for (const width of [390, 768, 1440]) {
    const context = await browser.newContext({viewport:{width,height:900}, reducedMotion:'reduce'});
    const page = await context.newPage();
    page.setDefaultTimeout(12_000);

    for (const search of [hotel, flight]) {
      const matchesQuery = (url, fields) => url.pathname === '/' + search.kind &&
        Object.entries(fields).every(([name, value]) => url.searchParams.get(name) === value);
      await page.goto(origin + '/' + search.kind + '?' + new URLSearchParams(search.dates));
      // Up to 940 px the filters fold behind one button so the results come first.
      if (width <= 940) await page.getByRole('button', {name:'Show filters', exact:true}).press('Enter');
      for (const [field, value] of Object.entries(search.choice)) {
        if (search.kind === 'flights') {
          const choice = field === 'sort' ? 'Shortest flight' : 'Nonstop';
          await page.locator('#filter-'+field).press('Enter');
          await page.getByRole('menuitemradio', {name:choice, exact:true}).press('Enter');
          assert.equal(await page.locator('#filter-'+field).getAttribute('value'),value);
        } else {
          await page.locator('select[name=' + field + ']').selectOption(value);
        }
      }
      await Promise.all([
        page.waitForURL(url => matchesQuery(url, search.choice), {waitUntil:'commit'}),
        page.getByRole('button', {name:'Apply', exact:true}).press('Enter'),
      ]);

      const rows = page.getByRole('article');
      const row = search.title ? rows.filter({has: page.getByRole('heading', {name:search.title, exact:true})}) : rows.first();
      const title = await row.getByRole('heading').innerText();
      // The link's name starts with its visible label and adds what tells it apart ('View room: <room> at Harbour House, USD …').
      const result = row.getByRole('link', {name:new RegExp('^' + search.action + ': ' + (search.title ? '.+ at ' + search.title + ', ' : '.+, ') + 'USD \\d')});
      await result.waitFor();
      const href = await result.getAttribute('href');
      await result.press('Enter');
      await page.getByRole('heading', {name:search.detail, exact:true}).waitFor();
      await page.evaluate(() => history.back());
      await page.waitForURL(url => matchesQuery(url, {...search.dates, ...search.choice}), {waitUntil:'commit'});

      await page.waitForFunction(target => document.activeElement?.getAttribute('href') === target, href);
      assert.equal(await row.getByRole('heading').innerText(),title);
      assert.ok(await result.evaluate(el => el === document.activeElement));
      assert.equal(await page.locator('select[name=guests]').inputValue(), search.dates.guests);
      assert.equal(await page.locator('input[type=date][name=startDate]').inputValue(), search.dates.startDate);
      assert.ok(await result.evaluate(el => {
        const bounds = el.getBoundingClientRect();
        return getComputedStyle(el).outlineStyle === 'solid' && bounds.top >= 0 && bounds.bottom <= innerHeight;
      }), 'Expected keyboard focus and its outline in the viewport.');

      const folder = out.dir('focus-after-filter', String(width));
      await page.screenshot({path:out.file(folder,search.kind+'-keyboard-back.png'),animations:'disabled'});
      console.log(`PASS ${width}px ${search.kind}: keyboard Apply, Enter and Back retained search values and visible result focus.`);
    }

    await context.close();
  }
} finally {
  await browser.close();
}

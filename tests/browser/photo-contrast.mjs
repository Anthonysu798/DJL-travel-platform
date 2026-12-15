// Supplemental review for photo-backed text that axe marks incomplete. Run
// against a discovery-enabled local mock stack. No credentials or real data.
//   node tests/browser/photo-contrast.mjs [--full]
// Compares the computed text color to the actual pixels behind its glyphs.
// Use a blank page to measure the two in-memory captures. A stable, opaque
// background and visible sample pixels are required, including inside rails.
import assert from 'node:assert/strict';
import { writeFileSync } from 'node:fs';
import { launchChromium } from './lib/browser.mjs';
import { output } from './lib/output.mjs';
import { apiOrigin, webOrigin } from './lib/origins.mjs';
import { carQuery, rentalWindow } from './lib/cars.mjs';
import { relativeSearches } from './lib/dates.mjs';

const origin = webOrigin();
const profile = await fetch(apiOrigin() + '/v1/capabilities', {
  headers: { 'X-DJL-Require-Profile': 'mock' }, redirect: 'error',
});
assert(profile.ok && (await profile.json()).profile === 'mock', 'Local mock API required');
const full = process.argv.includes('--full');
const widths = full ? [320, 375, 390, 768, 1024, 1440] : [390, 1440];
const languages = full ? ['en', 'fr', 'es', 'zh-Hans', 'zh-Hant'] : ['en'];
const { hotelQuery, flightQuery } = relativeSearches();
const car = carQuery({ pickup: 'YYZ', ...rentalWindow(), driverAge: '25_69' });
const hero = ['.journey-scene', 'h1, p'];
const caption = ['.gallery-place', 'strong, small'];
const auth = ['.auth-visual', 'figcaption span, figcaption strong'];
const routes = [
  ['stays', '/hotels', ...hero],
  ['stay-list', '/hotels?destination=Belize%20City&' + hotelQuery, ...hero],
  ['flights', '/flights', ...hero],
  ['flight-list', '/flights?' + flightQuery, ...hero],
  ['cars', '/cars', ...hero],
  ['car-list', '/cars?' + car, ...hero],
  ['hotel', '/hotels/hotel-refund?' + hotelQuery, ...caption],
  ['car', '/cars/car-refundable?' + car, ...caption],
  ['login', '/account', ...auth],
  ['create', '/account?mode=create', ...auth],
  ['home', '/', '.flights-intro', 'h2, p'],
];
const out = output(), folder = out.dir('photo-contrast'), results = [];

async function measure(page, reader, panel, selector) {
  // Centre the current panel so fixed headers and the price bar do not
  // impersonate the photo underneath it in a full-page screenshot.
  await panel.evaluate(el => el.scrollIntoView({ block: 'center', inline: 'center', behavior: 'instant' }));
  await panel.evaluate(async el => {
    await Promise.all([...el.querySelectorAll('img')].map(image => image.decode()));
    await document.fonts.ready;
    await new Promise(done => requestAnimationFrame(() => requestAnimationFrame(done)));
  });
  const items = await panel.evaluate((el, selector) => {
    const box = el.getBoundingClientRect();
    const desk = el.matches('.journey-scene') ? el.nextElementSibling?.getBoundingClientRect() : null;
    const canvas = document.createElement('canvas').getContext('2d', { willReadFrequently: true });
    return Array.from(el.querySelectorAll(selector)).filter(text => text.checkVisibility({
      checkOpacity: true, checkVisibilityCSS: true,
    })).map(text => {
      const style = getComputedStyle(text);
      const size = parseFloat(style.fontSize), weight = parseInt(style.fontWeight);
      canvas.clearRect(0, 0, 1, 1);
      canvas.fillStyle = style.webkitTextFillColor || style.color;
      canvas.fillRect(0, 0, 1, 1);
      const color = [...canvas.getImageData(0, 0, 1, 1).data];
      const range = document.createRange();
      range.selectNodeContents(text);
      const rects = [...range.getClientRects()].map(r => [r.left, r.top, r.right, r.bottom]);
      const clipped = rects.some(([l, t, r, b]) =>
        l < Math.max(box.left, 0) - 1 || t < Math.max(box.top, 0) - 1 ||
        r > Math.min(box.right, innerWidth) + 1 || b > Math.min(box.bottom, innerHeight, desk?.top ?? Infinity) + 1);
      return { tag: text.tagName, color, rects, clipped, threshold: size >= 24 || (weight >= 700 && size >= 56/3) ? 3 : 4.5 };
    });
  }, selector);
  assert.equal(items.length, 2, 'Expected a visible title and caption');
  const capture = async style => (await page.screenshot({ style, animations: 'disabled', scale: 'css', caret: 'hide' })).toString('base64');
  const normal = await capture('');
  const backing = await capture('* { -webkit-text-fill-color: transparent !important; text-shadow: none !important; }');
  return reader.evaluate(async ({ normal, backing, items }) => {
    async function pixels(data) {
      const image = await createImageBitmap(new Blob([Uint8Array.from(atob(data), x => x.charCodeAt(0))]));
      const canvas = new OffscreenCanvas(image.width, image.height);
      const ctx = canvas.getContext('2d');
      ctx.drawImage(image, 0, 0);
      image.close();
      return ctx.getImageData(0, 0, canvas.width, canvas.height);
    }
    const [before, behind] = await Promise.all([pixels(normal), pixels(backing)]);
    const channel = Array.from({ length: 256 }, (_, c) => c <= 10 ? c/3294.6 : ((c/255 + .055)/1.055)**2.4);
    const y = (r,g,b) => .2126*channel[r] + .7152*channel[g] + .0722*channel[b];
    const a = before.data, b = behind.data;
    return items.map(({ tag, rects, color, clipped, threshold }) => {
      let samples = 0, low = 0, min = Infinity;
      const alpha = color[3]/255;
      for (const [left,top,right,bottom] of rects)
        for (let row = Math.max(0, Math.floor(top)); row < Math.min(behind.height, bottom); ++row)
          for (let col = Math.max(0, Math.floor(left)); col < Math.min(behind.width, right); ++col) {
            const i = 4 * (row*behind.width + col);
            // Only compare pixels painted by the text, using the CSS color
            // before antialiasing. A small threshold ignores rounding noise.
            if (Math.max(...[0,1,2].map(k => Math.abs(a[i+k]-b[i+k]))) < 7) continue;
            const blend = k => Math.round(alpha*color[k] + (1-alpha)*b[i+k]);
            const fg = y(blend(0),blend(1),blend(2)), bg = y(b[i],b[i+1],b[i+2]);
            const ratio = (Math.max(bg,fg) + .05)/(Math.min(bg,fg) + .05);
            min = Math.min(min,ratio);
            samples++;
            if (ratio < threshold) low++;
          }
      return { tag, clipped, samples, low, minimum: samples ? +min.toFixed(3) : null, threshold,
        pass: !clipped && samples > 0 && low === 0 };
    });
  }, { normal, backing, items });
}

const browser = await launchChromium();
try {
  const reader = await browser.newPage();
  for (const language of languages) {
    const context = await browser.newContext({ reducedMotion: 'reduce', locale: 'en-CA', timezoneId: 'America/Toronto' });
    await context.addCookies([{ name: 'djl_language', value: language, url: origin }]);
    await context.route('**/*', route => new URL(route.request().url()).origin === origin ? route.continue() : route.abort());
    const page = await context.newPage();
    for (const width of widths) {
      await page.setViewportSize({ width, height: width < 350 ? 568 : width < 390 ? 667 : width < 768 ? 844 : 900 });
      for (const [route, path, panel, text] of routes) {
        await page.goto(origin + path, { waitUntil: 'load' });
        await page.locator('html[lang="' + language + '"]').waitFor();
        const review = async (name, locator, targets) => {
          const measurements = await measure(page, reader, locator, targets);
          results.push(...measurements.map(m => ({ route: name, language, width, ...m })));
        };
        await review(route, page.locator(panel), text);
        if (route === 'home' && language === 'en' && [390,1440].includes(width)) {
          const cards = page.locator('.discovery-strip article');
          assert(await cards.count() > 0, 'Enable local discovery for this pass');
          for (let i=0; i<await cards.count(); ++i) await review('destination-' + i, cards.nth(i), 'strong, small');
        }
      }
      console.log('Inspected', language, width, 'px');
    }
    await context.close();
  }
} finally {
  await browser.close();
  writeFileSync(out.file(folder, 'measurements.json'), JSON.stringify(results, null, 2) + '\n', { mode: 0o600 });
}
const flagged = results.filter(row => !row.pass);
for (const row of flagged.slice(0, 20)) console.log('REVIEW', row.route, row.language, row.width, row.tag, row.minimum, row.clipped ? 'clipped' : '');
console.log('Photo text:', results.length, 'measurements,', flagged.length, 'need review.');
if (flagged.length) process.exitCode = 1;

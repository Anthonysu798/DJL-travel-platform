// Run against the local traveler app in either supplier mode. Support is a
// scrollable public page and does not require an inventory or a login.
import assert from 'node:assert/strict';
import { launchChromium } from './lib/browser.mjs';
import { webOrigin } from './lib/origins.mjs';

// Route-specific styles must not recolor the shared traveler header.
const headerPalette = bar => bar.evaluate(header => {
  const register = header.querySelector('.nav-frame .nav-register');
  return {
    wordmark: getComputedStyle(header.querySelector('.nav-brand')).color,
    button: getComputedStyle(register).backgroundColor,
    arrow: getComputedStyle(register.querySelector('svg')).color,
  };
});

const browser = await launchChromium();
try {
  for (const locale of ['en', 'es', 'fr', 'zh-CN', 'zh-TW']) {
    const page = await browser.newPage({ locale, reducedMotion: 'reduce', viewport: { width: 1350, height: 550 } });
    page.setDefaultTimeout(8000);
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    await page.goto(webOrigin() + '/support');
    const bar = page.locator('header.topbar');
    const palette = await headerPalette(bar);
    const toggle = bar.locator('.nav-toggle');
    const sheet = page.getByRole('dialog');
    const original = await page.locator('#main').evaluate(el => el.offsetTop);
    await page.mouse.wheel(0, 350);
    await page.locator('header[data-scrolled]').waitFor();
    assert.equal(await page.locator('#main').evaluate(el => el.offsetTop), original);

    for (const width of [1600, 1320, 1221, 1180, 1051, 768, 390, 320]) {
      await page.setViewportSize({ width, height: 550 });
      const gaps = await bar.evaluate(header => {
        const groups = [...header.querySelectorAll('.nav-home,.nav-links,.nav-actions')]
          .map(item => item.getBoundingClientRect()).filter(rect => rect.width > 0);
        return groups.map((group, i) => group.left - (i ? groups[i-1].right : 0))
          .concat(innerWidth - groups.at(-1).right);
      });
      assert(gaps.every(gap => gap > 0), locale + ' navigation collides at ' + width);
    }
    await toggle.focus();
    await page.keyboard.press('Enter');
    await sheet.waitFor();
    assert(await sheet.evaluate(el => el.contains(document.activeElement)));
    await page.keyboard.press('Escape');
    await sheet.waitFor({ state: 'detached' });
    await page.locator('.nav-toggle:focus').waitFor();
    await toggle.click();
    await sheet.locator('a[href="/trips"]').click();
    await page.waitForURL('**/trips');
    await sheet.waitFor({ state: 'detached' });
    await toggle.click();
    await sheet.locator('a[href="/trips"][aria-current="page"]').waitFor();
    await page.setViewportSize({ width: 1440, height: 900 });
    await sheet.waitFor({ state: 'detached' });
    await bar.locator('.nav-links a[href="/trips"][aria-current="page"]').waitFor();
    assert.deepEqual(await headerPalette(bar), palette, locale + ' My trips changed the header palette');
    assert.deepEqual(errors, []);
    console.log('PASS', locale);
    await page.close();
  }
} finally {
  await browser.close();
}

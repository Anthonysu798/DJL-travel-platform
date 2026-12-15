import assert from 'node:assert/strict';
import { launchChromium } from '../browser/lib/browser.mjs';
import { output } from '../browser/lib/output.mjs';

const port = Number(process.env.DJL_REVIEW_WEB_PORT);
assert.ok(Number.isInteger(port) && port > 1024 && port < 65_536);
const out = output();
const browser = await launchChromium();
try {
  for (const [width, surface] of [[1440, 'desktop_web'], [390, 'mobile_web']]) {
    const page = await browser.newPage({ viewport: { width, height: 850 }, reducedMotion: 'reduce' });
    await page.goto('http://127.0.0.1:' + port);
    const toggle = page.getByRole('button', { name: 'Toggle navigation' });
    if (await toggle.isVisible()) {
      await toggle.click();
      await page.getByRole('dialog', { name: 'Main navigation' }).waitFor();
    }
    await page.getByRole('navigation', { name: 'Main navigation' }).getByRole('link', { name: 'Hotels', exact: true }).click();
    const status = page.getByRole('status').filter({ hasText: 'Loading travel options' });
    await status.waitFor({ timeout: 20_000 });
    const box = await status.boundingBox();
    assert.ok(box && box.y >= 0 && box.y + box.height <= page.viewportSize().height,
      width + 'px: loading message should appear in the viewport before the empty filter placeholder');
    await page.screenshot({ path: out.file(out.dir(surface, 'CU11'), 'delayed-hotel-loading-' + width + '.png') });
    await page.getByRole('heading', { name: /\d+ stays/ }).waitFor({ timeout: 20_000 });
    console.log('PASS ' + width + 'px: accessible loading status and then visible hotel results after provider delay.');
    await page.close();
  }
} finally {
  await browser.close();
}

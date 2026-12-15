import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { launchChromium } from './lib/browser.mjs';
import { webOrigin } from './lib/origins.mjs';
import { output } from './lib/output.mjs';

const read = async path => JSON.parse(await readFile(new URL('../../packages/i18n/'+path,import.meta.url),'utf8'));
const topics = await read('booking-help.json');
const helpLayoutIssues = [];

// No connection is needed to read an answer once the page has loaded.
// Opening a topic must never send a purchase, cancellation or support request.
async function offlineHelp(page, locale) {
  const messages = locale === 'en' ? {} : await read('messages/'+locale+'.json');
  const copy = key => messages[key] ?? key;
  const viewport = page.viewportSize();
  const main = page.getByRole('main');
  assert.equal(await main.locator('details').count(), 6);
  assert.equal(await main.locator('input, form, a[href^="tel:"], a[href^="mailto:"]').count(), 0);
  const writes = [];
  const observe = request => {
    if (!['GET', 'HEAD'].includes(request.method())) writes.push(request.method());
  };
  page.on('request', observe);
  await page.setViewportSize({width:320, height:568});
  const scale = await page.addStyleTag({content:'html {font-size:200%}'});
  await page.context().setOffline(true);
  try {
    assert.equal(await page.evaluate(()=>navigator.onLine),false);
    for (const [key, topic] of Object.entries(topics)) {
      const details = main.locator('#help-'+key);
      const summary = details.locator('summary');
      assert.equal((await summary.textContent()).trim(), copy(topic.title));
      const bounds = await summary.boundingBox();
      assert.ok(bounds && bounds.height>=44 && bounds.x >=0 && bounds.x+bounds.width<=321,locale+' '+key+' tap area');
      await summary.press('Enter');
      const answer = details.locator('p');
      await answer.waitFor();
      assert.equal((await answer.textContent()).trim(),copy(topic.body));
      await page.evaluate(()=>new Promise(done=>requestAnimationFrame(()=>requestAnimationFrame(()=>done()))));
      const overflow = await details.evaluate(node=>Math.max(node.scrollWidth - node.clientWidth, document.documentElement.scrollWidth-innerWidth));
      if (key==='cancellation' || overflow>1) {
        const out=output();
        await details.evaluate(node=>node.scrollIntoView({block:'start',behavior:'instant'}));
        await page.screenshot({path:out.file(out.dir('mobile_web','offline-help'),locale+'-'+key+'.png'),animations:'disabled'});
      }
      if (overflow>1) helpLayoutIssues.push({locale,key,overflow});
      await summary.press('Space');
      assert.equal(await answer.isVisible(),false);
    }
    assert.deepEqual(writes,[]);
    assert.equal(await main.locator('a[href="/trips"]').count(), 1);
    console.log('Checked offline help',locale,'six keyboard-accessible answers at 320px and 200% text');
  } finally {
    await page.context().setOffline(false);
    page.off('request',observe);
    await scale.evaluate(node=>node.remove());
    await page.setViewportSize(viewport);
  }
}

const browser = await launchChromium();
try {
  const page = await browser.newPage({ locale: 'en', reducedMotion: 'reduce', viewport: { width: 1214, height: 720 } });
  const url = webOrigin() + '/support?from=trips#main';
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  await page.goto(url);
  const picker = page.locator('.nav-frame .language-picker:enabled');
  const menu = page.getByRole('menu');
  const options = menu.getByRole('menuitemradio');
  const selected = menu.locator('[role="menuitemradio"][aria-checked="true"]');
  await picker.press('ArrowDown');
  await menu.locator('[role=menuitemradio]:first-child:focus').waitFor();
  assert.equal(await options.count(), 5);
  assert.equal(await selected.innerText(), 'English');
  await page.keyboard.press('End');
  await menu.locator('[role=menuitemradio]:last-child:focus').waitFor();
  await page.keyboard.press('Escape');
  await menu.waitFor({ state: 'detached' });
  await page.locator('.language-picker:focus').waitFor();

  for (const [locale, name] of [['fr','Français'], ['zh-Hans','简体中文'], ['zh-Hant','繁體中文'], ['es','Español'], ['en','English']]) {
    await picker.click();
    await Promise.all([
      page.waitForEvent('framenavigated', frame => frame === page.mainFrame()),
      menu.locator('span[lang="' + locale + '"]').click(),
    ]);
    await page.waitForLoadState('load');
    await page.locator('html[lang="' + locale + '"]').waitFor();
    assert.equal(page.url(), url);
    assert.equal((await page.context().cookies()).find(c => c.name === 'djl_language')?.value, locale);
    await picker.click();
    assert.equal(await selected.innerText(), name);
    // Radix installs outside-pointer dismissal after mounting the menu.
    // Wait for keyboard focus, then move the pointer off the trigger before
    // the single outside click. A second click could hide a broken dismissal.
    await page.locator('[role=menu]:focus-within').waitFor();
    await page.mouse.move(2, 2, { steps: 4 });
    await page.mouse.click(2, 2);
    await menu.waitFor({ state: 'detached' });
    await offlineHelp(page,locale);
    console.log('PASS', locale);
  }

  await page.setViewportSize({ width: 320, height: 480 });
  await page.locator('.nav-toggle').click();
  const sheet = page.getByRole('dialog');
  await sheet.locator('.language-picker').click();
  await menu.waitFor();
  const bounds = await menu.boundingBox();
  assert(bounds.x >= 0 && bounds.x + bounds.width <= 320 && bounds.y + bounds.height <= 480);
  await page.keyboard.press('Escape');
  await menu.waitFor({ state: 'detached' });
  await sheet.locator('.language-picker:focus').waitFor();
  assert.deepEqual(errors, []);
  assert.deepEqual(helpLayoutIssues, [],'Offline help clipping: '+JSON.stringify(helpLayoutIssues));
  console.log('PASS all six offline topics in each of five languages');
  console.log('PASS nested mobile menu');
} finally {
  await browser.close();
}

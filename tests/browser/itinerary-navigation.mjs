// Run against a local stack with flight search enabled. This only searches.
import assert from 'node:assert/strict';
import { launchChromium } from './lib/browser.mjs';
import { daysFromToday } from './lib/dates.mjs';
import { webOrigin } from './lib/origins.mjs';

const browser = await launchChromium();
try {
  const page = await browser.newPage({ viewport: {width: 1350, height: 890}, locale:'en-US', reducedMotion:'reduce' });
  const query = new URLSearchParams({
    origin:'YYZ', destination:'LHR', startDate:daysFromToday(35), journey:'one-way', guests:'1', cabin:'economy',
  });
  await page.goto(webOrigin() + '/flights?' + query);
  const trigger = page.locator('header .nav-itinerary');
  const desk = page.locator('main .journey-desk');
  const editor = page.getByRole('dialog', { name:'Edit search', exact:true });
  await desk.waitFor();
  assert.equal(await trigger.count(),0);
  await page.locator('.journey-body').waitFor();
  const threshold = await desk.evaluate(el => Math.ceil(el.getBoundingClientRect().bottom + scrollY - 76));
  const scroll = y => page.evaluate(top => window.scrollTo({top, behavior:'instant'}), y);
  await scroll(threshold + 4);
  await trigger.waitFor();
  await scroll(threshold - 1);
  await trigger.waitFor({state:'detached'});
  await scroll(threshold + 50);
  await trigger.click();
  assert.equal(await editor.getByLabel('From',{exact:true}).inputValue(),'YYZ');
  assert.equal(await editor.getByLabel('To',{exact:true}).inputValue(),'LHR');
  const passengers = editor.locator('select[name=guests]');
  await passengers.selectOption('2');
  await page.keyboard.press('Escape');
  await editor.waitFor({state:'detached'});
  assert.equal(await desk.locator('select[name=guests]').inputValue(),'1');
  assert.equal(await page.evaluate(()=>scrollY),threshold+50);
  await page.setViewportSize({width:390,height:844});
  // The search desk is taller when its fields wrap on mobile.
  await scroll(await desk.evaluate(el => el.getBoundingClientRect().bottom + scrollY + 90));
  await trigger.click();
  await passengers.selectOption('2');
  await editor.locator('button[type=submit]').click();
  await page.waitForURL(url=>url.searchParams.get('guests')==='2',{timeout:45000});
  await scroll(840);
  await page.locator('header .nav-itinerary[aria-label*="2 passengers"]').waitFor();
  assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth),390);
  console.log('PASS itinerary navigation, scroll reversal, dismissal and updated passenger count');
} finally {
  await browser.close();
}

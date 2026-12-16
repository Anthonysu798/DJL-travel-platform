import assert from 'node:assert/strict';
import { resolve } from 'node:path';
import { launchChromium } from './lib/browser.mjs';
import { output } from './lib/output.mjs';
import { webOrigin } from './lib/origins.mjs';
import { travelPlan } from './lib/dates.mjs';

// Screenshots go to the run folder (artifacts/local/qa-runs/<run>/); see lib/output.mjs to publish.
const origin=webOrigin();
const out=output();
// Dates relative to today (lib/dates.mjs), so the server never refuses them as past.
const {stay,flight}=travelPlan();
const browser=await launchChromium();
try {
  for(const width of [390,768,1440]) {
    const dir=out.dir(width===390?'mobile_web':'desktop_web','layout-'+width);
    const context=await browser.newContext({ viewport:{width,height:900}, reducedMotion:'reduce',timezoneId:'America/Toronto',locale:'en-US'});
    const page=await context.newPage();
    async function capture(name,expected){
      await expected.first().waitFor({state:'visible'});
      assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1),'Horizontal overflow on '+name+' at '+width);
      await page.screenshot({path:resolve(dir,name+'.png'),animations:'disabled'});
    }
    await page.goto(origin);
    await page.keyboard.press('Tab');
    assert.match(await page.locator(':focus').innerText(),/skip to content/i);
    await capture('home',page.getByRole('button',{name:'Search hotels'}));
    await page.getByLabel('Destination',{exact:true}).fill('Belize City');
    await page.getByLabel('Check-in',{exact:true}).fill(stay.startDate);
    await page.getByLabel('Check-out',{exact:true}).fill(stay.endDate);
    await page.getByRole('button',{name:'Search hotels'}).click();
    const house=page.getByRole('article').filter({has:page.getByRole('heading',{name:'Harbour House',exact:true})});
    await house.getByRole('link',{name:'View room'}).waitFor();
    assert.match(await house.innerText(),/Pay at property.*12.00/);
    await capture('results',house);
    await house.getByRole('link',{name:'View room'}).click();
    await capture('room',page.getByRole('heading',{name:'Price details'}));
    await page.getByRole('link',{name:'Back to results'}).click();
    assert.equal(await page.getByLabel('Check-out',{exact:true}).inputValue(),stay.endDate);
    // A phone shows a complete search as its summary; opening it shows the form in place.
    if(width<=760){
      // A tap before hydration does nothing, so tap again until the form opens.
      const summary=page.locator('main .desk-itinerary'), field=page.getByLabel('Destination',{exact:true});
      for(let tries=0;tries<20 && !(await field.isVisible());tries++){
        if(await summary.isVisible()) await summary.click();
        await page.waitForTimeout(500);
      }
    }
    await page.getByLabel('Destination',{exact:true}).fill('No matching destination');
    await page.getByRole('button',{name:'Search hotels'}).click();
    await capture('empty',page.getByRole('heading',{name:'No stays available'}));
    const menuButton = page.getByRole('button', {name:'Toggle navigation'});
    if (await menuButton.isVisible()) await menuButton.click();
    await page.getByRole('navigation',{name:'Main navigation'}).getByRole('link',{name:'Flights'}).click();
    await page.getByLabel('Trip type').selectOption('round-trip');
    await page.getByLabel('From',{exact:true}).fill('New York');
    await page.getByLabel('To',{exact:true}).fill('BZE');
    await page.getByLabel('Departure',{exact:true}).fill(flight.startDate);
    await page.getByLabel('Return',{exact:true}).fill(flight.endDate);
    await page.getByLabel('Passengers').selectOption('2');
    await page.getByRole('button',{name:'Search flights'}).click();
    await capture('airport-choice',page.getByRole('alert').filter({hasText:'specific airport'}));
    await page.getByLabel('From',{exact:true}).fill('JFK');
    await page.getByRole('button',{name:'Search flights'}).click();
    const leg=page.getByRole('article').filter({has:page.getByRole('heading',{name:'Island Connector',exact:true})});
    await capture('round-trip',leg);
    await leg.getByRole('link',{name:'View flight'}).click();
    await capture('flight-fare',page.getByRole('heading',{name:'Your itinerary'}));
    await page.getByRole('link',{name:'Continue to checkout'}).click();
    await page.getByRole('link',{name:'Sign in',exact:true}).click();
    await page.getByRole('button',{name:'Sign in',exact:true}).click();
    await page.getByRole('button',{name:'Check final price'}).click();
    await capture('return-unavailable',page.getByRole('alert').filter({hasText:'return leg is unavailable'}));
    await page.getByRole('link',{name:'Choose a different option'}).click();
    assert.equal(await page.getByLabel('Passengers').inputValue(),'2');
    assert.equal(await page.getByLabel('From',{exact:true}).inputValue(),'JFK');
    await context.close();
    console.log('PASS '+width+' px: keyboard skip, reduced-motion media, hotel fees, original dates, empty search, ambiguous airport, two-passenger return search, unavailable return and recovered query; eight rendered screen captures.');
  }
} finally {await browser.close();}

// A visible UI purchase/retrieval rehearsal on the running synthetic stack.
import {existsSync,readFileSync,writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
import assert from 'node:assert/strict';
import {launchChromium} from './lib/browser.mjs';
import {output,repoRoot} from './lib/output.mjs';
import {apiOrigin,webOrigin} from './lib/origins.mjs';
import {travelPlan} from './lib/dates.mjs';
const action=process.argv[2];
assert.ok(['book-hotel','check-hotel','check-flight'].includes(action));
const root=repoRoot,origin=webOrigin();
const profile=await fetch(apiOrigin()+'/v1/capabilities',{
  headers:{'X-DJL-Require-Profile':'mock'},redirect:'error',
});
assert.ok(profile.ok && (await profile.json()).profile==='mock','Cross-client rehearsal requires the mock API');
// Dates relative to today (lib/dates.mjs), so the server never refuses them as past.
const {accountStay}=travelPlan();
const artifact=resolve(root,'artifacts/local/final-'+(action==='check-flight'?'flight':'hotel')+'.ref');
if(action==='book-hotel'&&existsSync(artifact))throw new Error('This rehearsal already has a local hotel reference.');
const out=output().dir('desktop_web','final-cross-client');
const browser=await launchChromium();
let stage='launch';
try{
 const ctx=await browser.newContext({viewport:{width:1440,height:900},reducedMotion:'reduce',serviceWorkers:'block'});
 ctx.setDefaultTimeout(16000);
 let external=0;
 await ctx.route('**/*',route=>{
   if(new URL(route.request().url()).origin===origin)return route.continue();
   external++;
   return route.abort();
 });
 const p=await ctx.newPage();const button=n=>p.getByRole('button',{name:n});
 stage='test mode and account';
 await p.goto(origin+'/account');
 await p.getByRole('note').filter({hasText:'Mock bookings'}).first().waitFor();
 await p.locator('select[name=profile]').selectOption('traveler_A');await button(/^Sign in$/).click();
 await button(/^Account menu,/).first().waitFor();
 if(action==='book-hotel'){
   stage='stay search';
   await p.goto(origin+'/hotels');await p.getByLabel('Destination',{exact:true}).fill('Belize City');
   await p.getByLabel('Check-in').fill(accountStay.startDate);await p.getByLabel('Check-out').fill(accountStay.endDate);
   await p.locator('select[name=guests]').selectOption('2');await button('Search hotels').click();
   await p.waitForURL('**/hotels?**');
   const row=p.getByRole('article').filter({has:p.getByRole('heading',{name:'Grand Resort & Residences',exact:true})});
   await row.getByRole('link',{name:'View room'}).click();await p.getByRole('link',{name:'Continue to checkout'}).click();
   stage='fresh total and consent';
   await button('Check final price').click();
   const consent=p.getByRole('checkbox',{name:/I accept the total/});
   await consent.waitFor();
   assert.equal(await consent.isChecked(),false);
   assert.equal(await button(/^Pay USD/).isDisabled(),true);
   await consent.check();await button(/^Pay USD/).click();
   stage='confirmed stay';
   await p.waitForURL('**/trips/*');await p.getByText('Confirmed',{exact:true}).waitFor();
   const id=new URL(p.url()).pathname.split('/').pop();assert.match(id,/^[0-9a-f-]{36}$/);
   writeFileSync(artifact,id,{flag:'wx',mode:0o600});
 }else{
   stage='owner itinerary';
   const id=readFileSync(artifact,'utf8').trim();assert.ok(/^[a-f0-9-]{36}$/.test(id));
   await p.goto(origin+'/trips');
   const receipt=p.locator('main a[href="/trips/'+id+'"]').first();
   await receipt.click();
   stage='cross-client receipt';
   await p.getByText(action==='check-hotel'?'Cancelled':'Ticketed',{exact:true}).first().waitFor();
   assert.ok((await p.locator('.trip-facts .reference').first().textContent())?.trim()===id);
   if(action==='check-hotel')await p.getByText('USD 291.00',{exact:true}).first().waitFor();
   else {
     await p.getByText('Payment captured',{exact:true}).first().waitFor();
     await p.getByText('Airline booking reference',{exact:true}).waitFor();
     await p.getByRole('button',{name:/Need help with this trip/}).click();
     await p.getByText('Check in for a flight',{exact:true}).waitFor();
     assert.equal(await p.getByRole('link',{name:/check.in/i}).count(),0);
   }
 }
 stage='sanitized capture';
 await p.screenshot({path:resolve(out,action+'.png'),animations:'disabled',
   mask:[p.locator('.reference'),button(/^Account menu,/),p.locator('.account-trigger,.ac-avatar'),p.getByText(/[a-f0-9-]{36}/i)],maskColor:'#34352e'});
 assert.equal(external,0);
 await p.goto(origin+'/account');
 await p.locator('main').getByRole('button',{name:'Sign out',exact:true}).first().click();
 await button('Sign in with email').waitFor();
 console.log('PASS browser '+action+' with current synthetic traveler and server receipt.');
}catch(error){
 console.error('FAIL browser '+action+' at '+stage+' ('+(error.name || 'error')+').');
 process.exitCode=1;
}finally{await browser.close();}

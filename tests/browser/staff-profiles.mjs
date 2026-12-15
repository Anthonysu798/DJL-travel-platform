// Start isolated, visible Chromium contexts for Computer Use on the local fixture stack.
import {staffView} from './staff-view.mjs';
// Selectors come from the staff selector contract (PM decision 38; joined with PM decision 51f).
import * as ui from './lib/staff-selectors.mjs';
import {chromium} from 'playwright-core';
import {existsSync,readFileSync,unlinkSync} from 'node:fs';
import {resolve} from 'node:path';
import {mockConfig} from '../../services/api/src/config.mjs';
import {openDatabase} from '../../services/api/src/db.mjs';
import {recoveryCodeFor} from '../../services/api/src/security/passkeys.mjs';
const config=mockConfig(),db=openDatabase(config.databaseUrl),origin=process.env.DJL_STAFF_ORIGIN;
if(!/^http:\/\/localhost:\d+$/.test(origin||''))throw Error('Expected the isolated staff origin.');
const aliases=process.argv.slice(2);
const supported=new Set(['support','support_peer','support_other','finance','risk_analyst','manager','admin_A','admin_B','auditor','invitee']);
if(!aliases.length || aliases.some(k=>!supported.has(k)))throw Error('Specify supported synthetic fixture aliases.');
const existing=await db.query('SELECT alias FROM sec_passkeys WHERE alias=ANY($1::text[])',[aliases]);
if(existing.rowCount){
  const start=process.env.DJL_REVIEW_ENROLLMENT_WINDOW;
  if(!start)throw Error('A requested alias is already enrolled; preserve its existing authenticator.');
  const windows=start.split(',');
  if(windows.length>3)throw Error('Unexpected number of QA enrollment windows');
  const approved=await db.query(`SELECT actor FROM sec_audit WHERE action='passkey_enroll' AND outcome='allow' AND actor=ANY($1::text[])
    GROUP BY actor HAVING count(*)=cardinality($2::timestamptz[]) AND bool_and(EXISTS(SELECT 1 FROM unnest($2::timestamptz[]) w WHERE recorded_at>=w AND recorded_at<w+interval '1 minute'))`,[aliases,windows]);
  if(!existing.rows.every(row=>approved.rows.some(ok=>ok.actor===row.alias)))throw Error('Refusing to recover a credential outside the named isolated QA run.');
}
const browser=await chromium.launch({headless:process.env.DJL_STAFF_VIEW==='1',executablePath:process.env.DJL_CHROME||['/Applications/Google Chrome.app/Contents/MacOS/Google Chrome','/usr/bin/google-chrome','/usr/bin/chromium'].find(existsSync)});
const profiles=new Map();
try {
  for(const alias of aliases){
    const {rows:[person]}=await db.query('SELECT * FROM sec_people WHERE alias=$1',[alias]);
    if(!person?.active||person.role==='unassigned')continue;
    const ctx=await browser.newContext({viewport:{width:1240,height:820},reducedMotion:'reduce'});
    const page=await ctx.newPage(),cdp=await ctx.newCDPSession(page);
    await cdp.send('WebAuthn.enable');
    await cdp.send('WebAuthn.addVirtualAuthenticator',{options:{protocol:'ctap2',transport:'internal',hasResidentKey:true,hasUserVerification:true,isUserVerified:true,automaticPresenceSimulation:true}});
    await page.goto(origin+'/staff');
    await page.getByRole('button',{name:ui.buttons.registerOrRecover,exact:true}).click();
    await page.getByLabel(ui.labels.staffAlias).fill(alias);
    await page.getByLabel(ui.labels.recoveryCode).fill(recoveryCodeFor(person));
    await page.getByRole('button',{name:ui.buttons.registerPasskey,exact:true}).click();
    await page.getByText(ui.messages.passkeyRegistered).waitFor();
    await page.getByRole('button',{name:ui.buttons.signIn,exact:true}).click();
    await page.getByRole('button',{name:ui.buttons.signOut,exact:true}).waitFor();
    profiles.set(alias,page);console.log('Ready '+alias);
  }
  const bridge=process.env.DJL_STAFF_VIEW==='1'?staffView(profiles,origin):null;
  const focus=resolve('artifacts/local/staff-focus');
  console.log('Visible Chromium role profiles ready. Write a single prepared alias to artifacts/local/staff-focus to select a window.');
  const poll=setInterval(async()=>{
    if(!existsSync(focus))return;const alias=readFileSync(focus,'utf8').trim();unlinkSync(focus);
    if(profiles.has(alias))await profiles.get(alias).bringToFront().catch(()=>{});
  },400);
  await new Promise(done=>{process.once('SIGINT',done);process.once('SIGTERM',done);browser.once('disconnected',done)});
  clearInterval(poll);bridge?.close();
} finally {await browser.close();await db.end();}

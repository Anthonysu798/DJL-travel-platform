// Walk distinct test staff browser contexts with OS verification simulated by Chromium CTAP2.
// This is deliberately restricted to a separately launched disposable clean-check stack.
// Output: artifacts/local/qa-runs/<UTC>/staff_web/clean-stack by default (tests/browser/lib/output.mjs).
// The clean-check publishes a reviewed batch with DJL_QA_PUBLISH=1 and
// DJL_QA_OUTPUT=docs/qa/screenshots/staff_web/<batch>; a batch folder that already holds files is refused.
// Queues and records are also captured at 390 and 768 px, and the run fails on horizontal scroll.
import {refundRecovery} from './staff-refund-recovery.mjs';
import { resolve } from 'node:path';
import assert from 'node:assert/strict';
import { launchChromium } from './lib/browser.mjs';
import { captureWidths } from './lib/layout.mjs';
import { createOutput } from './lib/output.mjs';
import * as ui from './lib/staff-selectors.mjs';
import { mockConfig } from '../../services/api/src/config.mjs';
import { openDatabase } from '../../services/api/src/db.mjs';
import { recoveryCodeFor } from '../../services/api/src/security/passkeys.mjs';
const origin=process.env.DJL_STAFF_ORIGIN;
assert.ok(process.env.DJL_CLEAN_UI==='1' && /^http:\/\/localhost:\d+$/.test(origin) && origin!=='http://localhost:3001','Use the clean-check runner for this fixture.');
const config=mockConfig();assert.notEqual(new URL(config.databaseUrl).port,'55439');
const db=openDatabase(config.databaseUrl);
const base=createOutput();
const out=base.publishing?base.dir():base.dir('staff_web','clean-stack');
// Keep the back/forward cache on: the expired-session Back check depends on it.
const browser=await launchChromium({ignoreDefaultArgs:["--disable-back-forward-cache"]});
const yes=(p,label)=>p.getByRole('button',{name:label,exact:true});
const saved=async(p,state)=>{
  const refs=p.getByText(ui.referencePattern);
  // Hide reference fields during paint as well as masking matched text boxes.
  // A wrapping identifier can move while the screenshot disables transitions.
  const style=ui.paintHidden.cleanCheck;
  await p.screenshot({path:resolve(out,state+'.png'),animations:'disabled',style,mask:[refs],maskColor:'#34352e'});
};
// The same state at 390 and 768 px (<state>-390.png, <state>-768.png); fails on horizontal scroll.
const narrow=(p,state)=>captureWidths(p,{name:state,shoot:shot=>saved(p,shot)});
async function role(alias){
  const ctx=await browser.newContext({viewport:{width:1280,height:900},reducedMotion:'reduce'}),p=await ctx.newPage();
  p.setDefaultTimeout(15000);
  const cdp=await ctx.newCDPSession(p);
  await cdp.send('WebAuthn.enable');
  await cdp.send('WebAuthn.addVirtualAuthenticator',{options:{protocol:'ctap2',transport:'internal',hasResidentKey:true,hasUserVerification:true,isUserVerified:true,automaticPresenceSimulation:true}});
  const {rows:[person]}=await db.query('SELECT * FROM sec_people WHERE alias=$1',[alias]);
  await p.goto(origin+'/staff');
  await yes(p,ui.buttons.registerOrRecover).click();
  await p.getByLabel(ui.labels.staffAlias).fill(alias);
  await p.getByLabel(ui.labels.recoveryCode).fill(recoveryCodeFor(person));
  await yes(p,ui.buttons.registerPasskey).click();
  await p.getByText(ui.messages.passkeyRegistered).waitFor();
  await yes(p,ui.buttons.signIn).click();
  await yes(p,ui.buttons.signOut).waitFor();
  console.log('PASS browser registration and sign-in for '+alias);
  return p;
}
async function step(p){
  await yes(p,ui.buttons.verifyPasskey).click();await p.getByText(ui.messages.passkeyVerified,{exact:false}).waitFor();
}
async function submit(p,label){await p.locator(ui.hooks.form).getByRole('button',{name:label,exact:true}).click();}
try {
  const {rows:fixtures}=await db.query('SELECT name,booking_id FROM local_demo_fixtures');
  const ids=Object.fromEntries(fixtures.map(f=>[f.name,f.booking_id]));
  const support=await role('support');await saved(support,'workspace-support');await narrow(support,'workspace-support');
  await support.goto(origin+'/staff/cases');await support.getByRole('heading',{name:ui.headings.cases,exact:true}).waitFor();await saved(support,'cases');await narrow(support,'cases');
  await support.goto(origin+'/staff/cases/'+ids.assigned_contact);
  await step(support);await yes(support,ui.buttons.revealContact).click();await support.getByRole('checkbox').check();await submit(support,ui.buttons.revealContact);
  await yes(support,ui.buttons.maskContact).waitFor();
  await support.getByText(ui.messages.contactMasked,{exact:true}).waitFor({timeout:20000});
  await saved(support,'case-remasked');
  await yes(support,ui.buttons.requestRefund).click();
  await support.getByLabel(ui.labels.refundAmount).fill('11.00');await support.getByLabel(ui.labels.refundReason).fill('service_adjustment');
  await submit(support,ui.buttons.requestRefund);await support.getByText(ui.messages.refundRequested).waitFor();await saved(support,'refund-requested');await narrow(support,'refund-requested');
  const {rows:[request]}=await db.query('SELECT id FROM sec_refund_requests WHERE booking_id=$1 ORDER BY id LIMIT 1',[ids.assigned_contact]);
  await support.goto(origin+'/staff/refunds/'+request.id);await support.getByRole('heading',{name:ui.headings.unavailable}).waitFor();await saved(support,'refund-denied');
  // Visit two private documents, expire the session while the second is open,
  // then use browser Back without an explicit reload. No previous case may surface.
  await support.goto(origin+'/staff/cases/'+ids.assigned_contact);
  await support.getByRole('heading',{name:ui.headings.recordDetails}).waitFor();
  await support.goto(origin+'/staff/cases');
  await support.getByRole('heading',{name:ui.headings.cases,exact:true}).waitFor();
  await db.query("UPDATE sec_sessions SET last_seen=now()-interval '16 minutes' WHERE alias='support'");
  await support.goBack({waitUntil:'commit'}).catch(e=>{if(!String(e).includes('ERR_ABORTED'))throw e;});
  await support.getByRole('heading',{name:ui.headings.recordUnavailable}).waitFor();
  assert.equal(await support.getByRole('heading',{name:ui.headings.recordDetails}).count(),0);
  assert.equal(await support.locator(ui.hooks.staffUser).count(),0);
  await saved(support,'expired-history-denied');
  await support.goto(origin+'/staff');await support.getByLabel(ui.labels.staffAlias).fill('support');
  await yes(support,ui.buttons.signIn).click();await yes(support,ui.buttons.signOut).waitFor();
  console.log('PASS expired session, browser Back with BFCache enabled, no manual reload, previous staff case and role absent.');
  const finance=await role('finance');await finance.goto(origin+'/staff/refunds');await finance.getByRole('link',{name:ui.records.refundRequest,exact:true}).first().waitFor();await saved(finance,'refund-queue');await narrow(finance,'refund-queue');
  await finance.goto(origin+'/staff/refunds/'+request.id);await step(finance);
  await yes(finance,ui.buttons.reviewRefund).click();await finance.locator(ui.inForm(ui.hooks.decisionSelect)).selectOption('approve');await submit(finance,ui.buttons.reviewRefund);
  await finance.getByText(ui.messages.refundDecision).waitFor();
  for(let i=0;i<15;i++){
    await yes(finance,ui.buttons.refreshStatus).click();
    if(await finance.getByText(ui.statuses.settled,{exact:true}).count()) break;
    await new Promise(r=>setTimeout(r,350));
  }
  await finance.getByText(ui.statuses.settled,{exact:true}).first().waitFor();
  assert.equal((await db.query('SELECT amount_minor FROM mock_payment_refunds WHERE booking_id=$1',[ids.assigned_contact])).rows[0]?.amount_minor,1100);
  await saved(finance,'refund-settled');await narrow(finance,'refund-settled');
  await refundRecovery({db,support,finance,origin,step,saved});
  const manager=await role('manager');await manager.goto(origin+'/staff/risk/'+ids.risk_hold);await manager.getByRole('heading',{name:ui.headings.unavailable}).waitFor();await saved(manager,'risk-denied');
  const analyst=await role('risk_analyst');await analyst.goto(origin+'/staff/risk');await analyst.getByRole('link',{name:ui.records.bookingReview}).first().waitFor();await saved(analyst,'risk-queue');await narrow(analyst,'risk-queue');
  await analyst.goto(origin+'/staff/risk/'+ids.risk_hold);await step(analyst);await yes(analyst,ui.buttons.resolveHold).click();await analyst.locator(ui.inForm(ui.hooks.decisionSelect)).selectOption('release');await analyst.getByLabel(ui.labels.decisionReason).fill('reviewed');await submit(analyst,ui.buttons.resolveHold);
  await analyst.getByText(ui.messages.riskDecision).waitFor();await saved(analyst,'risk-released');
  await support.goto(origin+'/staff/cases/'+ids.assigned_contact);await yes(support,ui.buttons.addCaseNote).click();await support.getByLabel(ui.labels.caseNote,{exact:true}).fill('Synthetic follow-up.');
  await manager.goto(origin+'/staff/cases/'+ids.assigned_contact);await yes(manager,ui.buttons.reassignCase).click();await manager.getByLabel(ui.labels.teamMemberAlias).fill('support_peer');await submit(manager,ui.buttons.reassignCase);await manager.getByText(ui.messages.caseReassigned).waitFor();
  await submit(support,ui.buttons.addCaseNote);await support.getByRole('heading',{name:ui.headings.unavailable}).waitFor();await saved(support,'assignment-denied');
  const adminA=await role('admin_A'),adminB=await role('admin_B');
  await adminA.goto(origin+'/staff/access');await adminA.getByRole('heading',{name:ui.headings.inviteStaff}).waitFor();await saved(adminA,'access-queue');await narrow(adminA,'access-queue');
  await adminA.getByRole('link',{name:ui.records.invitee,exact:true}).click();await step(adminA);await yes(adminA,ui.buttons.reviewAccessGrant).click();await adminA.locator(ui.inForm(ui.hooks.roleSelect)).selectOption('support');await submit(adminA,ui.buttons.reviewAccessGrant);
  const grant=adminA.getByRole('link',{name:ui.links.openAccessRequest});await grant.waitFor();const href=await grant.getAttribute('href');
  await adminA.goto(origin+href);assert.equal(await yes(adminA,ui.buttons.reviewAccessGrant).count(),0);await saved(adminA,'self-approval-hidden');
  await adminB.goto(origin+href);await step(adminB);await yes(adminB,ui.buttons.reviewAccessGrant).click();await adminB.getByRole('checkbox').check();await submit(adminB,ui.buttons.reviewAccessGrant);await adminB.getByText(ui.messages.accessDecision).waitFor();await saved(adminB,'grant-approved');
  const grantee=await role('invitee');await grantee.goto(origin+'/staff/cases');await grantee.getByRole('heading',{name:ui.headings.cases,exact:true}).waitFor();
  await adminA.goto(origin+'/staff/access/invitee');await step(adminA);await yes(adminA,ui.buttons.manageStaffAccount).click();await adminA.locator(ui.inForm(ui.hooks.decisionSelect)).selectOption('suspend');await submit(adminA,ui.buttons.manageStaffAccount);await adminA.getByText(ui.messages.staffAccountUpdated).waitFor();
  await grantee.goBack({waitUntil:'commit'}).catch(e=>{if(!String(e).includes('ERR_ABORTED'))throw e;});
  await yes(grantee,ui.buttons.signIn).waitFor();
  await grantee.reload();await yes(grantee,ui.buttons.signIn).waitFor();await saved(grantee,'session-revoked');
  const auditor=await role('auditor');await auditor.goto(origin+'/staff/audit');await auditor.getByLabel(ui.labels.auditFilter).fill('invite_suspend_revoke');await yes(auditor,ui.buttons.search).click();await auditor.getByRole('link',{name:ui.records.inviteSuspendRevoke}).first().waitFor();await saved(auditor,'audit-filter');await narrow(auditor,'audit-filter');
  console.log('PASS queues and records at 390 and 768 px without horizontal scroll.');
  console.log('PASS scoped queues, verified reveal expiry, independent original-tender refund, analyst release, reassignment denial, two-admin approval, active-session revocation, filtered audit.');
} finally {await browser.close();await db.end();}

// Staff journeys on the RUNNING local stack (staff http://localhost:3001, API :4300, PostgreSQL 55439)
// using additive qa_<run>_* aliases only. Seeded aliases, passkeys, cases and bookings are guarded by
// a before/after tripwire and the run fails if any of them changed.
//
// Per role: passkey registration and sign-in in the UI (Chromium virtual authenticator), workspace
// module, queue, record detail, Verify passkey, the custom inline validation of every action form on
// empty submit (role=alert messages, focus, no request, no browser bubble), one successful action
// on a qa-owned record, and the queue and record at 390 and 768 px without horizontal scroll.
// The peer support alias first sees an empty queue and a denied record, then works the case after
// the manager hands it over, while the previous assignee loses it. The auditor's record is read-only.
//
//   node tests/browser/staff-live.mjs                 provision a fresh run, walk it, tear it down
//   node tests/browser/staff-live.mjs --run abc123    reuse a provisioned run (python3 infra/local/qa-staff.py provision)
//   node tests/browser/staff-live.mjs --keep          leave the run's aliases active afterwards
//   node tests/browser/staff-live.mjs --publish-evidence <batch>
//        write screenshots to docs/qa/screenshots/staff_web/<batch> (refuses an existing directory)
// Run it through infra/local/test-all.py --staff or with the stack environment from infra/local/stack.py.
import assert from 'node:assert/strict';
import { existsSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { parseArgs } from 'node:util';
import { mockConfig } from '../../services/api/src/config.mjs';
import { openDatabase } from '../../services/api/src/db.mjs';
import { recoveryCodeFor } from '../../services/api/src/security/passkeys.mjs';
import { provision, readState, teardown } from '../../infra/local/qa-staff.mjs';
import { launchChromium } from './lib/browser.mjs';
import { createOutput, repoRoot } from './lib/output.mjs';
import { staffOrigin } from './lib/origins.mjs';
import { isQaAlias } from './lib/qa-aliases.mjs';
import { assertStaffAppInteractive, button, enrollAndSignIn, maskedScreenshot, newStaffPage, verifyPasskey } from './lib/staff-session.mjs';
import * as ui from './lib/staff-selectors.mjs';
import { captureWidths } from './lib/layout.mjs';
import { expectInlineValidation } from './lib/inline-validation.mjs';
import { compareSnapshots, describeChanges, snapshotProtected } from './lib/tripwire.mjs';

const { values: options } = parseArgs({ options: {
  run: { type: 'string' }, keep: { type: 'boolean', default: false }, 'publish-evidence': { type: 'string' },
} });
const batch = options['publish-evidence'];
if (batch !== undefined) {
  assert.match(batch, /^[a-z0-9-]{1,48}$/, 'Evidence batch names are 1-48 lowercase letters, digits or dashes.');
  const target = resolve(repoRoot, 'docs/qa/screenshots/staff_web', batch);
  assert.ok(!existsSync(target), 'Refusing to reuse existing evidence batch ' + batch + '.');
  process.env.DJL_QA_OUTPUT = target;
  process.env.DJL_QA_PUBLISH = '1';
}

// Expected inline messages per action form, keyed by the accessible name of its submit button.
// docs/qa/testing-strategy.md lists these names as part of the staff selector contract; the values live in
// tests/browser/lib/staff-selectors.mjs (PM decision 38).
const actionForms = ui.actionForms;

const origin = staffOrigin();
const config = mockConfig();
const db = openDatabase(config.databaseUrl);
const out = createOutput();
const shots = out.dir('staff-live');
const secrets = new Set();
const results = [];
const redact = text => [...secrets].reduce((value, secret) => value.split(secret).join('[redacted]'), String(text));
const firstLine = error => redact(error?.message ?? error).split('\n').find(Boolean)?.slice(0, 240) ?? 'error';

async function check(role, name, fn) {
  const started = Date.now();
  try {
    await fn();
    results.push({ role, step: name, result: 'pass', ms: Date.now() - started });
    console.log(`PASS ${role}: ${name}`);
  } catch (error) {
    results.push({ role, step: name, result: 'fail', reason: firstLine(error), ms: Date.now() - started });
    console.log(`FAIL ${role}: ${name}: ${firstLine(error)}`);
    throw Object.assign(new Error('role stopped'), { recorded: true });
  }
}

async function recoveryCode(alias) {
  assert.ok(isQaAlias(alias), 'staff-live only signs in qa_<run>_* aliases.');
  const { rows: [person] } = await db.query('SELECT * FROM sec_people WHERE alias=$1 AND active', [alias]);
  assert.ok(person, 'QA alias is not active: ' + alias);
  const code = recoveryCodeFor(person);
  secrets.add(code);
  return code;
}

function actionForm(page, label) {
  return page.locator(ui.hooks.form).filter({ has: page.getByRole('button', { name: label, exact: true }) });
}

async function chooseAction(page, label) {
  await page.getByRole('button', { name: label, exact: true }).first().click();
  const form = actionForm(page, label);
  await form.waitFor();
  return form;
}

// Every action offered on the record must have a known form with custom inline validation.
async function validateEveryActionForm(page, kind) {
  const offered = await page.locator(ui.hooks.actionOption).allInnerTexts();
  assert.ok(offered.length, 'No actions offered on this record.');
  for (const raw of offered) {
    const label = raw.trim();
    const messages = actionForms[label] ?? actionForms[label + ':' + kind];
    assert.ok(messages, 'No validation expectation for action form "' + label + '"; update staff-live.mjs.');
    const form = await chooseAction(page, label);
    await expectInlineValidation(page, form, { submit: label, messages });
  }
  return offered.map(label => label.trim());
}

async function signedIn(browser, alias, module) {
  const { page } = await newStaffPage(browser);
  await enrollAndSignIn(page, { origin, alias, recoveryCode: await recoveryCode(alias) });
  await page.locator(ui.moduleLink(module)).first().waitFor();
  return page;
}

async function openRecord(page, path, heading = ui.headings.recordDetails) {
  await page.goto(origin + path);
  await page.getByRole('heading', { name: heading }).first().waitFor();
}

async function expectDenied(page, path) {
  await page.goto(origin + path);
  await page.getByRole('heading', { name: ui.headings.unavailable }).first().waitFor();
}

// Queue and record at 390 and 768 px: no horizontal scroll, one masked screenshot per width.
async function fitsNarrowWidths(page, name, paths) {
  for (const [label, path, heading] of paths) {
    await page.goto(origin + path);
    await page.getByRole('heading', { name: heading, exact: typeof heading === 'string' }).first().waitFor();
    await captureWidths(page, { name: `${name}-${label}`, shoot: shot => maskedScreenshot(page, out.file(shots, shot + '.png')) });
  }
}

async function role(name, fn) {
  try { await fn(); }
  catch (error) { if (!error.recorded) results.push({ role: name, step: 'unexpected', result: 'fail', reason: firstLine(error) }); }
}

const before = await snapshotProtected(db);
let state;
let browser;
try {
  browser = await launchChromium();
  // Check the staff app before writing anything, so a broken dev server never leaves qa rows behind.
  {
    const { page, context } = await newStaffPage(browser);
    try { await check('preflight', 'staff app is interactive', () => assertStaffAppInteractive(page, origin)); }
    finally { await context.close(); }
  }
  state = options.run ? readState(options.run) : await provision({ db });
  assert.ok(state && !state.tornDown, 'QA run is not provisioned or was torn down: ' + (options.run ?? 'new'));
  const { aliases, records } = state;
  const hotel = '/staff/cases/' + encodeURIComponent(records.hotelCase);
  const risk = '/staff/risk/' + encodeURIComponent(records.riskCase);
  const pages = {}; // signed-in pages kept for later cross-role steps (handover, revocation)

  await role('anonymous', async () => {
    const { page, context } = await newStaffPage(browser);
    await check('anonymous', 'sign-in form shows inline validation on empty submit', async () => {
      await page.goto(origin + '/staff');
      await expectInlineValidation(page, page.locator(ui.hooks.form).first(), { submit: ui.buttons.signIn, messages: [ui.validation.alias] });
      await button(page, ui.buttons.registerOrRecover).click();
      await expectInlineValidation(page, page.locator(ui.hooks.form).first(), { submit: ui.buttons.registerPasskey,
        messages: [ui.validation.alias, ui.validation.recoveryCode] });
      await maskedScreenshot(page, out.file(shots, 'sign-in-validation.png'));
    });
    await context.close();
  });

  await role('manager', async () => {
    let page;
    await check('manager', 'registers a passkey and signs in', async () => { page = pages.manager = await signedIn(browser, aliases.manager, 'cases'); });
    await check('manager', 'cases queue lists the qa case', async () => {
      await page.goto(origin + '/staff/cases');
      await page.getByRole('heading', { name: ui.headings.cases, exact: true }).waitFor();
      await page.locator(ui.linkTo(hotel)).waitFor();
      await maskedScreenshot(page, out.file(shots, 'manager-cases.png'));
    });
    await check('manager', 'record detail and Verify passkey', async () => { await openRecord(page, hotel); await verifyPasskey(page); });
    await check('manager', 'every action form validates inline on empty submit', async () => {
      const forms = await validateEveryActionForm(page, 'case');
      assert.ok(forms.includes(ui.buttons.reassignCase), 'Managers must be offered Reassign case.');
    });
    await check('manager', 'refund amount format is validated inline', async () => {
      const form = await chooseAction(page, ui.buttons.requestRefund);
      await form.getByLabel(ui.labels.refundAmount).fill('12.345');
      await form.getByLabel(ui.labels.refundReason).fill('service_adjustment');
      await expectInlineValidation(page, form, { submit: ui.buttons.requestRefund, messages: [ui.validation.refundAmountFormat] });
    });
    await check('manager', 'reassigns the qa case to the qa support alias', async () => {
      const form = await chooseAction(page, ui.buttons.reassignCase);
      await form.getByLabel(ui.labels.teamMemberAlias).fill(aliases.support);
      await form.getByRole('button', { name: ui.buttons.reassignCase, exact: true }).click();
      await page.getByText(ui.messages.caseReassigned).waitFor();
      await maskedScreenshot(page, out.file(shots, 'manager-reassigned.png'));
    });
    await check('manager', 'risk record is unavailable to a manager', async () => { await expectDenied(page, risk); });
    await check('manager', 'cases queue and case record fit 390 and 768 px', async () => {
      await fitsNarrowWidths(page, 'manager', [['cases', '/staff/cases', ui.headings.cases], ['case', hotel, ui.headings.recordDetails]]);
    });
  });

  await role('support', async () => {
    let page;
    await check('support', 'registers a passkey and signs in', async () => { page = pages.support = await signedIn(browser, aliases.support, 'cases'); });
    await check('support', 'assigned queue lists the reassigned case', async () => {
      await page.goto(origin + '/staff/cases');
      await page.locator(ui.linkTo(hotel)).waitFor();
    });
    await check('support', 'record detail and Verify passkey', async () => { await openRecord(page, hotel); await verifyPasskey(page); });
    await check('support', 'every action form validates inline on empty submit', async () => {
      const forms = await validateEveryActionForm(page, 'case');
      for (const expected of [ui.buttons.addCaseNote, ui.buttons.revealContact, ui.buttons.requestRefund]) assert.ok(forms.includes(expected), expected + ' missing');
    });
    await check('support', 'adds a case note', async () => {
      const form = await chooseAction(page, ui.buttons.addCaseNote);
      await form.getByLabel(ui.labels.caseNote, { exact: true }).fill('Synthetic QA follow-up.');
      await form.getByRole('button', { name: ui.buttons.addCaseNote, exact: true }).click();
      await page.getByText(ui.messages.caseNoteAdded).waitFor();
    });
    await check('support', 'requests a 1.00 refund for review', async () => {
      const form = await chooseAction(page, ui.buttons.requestRefund);
      await form.getByLabel(ui.labels.refundAmount).fill('1.00');
      await form.getByLabel(ui.labels.refundReason).fill('service_adjustment');
      await form.getByRole('button', { name: ui.buttons.requestRefund, exact: true }).click();
      await page.getByText(ui.messages.refundRequested).waitFor();
      await maskedScreenshot(page, out.file(shots, 'support-refund-requested.png'));
    });
    await check('support', 'own refund request is unavailable to the requester', async () => {
      const { rows: [request] } = await db.query('SELECT id FROM sec_refund_requests WHERE case_id=$1 AND maker=$2 ORDER BY id LIMIT 1',
        [records.hotelCase, aliases.support]);
      assert.ok(request, 'Refund request was not recorded.');
      state.refundRequest = request.id;
      await expectDenied(page, '/staff/refunds/' + request.id);
    });
  });

  await role('finance', async () => {
    let page;
    await check('finance', 'registers a passkey and signs in', async () => { page = await signedIn(browser, aliases.finance, 'refunds'); });
    const path = () => '/staff/refunds/' + state.refundRequest;
    await check('finance', 'refund queue lists the qa request', async () => {
      assert.ok(state.refundRequest, 'No qa refund request to review (support step failed).');
      await page.goto(origin + '/staff/refunds');
      await page.locator(ui.linkTo(path())).waitFor();
      await maskedScreenshot(page, out.file(shots, 'finance-refunds.png'));
    });
    await check('finance', 'record detail and Verify passkey', async () => {
      await openRecord(page, path(), ui.headings.refundAndSettlement);
      await verifyPasskey(page);
    });
    await check('finance', 'every action form validates inline on empty submit', async () => { await validateEveryActionForm(page, 'refund'); });
    await check('finance', 'rejects the qa refund request', async () => {
      const form = await chooseAction(page, ui.buttons.reviewRefund);
      await form.locator(ui.hooks.decisionSelect).selectOption('reject');
      await form.getByRole('button', { name: ui.buttons.reviewRefund, exact: true }).click();
      await page.getByText(ui.messages.refundDecision).waitFor();
    });
    await check('finance', 'refund queue and request fit 390 and 768 px', async () => {
      await fitsNarrowWidths(page, 'finance', [['refunds', '/staff/refunds', ui.headings.refunds], ['refund', path(), ui.headings.refundAndSettlement]]);
    });
  });

  await role('support_peer', async () => {
    let page;
    await check('support_peer', 'registers a passkey and signs in', async () => { page = await signedIn(browser, aliases.support_peer, 'cases'); });
    await check('support_peer', 'queue shows the empty state, not the case assigned to the other support alias', async () => {
      await page.goto(origin + '/staff/cases');
      await page.getByRole('heading', { name: ui.headings.cases, exact: true }).waitFor();
      await page.getByText(ui.messages.emptyQueue).waitFor();
      assert.equal(await page.locator(ui.linkTo(hotel)).count(), 0, 'A support alias must only see cases assigned to it.');
      await maskedScreenshot(page, out.file(shots, 'support-peer-empty-queue.png'));
    });
    await check('support_peer', 'record assigned to the other support alias is unavailable', async () => { await expectDenied(page, hotel); });
    await check('support_peer', 'manager hands the qa case to the peer support alias', async () => {
      assert.ok(pages.manager, 'No manager session (manager steps failed).');
      await openRecord(pages.manager, hotel);
      await verifyPasskey(pages.manager);
      const form = await chooseAction(pages.manager, ui.buttons.reassignCase);
      await form.getByLabel(ui.labels.teamMemberAlias).fill(aliases.support_peer);
      await form.getByRole('button', { name: ui.buttons.reassignCase, exact: true }).click();
      await pages.manager.getByText(ui.messages.caseReassigned).waitFor();
    });
    await check('support_peer', 'queue lists the handed-over case', async () => {
      await page.goto(origin + '/staff/cases');
      await page.locator(ui.linkTo(hotel)).waitFor();
    });
    await check('support_peer', 'record detail and Verify passkey', async () => { await openRecord(page, hotel); await verifyPasskey(page); });
    await check('support_peer', 'every action form validates inline on empty submit', async () => {
      const forms = await validateEveryActionForm(page, 'case');
      for (const expected of [ui.buttons.addCaseNote, ui.buttons.requestRefund]) assert.ok(forms.includes(expected), expected + ' missing');
      assert.ok(!forms.includes(ui.buttons.reassignCase), 'Support must not be offered Reassign case.');
    });
    await check('support_peer', 'previous support assignee loses the record', async () => {
      assert.ok(pages.support, 'No support session (support steps failed).');
      await expectDenied(pages.support, hotel);
    });
  });

  await role('risk_analyst', async () => {
    let page;
    await check('risk_analyst', 'registers a passkey and signs in', async () => { page = await signedIn(browser, aliases.risk_analyst, 'risk'); });
    await check('risk_analyst', 'risk queue lists the qa hold', async () => {
      await page.goto(origin + '/staff/risk');
      await page.locator(ui.linkTo(risk)).waitFor();
      await maskedScreenshot(page, out.file(shots, 'risk-queue.png'));
    });
    await check('risk_analyst', 'record detail and Verify passkey', async () => { await openRecord(page, risk); await verifyPasskey(page); });
    await check('risk_analyst', 'every action form validates inline on empty submit', async () => { await validateEveryActionForm(page, 'risk'); });
    // Before the release: a released booking leaves the analyst's queue and the record closes.
    await check('risk_analyst', 'risk queue and record fit 390 and 768 px', async () => {
      await fitsNarrowWidths(page, 'risk', [['queue', '/staff/risk', ui.headings.riskReviews], ['record', risk, ui.headings.recordDetails]]);
    });
    await check('risk_analyst', 'releases the qa hold', async () => {
      const form = await chooseAction(page, ui.buttons.resolveHold);
      await form.locator(ui.hooks.decisionSelect).selectOption('release');
      await form.getByLabel(ui.labels.decisionReason).fill('payment_verified');
      await form.getByRole('button', { name: ui.buttons.resolveHold, exact: true }).click();
      await page.getByText(ui.messages.riskDecision).waitFor();
    });
  });

  const invitee = state.aliases.support.replace(/_support$/, '_invitee');
  await role('admin', async () => {
    let page;
    await check('admin', 'registers a passkey and signs in', async () => { page = await signedIn(browser, aliases.admin_a, 'access'); });
    await check('admin', 'access queue and Invite staff form validate inline', async () => {
      await page.goto(origin + '/staff/access');
      await page.getByRole('heading', { name: ui.headings.inviteStaff }).waitFor();
      const form = page.locator(ui.hooks.form).filter({ has: page.getByRole('button', { name: ui.buttons.verifyAndInvite }) });
      await expectInlineValidation(page, form, { submit: ui.buttons.verifyAndInvite, messages: [ui.validation.inviteAlias] });
      await form.getByLabel(ui.labels.staffAlias).fill('9x');
      await expectInlineValidation(page, form, { submit: ui.buttons.verifyAndInvite, messages: [ui.validation.inviteAliasFormat] });
      await maskedScreenshot(page, out.file(shots, 'admin-access.png'));
    });
    await check('admin', 'invites a qa staff alias', async () => {
      assert.ok(isQaAlias(invitee, state.run));
      const form = page.locator(ui.hooks.form).filter({ has: page.getByRole('button', { name: ui.buttons.verifyAndInvite }) });
      await form.getByLabel(ui.labels.staffAlias).fill(invitee);
      await form.getByRole('button', { name: ui.buttons.verifyAndInvite }).click();
      await page.getByText(ui.messages.staffInvited).waitFor();
    });
    await check('admin', 'member record actions validate inline on empty submit', async () => {
      await openRecord(page, '/staff/access/' + invitee);
      await verifyPasskey(page);
      await validateEveryActionForm(page, 'member');
    });
    await check('admin', 'access queue and member record fit 390 and 768 px', async () => {
      await fitsNarrowWidths(page, 'admin', [['access', '/staff/access', ui.headings.staffAccess], ['member', '/staff/access/' + invitee, ui.headings.recordDetails]]);
    });
    await check('admin', 'requests an auditor grant for the invitee', async () => {
      const form = await chooseAction(page, ui.buttons.reviewAccessGrant);
      await form.locator(ui.hooks.roleSelect).selectOption('auditor');
      await form.getByRole('button', { name: ui.buttons.reviewAccessGrant, exact: true }).click();
      const link = page.getByRole('link', { name: ui.links.openAccessRequest });
      await link.waitFor();
      state.grantHref = await link.getAttribute('href');
      assert.match(state.grantHref ?? '', /^\/staff\/access\/requests\/[0-9a-f-]{36}$/);
      await page.goto(origin + state.grantHref);
      await page.getByRole('heading', { name: ui.headings.recordDetails }).waitFor();
      assert.equal(await page.getByRole('button', { name: ui.buttons.reviewAccessGrant, exact: true }).count(), 0, 'The maker must not see approval.');
    });
  });

  await role('admin_checker', async () => {
    let page;
    await check('admin_checker', 'second admin registers a passkey and signs in', async () => { page = await signedIn(browser, aliases.admin_b, 'access'); });
    await check('admin_checker', 'grant approval form validates inline on empty submit', async () => {
      assert.ok(state.grantHref, 'No qa grant request (admin step failed).');
      await openRecord(page, state.grantHref);
      await verifyPasskey(page);
      await validateEveryActionForm(page, 'grant');
    });
    await check('admin_checker', 'approves the grant as the independent checker', async () => {
      const form = await chooseAction(page, ui.buttons.reviewAccessGrant);
      await form.getByRole('checkbox').check();
      await form.getByRole('button', { name: ui.buttons.reviewAccessGrant, exact: true }).click();
      await page.getByText(ui.messages.accessDecision).waitFor();
      await maskedScreenshot(page, out.file(shots, 'grant-approved.png'));
    });
  });

  await role('auditor', async () => {
    let page;
    await check('auditor', 'registers a passkey and signs in', async () => { page = await signedIn(browser, aliases.auditor, 'audit'); });
    await check('auditor', 'filters the qa audit trail by action', async () => {
      await page.goto(origin + '/staff/audit');
      await page.getByLabel(ui.labels.auditFilter).fill('add_note');
      await button(page, ui.buttons.search).click();
      const entry = page.getByRole('link', { name: ui.records.addNote }).first();
      await entry.waitFor();
      await maskedScreenshot(page, out.file(shots, 'audit-filter.png'));
      await entry.click();
      await page.getByRole('heading', { name: ui.records.addNote }).first().waitFor();
    });
    // Verify passkey authorises actions; audit records offer none, so the auditor's record shows
    // neither actions nor Verify passkey (record-detail.tsx renders both only when actions exist).
    await check('auditor', 'audit record detail is read-only: fields shown, no actions and no Verify passkey', async () => {
      await page.getByRole('heading', { name: ui.headings.recordDetails }).waitFor();
      assert.equal(await page.locator(ui.hooks.actionOption).count(), 0, 'Audit records must offer no actions.');
      assert.equal(await button(page, ui.buttons.verifyPasskey).count(), 0, 'Verify passkey must not be offered without an action to authorise.');
      assert.equal(await page.locator(ui.hooks.form).count(), 0, 'Audit records must not render an action form.');
      await maskedScreenshot(page, out.file(shots, 'audit-record.png'));
    });
    await check('auditor', 'audit trail and record fit 390 and 768 px', async () => {
      const record = new URL(page.url()).pathname;
      assert.match(record, /^\/staff\/audit\/\d+$/);
      await fitsNarrowWidths(page, 'auditor', [['audit', '/staff/audit', ui.headings.auditHistory], ['record', record, ui.headings.recordDetails]]);
    });
    await check('auditor', 'sign-out covers every open staff tab before the gateway replies', async () => {
      const sibling = await page.context().newPage();
      let release;
      const held = new Promise(done => { release = done; });
      try {
        await sibling.goto(origin + '/staff/audit');
        await sibling.getByRole('heading', {name: ui.headings.auditHistory}).first().waitFor();
        await page.route('**/backend/v1/session', async route => {
          if (route.request().method() === 'DELETE') await held;
          await route.fallback();
        });
        const logout = page.waitForRequest(req => req.method() === 'DELETE' && req.url() === origin + '/backend/v1/session');
        await button(page, ui.buttons.signOut).click();
        await logout;
        for (const tab of [page, sibling]) {
          await tab.locator(ui.hooks.protectedContent).waitFor({state:'hidden', timeout:5000});
          await tab.getByText(ui.messages.signingOut, {exact:true}).first().waitFor({timeout:5000});
        }
        release();
        for (const tab of [page, sibling]) await button(tab, ui.buttons.signIn).waitFor();
      } finally {
        release();
        await sibling.close();
      }
    });
  });
} catch (error) {
  if (!error.recorded) {
    results.push({ role: 'setup', step: 'provision or launch', result: 'fail', reason: firstLine(error) });
    console.log('FAIL setup: ' + firstLine(error));
  } else console.log('Stopped: the staff app preflight failed, so no role journeys ran.');
} finally {
  await browser?.close();
  if (state && !options.keep && !state.tornDown) {
    try { await teardown({ db, run: state.run }); }
    catch (error) { results.push({ role: 'teardown', step: 'deactivate qa aliases', result: 'fail', reason: firstLine(error) }); }
  }
  try {
    const changes = compareSnapshots(before, await snapshotProtected(db));
    results.push({ role: 'tripwire', step: 'seeded aliases, passkeys, cases and fixtures unchanged',
      result: changes.length ? 'fail' : 'pass', ...(changes.length ? { reason: describeChanges(changes).join('; ') } : {}) });
    console.log((changes.length ? 'FAIL' : 'PASS') + ' tripwire: ' + (changes.length ? describeChanges(changes).join('; ') : `${before.size} protected rows unchanged`));
  } finally {
    await db.end();
  }
  const failed = results.filter(r => r.result === 'fail');
  writeFileSync(out.file(out.dir('staff-live'), 'summary.json'), JSON.stringify({
    suite: 'staff-live', qaRun: state?.run ?? null, kept: options.keep, published: out.publishing,
    passed: results.length - failed.length, failed: failed.length, steps: results,
  }, null, 2) + '\n', { mode: 0o600 });
  console.log(`${failed.length ? 'FAIL' : 'PASS'} staff-live: ${results.length - failed.length}/${results.length} checks passed. Output: ${shots}`);
  process.exitCode = failed.length ? 1 : 0;
}

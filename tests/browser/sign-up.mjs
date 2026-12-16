// Traveler self-service sign-up, booking, sign-out and email sign-in on the running synthetic stack.
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { resolve } from 'node:path';
import { launchChromium } from './lib/browser.mjs';
import { output } from './lib/output.mjs';
import { webOrigin } from './lib/origins.mjs';
import { travelPlan } from './lib/dates.mjs';

const origin = webOrigin();
// Dates relative to today (lib/dates.mjs), so the server never refuses them as past.
const { accountStay } = travelPlan();
const out = output().dir('desktop_web', 'traveler-sign-up');
// Synthetic, single-use values. Inputs are masked in every capture.
const email = `signup-${randomBytes(4).toString('hex')}@example.invalid`;
const password = `${randomBytes(6).toString('hex')} harbour lantern`;

const browser = await launchChromium();
try {
  const context = await browser.newContext({ viewport: { width: 1440, height: 900 }, reducedMotion: 'reduce', locale: 'en-US' });
  const page = await context.newPage();
  const button = (name) => page.getByRole('button', { name, exact: typeof name === 'string' });
  const capture = async (name) => page.screenshot({ path: resolve(out, name + '.png'), animations: 'disabled',
    mask: [page.locator('input:not([type=checkbox])'), page.getByText(/^Traveler [A-Z0-9]{6}$/)], maskColor: '#171715' });

  await page.goto(origin + '/account?mode=create');
  assert.equal(await page.getByRole('tab', { name: 'Create account' }).getAttribute('aria-selected'), 'true');
  await page.getByLabel('Email').fill(email);
  await page.getByLabel('Password', { exact: true }).fill('too short');
  await button('Create account').click();
  await page.getByRole('alert').filter({ hasText: 'at least 15 characters' }).waitFor();
  await page.getByLabel('Password', { exact: true }).fill(password);
  assert.equal(await page.locator('.password-rule').getAttribute('data-met'), 'true');
  await button('Show password').click();
  assert.equal(await page.getByLabel('Password', { exact: true }).getAttribute('type'), 'text');
  await capture('create-account');
  await button('Create account').click();
  await page.getByRole('heading', { name: 'Your account is ready' }).waitFor();
  const menu = page.getByRole('button', { name: /^Account menu, Traveler [A-Z0-9]{6}$/ });
  await menu.waitFor();
  const alias = (await menu.getAttribute('aria-label')).replace('Account menu, ', '');
  assert.equal(await button('Sign out').count(), 1);
  await capture('account-ready');

  await page.goto(origin + '/hotels');
  await page.getByLabel('Destination', { exact: true }).fill('Belize City');
  await page.getByLabel('Check-in').fill(accountStay.startDate);
  await page.getByLabel('Check-out').fill(accountStay.endDate);
  await button('Search hotels').click();
  await page.waitForURL('**/hotels?**');
  const row = page.getByRole('article').filter({ has: page.getByRole('heading', { name: 'Grand Resort & Residences', exact: true }) });
  await row.getByRole('link', { name: 'View room' }).click();
  await page.getByRole('link', { name: 'Continue to checkout' }).click();
  await button('Check final price').click();
  await page.getByRole('checkbox').check();
  await button(/^Pay USD/).click();
  await page.waitForURL('**/trips/*');
  await page.getByText('Confirmed', { exact: true }).waitFor();
  const tripId = new URL(page.url()).pathname.split('/').pop();

  await page.goto(origin + '/account');
  await page.getByRole('table', { name: 'Recent bookings' }).getByRole('link', { name: 'Grand Resort & Residences' }).waitFor();
  await button('Sign out').click();
  await button('Sign in').waitFor();
  assert.equal((await page.request.get(origin + '/backend/v1/session')).status(), 401);

  await page.getByLabel('Email').fill(email);
  await page.getByLabel('Password', { exact: true }).fill(password + ' wrong');
  await button('Sign in with email').click();
  await page.getByRole('alert').filter({ hasText: 'Check your email and password' }).waitFor();
  await page.getByLabel('Password', { exact: true }).fill(password);
  await button('Sign in with email').click();
  await button('Sign out').waitFor();
  assert.equal(await page.getByRole('button', { name: 'Account menu, ' + alias }).count(), 1);
  await page.goto(origin + '/trips/' + tripId);
  await page.getByText('Confirmed', { exact: true }).first().waitFor();

  const duplicate = await browser.newContext({ viewport: { width: 1440, height: 900 } });
  const other = await duplicate.newPage();
  await other.goto(origin + '/account?mode=create');
  await other.getByLabel('Email').fill(email.toUpperCase());
  await other.getByLabel('Password', { exact: true }).fill(password);
  await other.getByRole('button', { name: 'Create account', exact: true }).click();
  await other.getByRole('alert').filter({ hasText: 'already uses this email' }).waitFor();
  const staffAttempt = await other.request.post(origin + '/backend/v1/travelers', {
    headers: { Origin: origin, 'Content-Type': 'application/json' },
    data: { email: 'staff-' + email, password, audience: 'staff', role: 'admin' },
  });
  assert.equal(staffAttempt.status(), 201);
  assert.equal((await staffAttempt.json()).role, 'traveler', 'The gateway must drop audience and role fields.');
  await duplicate.close();
  await context.close();
  console.log('PASS sign-up: password rule, create and land on dashboard, book a hotel, sign out, wrong password denied, email sign-in restores trips, duplicate email denied, staff fields ignored.');
} finally { await browser.close(); }

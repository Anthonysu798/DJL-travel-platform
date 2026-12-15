// Staff browser contexts with a Chromium CTAP2 virtual authenticator, so passkey ceremonies
// run for real in the page without an OS prompt. Recovery codes are passed in by the caller,
// typed into a password field and never logged or captured.
// Selectors come from the staff selector contract (./staff-selectors.mjs, PM decision 38).
import * as ui from './staff-selectors.mjs';

const authenticator = {
  protocol: 'ctap2', transport: 'internal', hasResidentKey: true,
  hasUserVerification: true, isUserVerified: true, automaticPresenceSimulation: true,
};

export async function newStaffPage(browser, { viewport = { width: 1280, height: 900 }, reducedMotion = 'reduce', timeout = 20_000 } = {}) {
  const context = await browser.newContext({ viewport, reducedMotion, locale: 'en-US' });
  const page = await context.newPage();
  page.setDefaultTimeout(timeout);
  const cdp = await context.newCDPSession(page);
  await cdp.send('WebAuthn.enable');
  await cdp.send('WebAuthn.addVirtualAuthenticator', { options: authenticator });
  return { context, page };
}

export const button = (scope, name) => scope.getByRole('button', { name, exact: typeof name === 'string' });

export async function enrollAndSignIn(page, { origin, alias, recoveryCode }) {
  await page.goto(origin + '/staff');
  await button(page, ui.buttons.registerOrRecover).click();
  await page.getByLabel(ui.labels.staffAlias).fill(alias);
  await page.getByLabel(ui.labels.recoveryCode).fill(recoveryCode);
  await button(page, ui.buttons.registerPasskey).click();
  await page.getByText(ui.messages.passkeyRegistered).waitFor();
  await button(page, ui.buttons.signIn).click();
  await button(page, ui.buttons.signOut).waitFor();
}

// Fail fast with a clear reason when the staff app serves HTML but its client bundle does not run
// (for example a dev server whose .next folder was replaced by a production build).
export async function assertStaffAppInteractive(page, origin, timeout = 30_000) {
  const broken = [];
  const watch = response => {
    if (response.status() >= 500 && new URL(response.url()).pathname.startsWith('/_next/')) broken.push(response.status());
  };
  page.on('response', watch);
  try {
    await page.goto(origin + '/staff');
    await button(page, ui.buttons.registerOrRecover).click();
    await page.getByLabel(ui.labels.recoveryCode).waitFor({ timeout });
  } catch (error) {
    const why = broken.length ? `${broken.length} /_next asset request(s) failed with HTTP 5xx` : error.message.split('\n')[0];
    throw new Error('Staff app is not interactive at ' + origin + ' (' + why + '). Check the staff dev server; tests did not change it.');
  } finally {
    page.off('response', watch);
  }
  await button(page, ui.buttons.returnToSignIn).click();
}

// Next.js mounts a route announcer (#__next-route-announcer__, role=alert) on every page, so a bare
// getByRole('alert') resolves to it at once, or breaks strict mode once a real alert appears.
// This locator is every other alert: the product's own feedback. It stays strict, so two product
// alerts at the same time are still an error.
export const ROUTE_ANNOUNCER_ID = ui.hooks.routeAnnouncerId;
export function feedbackAlert(scope) {
  return scope.getByRole('alert').and(scope.locator(`:not(#${ROUTE_ANNOUNCER_ID})`));
}

export async function verifyPasskey(page) {
  await button(page, ui.buttons.verifyPasskey).click();
  await page.getByText(ui.messages.passkeyVerified, { exact: false }).waitFor();
}

// Hide opaque references while painting and mask any UUID text left visible.
export async function maskedScreenshot(page, path) {
  const references = page.getByText(ui.referencePattern);
  const style = ui.paintHidden.session;
  await page.screenshot({ path, animations: 'disabled', style, mask: [references], maskColor: '#34352e' });
}

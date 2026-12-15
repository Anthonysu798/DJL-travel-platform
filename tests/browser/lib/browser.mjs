// Locate and launch the installed Chromium for browser suites.
import { existsSync } from 'node:fs';
import { chromium } from 'playwright-core';

export const chromeCandidates = [
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  '/Applications/Chromium.app/Contents/MacOS/Chromium',
  '/usr/bin/google-chrome',
  '/usr/bin/chromium',
  '/usr/bin/chromium-browser',
];

export function chromeExecutable(env = process.env, exists = existsSync) {
  const path = env.DJL_CHROME || chromeCandidates.find(exists);
  if (!path) throw new Error('Set DJL_CHROME to an installed Chromium executable.');
  return path;
}

export function launchChromium(options = {}, env = process.env) {
  return chromium.launch({ executablePath: chromeExecutable(env), headless: env.DJL_HEADED !== '1', ...options });
}

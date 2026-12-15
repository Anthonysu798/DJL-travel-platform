// Field limits have one source, packages/contracts/limits.json. The contract publishes them, and the API,
// the web app and the mobile app must enforce the same numbers. Runs without PostgreSQL or a browser.
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { kindModule } from '../../services/api/src/integrations/travel/kinds/index.mjs';
import { maxRentalDays } from '../../services/api/src/integrations/travel/kinds/car.mjs';
import { counterHours } from '../../services/api/src/integrations/travel/shared/rental-locations.mjs';
import { anyKindNameRule, cleanEmail, cleanName, defaultNameRule, travelerName } from '../../services/api/src/modules/bookings/validation.mjs';
import { maxPageSize } from '../../services/api/src/modules/catalog/page.mjs';
import { maxEmail } from '../../services/api/src/security/email.mjs';
import { maxAheadDays } from '../../services/api/src/validation/dates.mjs';
import { catalogQuery, offerQuery, quoteBody } from '../../services/api/src/validation/requests.mjs';

const root = fileURLToPath(new URL('../../', import.meta.url));
const read = path => readFileSync(join(root, path), 'utf8');
const limits = JSON.parse(read('packages/contracts/limits.json'));
const openapi = JSON.parse(read('packages/contracts/openapi.json'));
const schemas = openapi.components.schemas;
const now = new Date('2026-12-07T12:00:00Z');
const car = { pickup: 'YYZ', pickupDate: '2027-02-06', pickupTime: '10:00', dropoffDate: '2027-02-09', dropoffTime: '10:00' };
const hotelQuote = { offerId: 'hotel-refund', startDate: '2027-02-06', endDate: '2027-02-08' };

/** A numeric constant from a source file another team owns, e.g. `nameMax = 90`. */
function constant(path, pattern) {
  const match = pattern.exec(read(path));
  assert.ok(match, `${path} no longer matches ${pattern}; update this parity test with the new location`);
  return Number(match[1]);
}

const queryParameter = (path, name) => openapi.paths[path].get.parameters.find(parameter => parameter.name === name).schema;

test('limits.json is the shape the contract build reads', () => {
  for (const [name, rule] of Object.entries(limits)) {
    if (name.startsWith('$')) continue;
    assert.equal(typeof rule, 'object', name);
    for (const [key, value] of Object.entries(rule)) {
      if (name === 'counterHours') assert.match(value, /^(?:[01]\d|2[0-3]):[0-5]\d$/, `${name}.${key}`);
      else assert.ok(Number.isSafeInteger(value) && value >= 0, `${name}.${key}`);
    }
    if ('min' in rule && 'max' in rule) assert.ok(rule.min <= rule.max, name);
  }
});

test('the contract publishes limits.json', () => {
  const name = schemas.Purchase.properties.passengerName;
  assert.equal(name.minLength, Math.min(limits.passengerName.min, limits.leadDriverName.min));
  assert.equal(name.maxLength, Math.max(limits.passengerName.max, limits.leadDriverName.max));
  assert.match(name.description, new RegExp(`${limits.passengerName.min}-${limits.passengerName.max} characters`));
  assert.match(name.description, new RegExp(`${limits.leadDriverName.min}-${limits.leadDriverName.max} characters`));
  assert.equal(schemas.Purchase.properties.contactEmail.maxLength, limits.contactEmail.max);
  assert.equal(schemas.Account.properties.name.maxLength, limits.accountName.max);
  assert.equal(schemas.Account.properties.email.maxLength, limits.accountEmail.max);
  assert.equal(schemas.TravelerCredentials.properties.email.maxLength, limits.accountEmail.max);
  assert.equal(schemas.TravelerCredentials.properties.password.maxLength, limits.password.rawMax);
  assert.match(schemas.TravelerCredentials.properties.password.description, new RegExp(`${limits.password.min} to ${limits.password.max} characters`));
  assert.deepEqual([schemas.QuoteRequest.properties.quantity.minimum, schemas.QuoteRequest.properties.quantity.maximum], [limits.quantity.min, limits.quantity.max]);
  for (const path of ['/v1/hotels', '/v1/flights', '/v1/cars', '/v1/trips']) {
    const limit = queryParameter(path, 'limit');
    assert.deepEqual([limit.minimum, limit.maximum], [limits.pageSize.min, limits.pageSize.max], path);
  }
  const seats = queryParameter('/v1/cars', 'seats');
  assert.deepEqual([seats.minimum, seats.maximum], [limits.carSeats.min, limits.carSeats.max]);
  const days = schemas.CarDetails.properties.rentalDays;
  assert.deepEqual([days.minimum, days.maximum], [limits.rentalDays.min, limits.rentalDays.max]);
  assert.match(schemas.QuoteRequest.properties.pickupTime.description, new RegExp(`${limits.counterHours.open}-${limits.counterHours.close}`));
  for (const field of ['origin', 'destination', 'cabin']) assert.equal(schemas.QuoteRequest.properties[field].maxLength, limits.ignoredQuoteField.max, field);
  const horizon = limits.bookingHorizonDays.max;
  assert.match(schemas.QuoteRequest.properties.startDate.description, new RegExp(`at most ${horizon} days ahead`));
  const pickupDate = openapi.paths['/v1/cars'].get.parameters.find(parameter => parameter.name === 'pickupDate');
  assert.match(pickupDate.description, new RegExp(`at most ${horizon} days ahead`));
  assert.match(schemas.Error.properties.error['x-error-codes'].INVALID_DATES.description, new RegExp(`more than ${horizon} days ahead`));
});

test('the API enforces limits.json', () => {
  assert.deepEqual([defaultNameRule.min, defaultNameRule.max], [limits.passengerName.min, limits.passengerName.max]);
  assert.deepEqual([anyKindNameRule.min, anyKindNameRule.max],
    [Math.min(limits.passengerName.min, limits.leadDriverName.min), Math.max(limits.passengerName.max, limits.leadDriverName.max)]);
  const driver = kindModule('car').travelerRules.passengerName;
  assert.deepEqual([driver.min, driver.max], [limits.leadDriverName.min, limits.leadDriverName.max]);
  for (const kind of ['hotel', 'flight']) assert.equal(kindModule(kind).travelerRules, undefined, `${kind} uses the default name rule`);
  // Boundaries, as the purchase path applies them.
  const name = length => 'A'.repeat(length);
  assert.equal(cleanName(name(limits.passengerName.max)), name(limits.passengerName.max));
  assert.throws(() => cleanName(name(limits.passengerName.max + 1)), { code: 'INVALID_TRAVELER' });
  assert.throws(() => travelerName(name(limits.passengerName.min - 1), kindModule('hotel')), { code: 'INVALID_TRAVELER' });
  assert.equal(travelerName(name(limits.leadDriverName.max), kindModule('car')), name(limits.leadDriverName.max));
  assert.throws(() => travelerName(name(limits.leadDriverName.max + 1), kindModule('car')), { code: 'INVALID_TRAVELER' });
  const email = length => 'a'.repeat(length - '@example.test'.length) + '@example.test';
  assert.equal(cleanEmail(email(limits.contactEmail.max)), email(limits.contactEmail.max));
  assert.throws(() => cleanEmail(email(limits.contactEmail.max + 1)), { code: 'INVALID_TRAVELER' });
  assert.equal(maxEmail, limits.accountEmail.max);
  assert.equal(constant('services/api/src/security/core.mjs', /const maxName = (\d+);/), limits.accountName.max);
  assert.equal(constant('services/api/src/security/travelers.mjs', /const maxRawPassword = (\d+);/), limits.password.rawMax);
  assert.equal(constant('services/api/src/security/travelers.mjs', /if \(length < (\d+)\) invalid\(/), limits.password.min);
  assert.equal(constant('services/api/src/security/travelers.mjs', /if \(length > (\d+)\) invalid\(/), limits.password.max);
  // Counts and pages.
  assert.equal(quoteBody({ ...hotelQuote, quantity: limits.quantity.max }, now).quantity, limits.quantity.max);
  for (const quantity of [limits.quantity.min - 1, limits.quantity.max + 1]) {
    assert.throws(() => quoteBody({ ...hotelQuote, quantity }, now), { code: 'INVALID_QUANTITY' }, String(quantity));
  }
  assert.equal(maxPageSize, limits.pageSize.max);
  assert.throws(() => catalogQuery('hotel', { limit: String(limits.pageSize.max + 1) }, now), { code: 'INVALID_PAGE' });
  assert.throws(() => catalogQuery('hotel', { limit: String(limits.pageSize.min - 1) }, now), { code: 'INVALID_PAGE' });
  for (const seats of [limits.carSeats.min, limits.carSeats.max]) catalogQuery('car', { ...car, seats: String(seats) }, now);
  for (const seats of [limits.carSeats.min - 1, limits.carSeats.max + 1]) {
    assert.throws(() => catalogQuery('car', { ...car, seats: String(seats) }, now), { code: 'INVALID_QUERY' }, String(seats));
  }
  assert.equal(maxRentalDays, limits.rentalDays.max);
  assert.deepEqual({ ...counterHours }, limits.counterHours);
  // Booking horizon (18 months), car pickups included: the last allowed start date passes, the next day does not.
  assert.equal(maxAheadDays, limits.bookingHorizonDays.max);
  const lastDay = new Date(Date.parse('2026-12-07T00:00:00Z') + limits.bookingHorizonDays.max * 86_400_000).toISOString().slice(0, 10);
  const dayAfter = new Date(Date.parse(lastDay + 'T00:00:00Z') + 86_400_000).toISOString().slice(0, 10);
  const dayAfterNext = new Date(Date.parse(lastDay + 'T00:00:00Z') + 2 * 86_400_000).toISOString().slice(0, 10);
  // now is 12:00 UTC, so "today" in the latest zone (UTC-12) is 2026-12-07.
  quoteBody({ ...hotelQuote, startDate: lastDay, endDate: dayAfter }, now);
  assert.throws(() => quoteBody({ ...hotelQuote, startDate: dayAfter, endDate: dayAfterNext }, now), { code: 'INVALID_DATES' });
  catalogQuery('car', { ...car, pickupDate: lastDay, dropoffDate: dayAfter }, now);
  assert.throws(() => catalogQuery('car', { ...car, pickupDate: dayAfter, dropoffDate: dayAfterNext }, now),
    error => error.code === 'INVALID_DATES' && error.details?.field === 'pickupDate');
  // Another kind's quote field is bounded, then ignored.
  quoteBody({ ...hotelQuote, origin: 'x'.repeat(limits.ignoredQuoteField.max) }, now);
  assert.throws(() => quoteBody({ ...hotelQuote, origin: 'x'.repeat(limits.ignoredQuoteField.max + 1) }, now), { code: 'INVALID_REQUEST' });
});

test('the web app mirrors limits.json', () => {
  const checkout = read('apps/web/src/features/checkout/checkout-form.tsx');
  const match = /checkoutLimits = \{ passengerNameMax: (\d+), contactEmailMax: (\d+) \}/.exec(checkout);
  assert.ok(match, 'checkout-form.tsx exports checkoutLimits');
  assert.deepEqual(match.slice(1).map(Number), [limits.passengerName.max, limits.contactEmail.max]);
  assert.equal(constant('apps/web/src/features/account/account-panel.tsx', /const passwordMinimum = (\d+);/), limits.password.min);
  assert.equal(constant('apps/web/src/features/cars/search-validation.ts', /export const maxAheadDays = (\d+);/), limits.bookingHorizonDays.max);
});

test('the mobile app mirrors limits.json', () => {
  const path = 'apps/mobile/lib/core/validation/field_rules.dart';
  assert.equal(constant(path, /static const nameMin = (\d+);/), limits.passengerName.min);
  assert.equal(constant(path, /static const nameMax = (\d+);/), limits.passengerName.max);
  assert.equal(constant(path, /static const emailMax = (\d+);/), limits.contactEmail.max);
  assert.equal(constant(path, /static const passwordMin = (\d+);/), limits.password.min);
  assert.equal(constant(path, /static const passwordMax = (\d+);/), limits.password.max);
  assert.equal(constant('apps/mobile/lib/features/cars/domain/rental_rules.dart', /static const maxAheadDays = (\d+);/), limits.bookingHorizonDays.max);
});

// ---------------------------------------------------------------------------------------------------------------
// Message parity (V11-MOB.2, PM decision 40): every inline message the two clients share, compared as written in
// both directions. Mobile: FieldMessages in apps/mobile/lib/core/validation/field_rules.dart and the string constants
// of RentalRules in apps/mobile/lib/features/cars/domain/rental_rules.dart. Web: fieldMessages, newPasswordShort and
// rentalMessages in apps/web/src/lib/field-messages.ts, which the web forms import. A rule one side has and the other
// lacks, a renamed rule or a changed word fails here; each constant must also be used by its app's rule code, and
// where the API words a rule, both clients must show the API's words.

const mobileRulesPath = 'apps/mobile/lib/core/validation/field_rules.dart';
const mobileRentalPath = 'apps/mobile/lib/features/cars/domain/rental_rules.dart';
const webMessagesPath = 'apps/web/src/lib/field-messages.ts';

/** The body of `<opener> { ... }` (balanced braces; strings and comments skipped), or null. */
function block(source, opener) {
  const start = source.indexOf(opener);
  if (start < 0) return null;
  let depth = 0;
  let quote = null;
  for (let i = source.indexOf('{', start + opener.length - 1); i < source.length; i++) {
    const char = source[i];
    if (quote) { if (char === '\\') i++; else if (char === quote) quote = null; continue; }
    if (char === '/' && source[i + 1] === '/') { i = source.indexOf('\n', i); if (i < 0) return null; continue; }
    if (char === '/' && source[i + 1] === '*') { i = source.indexOf('*/', i + 2) + 1; if (i <= 0) return null; continue; }
    if (char === '"' || char === "'" || char === '`') quote = char;
    else if (char === '{') depth++;
    else if (char === '}' && --depth === 0) return source.slice(source.indexOf('{', start + opener.length - 1) + 1, i);
  }
  return null;
}

/** Adjacent string literals at the start of `text` (Dart or TypeScript), decoded and joined; `{name}` marks an interpolation. */
function literals(text, { dart }) {
  const parts = [];
  let rest = text.trimStart();
  for (;;) {
    const raw = dart && rest.startsWith('r') && /^r['"]/.test(rest);
    const body = raw ? rest.slice(1) : rest;
    const quote = body[0];
    if (!['"', "'", ...(dart ? [] : ['`'])].includes(quote)) break;
    let value = '';
    let i = 1;
    for (; i < body.length && body[i] !== quote; i++) {
      const char = body[i];
      if (char === '\\' && !raw) {
        const next = body[++i];
        value += { n: '\n', t: '\t' }[next] ?? next;
      } else if (dart && !raw && char === '$') {
        const name = /^\$(?:\{(\w+)\}|(\w+))/.exec(body.slice(i));
        if (!name) throw new Error(`Unreadable Dart interpolation in ${body.slice(0, 60)}`);
        value += `{${name[1] ?? name[2]}}`;
        i += name[0].length - 1;
      } else if (!dart && quote === '`' && char === '$' && body[i + 1] === '{') {
        const end = body.indexOf('}', i);
        value += `{${body.slice(i + 2, end).trim()}}`;
        i = end;
      } else value += char;
    }
    if (body[i] !== quote) throw new Error(`Unterminated string literal: ${body.slice(0, 60)}`);
    parts.push(value);
    rest = body.slice(i + 1).trimStart();
    if (!dart || !/^r?['"]/.test(rest)) break;  // Dart joins adjacent literals; TypeScript has no such form
  }
  return parts.length ? { value: parts.join(''), rest } : null;
}

/** Dart `static const name = '...';` string constants and `static String name(int n) => '...';` templates of a class. */
function dartMessages(source, className) {
  const body = block(source, `abstract final class ${className} {`);
  assert.ok(body, `${className} is no longer an abstract final class in its file; update the message parity test`);
  const messages = {};
  const declaration = /static\s+(?:const\s+(\w+)\s*=|String\s+(\w+)\s*\(\s*int\s+\w+\s*\)\s*=>)/g;
  let match;
  while ((match = declaration.exec(body))) {
    const name = match[1] ?? match[2];
    const parsed = literals(body.slice(declaration.lastIndex), { dart: true });
    if (!parsed) continue;                                 // a number or another non-string constant
    assert.match(parsed.rest, /^;/, `${className}.${name}: a message must be one plain literal`);
    messages[name] = parsed.value;
  }
  return messages;
}

/** TypeScript `export const name = { key: "..." } as const;` entries and `export function name(n) { return `...`; }`. */
function webMessages(source) {
  const objects = {};
  for (const name of ['fieldMessages', 'rentalMessages']) {
    const body = block(source, `export const ${name} = {`);
    assert.ok(body, `${webMessagesPath} no longer exports ${name}; update the message parity test`);
    // Entries in order: `key: "literal",`, with comments between them. Anything else is refused, not skipped.
    const entries = {};
    let rest = body;
    for (;;) {
      rest = rest.replace(/^(?:\s+|\/\/[^\n]*|\/\*[\s\S]*?\*\/)+/, '');
      if (!rest) break;
      const key = /^(\w+)\s*:/.exec(rest);
      assert.ok(key, `${name}: unreadable entry at "${rest.slice(0, 40)}"`);
      const parsed = literals(rest.slice(key[0].length), { dart: false });
      assert.ok(parsed, `${name}.${key[1]} must be a plain string literal`);
      assert.match(parsed.rest, /^(,|$)/, `${name}.${key[1]}: a message must be one plain literal`);
      assert.ok(!(key[1] in entries), `${name}.${key[1]} is declared twice`);
      entries[key[1]] = parsed.value;
      rest = parsed.rest.replace(/^,/, '');
    }
    objects[name] = entries;
  }
  const templates = {};
  for (const found of source.matchAll(/export function (\w+)\(\s*(\w+)\s*:\s*number\s*\)\s*\{\s*return\s+/g)) {
    const parsed = literals(source.slice(found.index + found[0].length), { dart: false });
    assert.ok(parsed, `${found[1]} must return one template literal`);
    templates[found[1]] = parsed.value.replaceAll(`{${found[2]}}`, '{n}');
  }
  return { ...objects, templates };
}

/** Every difference between the two clients' shared messages, both directions. Placeholders compare as {n}. */
function messageParity({ fieldRules, rentalRules, web }) {
  const problems = [];
  const mobileField = dartMessages(fieldRules, 'FieldMessages');
  const mobileRental = dartMessages(rentalRules, 'RentalRules');
  const parsedWeb = webMessages(web);
  const normalize = text => text.replace(/\{\w+\}/g, '{n}');
  const webField = { ...parsedWeb.fieldMessages, ...parsedWeb.templates };
  const compare = (group, mobile, webSide) => {
    for (const key of Object.keys(mobile)) {
      if (!(key in webSide)) problems.push(`${group}.${key}: mobile has it, the web does not`);
      else if (normalize(mobile[key]) !== normalize(webSide[key])) problems.push(`${group}.${key}: mobile "${mobile[key]}" but web "${webSide[key]}"`);
    }
    for (const key of Object.keys(webSide)) if (!(key in mobile)) problems.push(`${group}.${key}: the web has it, mobile does not`);
  };
  compare('FieldMessages', mobileField, webField);
  compare('RentalRules', mobileRental, parsedWeb.rentalMessages);
  return { problems, mobileField, mobileRental, web: parsedWeb };
}

const sources = () => ({ fieldRules: read(mobileRulesPath), rentalRules: read(mobileRentalPath), web: read(webMessagesPath) });

/**
 * Source with its comments dropped, so a constant named only in a comment (a Dart doc reference such as
 * `/// Returns [FieldMessages.x]`, a JSDoc line, or a trailing `// same text as fieldMessages.x` beside a hard-coded
 * literal) does not count as used. Whole-line `//`, `///`, `/*` and ` * ` lines go; a trailing `//` comment (after
 * whitespace, outside any string on that line, so `'https://…'` and "driver's" are read correctly) goes too. A string
 * left open at the end of a line keeps the rest of that line: where unsure it keeps code, never cuts it.
 */
function codeOnly(source) {
  return source.split('\n').map(line => {
    if (/^\s*(?:\/\/|\/\*|\*)/.test(line)) return '';
    let quote = null;
    for (let i = 0; i < line.length; i++) {
      const char = line[i];
      if (quote) { if (char === '\\') i++; else if (char === quote) quote = null; continue; }
      if (char === '"' || char === "'" || char === '`') quote = char;
      else if (char === '/' && line[i + 1] === '/' && i > 0 && /\s/.test(line[i - 1])) return line.slice(0, i);
    }
    return line;
  }).join('\n');
}

test('message parity (decision 40): every shared message is worded the same on mobile and the web, both directions', () => {
  const { problems, mobileField, mobileRental, web } = messageParity(sources());
  assert.deepEqual(problems, []);
  // The groups are the full shared set, not an accidentally empty parse.
  assert.ok(Object.keys(mobileField).length >= 27, `FieldMessages has ${Object.keys(mobileField).length} messages`);
  assert.equal(Object.keys(mobileRental).length, 8, 'RentalRules has 8 car search messages');
  assert.equal(mobileField.newPasswordShort, 'Use at least 15 characters: {more} more to go.');
  assert.equal(web.templates.newPasswordShort, 'Use at least 15 characters: {n} more to go.');
});

test('message parity (decision 40): each shared message is used by its client\'s rule code', () => {
  const { mobileField, mobileRental, web } = messageParity(sources());
  const files = (folder, pattern, skip) => {
    const found = [];
    const walk = dir => {
      for (const entry of readdirSync(join(root, dir), { withFileTypes: true })) {
        const path = `${dir}/${entry.name}`;
        if (entry.isDirectory()) walk(path);
        else if (pattern.test(entry.name) && !skip.test(entry.name)) found.push(codeOnly(read(path)));
      }
    };
    walk(folder);
    return found.join('\n');
  };
  const webCode = files('apps/web/src', /\.tsx?$/, /\.test\.tsx?$|^field-messages\.ts$/);
  const mobileCode = files('apps/mobile/lib', /\.dart$/, /^$/);
  const rentalBody = codeOnly(block(read(mobileRentalPath), 'abstract final class RentalRules {'));
  // Explicit exceptions, each with the web test that pins the composed text to the shared constant.
  const composedOnWeb = {
    // hotels/search-validation.ts missingProblem builds "Enter a destination." (and its longer forms) from its copy
    // table; field-messages.test.ts asserts the one-field sentence equals fieldMessages.destinationMissing.
    destinationMissing: ['apps/web/src/lib/field-messages.test.ts', 'missingProblem("hotels", ["destination"])?.message).toBe(fieldMessages.destinationMissing)'],
  };
  for (const [key, [path, pin]] of Object.entries(composedOnWeb)) assert.ok(read(path).includes(pin), `${key}: ${path} no longer pins the composed text`);
  const unused = [
    ...Object.keys(web.fieldMessages).filter(key => !(key in composedOnWeb) && !new RegExp(`\\bfieldMessages\\.${key}\\b`).test(webCode)).map(key => `web fieldMessages.${key}`),
    ...Object.keys(web.rentalMessages).filter(key => !new RegExp(`\\brentalMessages\\.${key}\\b`).test(webCode)).map(key => `web rentalMessages.${key}`),
    ...Object.keys(web.templates).filter(key => !new RegExp(`\\b${key}\\(`).test(webCode)).map(key => `web ${key}()`),
    ...Object.keys(mobileField).filter(key => !new RegExp(`\\bFieldMessages\\.${key}\\b`).test(mobileCode)).map(key => `mobile FieldMessages.${key}`),
    // RentalRules uses its own constants unqualified: count uses past the declaration.
    ...Object.keys(mobileRental).filter(key => (rentalBody.match(new RegExp(`\\b${key}\\b`, 'g')) ?? []).length < 2
      && !new RegExp(`\\bRentalRules\\.${key}\\b`).test(mobileCode)).map(key => `mobile RentalRules.${key}`),
  ];
  assert.deepEqual(unused, [], 'Shared messages no rule shows');
});

test('message parity (decision 40): where the API words a rule, both clients show the API\'s words', () => {
  const { mobileField, mobileRental } = messageParity(sources());
  // Lead driver: the API refuses any other name (hidden characters, over 80) with its travelerRules message.
  assert.equal(mobileField.leadDriverInvalid, kindModule('car').travelerRules.passengerName.message);
  assert.match(mobileField.leadDriverMissing, /^Enter the lead driver's name as it appears on their licence\.$/);
  assert.ok(kindModule('car').travelerRules.passengerName.message.startsWith(mobileField.leadDriverMissing.slice(0, -1)),
    'The missing-name text is the API wording without its limit');
  assert.ok(read('services/api/src/security/travelers.mjs').includes(`invalid('${mobileField.newPasswordLong}')`), 'password too long');
  // Hotel destination over the limit (PM decision 50): the API's refusal, word for word, on both clients.
  assert.equal(mobileField.destinationLong, apiDestinationRule().message);
  // Car search: the API's refusals (kinds/car.mjs and validation/dates.mjs), counter hours from the shared limits.
  const carSource = read('services/api/src/integrations/travel/kinds/car.mjs') + read('services/api/src/validation/dates.mjs');
  for (const [key, text] of Object.entries(mobileRental)) {
    if (key === 'counterHours') assert.equal(text, `Pick-up counters are open ${counterHours.open}–${counterHours.close} local time.`);
    else assert.ok(carSource.includes(`'${text}'`), `RentalRules.${key} is not the API's wording: "${text}"`);
  }
});

test('message parity catches drift in either direction (in-memory mutations of the real sources)', () => {
  const real = sources();
  const mutate = (key, from, to) => ({ ...real, [key]: real[key].replace(from, to) });
  const problems = changed => messageParity(changed).problems;
  // A changed word on mobile, a changed word on the web, a car message changed on one side.
  assert.deepEqual(problems(mutate('fieldRules', "'Enter a destination.'", "'Enter your destination.'")),
    ['FieldMessages.destinationMissing: mobile "Enter your destination." but web "Enter a destination."']);
  assert.deepEqual(problems(mutate('web', '"Enter your password."', '"Type your password."')),
    ['FieldMessages.signInPasswordMissing: mobile "Enter your password." but web "Type your password."']);
  assert.deepEqual(problems(mutate('rentalRules', "'Choose a drop-off after pick-up.'", "'Choose a drop-off time after pick-up.'")),
    ['RentalRules.dropoffOrder: mobile "Choose a drop-off time after pick-up." but web "Choose a drop-off after pick-up."']);
  // A rule only one side has, each way, and a renamed rule.
  assert.deepEqual(problems(mutate('fieldRules', 'abstract final class FieldMessages {', "abstract final class FieldMessages {\n  static const extraRule = 'Only on mobile.';")),
    ['FieldMessages.extraRule: mobile has it, the web does not']);
  assert.deepEqual(problems(mutate('web', 'export const fieldMessages = {', 'export const fieldMessages = {\n  extraRule: "Only on the web.",')),
    ['FieldMessages.extraRule: the web has it, mobile does not']);
  assert.deepEqual(problems(mutate('web', 'leadDriverMissing:', 'driverMissing:')),
    ['FieldMessages.leadDriverMissing: mobile has it, the web does not', 'FieldMessages.driverMissing: the web has it, mobile does not']);
  // The old mobile lead-driver wording (before decision 40) is caught.
  assert.deepEqual(problems(mutate('fieldRules', `"Enter the lead driver's name as it appears on their licence."`,
    `"Enter the lead driver's name as it appears on their licence (up to 80 characters)."`)),
  [`FieldMessages.leadDriverMissing: mobile "Enter the lead driver's name as it appears on their licence (up to 80 characters)." but web "Enter the lead driver's name as it appears on their licence."`]);
  // The password template's fixed text, either side.
  assert.deepEqual(problems(mutate('web', '`Use at least 15 characters: ${more} more to go.`', '`Use at least 15 characters (${more} more).`')),
    ['FieldMessages.newPasswordShort: mobile "Use at least 15 characters: {more} more to go." but web "Use at least 15 characters ({n} more)."']);
  // PM decision 50: the destination length sentence, changed on mobile, and missing on the web.
  assert.deepEqual(problems(mutate('fieldRules', "'Enter a destination of up to 100 characters.'", "'Enter a destination of up to 100 letters.'")),
    ['FieldMessages.destinationLong: mobile "Enter a destination of up to 100 letters." but web "Enter a destination of up to 100 characters."']);
  assert.deepEqual(problems(mutate('web', /\n\s*destinationLong: "[^"]*",/, '')), ['FieldMessages.destinationLong: mobile has it, the web does not']);
  // A message that is not one plain literal is refused rather than read wrongly.
  assert.throws(() => messageParity(mutate('web', '"Enter a destination."', '"Enter a " + "destination."')), /plain literal/);
});

test('message parity: a constant named only in a comment does not count as used (independent review, allowed and denied)', () => {
  const uses = (source, name) => new RegExp(`\\b${name.replace('.', '\\.')}\\b`).test(codeOnly(source));
  // Denied: a hard-coded literal with the constant named only in a comment beside or above it.
  for (const commented of [
    '  // Same text as fieldMessages.leadDriverMissing.\n  missing: "Enter the lead driver\'s name as it appears on their licence.",',
    '  missing: "Enter the lead driver\'s name as it appears on their licence.", // fieldMessages.leadDriverMissing',
    '/**\n * Shows fieldMessages.leadDriverMissing.\n */\nconst missing = "Enter a name.";',
    '/* fieldMessages.leadDriverMissing */\nconst missing = "Enter a name.";',
  ]) assert.equal(uses(commented, 'fieldMessages.leadDriverMissing'), false, commented);
  for (const commented of [
    '  /// Returns [FieldMessages.travelerNameShort] for a short name.\n  static String? name(String raw) => \'Too short.\';',
    '    if (value.isEmpty) return \'Too short.\'; // FieldMessages.travelerNameShort',
  ]) assert.equal(uses(commented, 'FieldMessages.travelerNameShort'), false, commented);
  // Allowed: real references stay, also after a string holding "//" and before a trailing comment.
  for (const [code, name] of [
    ['  missing: fieldMessages.leadDriverMissing,', 'fieldMessages.leadDriverMissing'],
    ['const help = "https://example.test/help"; const missing = fieldMessages.leadDriverMissing; // the API wording', 'fieldMessages.leadDriverMissing'],
    ["    if (value.length < nameMin) return FieldMessages.travelerNameShort; // 2 characters", 'FieldMessages.travelerNameShort'],
    ["    final link = 'https://example.test'; return FieldMessages.travelerNameShort;", 'FieldMessages.travelerNameShort'],
  ]) assert.equal(uses(code, name), true, code);
});

/** The API's hotel destination rule, read from its behaviour: the longest accepted length and the refusal it gives past it. */
function apiDestinationRule() {
  const parse = destination => kindModule('hotel').parseSearch({ destination });
  let max = 0;
  while (max < 1000) { try { parse('B'.repeat(max + 1)); max += 1; } catch { break; } }
  let refusal;
  try { parse('B'.repeat(max + 1)); } catch (error) { refusal = error; }
  assert.ok(refusal, 'The API refuses no hotel destination length up to 1000 characters');
  return { max, code: refusal.code, field: refusal.details?.field, message: refusal.message };
}

test('hotel destination length (PM decision 50): the API, the web and mobile share the limit and the API\'s sentence', () => {
  const api = apiDestinationRule();
  assert.deepEqual({ ...api, message: undefined }, { max: 100, code: 'INVALID_QUERY', field: 'destination', message: undefined });
  assert.equal(api.message, 'Enter a destination of up to 100 characters.');
  assert.equal(Number(/up to (\d+) characters/.exec(api.message)?.[1]), api.max, 'the sentence names the limit the API enforces');
  // Both clients enforce the same number and show the same sentence (both directions are in the message parity test).
  assert.equal(constant('apps/web/src/features/hotels/search-validation.ts', /export const maxDestinationLength = (\d+);/), api.max);
  assert.equal(constant(mobileRulesPath, /static const destinationMax = (\d+);/), api.max);
  const { mobileField, web } = messageParity(sources());
  assert.equal(web.fieldMessages.destinationLong, api.message);
  assert.equal(mobileField.destinationLong, api.message);
  // Each client's rule returns the constant (the used-in-code test checks the reference; these pin where).
  assert.match(codeOnly(read('apps/web/src/features/hotels/search-validation.ts')), /> maxDestinationLength\)[\s\S]{0,40}fieldMessages\.destinationLong/);
  assert.match(codeOnly(read(mobileRulesPath)), /value\.length > destinationMax\) return FieldMessages\.destinationLong;/);
  // Flight and car places are chosen, not typed: three-letter airport codes and supported counters (PM decision 50
  // checked them; no free-text length rule there for the clients to mirror).
  const searchValidation = read('apps/web/src/features/hotels/search-validation.ts');
  assert.match(searchValidation, /airportPattern = \/\^\[A-Z\]\{3\}\$\//);
});

// ---------------------------------------------------------------------------------------------------------------
// Wave 2l (PM decisions 53 to 56 and 59).

const webHttpPath = 'apps/web/src/lib/http.ts';
const mobileFailurePath = 'apps/mobile/lib/core/travel_failure.dart';
const bookingsServicePath = 'services/api/src/modules/bookings/service.mjs';
const servicingServicePath = 'services/api/src/modules/servicing/service.mjs';
const hiddenSentence = 'Remove hidden characters from the destination.';

/** `key: "literal",` entries of a TypeScript `export const <name> = { ... } as const;` object, or null when absent. */
function webObject(source, name) {
  const body = block(source, `export const ${name} = {`);
  if (body === null) return null;
  const entries = {};
  let rest = body;
  for (;;) {
    rest = rest.replace(/^(?:\s+|\/\/[^\n]*|\/\*[\s\S]*?\*\/)+/, '');
    if (!rest) break;
    const key = /^(\w+)\s*:/.exec(rest);
    assert.ok(key, `${name}: unreadable entry at "${rest.slice(0, 40)}"`);
    const parsed = literals(rest.slice(key[0].length), { dart: false });
    assert.ok(parsed, `${name}.${key[1]} must be a plain string literal`);
    assert.match(parsed.rest, /^(,|$)/, `${name}.${key[1]}: a message must be one plain literal`);
    entries[key[1]] = parsed.value;
    rest = parsed.rest.replace(/^,/, '');
  }
  return entries;
}

/** The `static const <name>Message = '...';` sentences of the mobile TravelFailure class. */
function mobileFailureMessages(source) {
  const body = block(source, 'class TravelFailure implements Exception {');
  assert.ok(body, `${mobileFailurePath} no longer declares class TravelFailure; update this parity test`);
  const messages = {};
  const declaration = /static\s+const\s+(\w+Message)\s*=/g;
  let match;
  while ((match = declaration.exec(body))) {
    const parsed = literals(body.slice(declaration.lastIndex), { dart: true });
    assert.ok(parsed, `TravelFailure.${match[1]} must be a plain string literal`);
    assert.match(parsed.rest, /^;/, `TravelFailure.${match[1]}: a message must be one plain literal`);
    messages[match[1]] = parsed.value;
  }
  return messages;
}

/** The API's own message for a 409 the purchase raises, e.g. QUOTE_USED, read from the bookings service source. */
function apiConflictMessage(service, code) {
  return new RegExp(`new ServiceError\\('${code}', 409, '([^']+)'\\)`).exec(service)?.[1] ?? null;
}

// The sentences each client shows for these failures. Web failureMessages key, mobile TravelFailure constant.
const failurePairs = [['rateLimited', 'rateLimitedMessage'], ['rateLimitedWait', 'rateLimitedWaitMessage'],
  ['providerUnavailable', 'providerUnavailableMessage']];
// Mobile terminal states that must read the API's own sentence (PM decision 59). The web shows the server's message.
const apiConflicts = [['QUOTE_USED', 'quoteUsedMessage'], ['IDEMPOTENCY_CONFLICT', 'idempotencyConflictMessage']];
// Mobile sentences for the API's own servicing refusals (PM decision 80), read from the servicing service.
const servicingRefusals = [['CANCELLATION_DEADLINE', 'cancellationDeadlineMessage']];

/** Every difference between the web, mobile and API failure sentences, both directions. */
function failureParity({ http, failure, service, servicing }) {
  const problems = [];
  const web = webObject(http, 'failureMessages');
  if (web === null) return { problems: [`${webHttpPath} no longer exports failureMessages`], web: {}, mobile: {} };
  const mobile = mobileFailureMessages(failure);
  for (const [webKey, mobileKey] of failurePairs) {
    if (!(webKey in web)) problems.push(`failureMessages.${webKey}: mobile has ${mobileKey}, the web does not`);
    if (!(mobileKey in mobile)) problems.push(`TravelFailure.${mobileKey}: the web has failureMessages.${webKey}, mobile does not`);
    if (webKey in web && mobileKey in mobile && web[webKey] !== mobile[mobileKey]) {
      problems.push(`${webKey}: mobile "${mobile[mobileKey]}" but web "${web[webKey]}"`);
    }
  }
  for (const [code, mobileKey] of apiConflicts) {
    const api = apiConflictMessage(service, code);
    if (api === null) problems.push(`${code}: the API no longer raises it as a 409 with a plain message`);
    else if (!(mobileKey in mobile)) problems.push(`TravelFailure.${mobileKey}: missing; mobile must show the API's ${code} sentence`);
    else if (mobile[mobileKey] !== api) problems.push(`${code}: mobile "${mobile[mobileKey]}" but the API "${api}"`);
  }
  for (const [code, mobileKey] of servicingRefusals) {
    const api = apiConflictMessage(servicing, code);
    if (api === null) problems.push(`${code}: the API no longer raises it as a 409 with a plain message`);
    else if (!(mobileKey in mobile)) problems.push(`TravelFailure.${mobileKey}: missing; mobile must show the API's ${code} sentence`);
    else if (mobile[mobileKey] !== api) problems.push(`${code}: mobile "${mobile[mobileKey]}" but the API "${api}"`);
  }
  const known = new Set([...failurePairs.map(([, key]) => key), ...apiConflicts.map(([, key]) => key),
    ...servicingRefusals.map(([, key]) => key)]);
  for (const key of Object.keys(mobile)) if (!known.has(key)) problems.push(`TravelFailure.${key}: not compared with the web or the API`);
  const webKnown = new Set(failurePairs.map(([key]) => key));
  for (const key of Object.keys(web)) if (!webKnown.has(key)) problems.push(`failureMessages.${key}: not compared with mobile`);
  return { problems, web, mobile };
}

const failureSources = () => ({ http: read(webHttpPath), failure: read(mobileFailurePath), service: read(bookingsServicePath),
  servicing: read(servicingServicePath) });

test('failure sentences (PM decisions 53, 54 and 59): the web, mobile and the API agree, both directions', () => {
  const { problems, web, mobile } = failureParity(failureSources());
  assert.deepEqual(problems, []);
  assert.deepEqual(web, {
    rateLimited: 'Too many attempts. Wait a few minutes, then try again.',
    rateLimitedWait: 'Too many attempts.',
    providerUnavailable: 'Our travel partner is not answering. Try again in a moment.',
  });
  assert.equal(mobile.quoteUsedMessage, 'This quote already belongs to a booking. Check My Trips.');
  assert.equal(mobile.idempotencyConflictMessage, 'This purchase key already belongs to a different request.');
  assert.equal(mobile.cancellationDeadlineMessage, 'The cancellation deadline has passed.');
  // Each client's code shows the constants where the decisions say (comments do not count).
  const failure = codeOnly(read(mobileFailurePath));
  // A 429 with Retry-After (the rate_limited throttle and the too_many_attempts password lock, whose trusted "Wait 15
  // minutes" would contradict the countdown) reads rateLimitedWaitMessage before any server detail (independent review).
  assert.match(failure, /retryAfter != null && _countdownCodes\.contains\(code\)\s*\?\s*rateLimitedWaitMessage\s*:\s*detail \?\? messageForCode\(code\)/);
  assert.match(failure, /static const _countdownCodes = \{'rate_limited', 'too_many_attempts'\};/);
  assert.match(failure, /'too_many_attempts' \|\| 'rate_limited' => rateLimitedMessage,/);
  assert.match(failure, /'provider_unavailable' => providerUnavailableMessage,/);
  assert.match(failure, /'quote_used' => quoteUsedMessage,/);
  assert.match(failure, /'idempotency_conflict' => idempotencyConflictMessage,/);
  assert.match(failure, /'cancellation_deadline' => cancellationDeadlineMessage,/);
  const http = codeOnly(read(webHttpPath));
  assert.match(http, /error\.code === "PROVIDER_UNAVAILABLE"\) return failureMessages\.providerUnavailable;/);
  // A countdownCodes refusal with Retry-After reads the short sentence (PM decisions 53 and 62); RATE_LIMITED without it
  // asks to wait.
  assert.match(http, /error\.retryAfter && countdownCodes\.includes\(error\.code\)\) return failureMessages\.rateLimitedWait;/);
  assert.match(http, /error\.code === "RATE_LIMITED"\) return failureMessages\.rateLimited;/);
  // Every web surface with a Retry-After countdown words its notice with countdownMessage.
  for (const path of ['apps/web/src/features/checkout/checkout-form.tsx', 'apps/web/src/features/account/account-panel.tsx']) {
    const code = codeOnly(read(path));
    assert.match(code, /useRetryCountdown\(\)/, path);
    assert.match(code, /countdownMessage\(error\)/, path);
  }
  assert.doesNotMatch(codeOnly(read('apps/web/src/features/checkout/checkout-form.tsx')), /setError\(message\(error\)\)/,
    'checkout shows a Retry-After countdown: its notices go through countdownMessage');
});

test('failure sentences catch drift on each side (in-memory mutations of the real sources)', () => {
  const real = failureSources();
  const mutate = (key, from, to) => {
    const next = real[key].replace(from, to);
    assert.notEqual(next, real[key], `mutation did not apply: ${from}`);
    return { ...real, [key]: next };
  };
  const problems = changed => failureParity(changed).problems;
  assert.deepEqual(problems(mutate('failure', "rateLimitedWaitMessage = 'Too many attempts.'", "rateLimitedWaitMessage = 'Too many tries.'")),
    ['rateLimitedWait: mobile "Too many tries." but web "Too many attempts."']);
  assert.deepEqual(problems(mutate('http', 'providerUnavailable: "Our travel partner is not answering. Try again in a moment."',
    'providerUnavailable: "Our partner is not answering. Try again in a moment."')),
  ['providerUnavailable: mobile "Our travel partner is not answering. Try again in a moment." but web "Our partner is not answering. Try again in a moment."']);
  assert.deepEqual(problems(mutate('http', /\n\s*rateLimited: "[^"]*",/, '')), ['failureMessages.rateLimited: mobile has rateLimitedMessage, the web does not']);
  assert.deepEqual(problems(mutate('failure', 'static const providerUnavailableMessage =', 'static const partnerDownMessage =')), [
    'TravelFailure.providerUnavailableMessage: the web has failureMessages.providerUnavailable, mobile does not',
    'TravelFailure.partnerDownMessage: not compared with the web or the API',
  ]);
  assert.deepEqual(problems(mutate('http', 'export const failureMessages = {', 'export const failureMessages = {\n  extra: "Only on the web.",')),
    ['failureMessages.extra: not compared with mobile']);
  // PM decision 59: the old mobile wording, or a reworded API, is caught.
  assert.deepEqual(problems(mutate('failure', "'This quote already belongs to a booking. Check My Trips.'", "'This quote belongs to a booking. Check My Trips.'")),
    ['QUOTE_USED: mobile "This quote belongs to a booking. Check My Trips." but the API "This quote already belongs to a booking. Check My Trips."']);
  assert.deepEqual(problems(mutate('service', "'This purchase key already belongs to a different request.'", "'This key belongs to another purchase.'")),
    ['IDEMPOTENCY_CONFLICT: mobile "This purchase key already belongs to a different request." but the API "This key belongs to another purchase."']);
  assert.deepEqual(problems(mutate('http', 'export const failureMessages = {', 'export const otherMessages = {')),
    [`${webHttpPath} no longer exports failureMessages`]);
  // PM decision 80: the deadline sentence drifting on either side, or the mobile constant going, is caught.
  assert.deepEqual(problems(mutate('failure', "'The cancellation deadline has passed.'", "'The deadline has passed.'")),
    ['CANCELLATION_DEADLINE: mobile "The deadline has passed." but the API "The cancellation deadline has passed."']);
  assert.deepEqual(problems(mutate('servicing', "'CANCELLATION_DEADLINE', 409, 'The cancellation deadline has passed.'",
    "'CANCELLATION_DEADLINE', 409, 'Cancellation is closed.'")),
  ['CANCELLATION_DEADLINE: mobile "The cancellation deadline has passed." but the API "Cancellation is closed."']);
  assert.deepEqual(problems(mutate('failure', 'static const cancellationDeadlineMessage =', 'static const deadlineMessage =')), [
    "TravelFailure.cancellationDeadlineMessage: missing; mobile must show the API's CANCELLATION_DEADLINE sentence",
    'TravelFailure.deadlineMessage: not compared with the web or the API',
  ]);
});

// PM decision 62: the web sign-in and create-account lock (TOO_MANY_ATTEMPTS) with Retry-After reads "Too many attempts."
// beside the countdown, as mobile does; without Retry-After each client keeps its own sentence.
const webAccountPath = 'apps/web/src/features/account/account-panel.tsx';

/** The web's countdownCodes (wire codes) and the mobile TravelFailure._countdownCodes (lowercase), or null when absent. */
function countdownCodeLists({ http, failure }) {
  const web = /export const countdownCodes: readonly string\[\] = \[([^\]]*)\];/.exec(codeOnly(http));
  const mobile = /static const _countdownCodes = \{([^}]*)\};/.exec(codeOnly(failure));
  const list = (match, quote) => match ? [...match[1].matchAll(new RegExp(`${quote}([A-Za-z_]+)${quote}`, 'g'))].map(m => m[1]) : null;
  return { web: list(web, '"'), mobile: list(mobile, "'") };
}

/** Every way the web and mobile disagree on which refusals read "Too many attempts." beside a countdown. */
function countdownParity({ http, failure, account }) {
  const problems = [];
  const { web, mobile } = countdownCodeLists({ http, failure });
  if (web === null) return [`${webHttpPath} no longer exports countdownCodes`];
  if (mobile === null) return [`${mobileFailurePath} no longer declares TravelFailure._countdownCodes`];
  const wire = new Set(web.map(code => code.toLowerCase()));
  for (const code of mobile) if (!wire.has(code)) problems.push(`${code}: mobile reads "Too many attempts." beside its countdown, the web does not`);
  for (const code of web) if (!mobile.includes(code.toLowerCase())) problems.push(`${code}: the web reads "Too many attempts." beside its countdown, mobile does not`);
  // The sign-in and create-account notice: only a lock WITHOUT Retry-After keeps its own sentence; everything else,
  // a lock with Retry-After included, goes through countdownMessage.
  const auth = block(codeOnly(account), 'export function authErrorMessage(error: unknown) {');
  if (auth === null) return [...problems, `${webAccountPath} no longer declares authErrorMessage`];
  const lock = /if \(error instanceof ApiError && error\.code === "TOO_MANY_ATTEMPTS"([^)]*)\) \{/.exec(auth);
  if (lock && !/&& !error\.retryAfter$/.test(lock[1])) problems.push('authErrorMessage words a TOO_MANY_ATTEMPTS lock with Retry-After itself');
  if (!/return countdownMessage\(error\);\s*$/.test(auth)) problems.push('authErrorMessage does not end with countdownMessage(error)');
  return problems;
}

const countdownSources = () => ({ http: read(webHttpPath), failure: read(mobileFailurePath), account: read(webAccountPath) });

test('decision 62: the web sign-in and create-account lock with Retry-After reads like mobile (allowed)', () => {
  const real = countdownSources();
  assert.deepEqual(countdownParity(real), []);
  assert.deepEqual(countdownCodeLists(real), { web: ['RATE_LIMITED', 'TOO_MANY_ATTEMPTS'], mobile: ['rate_limited', 'too_many_attempts'] });
  // Both clients word that notice with the same shared constant (failure sentences test: rateLimitedWait), and both
  // sign-in forms show the countdown next to it.
  const account = codeOnly(real.account);
  assert.equal((account.match(/setError\(authErrorMessage\(error\), startWait\(retry, error\)\);/g) ?? []).length, 2, 'sign-in and create account');
  assert.equal((account.match(/<RetryNote id="(signin|create)-retry"/g) ?? []).length, 2);
  // Without Retry-After the web keeps its lock sentence and mobile its trusted server sentence or rateLimitedMessage.
  assert.match(account, /"Too many sign-in attempts\. Password sign-in is paused for this account\. Try again later\."/);
  assert.doesNotMatch(account, /"Too many sign-in attempts\. Password sign-in is paused for this account\."/, 'the old with-Retry-After sentence is gone');
  assert.match(codeOnly(real.failure), /'too_many_attempts' \|\| 'rate_limited' => rateLimitedMessage,/);
});

test('decision 62: drift in either client, or a lock worded apart from the countdown, is caught (denied)', () => {
  const real = countdownSources();
  const mutate = (key, from, to) => {
    const next = real[key].replace(from, to);
    assert.notEqual(next, real[key], `mutation did not apply: ${from}`);
    return { ...real, [key]: next };
  };
  assert.deepEqual(countdownParity(mutate('http', '["RATE_LIMITED", "TOO_MANY_ATTEMPTS"]', '["RATE_LIMITED"]')),
    ['too_many_attempts: mobile reads "Too many attempts." beside its countdown, the web does not']);
  assert.deepEqual(countdownParity(mutate('failure', "_countdownCodes = {'rate_limited', 'too_many_attempts'}", "_countdownCodes = {'rate_limited'}")),
    ['TOO_MANY_ATTEMPTS: the web reads "Too many attempts." beside its countdown, mobile does not']);
  assert.deepEqual(countdownParity(mutate('http', '["RATE_LIMITED", "TOO_MANY_ATTEMPTS"]', '["RATE_LIMITED", "TOO_MANY_ATTEMPTS", "SERVICE_BUSY"]')),
    ['SERVICE_BUSY: the web reads "Too many attempts." beside its countdown, mobile does not']);
  // The wave 2l wording (a sentence of its own beside the countdown) is caught.
  assert.deepEqual(countdownParity(mutate('account', 'error.code === "TOO_MANY_ATTEMPTS" && !error.retryAfter) {', 'error.code === "TOO_MANY_ATTEMPTS") {')),
    ['authErrorMessage words a TOO_MANY_ATTEMPTS lock with Retry-After itself']);
  assert.deepEqual(countdownParity(mutate('account', 'return countdownMessage(error);\n}', 'return message(error);\n}')),
    ['authErrorMessage does not end with countdownMessage(error)']);
  assert.deepEqual(countdownParity(mutate('http', 'export const countdownCodes', 'export const waitCodes')), [`${webHttpPath} no longer exports countdownCodes`]);
});

/** The API's sentence for a hidden character in the hotel destination, read from its behaviour. */
function apiHiddenRule(field = 'destination', value = 'Belize​City') {
  try { kindModule('hotel').parseSearch({ [field]: value }); } catch (error) {
    return { code: error.code, status: error.status, field: error.details?.field, message: error.message };
  }
  return null;
}

/** Where either client's hidden-character sentence differs from the API's. */
function hiddenWordingProblems({ mobileField, web }, apiMessage) {
  const problems = [];
  if (mobileField.destinationHidden !== apiMessage) problems.push(`mobile FieldMessages.destinationHidden "${mobileField.destinationHidden}" but the API "${apiMessage}"`);
  if (web.fieldMessages.destinationHidden !== apiMessage) problems.push(`web fieldMessages.destinationHidden "${web.fieldMessages.destinationHidden}" but the API "${apiMessage}"`);
  return problems;
}

// PM decision 129 (17), with decision 53: a 429 RATE_LIMITED on a surface without a Retry-After countdown reads
// "Too many attempts. Wait a few minutes, then try again." on the web as on mobile, never the API's own "Too many
// requests. Try again in N seconds.". A 429 whose body names no code is the throttle on both clients.
/** Every way the web and mobile disagree on the non-countdown 429 wording. */
function nonCountdownParity({ http, failure }) {
  const problems = [];
  const web = codeOnly(http);
  const mobile = codeOnly(failure);
  const message = /export function message\(error: unknown\) \{([\s\S]*?)\n\}/.exec(web);
  if (!message) return [`${webHttpPath} no longer exports message(error)`];
  const rateLine = message[1].search(/error\.code === "RATE_LIMITED"\) return failureMessages\.rateLimited;/);
  if (rateLine < 0) problems.push('web message() does not word RATE_LIMITED as failureMessages.rateLimited');
  else if (rateLine > message[1].search(/error\.message/)) problems.push('web message() shows the server\'s text before the RATE_LIMITED sentence');
  if (/retryAfter/.test(message[1])) problems.push('web message() depends on Retry-After: a surface without a countdown must ask to wait');
  if (!/response\.status === 429 \? "RATE_LIMITED"/.test(web)) problems.push('web decodeResponse does not read a code-less 429 as RATE_LIMITED');
  if (!/'too_many_attempts' \|\| 'rate_limited' => rateLimitedMessage,/.test(mobile)) problems.push('mobile messageForCode does not word rate_limited as rateLimitedMessage');
  if (!/429 => 'rate_limited',/.test(mobile)) problems.push('mobile defaultCodeForStatus does not read a code-less 429 as rate_limited');
  const trusted = /static const _trustedServerMessages = \{([\s\S]*?)\};/.exec(mobile);
  if (trusted && /'Too many requests/.test(trusted[1])) problems.push('mobile trusts the API\'s RATE_LIMITED text');
  return problems;
}

const nonCountdownSources = () => ({ http: read(webHttpPath), failure: read(mobileFailurePath) });

test('decision 129 (17): a 429 without a countdown reads the wait sentence on the web as on mobile (allowed)', () => {
  assert.deepEqual(nonCountdownParity(nonCountdownSources()), []);
  // The API's own throttle text is the one both clients replace.
  assert.match(read('services/api/src/security/throttle.mjs'), /httpError\(429, 'RATE_LIMITED',\s*`Too many requests\. Try again in /);
});

test('decision 129 (17): drift in either client is caught (denied, in-memory mutations of the real sources)', () => {
  const real = nonCountdownSources();
  const mutate = (key, from, to) => {
    const next = real[key].replace(from, to);
    assert.notEqual(next, real[key], `mutation did not apply: ${from}`);
    return { ...real, [key]: next };
  };
  assert.deepEqual(nonCountdownParity(mutate('http', /\n\s*if \(error instanceof ApiError && error\.code === "RATE_LIMITED"\) return failureMessages\.rateLimited;/, '')),
    ['web message() does not word RATE_LIMITED as failureMessages.rateLimited']);
  assert.deepEqual(nonCountdownParity(mutate('http', 'error.code === "RATE_LIMITED") return failureMessages.rateLimited;',
    'error.code === "RATE_LIMITED" && !error.retryAfter) return failureMessages.rateLimited;')),
  ['web message() does not word RATE_LIMITED as failureMessages.rateLimited', 'web message() depends on Retry-After: a surface without a countdown must ask to wait']);
  assert.deepEqual(nonCountdownParity(mutate('http', '(response.status === 429 ? "RATE_LIMITED" : "UNAVAILABLE")', '"UNAVAILABLE"')),
    ['web decodeResponse does not read a code-less 429 as RATE_LIMITED']);
  assert.deepEqual(nonCountdownParity(mutate('failure', "429 => 'rate_limited',", "429 => 'unavailable',")),
    ['mobile defaultCodeForStatus does not read a code-less 429 as rate_limited']);
  assert.deepEqual(nonCountdownParity(mutate('failure', 'static const _trustedServerMessages = {', "static const _trustedServerMessages = {\n    'Too many requests. Try again later.',")),
    ['mobile trusts the API\'s RATE_LIMITED text']);
  assert.deepEqual(nonCountdownParity(mutate('http', 'export function message(error: unknown) {', 'export function describe(error: unknown) {')),
    [`${webHttpPath} no longer exports message(error)`]);
});

test('hotel destination hidden characters (PM decision 55): the API, the web and mobile share the API\'s sentence', () => {
  assert.deepEqual(apiHiddenRule(), { code: 'INVALID_QUERY', status: 400, field: 'destination', message: hiddenSentence });
  assert.deepEqual(apiHiddenRule('q'), { code: 'INVALID_QUERY', status: 400, field: 'q', message: hiddenSentence });
  // Before the length, as both clients check it.
  assert.equal(apiHiddenRule('destination', 'B'.repeat(150) + '‮').message, hiddenSentence);
  // A clean destination at the limit is accepted, so the sentence is not the API's answer to everything.
  assert.equal(apiHiddenRule('destination', 'B'.repeat(apiDestinationRule().max)), null);
  const parity = messageParity(sources());
  assert.deepEqual(hiddenWordingProblems(parity, apiHiddenRule().message), []);
  assert.equal(parity.web.fieldMessages.destinationHidden, hiddenSentence);
  assert.equal(parity.mobileField.destinationHidden, hiddenSentence);
  // Each client's destination rule returns the constant, before its length check.
  const webRule = codeOnly(read('apps/web/src/features/hotels/search-validation.ts'));
  const webHidden = webRule.search(/hiddenCharacters\.test\(values\.destination!\)\) \{\s*return \{ message: fieldMessages\.destinationHidden, fields: \["destination"\] \};/);
  const webLong = webRule.search(/values\.destination!\.length > maxDestinationLength/);
  assert.ok(webHidden > 0 && webHidden < webLong, 'web: the hidden-character check comes before the length check');
  assert.match(webRule, /const hiddenCharacters = \/\[\\p\{Cc\}\\p\{Cf\}\]\/u;/);
  const mobileRule = codeOnly(block(read(mobileRulesPath), 'static String? destination(String raw) {'));
  const mobileHidden = mobileRule.search(/_controlOrFormat\.hasMatch\(value\)\) \{\s*return FieldMessages\.destinationHidden;/);
  const mobileLong = mobileRule.search(/value\.length > destinationMax/);
  assert.ok(mobileHidden > 0 && mobileHidden < mobileLong, 'mobile: the hidden-character check comes before the length check');
  assert.match(read(mobileRulesPath), /static final _controlOrFormat = RegExp\(r'\[\\p\{Cc\}\\p\{Cf\}\]', unicode: true\);/);
});

test('hotel destination hidden characters: drift on either client, or in the API, is caught', () => {
  const real = sources();
  const mutate = (key, from, to) => ({ ...real, [key]: real[key].replace(from, to) });
  const problems = changed => messageParity(changed).problems;
  assert.deepEqual(problems(mutate('fieldRules', `'${hiddenSentence}'`, "'Remove invisible characters from the destination.'")),
    [`FieldMessages.destinationHidden: mobile "Remove invisible characters from the destination." but web "${hiddenSentence}"`]);
  assert.deepEqual(problems(mutate('web', /\n\s*destinationHidden: "[^"]*",/, '')), ['FieldMessages.destinationHidden: mobile has it, the web does not']);
  // Both clients reworded the same way agree with each other, but no longer with the API's sentence.
  const reworded = 'Remove invisible characters from the destination.';
  const both = messageParity({ ...real, fieldRules: real.fieldRules.replace(`'${hiddenSentence}'`, `'${reworded}'`),
    web: real.web.replace(`"${hiddenSentence}"`, `"${reworded}"`) });
  assert.deepEqual(both.problems, []);
  assert.deepEqual(hiddenWordingProblems(both, apiHiddenRule().message), [
    `mobile FieldMessages.destinationHidden "${reworded}" but the API "${hiddenSentence}"`,
    `web fieldMessages.destinationHidden "${reworded}" but the API "${hiddenSentence}"`,
  ]);
  // The API reworded alone: both clients are named.
  assert.equal(hiddenWordingProblems(messageParity(real), 'Remove hidden characters.').length, 2);
});

/** Every difference between limits.json hotelDestination and the contract, the API and both clients. */
function destinationLimitProblems({ limits: published, openapi: document, web, mobile, apiMax }) {
  const problems = [];
  const max = published.hotelDestination?.max;
  if (!Number.isSafeInteger(max)) return ['limits.json has no hotelDestination.max'];
  // GET /v1/hotels, and since v1.2.4 (PM decision 64) hotel offers on GET /v1/offers/{id}.
  for (const [route, label] of [['/v1/hotels', 'GET /v1/hotels'], ['/v1/offers/{id}', 'GET /v1/offers/{id}']]) {
    for (const name of ['destination', 'q']) {
      const schema = document.paths[route].get.parameters.find(parameter => parameter.name === name)?.schema;
      if (schema?.maxLength !== max) problems.push(`openapi.json ${label} ${name} maxLength ${schema?.maxLength} but limits.json ${max}`);
    }
  }
  if (apiMax !== max) problems.push(`the API accepts ${apiMax} but limits.json ${max}`);
  const webMax = Number(/export const maxDestinationLength = (\d+);/.exec(web)?.[1]);
  if (webMax !== max) problems.push(`web maxDestinationLength ${webMax} but limits.json ${max}`);
  const mobileMax = Number(/static const destinationMax = (\d+);/.exec(mobile)?.[1]);
  if (mobileMax !== max) problems.push(`mobile destinationMax ${mobileMax} but limits.json ${max}`);
  return problems;
}

test('limits.json publishes the hotel destination limit (PM decisions 56 and 64, contract v1.2.4)', () => {
  const real = { limits, openapi, web: read('apps/web/src/features/hotels/search-validation.ts'), mobile: read(mobileRulesPath),
    apiMax: apiDestinationRule().max };
  assert.deepEqual(limits.hotelDestination, { max: 100 });
  assert.deepEqual(destinationLimitProblems(real), []);
  // PM decision 64: other lengths count after trimming, but the destination counts the value as sent.
  assert.match(limits.$comment, /UTF-16 code units after trimming unless noted/);
  assert.match(limits.$comment, /hotelDestination is counted on the value as sent \(the API does not trim it\)/);
  assert.match(limits.$comment, /control or format character \(Unicode Cc or Cf\) is refused before its length is counted; clients trim before sending/);
  // The contract version moved with it, in the document and both generated clients (contract drift pins it).
  assert.equal(openapi.info.version, '1.3.1');
  assert.match(read('packages/contracts/generated/client.ts'), /export const contractVersion = "1\.3\.1";/);
  assert.match(read('packages/contracts/generated/dart/lib/djl_contracts.dart'), /const contractVersion = '1\.3\.1';/);
  assert.match(read('packages/contracts/generated/dart/pubspec.yaml'), /^version: 1\.3\.1$/m);
  assert.match(read('packages/contracts/README.md'), /^# Travel API v1\.3 \(1\.3\.1\)$/m);
  // The published descriptions carry both sentences of the API.
  const destination = openapi.paths['/v1/hotels'].get.parameters.find(parameter => parameter.name === 'destination');
  assert.ok(destination.description.includes(`'${apiDestinationRule().message}'`), 'the length sentence is published');
  assert.ok(destination.description.includes(`'${hiddenSentence}'`), 'the hidden-character sentence is published');
  // Flights keep a plain destination: three-letter airport codes, no free-text limit.
  assert.equal(queryParameter('/v1/flights', 'destination').maxLength, undefined);
  // Denied: drift on any side is named.
  assert.deepEqual(destinationLimitProblems({ ...real, limits: { ...limits, hotelDestination: { max: 101 } } }), [
    'openapi.json GET /v1/hotels destination maxLength 100 but limits.json 101',
    'openapi.json GET /v1/hotels q maxLength 100 but limits.json 101',
    'openapi.json GET /v1/offers/{id} destination maxLength 100 but limits.json 101',
    'openapi.json GET /v1/offers/{id} q maxLength 100 but limits.json 101',
    'the API accepts 100 but limits.json 101',
    'web maxDestinationLength 100 but limits.json 101',
    'mobile destinationMax 100 but limits.json 101',
  ]);
  assert.deepEqual(destinationLimitProblems({ ...real, mobile: real.mobile.replace('destinationMax = 100;', 'destinationMax = 120;') }),
    ['mobile destinationMax 120 but limits.json 100']);
  assert.deepEqual(destinationLimitProblems({ ...real, apiMax: 99 }), ['the API accepts 99 but limits.json 100']);
  assert.deepEqual(destinationLimitProblems({ ...real, limits: { ...limits, hotelDestination: undefined } }), ['limits.json has no hotelDestination.max']);
});

// PM decision 64 (contract v1.2.4): the limit and the hidden-character rule apply to the destination as sent (the API
// does not trim it), hotel offers on GET /v1/offers/{id} publish the same rules, and the published sentences are the
// API's own.
test('decision 64: the destination rules apply to the value as sent, on GET /v1/hotels and hotel offers alike (allowed and denied)', () => {
  const now = new Date('2026-12-07T12:00:00Z');
  const refusal = run => { try { run(); return null; } catch (error) { return { code: error.code, field: error.details?.field, message: error.message }; } };
  const long = 'Enter a destination of up to 100 characters.';
  for (const field of ['destination', 'q']) {
    const viaHotels = value => refusal(() => catalogQuery('hotel', { [field]: value }, now));
    const viaOffer = value => refusal(() => offerQuery('hotel-refund', { [field]: value }, now));
    for (const via of [viaHotels, viaOffer]) {
      // Allowed: the limit itself, and a trimmed value with inner spaces.
      assert.equal(via('B'.repeat(100)), null, field);
      assert.equal(via('Belize City'), null, field);
      // Denied, as sent: spaces around 99 visible characters push the value past the limit, and a trailing line break
      // is a hidden character. A client trims first, so it never sends either.
      assert.deepEqual(via('  ' + 'B'.repeat(99) + ' '), { code: 'INVALID_QUERY', field, message: long }, field);
      assert.deepEqual(via('Belize City\n'), { code: 'INVALID_QUERY', field, message: hiddenSentence }, field);
      assert.deepEqual(via('B'.repeat(101)), { code: 'INVALID_QUERY', field, message: long }, field);
    }
  }
  // Other kinds' offers do not apply the hotel rules: a car ignores both keys, a flight reads destination as an airport.
  assert.equal(refusal(() => offerQuery('car-refundable', { destination: 'B'.repeat(150), q: 'a\u200bb' }, now)), null);
  assert.equal(refusal(() => offerQuery('flight-overnight', { q: 'B'.repeat(150) }, now)), null);
  // The published descriptions say so, for both routes and both keys, with the API's two sentences.
  for (const route of ['/v1/hotels', '/v1/offers/{id}']) {
    for (const name of ['destination', 'q']) {
      const parameter = openapi.paths[route].get.parameters.find(entry => entry.name === name);
      assert.ok(parameter, `${route} ${name} is published`);
      assert.ok(parameter.description.includes(`'${long}'`) && parameter.description.includes(`'${hiddenSentence}'`), `${route} ${name}`);
      assert.match(parameter.description, /Both rules apply to the value as sent: the API counts and checks it without trimming, so clients trim before sending/);
      assert.match(parameter.description, new RegExp(`error\\.field ${name}\\)`));
      assert.doesNotMatch(parameter.description, /after trimming/, `${route} ${name}`);
    }
  }
  assert.match(openapi.paths['/v1/offers/{id}'].get.parameters.find(entry => entry.name === 'destination').description, /^Hotel offers: /);
  assert.doesNotMatch(JSON.stringify(openapi), /code units after trimming/, 'no published description keeps the v1.2.3 wording');
});

// Contract v1.2.6: the supplier's traveler details. The API words every refusal (modules/bookings/traveler-details.mjs);
// the web checkout (passenger-details.tsx travelerDetailMessages) and mobile (traveler_detail_rules.dart
// TravelerDetailMessages) show the same sentences and enforce the same limits.
test('traveler detail sentences and limits match across the API, the contract, the web and mobile (v1.2.6)', async () => {
  const api = await import('../../services/api/src/modules/bookings/traveler-details.mjs');
  const apiSentences = new Set([...Object.values(api.travelerDetailsMessages), 'Enter a valid contact email.']);
  const web = read('apps/web/src/features/checkout/passenger-details.tsx');
  const webBlock = /export const travelerDetailMessages = \{([\s\S]*?)\} as const;/.exec(web)?.[1] ?? '';
  const webSentences = [...webBlock.matchAll(/:\s*"([^"]+)"/g)].map(match => match[1]);
  const mobile = read('apps/mobile/lib/core/validation/traveler_detail_rules.dart');
  const mobileBlock = /abstract final class TravelerDetailMessages \{([\s\S]*?)\n\}/.exec(mobile)?.[1] ?? '';
  const mobileSentences = [...mobileBlock.matchAll(/static const \w+\s*=\s*'([^']+)';/g)].map(match => match[1]);
  assert.ok(webSentences.length >= 10, 'web sentences found');
  assert.ok(mobileSentences.length >= 10, 'mobile sentences found');
  for (const sentence of [...webSentences, ...mobileSentences]) assert.ok(apiSentences.has(sentence), `not an API sentence: ${sentence}`);
  // Mobile also keeps the server-only sentences it may display; every rule a client checks reads the same on both.
  const mobileOnly = ['Enter a valid contact email.', 'Enter details for every passenger.', 'This booking does not take passenger details.'];
  assert.deepEqual(new Set(webSentences), new Set(mobileSentences.filter(sentence => !mobileOnly.includes(sentence))));
  // Limits: limits.json is the source.
  assert.deepEqual(limits.travelerNamePart, { min: api.travelerNamePart.min, max: api.travelerNamePart.max });
  assert.deepEqual(limits.contactPhone, { min: api.contactPhoneRule.min, max: api.contactPhoneRule.max });
  assert.equal(schemas.PurchaseTraveler.properties.givenName.maxLength, limits.travelerNamePart.max);
  assert.equal(schemas.Purchase.properties.contactPhone.maxLength, limits.contactPhone.max);
  assert.equal(constant('apps/web/src/features/checkout/passenger-details.tsx', /nameMax: (\d+)/), limits.travelerNamePart.max);
  assert.equal(constant('apps/mobile/lib/core/validation/traveler_detail_rules.dart', /static const nameMax = (\d+);/), limits.travelerNamePart.max);
  // Titles and genders are the contract's enums everywhere.
  assert.deepEqual(schemas.TravelerTitle.enum, [...api.travelerTitles]);
  assert.deepEqual(schemas.TravelerGender.enum, [...api.travelerGenders]);
});

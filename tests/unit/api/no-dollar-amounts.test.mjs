// Traveler-facing amounts name their ISO currency ("USD 15.00"), never "$15.00" (contract 1.2.2). This scans the API
// source and seeds for any dollar-sign amount, and every offer the catalog serves for any dollar sign at all.
import assert from 'node:assert/strict';
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { cancellationTerms, getOffer, offerAt, reprice, searchOffers } from '../../../services/api/src/integrations/travel/catalog.mjs';
import { registeredKinds } from '../../../services/api/src/integrations/travel/kinds/index.mjs';

const apiRoot = fileURLToPath(new URL('../../../services/api/', import.meta.url));
// A dollar sign before a decimal or thousands amount ("$15.00", "$ 1,500"), a "$" glued in front of an interpolated
// amount ("$${...}"), or a "$" string concatenated in front of a value ('$' + ...). SQL placeholders ($1, $2::uuid)
// are not amounts. Comment lines are skipped (they may quote the forbidden form).
const dollarAmount = /\$\s?\d{1,3}(?:,\d{3})+\b|\$\s?\d+\.\d{2}\b|\$\$\{|['"`]\$\s?['"`]\s*\+/;
const comment = /^\s*(?:\/\/|\/\*|\*|--)/;
// The only '$' string literals: the scrypt verifier separator and SQL placeholder numbering.
const allowed = new Set([
  "src/security/travelers.mjs:  return ['scrypt', cost.log2N, cost.r, cost.p, salt.toString('base64'), key.toString('base64')].join('$');",
  "src/security/travelers.mjs:  const [scheme, log2N, r, p, salt, expected] = String(verifier).split('$');",
  "src/modules/bookings/kind-records.mjs:      `INSERT INTO travel_car_rentals(${columns.join(',')}) VALUES(${columns.map((_, index) => '$' + (index + 1)).join(',')})`,",
]);

function files(directory) {
  return readdirSync(directory).flatMap(name => {
    const path = join(directory, name);
    if (name === 'node_modules') return [];
    return statSync(path).isDirectory() ? files(path) : [path];
  });
}

test('no dollar-sign amount in the API source, migrations or seeds', () => {
  const sources = [...files(join(apiRoot, 'src')), ...files(join(apiRoot, 'db'))].filter(path => /\.(mjs|js|sql|json)$/.test(path));
  assert.ok(sources.length > 50, 'scanned ' + sources.length + ' files');
  const found = [];
  for (const path of sources) {
    readFileSync(path, 'utf8').split('\n').forEach(line => {
      const key = relative(apiRoot, path) + ':' + line;
      if (!comment.test(line) && dollarAmount.test(line) && !allowed.has(key)) found.push(key);
    });
  }
  assert.deepEqual(found, []);
  // The detector itself catches the forms it is meant to catch, and ignores SQL placeholders.
  for (const sample of ["'costs $15.00'", "`costs $${amount}`", "'$' + money(fee)", '"$ 25.00"', "'from $1,500'"]) {
    assert.match(sample, dollarAmount, sample);
  }
  for (const sample of ['WHERE id=$1', 'VALUES($1,$2::uuid,$3)', '($2::timestamptz IS NULL OR id < $3)', 'LIMIT $4', 'SET a=$1,b=$12']) {
    assert.doesNotMatch(sample, dollarAmount, sample);
  }
});

test('no offer, repriced offer or cancellation status the catalog serves contains a dollar sign', () => {
  const now = new Date('2026-12-07T12:00:00Z');
  const queries = {
    hotel: [{}, { startDate: '2027-02-06', endDate: '2027-02-09', guests: '2' }],
    flight: [{}, { origin: 'YVR', destination: 'HND', startDate: '2027-03-01', endDate: '2027-03-10' }],
    car: [{}, { pickup: 'YYZ', dropoff: 'YUL', pickupDate: '2027-02-06', pickupTime: '10:00', dropoffDate: '2027-02-09', dropoffTime: '10:00', driverAge: '21_24' }],
  };
  let checked = 0;
  for (const module of registeredKinds()) {
    for (const input of queries[module.kind]) {
      for (const offer of searchOffers(module.kind, input, { now })) {
        const shown = [offerAt(offer, now), getOffer(offer.id, input, { now })];
        try { shown.push(reprice(offer)); } catch { /* a scenario that refuses repricing has no offer to show */ }
        if (offer.capabilities.includes('cancel')) shown.push(cancellationTerms(offer, now));
        for (const value of shown) assert.doesNotMatch(JSON.stringify(value), /\$/, offer.id);
        assert.match(offer.terms, /USD \d+\.\d{2}|nonrefundable/, offer.id);
        checked++;
      }
    }
  }
  assert.ok(checked >= 60, 'checked ' + checked + ' offers');
});

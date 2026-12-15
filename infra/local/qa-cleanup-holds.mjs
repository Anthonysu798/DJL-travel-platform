// One-shot cleanup: decline the held bookings that earlier QA runs left in the seeded risk queue, through the bookings
// service risk decision, each with an audit row (action and reason fixture_qa_cleanup): car risk_hold and car
// high_velocity holds of car QA runs (qa-cars-*@example.invalid travelers), and flight risk_hold (PM decision 52) and
// car risk_hold (PM decision 65) holds of torn-down qa staff runs (qa_<run>_traveler). Idempotent: a second run finds
// nothing to do. Prints counts only, with the declines counted per kind.
// Eligibility and refusals (seeded travelers, seeded fixtures, active qa staff runs, other travelers) are in
// tests/browser/lib/qa-hold-sweep.mjs.
//
//   python3 infra/local/stack.py qa-cleanup-holds [--dry-run] [--min-age-minutes N]
//
// Run it through stack.py so the local synthetic settings are used; mockConfig refuses anything but a loopback
// djl_mock database in synthetic mode.
import { parseArgs } from 'node:util';
import { mockConfig } from '../../services/api/src/config.mjs';
import { openDatabase, transaction } from '../../services/api/src/db.mjs';
import * as security from '../../services/api/src/security/index.mjs';
import { bookingsService } from '../../services/api/src/modules/bookings/service.mjs';
import { DEFAULT_MIN_AGE_MINUTES, formatSweep, sweepQaHolds } from '../../tests/browser/lib/qa-hold-sweep.mjs';

const { values } = parseArgs({ options: {
  'dry-run': { type: 'boolean', default: false },
  'min-age-minutes': { type: 'string', default: String(DEFAULT_MIN_AGE_MINUTES) },
} });
const minAgeMinutes = /^\d{1,5}$/.test(values['min-age-minutes']) ? Number(values['min-age-minutes']) : NaN;
const dryRun = values['dry-run'];

const config = mockConfig();
const db = openDatabase(config.databaseUrl);
try {
  const report = await sweepQaHolds({ db, transaction, service: bookingsService(db, security, config),
    writeAudit: security.writeAudit, audit: security, now: config.now(), minAgeMinutes, dryRun });
  console.log((report.failed ? 'FAIL ' : 'PASS ') + 'qa-cleanup-holds: ' + formatSweep(report, { dryRun }));
  process.exitCode = report.failed ? 1 : 0;
} catch (error) {
  console.error('FAIL qa-cleanup-holds: ' + String(error?.message ?? error).split('\n')[0].slice(0, 300));
  process.exitCode = 1;
} finally {
  await db.end();
}

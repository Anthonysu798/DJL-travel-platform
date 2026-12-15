import { mockConfig } from '../../services/api/src/config.mjs';
import { openDatabase } from '../../services/api/src/db.mjs';
import { recoveryCodeFor } from '../../services/api/src/security/passkeys.mjs';

const alias = process.argv[2];
if (!alias || !/^[a-zA-Z][a-zA-Z0-9_]{2,39}$/.test(alias)) throw new Error('Enter the synthetic staff alias.');
const config = mockConfig();
const db = openDatabase(config.databaseUrl);
try {
  const { rows: [person] } = await db.query(
    "SELECT * FROM sec_people WHERE alias=$1 AND active AND audience='staff' AND role<>'unassigned' AND (grant_until IS NULL OR grant_until>$2)",
    [alias,config.now()]);
  if (!person) throw new Error('The synthetic staff account is unavailable.');
  // Print the one-use local onboarding code only to the requesting operator's terminal.
  if (!process.stdout.isTTY) throw new Error('Use an interactive terminal for local staff recovery.');
  process.stdout.write(recoveryCodeFor(person) + '\n');
} finally {
  await db.end();
}

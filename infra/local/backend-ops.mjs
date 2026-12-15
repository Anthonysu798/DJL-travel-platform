import { mockConfig } from '../../services/api/src/config.mjs';
import { openDatabase } from '../../services/api/src/db.mjs';
import { operationSignals } from '../../services/api/src/workers/operations.mjs';
import { backupSyntheticDatabase, restoreSyntheticDatabase } from './backend-backup.mjs';

const [action, file] = process.argv.slice(2);
const config = mockConfig();
const key = Buffer.from(process.env.DJL_BACKUP_KEY ?? '', 'hex');
try {
  if (action === 'check') {
    const target = mockConfig({ ...process.env, DATABASE_URL: process.env.DJL_BACKEND_TARGET_URL ?? config.databaseUrl });
    const database = openDatabase(target.databaseUrl);
    try {
      const signals = await operationSignals(database, config.now());
      console.log(JSON.stringify({ code: 'LOCAL_OPERATIONS_CHECK', signals }));
    } finally {
      await database.end();
    }
  } else if (action === 'backup' && key.length === 32 && file) {
    const result = await backupSyntheticDatabase({ databaseUrl: config.databaseUrl, file, key });
    console.log(JSON.stringify({ code: 'LOCAL_ENCRYPTED_BACKUP', ...result }));
  } else if (action === 'restore' && key.length === 32 && file) {
    const result = await restoreSyntheticDatabase({
      sourceUrl: config.databaseUrl, targetUrl: process.env.DJL_BACKEND_TARGET_URL, file, key, now: config.now(),
    });
    console.log(JSON.stringify({ code: result.ready ? 'LOCAL_RESTORE_READY' : 'LOCAL_RESTORE_NEEDS_REVIEW', ...result }));
    if (!result.ready) process.exitCode = 2;
  } else {
    throw new Error('Use the synthetic backup, restore, or check command.');
  }
} catch {
  console.error(JSON.stringify({ code: 'LOCAL_OPERATION_FAILED' }));
  process.exitCode = 1;
} finally {
  key.fill(0);
}

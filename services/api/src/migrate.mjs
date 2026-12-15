import { readdir, readFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
import { openDatabase, transaction } from './db.mjs';

export async function migrate(database) {
  const migrations = new URL('../db/migrations/', import.meta.url);
  const filenames = (await readdir(migrations)).filter(name => /^\d+.*\.sql$/.test(name)).sort();
  await transaction(database, async connection => {
    await connection.query("SELECT pg_advisory_xact_lock(hashtext('djl-api-migrations'))");
    await connection.query('CREATE TABLE IF NOT EXISTS api_migrations(name text PRIMARY KEY)');
    for (const filename of filenames) {
      const applied = await connection.query('SELECT 1 FROM api_migrations WHERE name=$1', [filename]);
      if (applied.rowCount) continue;
      await connection.query(await readFile(new URL(filename, migrations), 'utf8'));
      await connection.query('INSERT INTO api_migrations(name) VALUES ($1)', [filename]);
    }
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const database = openDatabase();
  try {
    await migrate(database);
    console.log('API migrations applied');
  } finally {
    await database.end();
  }
}

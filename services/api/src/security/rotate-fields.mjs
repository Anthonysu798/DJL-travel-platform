import { pathToFileURL } from 'node:url';
import { mockConfig } from '../config.mjs';
import { openDatabase, transaction } from '../db.mjs';
import { activeKeyVersion, decryptField, encryptField } from './core.mjs';

// Identifiers are fixed by the mock schema and never obtained from the caller.
const fieldStores = [
  { table: 'sec_accounts', id: 'alias', fields: 'fields' },
  { table: 'travel_bookings', id: 'id', fields: 'traveler_fields' },
];

export async function rotateEncryptedFields(database) {
  const activeVersion = activeKeyVersion();
  return transaction(database, async connection => {
    const totals = { fields:0, notes:0 };
    for (const store of fieldStores) {
      const { rows } = await connection.query(
        `SELECT ${store.id} AS id,${store.fields} AS fields FROM ${store.table}
         WHERE ${store.fields} IS NOT NULL ORDER BY ${store.id} FOR UPDATE`);
      for (const row of rows) {
        const fields = {...row.fields};
        let changed = false;
        for (const [field, envelope] of Object.entries(fields)) {
          if (envelope.version === activeVersion) continue;
          const value = decryptField({ recordId:row.id, field, envelope });
          fields[field] = encryptField({ recordId:row.id, field, value });
          totals.fields++;
          changed = true;
        }
        if (changed) await connection.query(
          `UPDATE ${store.table} SET ${store.fields}=$2 WHERE ${store.id}=$1`, [row.id,fields]);
      }
    }
    const { rows: notes } = await connection.query(
      'SELECT id,case_id,encryption_context,envelope FROM sec_notes ORDER BY id FOR UPDATE');
    for (const note of notes) {
      if (note.envelope.version === activeVersion) continue;
      const recordId = note.encryption_context ?? note.case_id;
      const value = decryptField({ recordId, field:'note', envelope:note.envelope });
      const updated = encryptField({ recordId, field:'note', value });
      await connection.query('UPDATE sec_notes SET envelope=$2 WHERE id=$1', [note.id,updated]);
      totals.notes++;
    }
    return totals;
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try {
    const database = openDatabase(mockConfig().databaseUrl);
    try {
      console.log(JSON.stringify({ code:'LOCAL_FIELDS_ROTATED', ...(await rotateEncryptedFields(database)) }));
    } finally { await database.end(); }
  } catch {
    console.error(JSON.stringify({code:'LOCAL_ROTATION_FAILED'}));
    process.exitCode=1;
  }
}

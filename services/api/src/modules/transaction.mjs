/**
 * Runs `run(connection)` inside BEGIN/COMMIT on one pooled connection, rolling back on any error.
 * Same behaviour as db.mjs transaction(), kept free of the pg driver so domain services can be unit tested
 * with an injected pool double (tests/unit/api forbids importing pg or db.mjs).
 * @param {{connect: () => Promise<{query: Function, release: Function}>}} database
 * @template T
 * @param {(connection: {query: Function}) => Promise<T>} run
 * @returns {Promise<T>}
 */
export async function transaction(database, run) {
  const connection = await database.connect();
  try {
    await connection.query('BEGIN');
    const result = await run(connection);
    await connection.query('COMMIT');
    return result;
  } catch (error) {
    await connection.query('ROLLBACK');
    throw error;
  } finally {
    connection.release();
  }
}

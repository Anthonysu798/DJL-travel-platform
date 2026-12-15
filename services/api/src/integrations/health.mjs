import { ServiceError } from '../errors.mjs';

export async function assertProviderAvailable(connection, provider) {
  const { rows } = await connection.query('SELECT available FROM mock_provider_health WHERE provider=$1', [provider]);
  if (!rows[0]?.available) throw new ServiceError('MOCK_PROVIDER_OUTAGE', 503);
}

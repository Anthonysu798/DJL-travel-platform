// Additive settings for the isolated synthetic environment. Unset variables reproduce today's
// behaviour exactly: loopback listen address and Host allowlist, localhost WebAuthn, mock providers.
// New variables may only narrow these guards; anything that would widen them is refused.
import { databaseSettings } from './database.mjs';
import { ConfigError, problemCollector } from './problems.mjs';
import { PROVIDER_PORTS, syntheticProviders } from './providers.mjs';
import { runtimeSettings } from './runtime.mjs';
import { LOG_LEVELS, LOOPBACK_HOSTS, LOOPBACK_LISTEN, parseBoolean, parseEnum, parseHostList } from './schema.mjs';

const LOCAL_ORIGIN = /^http:\/\/(?:localhost|127\.0\.0\.1|\[::1\]):[1-9][0-9]{0,4}$/;
const STAFF_PASSKEY_ORIGIN = /^http:\/\/localhost:[1-9][0-9]{0,4}$/;

const validPort = origin => Number(origin.split(':').at(-1)) <= 65535;
const localOrigin = value => typeof value === 'string' && LOCAL_ORIGIN.test(value) && validPort(value) ? value : null;

/** @param {Record<string, string|undefined>} env */
export function localExtensions(env) {
  const collector = problemCollector();
  for (const { variable, synthetic } of Object.values(PROVIDER_PORTS)) {
    if (env[variable] && env[variable] !== synthetic) collector.invalid(variable, 'local mode runs the synthetic provider only');
  }
  const listenHost = env.DJL_LISTEN_HOST || '127.0.0.1';
  if (!LOOPBACK_LISTEN.includes(listenHost)) collector.invalid('DJL_LISTEN_HOST', 'local mode listens on loopback only');
  const allowedHosts = env.DJL_ALLOWED_HOSTS ? parseHostList(env.DJL_ALLOWED_HOSTS, 'DJL_ALLOWED_HOSTS', collector) : [...LOOPBACK_HOSTS];
  if (allowedHosts.some(host => !LOOPBACK_HOSTS.includes(host.replace(/:\d+$/, '')))) {
    collector.invalid('DJL_ALLOWED_HOSTS', 'local mode accepts loopback hosts only');
  }
  const rpId = env.DJL_WEBAUTHN_RP_ID || 'localhost';
  if (rpId !== 'localhost') collector.invalid('DJL_WEBAUTHN_RP_ID', 'local mode uses localhost');
  if (env.DJL_WEBAUTHN_ORIGINS) collector.invalid('DJL_WEBAUTHN_ORIGINS', 'local mode derives passkey origins from DJL_STAFF_ORIGIN');
  const logLevel = parseEnum(env, 'DJL_LOG_LEVEL', LOG_LEVELS, 'info', collector);
  if (parseBoolean(env, 'DJL_TRUST_PROXY', false, collector)) collector.invalid('DJL_TRUST_PROXY', 'local mode does not run behind a proxy');
  const build = env.DJL_BUILD_ID || 'local';
  if (!/^[A-Za-z0-9._-]{1,64}$/.test(build)) collector.invalid('DJL_BUILD_ID', 'use letters, digits, dot, dash or underscore (max 64)');
  const database = databaseSettings(env, 'local', collector);
  const runtime = runtimeSettings(env, 'local', collector, { port: Number(env.PORT ?? 4300) });
  if (collector.size) throw new ConfigError('Local synthetic configuration is invalid.', collector.problems);

  // Today the passkey module accepts only http://localhost:<port>; an invalid value disables
  // passkeys at use time (IDENTITY_UNAVAILABLE) rather than at boot, so keep that behaviour.
  const staffSetting = env.DJL_STAFF_ORIGIN ?? 'http://localhost:3001';
  const staffPasskeyOrigin = STAFF_PASSKEY_ORIGIN.test(staffSetting) && validPort(staffSetting) ? staffSetting : null;
  return {
    environment: 'local', service: 'api', build, listenHost, allowedHosts,
    publicOrigins: { web: localOrigin(env.DJL_WEB_ORIGIN ?? 'http://127.0.0.1:3000'), staff: localOrigin(staffSetting) },
    webauthn: { rpId, origins: staffPasskeyOrigin ? [staffPasskeyOrigin] : [] },
    providers: syntheticProviders(), logLevel, trustProxy: false, database, ...runtime,
  };
}

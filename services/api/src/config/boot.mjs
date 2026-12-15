// Boot-time configuration for the API and worker processes. A refused configuration ends the
// process with exit code 1 and a message that names variables only (ConfigError) or one of the
// fixed, value-free synthetic refusals from mockConfig(). Configuration values are never printed.
import { loadConfig } from '../config.mjs';

/**
 * @param {{env?: Record<string, string|undefined>, options?: object, service?: string,
 *   writeError?: (text: string) => void, exit?: (code: number) => never}} [io]
 * @returns {ReturnType<typeof loadConfig>}
 */
export function loadConfigOrExit({
  env = process.env, options, service = 'api',
  writeError = text => process.stderr.write(text + '\n'), exit = code => process.exit(code),
} = {}) {
  try {
    return loadConfig(env, options);
  } catch (error) {
    writeError(bootFailure(error, service));
    return exit(1);
  }
}

/** The text printed when configuration is refused: a readable message, then one JSON line. */
export function bootFailure(error, service = 'api') {
  const configError = error?.name === 'ConfigError';
  const message = configError || typeof error?.message === 'string' ? String(error.message) : 'Configuration is invalid.';
  const summary = { level: 'error', service, code: 'CONFIG_INVALID', ...(configError ? { variables: error.variables } : {}) };
  return 'The ' + service + ' cannot start: ' + message + '\n' + JSON.stringify(summary);
}

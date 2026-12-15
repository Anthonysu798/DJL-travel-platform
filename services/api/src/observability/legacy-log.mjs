// Bridges modules that still log with logger.warn(JSON.stringify({ code, ... })) (order worker,
// operations monitor) onto the structured logger. The line is parsed and re-emitted through
// createLogger, so the allowlist, redaction and scrubbing apply exactly as for any other event;
// unparseable text is never echoed, only counted as LEGACY_LOG_UNPARSED.

/**
 * @param {ReturnType<typeof import('./logger.mjs').createLogger>} log
 * @returns {{debug: Function, info: Function, log: Function, warn: Function, error: Function}}
 */
export function legacyLogAdapter(log) {
  const forward = level => line => {
    let event;
    try {
      event = typeof line === 'string' ? JSON.parse(line) : line;
    } catch {
      event = undefined;
    }
    if (!event || typeof event !== 'object' || Array.isArray(event)) {
      log[level]('LEGACY_LOG_UNPARSED');
      return;
    }
    const { code, ...fields } = event;
    log[level](typeof code === 'string' ? code : 'LOG_EVENT', fields);
  };
  return { debug: forward('debug'), info: forward('info'), log: forward('info'), warn: forward('warn'), error: forward('error') };
}

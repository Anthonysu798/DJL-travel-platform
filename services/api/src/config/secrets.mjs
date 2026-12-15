// The *_FILE convention: a secret may be supplied as NAME (value) or NAME_FILE (absolute path to a
// file mounted by the orchestrator's secret store). Setting both is ambiguous and rejected.
import { readFileSync } from 'node:fs';
import { isAbsolute } from 'node:path';

const MAX_SECRET_BYTES = 16 * 1024;

/**
 * Read NAME or NAME_FILE. Problems are reported to `collector` by variable name only.
 * @param {Record<string, string|undefined>} env
 * @param {string} name
 * @param {{missing:Function, invalid:Function}} collector
 * @param {{readFile?: (path:string) => string|Buffer, allowFile?: boolean}} [options]
 * @returns {string|undefined}
 */
export function readSecret(env, name, collector, { readFile = path => readFileSync(path), allowFile = true } = {}) {
  const fileVariable = name + '_FILE';
  const direct = env[name];
  const path = env[fileVariable];
  if (!allowFile) return direct === '' ? undefined : direct;
  if (direct !== undefined && direct !== '' && path !== undefined && path !== '') {
    collector.invalid(name, 'set either ' + name + ' or ' + fileVariable + ', not both');
    return undefined;
  }
  if (path === undefined || path === '') return direct === '' ? undefined : direct;
  if (!isAbsolute(path)) {
    collector.invalid(fileVariable, 'must be an absolute path');
    return undefined;
  }
  let content;
  try {
    content = readFile(path);
  } catch {
    collector.invalid(fileVariable, 'file is not readable');
    return undefined;
  }
  const text = Buffer.isBuffer(content) ? content.toString('utf8') : String(content);
  if (Buffer.byteLength(text) > MAX_SECRET_BYTES) {
    collector.invalid(fileVariable, 'file is larger than 16 KiB');
    return undefined;
  }
  const value = text.replace(/\r?\n$/, '');
  if (!value) {
    collector.invalid(fileVariable, 'file is empty');
    return undefined;
  }
  return value;
}

export const isHexKey = value => typeof value === 'string' && /^[a-f0-9]{64}$/i.test(value);

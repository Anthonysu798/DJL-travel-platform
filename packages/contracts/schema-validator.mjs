// Dependency-free validator for the JSON Schema subset openapi.json uses. Tests use it to check example
// payloads and real API output against the published schemas. It refuses keywords it does not implement,
// so a schema change can never be skipped silently.

const annotations = new Set(['description', 'title', 'default', 'examples', 'deprecated', 'readOnly', 'writeOnly']);
const implemented = new Set(['$ref', 'type', 'enum', 'const', 'properties', 'required', 'additionalProperties', 'items',
  'minimum', 'maximum', 'minLength', 'maxLength', 'pattern', 'format']);
const formats = {
  'date-time': value => /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,9})?(?:Z|[+-]\d{2}:\d{2})$/.test(value) && !Number.isNaN(Date.parse(value)),
  email: value => /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(value),
};

function typeOf(value) {
  if (value === null) return 'null';
  if (Array.isArray(value)) return 'array';
  if (typeof value === 'number') return Number.isInteger(value) ? 'integer' : 'number';
  return typeof value;
}

const typeMatches = (expected, actual) => expected === actual || (expected === 'number' && actual === 'integer');

/** Keywords in `schema` (not its children) this validator does not implement. */
export function unsupportedKeywords(schema) {
  return Object.keys(schema).filter(key => !implemented.has(key) && !annotations.has(key) && !key.startsWith('x-'));
}

/**
 * @param {object} document the OpenAPI document that $ref values point into
 * @returns {(schema: object, value: unknown, path?: string) => string[]} a validator returning error messages
 */
export function createValidator(document) {
  function resolve(reference) {
    if (!reference.startsWith('#/')) throw new Error('Only local references are supported: ' + reference);
    const target = reference.slice(2).split('/').reduce((node, part) => node?.[part.replace(/~1/g, '/').replace(/~0/g, '~')], document);
    if (!target) throw new Error('Unresolved reference ' + reference);
    return target;
  }

  function validate(schema, value, path = '$') {
    const unknown = unsupportedKeywords(schema);
    if (unknown.length) throw new Error(`Unsupported schema keyword(s) ${unknown.join(', ')} at ${path}`);
    if (schema.$ref) return validate(resolve(schema.$ref), value, path);
    const errors = [];
    const actual = typeOf(value);
    if (schema.type !== undefined) {
      const types = Array.isArray(schema.type) ? schema.type : [schema.type];
      if (!types.some(type => typeMatches(type, actual))) return [`${path}: expected ${types.join(' or ')}, got ${actual}`];
    }
    if (schema.enum && !schema.enum.some(option => option === value)) errors.push(`${path}: ${JSON.stringify(value)} is not one of ${schema.enum.join(', ')}`);
    if (Object.hasOwn(schema, 'const') && schema.const !== value) errors.push(`${path}: expected ${JSON.stringify(schema.const)}`);
    if (actual === 'string') {
      if (schema.minLength !== undefined && value.length < schema.minLength) errors.push(`${path}: shorter than ${schema.minLength}`);
      if (schema.maxLength !== undefined && value.length > schema.maxLength) errors.push(`${path}: longer than ${schema.maxLength}`);
      if (schema.pattern !== undefined && !new RegExp(schema.pattern, 'u').test(value)) errors.push(`${path}: does not match ${schema.pattern}`);
      if (schema.format !== undefined) {
        if (!formats[schema.format]) throw new Error(`Unsupported format ${schema.format} at ${path}`);
        if (!formats[schema.format](value)) errors.push(`${path}: not a valid ${schema.format}`);
      }
    }
    if (actual === 'integer' || actual === 'number') {
      if (schema.minimum !== undefined && value < schema.minimum) errors.push(`${path}: below ${schema.minimum}`);
      if (schema.maximum !== undefined && value > schema.maximum) errors.push(`${path}: above ${schema.maximum}`);
    }
    if (actual === 'array' && schema.items) value.forEach((item, index) => errors.push(...validate(schema.items, item, `${path}[${index}]`)));
    if (actual === 'object') {
      const properties = schema.properties ?? {};
      for (const key of schema.required ?? []) if (!Object.hasOwn(value, key)) errors.push(`${path}: missing required ${key}`);
      for (const [key, item] of Object.entries(value)) {
        if (Object.hasOwn(properties, key)) errors.push(...validate(properties[key], item, `${path}.${key}`));
        else if (schema.additionalProperties === false) errors.push(`${path}: unexpected property ${key}`);
        else if (schema.additionalProperties && typeof schema.additionalProperties === 'object') {
          errors.push(...validate(schema.additionalProperties, item, `${path}.${key}`));
        }
      }
    }
    return errors;
  }

  return validate;
}

/** Every schema object reachable in `document` (components, parameters, responses), for keyword audits. */
export function* schemaNodes(node, path = '$') {
  if (!node || typeof node !== 'object') return;
  if (Array.isArray(node)) {
    for (const [index, item] of node.entries()) yield* schemaNodes(item, `${path}[${index}]`);
    return;
  }
  if (node.schema && typeof node.schema === 'object') yield* walkSchema(node.schema, `${path}.schema`);
  for (const [key, value] of Object.entries(node)) {
    if (key === 'schema') continue;
    if (key === 'schemas' && path.endsWith('.components')) {
      for (const [name, schema] of Object.entries(value)) yield* walkSchema(schema, `${path}.schemas.${name}`);
    } else yield* schemaNodes(value, `${path}.${key}`);
  }
}

function* walkSchema(schema, path) {
  yield [path, schema];
  for (const [key, child] of Object.entries(schema.properties ?? {})) yield* walkSchema(child, `${path}.properties.${key}`);
  if (schema.items) yield* walkSchema(schema.items, `${path}.items`);
  if (schema.additionalProperties && typeof schema.additionalProperties === 'object') yield* walkSchema(schema.additionalProperties, `${path}.additionalProperties`);
}

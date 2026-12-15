// Every request body in the public contract must reject unknown properties, so
// generated clients and the server agree that extra fields are an error.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

const openapi = JSON.parse(readFileSync(new URL('../../../packages/contracts/openapi.json', import.meta.url), 'utf8'));
const schemas = openapi.components?.schemas ?? {};

function resolve(schema, seen = new Set()) {
  if (!schema?.$ref) return schema;
  const name = schema.$ref.split('/').at(-1);
  assert.ok(!seen.has(name), 'circular reference ' + name);
  seen.add(name);
  return resolve(schemas[name], seen);
}

// Collects object schemas reachable from a request body, including oneOf/anyOf/allOf branches.
function objectSchemas(schema, found = []) {
  const resolved = resolve(schema);
  if (!resolved) return found;
  for (const key of ['oneOf', 'anyOf', 'allOf']) for (const branch of resolved[key] ?? []) objectSchemas(branch, found);
  if (resolved.type === 'object' || resolved.properties) found.push(resolved);
  return found;
}

test('every request body schema sets additionalProperties: false', () => {
  const loose = [];
  let bodies = 0;
  for (const [path, operations] of Object.entries(openapi.paths)) {
    for (const [method, operation] of Object.entries(operations)) {
      const schema = operation.requestBody?.content?.['application/json']?.schema;
      if (!schema) continue;
      bodies++;
      const objects = objectSchemas(schema);
      if (!objects.length || objects.some(object => object.additionalProperties !== false)) loose.push(`${method.toUpperCase()} ${path}`);
    }
  }
  assert.ok(bodies > 0, 'the contract declares request bodies');
  assert.deepEqual(loose, []);
});

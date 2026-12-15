import test from 'node:test';
import assert from 'node:assert/strict';
import { apiOrigin, checkedOrigin, staffOrigin, webOrigin } from './origins.mjs';

test('defaults match the running local stack', () => {
  assert.equal(webOrigin({}), 'http://127.0.0.1:3000');
  assert.equal(staffOrigin({}), 'http://localhost:3001');
  assert.equal(apiOrigin({}), 'http://127.0.0.1:4300');
  assert.equal(webOrigin({ DJL_LOCAL_WEB_PORT: '3100' }), 'http://127.0.0.1:3100');
});

test('only loopback http origins are accepted', () => {
  for (const bad of ['https://127.0.0.1:3000', 'http://example.com:3000', 'http://127.0.0.1', 'http://127.0.0.1:3000/path', 'http://10.0.0.1:80']) {
    assert.throws(() => checkedOrigin(bad, 'X'), /loopback/, bad);
  }
  assert.throws(() => webOrigin({ DJL_LOCAL_WEB_PORT: '80' }), /Invalid local port/);
});

test('the staff origin must use the localhost relying party name', () => {
  assert.throws(() => staffOrigin({ DJL_STAFF_ORIGIN: 'http://127.0.0.1:3001' }), /localhost/);
  assert.equal(staffOrigin({ DJL_STAFF_ORIGIN: 'http://localhost:4100' }), 'http://localhost:4100');
});

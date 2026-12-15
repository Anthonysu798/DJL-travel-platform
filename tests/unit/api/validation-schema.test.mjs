import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  idempotencyKey, invalid, offerId, optionalEnum, optionalInteger, optionalRecordId, optionalString, recordId, requiredString, strictFields,
} from '../../../services/api/src/validation/schema.mjs';

test('invalid() builds the error envelope fields and only names safe field identifiers', () => {
  const error = invalid('INVALID_QUERY', 'Bad.', 'startDate');
  assert.equal(error.code, 'INVALID_QUERY');
  assert.equal(error.status, 400);
  assert.deepEqual(error.details, { field: 'startDate' });
  assert.equal(invalid('X_Y', 'm', '<script>').details, undefined);
  assert.equal(invalid('X_Y', 'm', 'a'.repeat(60)).details, undefined);
});

test('strictFields rejects unknown keys and non-objects without echoing the key', () => {
  assert.deepEqual(strictFields({ a: 1 }, ['a', 'b']), { a: 1 });
  assert.deepEqual(strictFields({}, []), {});
  for (const body of [{ c: 1 }, null, [], 'x']) {
    assert.throws(() => strictFields(body, ['a']), error => error.code === 'INVALID_REQUEST' && error.details === undefined &&
      error.message === 'This request has an unsupported field.');
  }
  assert.throws(() => strictFields({ c: 1 }, [], { code: 'INVALID_DETAILS', message: 'm' }), { code: 'INVALID_DETAILS' });
});

test('optionalString trims, bounds length, blocks control and format characters and checks patterns', () => {
  const rules = { field: 'q', code: 'INVALID_QUERY', message: 'm', max: 5 };
  assert.equal(optionalString(undefined, rules), undefined);
  assert.equal(optionalString(null, rules), undefined);
  assert.equal(optionalString('  ab ', rules), 'ab');
  assert.equal(optionalString('', rules), '');
  assert.equal(optionalString('  ', { ...rules, emptyAsAbsent: true }), undefined);
  for (const value of ['abcdef', 'a\u0000b', 'a​b', 12, ['a'], {}]) {
    assert.throws(() => optionalString(value, rules), { code: 'INVALID_QUERY', details: { field: 'q' } }, JSON.stringify(value));
  }
  assert.throws(() => optionalString('ab1', { ...rules, pattern: /^[a-z]+$/ }), { code: 'INVALID_QUERY' });
  assert.throws(() => optionalString('a', { ...rules, min: 2 }), { code: 'INVALID_QUERY' });
  assert.throws(() => requiredString(undefined, rules), { code: 'INVALID_QUERY' });
  assert.equal(requiredString('ok', rules), 'ok');
});

test('optionalInteger accepts integers and digit strings only, within range', () => {
  const rules = { field: 'quantity', code: 'INVALID_QUANTITY', message: 'm', min: 1, max: 9 };
  assert.equal(optionalInteger(undefined, rules), undefined);
  assert.equal(optionalInteger(2, rules), 2);
  assert.equal(optionalInteger('9', rules), 9);
  for (const value of ['2.0', [3], 0, 10, '10', '-1', ' 2', '1e1', '', true, 2.5, NaN, Infinity, '0x2']) {
    assert.throws(() => optionalInteger(value, rules), { code: 'INVALID_QUANTITY', details: { field: 'quantity' } }, String(value));
  }
});

test('optionalEnum normalizes, treats empty as absent and rejects other values', () => {
  const lower = { code: 'INVALID_QUERY', normalize: text => text.toLowerCase() };
  assert.equal(optionalEnum('SKI', ['ski'], lower), 'ski');
  assert.equal(optionalEnum('', ['ski'], lower), undefined);
  assert.equal(optionalEnum(undefined, ['ski'], lower), undefined);
  for (const value of ['beach', 3, ['ski'], 'x'.repeat(65)]) assert.throws(() => optionalEnum(value, ['ski'], lower), { code: 'INVALID_QUERY' });
  assert.throws(() => optionalEnum('usd', ['USD', 'CAD']), { code: 'INVALID_REQUEST' });
  assert.throws(() => optionalEnum('EUR', ['USD', 'CAD']), { code: 'INVALID_REQUEST' });
  assert.equal(optionalEnum('CAD', ['USD', 'CAD']), 'CAD');
});

test('record and offer ids read as unavailable when malformed', () => {
  const id = '6f1c1b0e-3d55-4a0e-9a59-2d3c4b5a6f70';
  assert.equal(recordId(id), id);
  assert.equal(optionalRecordId(undefined), undefined);
  for (const value of ['6f1c1b0e-3d55-4a0e-9a59-2d3c4b5a6f7', 'not-a-uuid', '', 5, null]) {
    assert.throws(() => recordId(value), { code: 'NOT_FOUND', status: 404 });
  }
  assert.equal(offerId('hotel-refund'), 'hotel-refund');
  for (const value of ['Hotel', 'a/b', '', 'x'.repeat(81), 3]) assert.throws(() => offerId(value), { code: 'NOT_FOUND' });
});

test('idempotency keys are 8 to 128 safe characters', () => {
  assert.equal(idempotencyKey('abcd1234'), 'abcd1234');
  assert.equal(idempotencyKey('a'.repeat(128)), 'a'.repeat(128));
  for (const value of ['short', 'a'.repeat(129), 'has space1', undefined, 12345678]) {
    assert.throws(() => idempotencyKey(value), { code: 'INVALID_IDEMPOTENCY_KEY', status: 400 });
  }
});

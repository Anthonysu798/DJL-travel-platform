import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ServiceError } from '../../../services/api/src/errors.mjs';
import {
  DISPOSITIONS, LEGACY_CODE_MAP, PROVIDER_ERROR_CODES, ProviderError, ProviderRejectedError, ProviderUncertainError,
  ProviderUnavailableError, classifyProviderError, describeProviderError, providerErrorForStatus, withProviderErrors,
} from '../../../services/api/src/integrations/errors.mjs';

test('every taxonomy code has an HTTP status and one disposition', () => {
  for (const [code, spec] of Object.entries(PROVIDER_ERROR_CODES)) {
    assert.ok(DISPOSITIONS.includes(spec.disposition), code);
    assert.ok(Number.isInteger(spec.status) && spec.status >= 400 && spec.status < 600, code);
    assert.deepEqual(describeProviderError(code), { code, status: spec.status, disposition: spec.disposition });
  }
  assert.equal(describeProviderError('NOPE'), undefined);
  assert.equal(PROVIDER_ERROR_CODES.PROVIDER_UNAVAILABLE.disposition, 'retryable');
  assert.equal(PROVIDER_ERROR_CODES.OUTCOME_UNKNOWN.disposition, 'reconcile');
  for (const code of ['SOLD_OUT', 'PRICE_CHANGED', 'PAYMENT_DECLINED', 'PAYMENT_ACTION_REQUIRED', 'INVALID_INPUT', 'NOT_SUPPORTED']) {
    assert.equal(PROVIDER_ERROR_CODES[code].disposition, 'definitive', code);
  }
});

test('error classes carry disposition flags and render as safe ServiceErrors', () => {
  const unavailable = new ProviderUnavailableError({ provider: 'mock', operation: 'search' });
  assert.ok(unavailable instanceof ServiceError && unavailable instanceof ProviderError);
  assert.equal(unavailable.code, 'PROVIDER_UNAVAILABLE');
  assert.equal(unavailable.status, 503);
  assert.equal(unavailable.retryable, true);
  assert.equal(new ProviderUnavailableError({ code: 'RATE_LIMITED' }).code, 'RATE_LIMITED');
  const uncertain = new ProviderUncertainError({ operation: 'create' });
  assert.equal(uncertain.pendingReconciliation, true);
  assert.equal(uncertain.disposition, 'reconcile');
  const rejected = new ProviderRejectedError('SOLD_OUT');
  assert.equal(rejected.status, 409);
  assert.equal(rejected.retryable, false);
  assert.throws(() => new ProviderRejectedError('OUTCOME_UNKNOWN'), TypeError);
  assert.throws(() => new ProviderError('MADE_UP'), TypeError);
});

test('unsafe labels and causes never reach the serialized error', () => {
  const cause = new Error('upstream said: card 4111111111111111 for jane@example.com');
  const error = new ProviderRejectedError('PAYMENT_DECLINED', { provider: 'Bad Provider!', operation: 'x'.repeat(100), providerCode: 'lower', cause, retryAfterSeconds: 99999 });
  assert.equal(error.provider, undefined);
  assert.equal(error.operation, undefined);
  assert.equal(error.providerCode, undefined);
  assert.equal(error.retryAfterSeconds, undefined);
  assert.equal(error.cause, cause);
  const text = error.message + JSON.stringify(error) + JSON.stringify(Object.entries(error));
  assert.ok(!text.includes('4111') && !text.includes('jane@'), 'cause text is not serialized');
});

test('legacy synthetic codes map onto the taxonomy and keep the original as providerCode', () => {
  const expectations = {
    MOCK_PROVIDER_OUTAGE: 'retryable', SUPPLIER_OUTCOME_UNKNOWN: 'reconcile', SUPPLIER_UNAVAILABLE: 'definitive',
    SOLD_OUT: 'definitive', AUTHORIZATION_EXPIRED: 'definitive', REFUND_LIMIT: 'definitive', REFUND_BINDING_CHANGED: 'definitive',
    INVALID_PAYMENT_TOKEN: 'definitive', PROVIDER_UNAVAILABLE: 'retryable',
  };
  for (const [legacy, disposition] of Object.entries(expectations)) {
    const classified = classifyProviderError(new ServiceError(legacy, 409), { provider: 'mock', operation: 'create' });
    assert.equal(classified.disposition, disposition, legacy);
    assert.equal(classified.code, LEGACY_CODE_MAP[legacy]);
    assert.equal(classified.providerCode, legacy);
    assert.equal(classified.provider, 'mock');
  }
});

test('unknown and transport failures fail safe: reconcile on mutations, retry on reads', () => {
  const abort = Object.assign(new Error('aborted'), { name: 'AbortError' });
  assert.equal(classifyProviderError(abort, { operation: 'create' }).code, 'OUTCOME_UNKNOWN');
  assert.equal(classifyProviderError(abort, { operation: 'search' }).code, 'PROVIDER_UNAVAILABLE');
  assert.equal(classifyProviderError(Object.assign(new Error(), { name: 'TimeoutError' }), { operation: 'refund' }).code, 'OUTCOME_UNKNOWN');
  assert.equal(classifyProviderError(Object.assign(new Error(), { code: 'ECONNRESET' }), { operation: 'capture' }).code, 'OUTCOME_UNKNOWN');
  assert.equal(classifyProviderError(Object.assign(new Error(), { code: 'ECONNREFUSED' }), { operation: 'capture' }).code, 'PROVIDER_UNAVAILABLE');
  assert.equal(classifyProviderError(new TypeError('boom'), { operation: 'authorize' }).code, 'OUTCOME_UNKNOWN');
  assert.equal(classifyProviderError(new TypeError('boom'), { operation: 'lookup' }).code, 'PROVIDER_UNAVAILABLE');
  assert.equal(classifyProviderError('string thrown', {}).code, 'PROVIDER_UNAVAILABLE');
  const original = new ProviderRejectedError('SOLD_OUT');
  assert.equal(classifyProviderError(original), original);
  assert.equal(classifyProviderError({ code: 'SOLD_OUT' }).code, 'SOLD_OUT');
});

test('HTTP statuses map to the taxonomy with mutation-aware 5xx handling', () => {
  const cases = [
    [429, 'search', 'RATE_LIMITED'], [500, 'search', 'PROVIDER_UNAVAILABLE'], [502, 'create', 'OUTCOME_UNKNOWN'],
    [408, 'refund', 'OUTCOME_UNKNOWN'], [401, 'search', 'PROVIDER_MISCONFIGURED'], [403, 'create', 'PROVIDER_MISCONFIGURED'],
    [404, 'getOffer', 'NOT_FOUND'], [409, 'create', 'SUPPLIER_REJECTED'], [402, 'authorize', 'PAYMENT_DECLINED'],
    [422, 'create', 'INVALID_INPUT'], [400, 'search', 'INVALID_INPUT'],
  ];
  for (const [status, operation, code] of cases) assert.equal(providerErrorForStatus(status, { operation }).code, code, status + ' ' + operation);
});

test('withProviderErrors passes results through and classifies failures', async () => {
  assert.equal(await withProviderErrors({ operation: 'search' }, () => 42), 42);
  await assert.rejects(withProviderErrors({ operation: 'create' }, async () => { throw new Error('lost'); }), { code: 'OUTCOME_UNKNOWN' });
  await assert.rejects(withProviderErrors({ operation: 'create' }, () => { throw new ServiceError('SOLD_OUT', 409); }), { code: 'SOLD_OUT', disposition: 'definitive' });
});

test('request validation codes from the kind modules are definitive INVALID_INPUT/NOT_SUPPORTED, never a retryable outage', () => {
  const expectations = {
    INVALID_ROUTE: 'INVALID_INPUT', INVALID_QUANTITY: 'INVALID_INPUT', OUTSIDE_COUNTER_HOURS: 'INVALID_INPUT',
    DRIVER_AGE_UNSUPPORTED: 'INVALID_INPUT', INVALID_DATES: 'INVALID_INPUT', UNSUPPORTED_KIND: 'NOT_SUPPORTED',
  };
  for (const [legacy, code] of Object.entries(expectations)) {
    assert.equal(LEGACY_CODE_MAP[legacy], code, legacy);
    // Reads and mutations alike: a validation refusal is never reclassified as an outage or an unknown outcome.
    for (const operation of ['search', 'getOffer', 'reprice', 'create']) {
      const cause = new ServiceError(legacy, 400, 'Choose a supported pick-up location.', { field: 'pickup' });
      const classified = classifyProviderError(cause, { provider: 'mock', operation });
      assert.ok(classified instanceof ProviderRejectedError, `${legacy} ${operation}`);
      assert.deepEqual([classified.code, classified.disposition, classified.retryable, classified.pendingReconciliation],
        [code, 'definitive', false, false], `${legacy} ${operation}`);
      assert.equal(classified.providerCode, legacy);
      assert.equal(classified.status, code === 'INVALID_INPUT' ? 400 : 409);
      assert.equal(classified.cause, cause, 'the original error stays available to domainError()');
    }
  }
  // Codes outside the map still fail safe exactly as before.
  assert.equal(classifyProviderError(new ServiceError('SOMETHING_NEW', 400), { operation: 'search' }).code, 'PROVIDER_UNAVAILABLE');
  assert.equal(classifyProviderError(new ServiceError('SOMETHING_NEW', 400), { operation: 'create' }).code, 'OUTCOME_UNKNOWN');
});

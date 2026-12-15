import { ServiceError } from '../../errors.mjs';

// Synthetic payment method tokens. Raw card data is never accepted: anything else is INVALID_PAYMENT_TOKEN.
const fixtures = new Map([
  ['tok_mock_success', 'success'],
  ['tok_mock_decline', 'decline'],
  ['tok_mock_step_up', 'step_up'],
  ['tok_mock_step_up_complete', 'success'],
]);

export function mockPaymentToken(token) {
  const fixture = fixtures.get(token);
  if (!fixture) throw new ServiceError('INVALID_PAYMENT_TOKEN', 400, 'Select a mock payment method.');
  return fixture;
}

import { ServiceError } from '../../../errors.mjs';

// Traveler count shared by every kind. Values arrive as numbers (JSON) or digit strings (query).
export function quantity(value, max = 9) {
  const result = Number(value ?? 1);
  if (!Number.isInteger(result) || result < 1 || result > max) {
    throw new ServiceError('INVALID_QUANTITY', 400, 'Enter a valid traveler count.');
  }
  return result;
}

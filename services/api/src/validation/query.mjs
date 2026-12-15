import { invalid } from './schema.mjs';

// One bound for every query string the API accepts (PM decision 33, V11-SPINE.2). The HTTP handler applies it to
// the raw search parameters before routing, so a route that reads no query (trip detail, receipts, health probes,
// identity) is bounded too; the route parsers in requests.mjs apply the same rule to the parsed object again.
//
// - at most 32 parameters, counted as sent (a repeated key counts each time);
// - at most 200 characters in each decoded value, and in each key name.
// Anything else is 400 INVALID_QUERY. Key names and values are never echoed back.

export const maxQueryKeys = 32;
export const maxQueryValue = 200;

export const queryTooLarge = () => invalid('INVALID_QUERY', 'This search has too many or too long values.');

/**
 * Bounds [key, value] pairs (URLSearchParams entries or Object.entries of a parsed query).
 * @param {Iterable<[string, unknown]>} entries
 */
export function assertBoundedQuery(entries) {
  let count = 0;
  for (const [key, value] of entries) {
    count += 1;
    if (count > maxQueryKeys || typeof key !== 'string' || key.length > maxQueryValue ||
        typeof value !== 'string' || value.length > maxQueryValue) {
      throw queryTooLarge();
    }
  }
}

/**
 * The handler's view of a query string: bounded first, then collapsed to an object as routes expect
 * (the last value of a repeated key wins, exactly as Object.fromEntries(url.searchParams) did).
 * @param {URLSearchParams} searchParams
 * @returns {Record<string, string>}
 */
export function boundedQueryObject(searchParams) {
  assertBoundedQuery(searchParams);
  return Object.fromEntries(searchParams);
}

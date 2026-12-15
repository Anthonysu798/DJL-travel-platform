import { unavailable } from '../errors.mjs';

/**
 * Composes route handlers. Each handler takes the request context and returns a result
 * ({ status, body, dropResponse? }) or a falsy value to pass. Unmatched requests are unavailable.
 */
export function composeRoutes(handlers) {
  return async function route(context) {
    for (const handler of handlers) {
      const result = await handler(context);
      if (result) return result;
    }
    throw unavailable();
  };
}

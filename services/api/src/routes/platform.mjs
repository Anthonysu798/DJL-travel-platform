import { ServiceError, unavailable } from '../errors.mjs';
import { transaction } from '../modules/transaction.mjs';
import { createGuest, favorites, lockGuest } from '../modules/platform/guests.mjs';
import { notifications } from '../modules/platform/notifications.mjs';
import { preferences, searches, watchInput, historyInput } from '../modules/platform/searches.mjs';
import { strictFields } from '../validation/schema.mjs';

const endpoints = [
  ['guest', 'POST', /^\/v1\/guest-sessions$/],
  ['favorites', 'GET', /^\/v1\/favorites$/],
  ['favorites', 'PUT DELETE', /^\/v1\/favorites\/travel\/destination\/([a-z0-9-]{1,100})$/],
  ['favorites', 'POST', /^\/v1\/favorites\/merge$/],
  ['preferences', 'GET PUT', /^\/v1\/preferences$/],
  ['history', 'GET POST DELETE', /^\/v1\/search-history$/],
  ['history', 'DELETE', /^\/v1\/search-history\/([^/]+)$/],
  ['notifications', 'GET', /^\/v1\/notifications(?:\/(unread-count))?$/],
  ['notifications', 'POST', /^\/v1\/notifications\/(read-all)$/],
  ['notifications', 'PUT', /^\/v1\/notifications\/([^/]+)\/read$/],
  ['notifications', 'DELETE', /^\/v1\/notifications\/([a-fA-F0-9-]{36})$/],
  ['watches', 'GET POST', /^\/v1\/fare-watches$/],
  ['watches', 'DELETE', /^\/v1\/fare-watches\/([^/]+)$/],
];

export function platformRoutes({ config, database, security }) {
  return async ({ request, method, path, body = {}, query = {}, now }) => {
    const endpoint = endpoints.find(([, verbs, pattern]) => verbs.split(' ').includes(method) && pattern.test(path));
    if (!endpoint) return null;
    if (!config.platformEnabled) throw new ServiceError('NOT_SUPPORTED', 409, 'This feature is unavailable.');
    const [name, , pattern] = endpoint;
    const [, id] = pattern.exec(path);
    const merge = name === 'favorites' && method === 'POST';
    if (merge) {
      strictFields(body, ['consent']);
      if (body.consent !== true) throw new ServiceError('ACTION_DENIED', 403, 'Confirm before merging saved destinations.');
    } else if (name === 'preferences' && method === 'PUT') strictFields(body, ['syncHistory']);
    else if (name === 'history' && method === 'POST') body = historyInput(body, now);
    else if (name === 'watches' && method === 'POST') body = watchInput(body, now);
    else strictFields(body, []);
    if (name === 'guest') return { status: 201, body: await createGuest(database, request, config, now) };

    // Never downgrade an invalid bearer to anonymous access.
    const anonymous = !merge && ['favorites', 'notifications'].includes(name) &&
      request.headers?.authorization === undefined && request.headers?.['x-djl-guest'] !== undefined;
    const owner = anonymous ? null : (await security.authenticate({ request, database, audience: 'traveler', now })).id;
    const result = await transaction(database, async c => {
      if (owner && method !== 'GET') {
        const { rowCount } = await c.query(`SELECT 1 FROM sec_people WHERE alias=$1 AND audience='traveler' AND active FOR UPDATE`, [owner]);
        if (!rowCount) throw unavailable();
      }
      const guest = anonymous || merge ? await lockGuest(c, request, now, owner) : null;
      const input = { guestId:guest?.id, owner, method, id, now, body, security };
      if (name === 'favorites') return favorites(c, { ...input, guest, dest: id });
      if (name === 'preferences') return preferences(c, input);
      if (name === 'notifications') {
        const action = method === 'GET' || method === 'POST' ? id : undefined;
        return notifications(c, { ...input, query, action, id: action ? undefined : id });
      }
      return searches(c, { ...input, history: name === 'history' });
    });
    return { status: 200, body: result };
  };
}

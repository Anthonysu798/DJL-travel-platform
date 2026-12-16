import { ServiceError, unavailable } from '../errors.mjs';
import { transaction } from '../modules/transaction.mjs';
import {
  assistantBody, assistantContext, closeCase, getCase, listCases, openCaseBody, openCase, replyBody, replyToCase,
} from '../modules/support/service.mjs';
import { createAssistant } from '../integrations/assistant/index.mjs';
import { strictFields } from '../validation/schema.mjs';

const casePath = /^\/v1\/support\/cases\/([^/]+)(?:\/(messages|close))?$/;
const windowMs = 10 * 60_000;
const perWindow = 30;

// Traveler support desk (cases and the assistant). The assistant provider is chosen once at startup; a missing or
// invalid provider key falls back to the grounded mock so the desk never goes dark.
export function supportRoutes({ database, security, env = process.env, assistant }) {
  let ready = assistant ? Promise.resolve(assistant) : createAssistant(env).catch(() => createAssistant({}));
  const usage = new Map();
  const limit = (owner, now) => {
    const at = now.getTime();
    const recent = (usage.get(owner) ?? []).filter(t => at - t < windowMs);
    if (recent.length >= perWindow) throw new ServiceError('RATE_LIMITED', 429, 'Too many questions in a short time. Try again in a few minutes.', { retryAfter: 120 });
    recent.push(at);
    usage.set(owner, recent);
  };
  const traveler = async (request, now) => (await security.authenticate({ request, database, audience: 'traveler', now })).id;
  const active = async (c, owner) => {
    const { rowCount } = await c.query(`SELECT 1 FROM sec_people WHERE alias=$1 AND audience='traveler' AND active FOR UPDATE`, [owner]);
    if (!rowCount) throw unavailable();
  };
  return async function support({ request, method, path, body = {}, now }) {
    if (path === '/v1/support/assistant' && method === 'POST') {
      const input = assistantBody(body);
      const owner = await traveler(request, now);
      limit(owner, now);
      const context = await transaction(database, c => assistantContext(c, owner));
      const answer = await (await ready).reply({ ...input, context, signal: AbortSignal.timeout(30_000) });
      return { status: 200, body: { text: answer.text, topic: answer.topic ?? 'other', suggestCase: !!answer.suggestCase,
        provider: answer.degraded ? 'mock' : (await ready).provider } };
    }
    if (path === '/v1/support/cases') {
      if (method === 'GET') {
        strictFields(body, []);
        const owner = await traveler(request, now);
        return { status: 200, body: await transaction(database, c => listCases(c, owner)) };
      }
      if (method === 'POST') {
        const input = openCaseBody(body);
        const owner = await traveler(request, now);
        return { status: 201, body: await transaction(database, async c => { await active(c, owner); return openCase(c, owner, input, now); }) };
      }
      return null;
    }
    const match = casePath.exec(path);
    if (!match) return null;
    const [, id, action] = match;
    if (method === 'GET' && !action) {
      strictFields(body, []);
      const owner = await traveler(request, now);
      return { status: 200, body: await transaction(database, c => getCase(c, owner, id)) };
    }
    if (method === 'POST' && action === 'messages') {
      const input = replyBody(body);
      const owner = await traveler(request, now);
      return { status: 200, body: await transaction(database, async c => { await active(c, owner); return replyToCase(c, owner, id, input, now); }) };
    }
    if (method === 'POST' && action === 'close') {
      strictFields(body, []);
      const owner = await traveler(request, now);
      return { status: 200, body: await transaction(database, async c => { await active(c, owner); return closeCase(c, owner, id, now); }) };
    }
    return null;
  };
}

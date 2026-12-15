// A local fake of the Stripe v1 endpoints the stripe payment adapter calls, serving synthetic objects shaped from
// the API reference (https://docs.stripe.com/api/payment_intents, /api/refunds, /api/payment_methods,
// /api/confirmation_tokens, /api/errors). Plain HTTP on 127.0.0.1; the adapter keeps its https-only base URL and
// reaches this server through the transport below, which rewrites the origin. Library, not a test file.
//
// Synthetic payment methods (no card data anywhere):
//   pm_fake_visa, pm_fake_ok_*  authorize to requires_capture      pm_fake_3ds          requires_action (3-D Secure)
//   pm_fake_decline             402 card_error card_declined        pm_fake_insufficient 402 card_declined/insufficient_funds
//   pm_fake_auth_required       402 card_error authentication_required
//   pm_fake_sepa                a non-card PaymentMethod             ctoken_fake_ok / _expired / _used  ConfirmationTokens
//   ctoken_fake_3ds, ctoken_fake_3ds_<suffix>  a ConfirmationToken whose confirmation requires_action; once an intent
//                               used it, retrieving it names that intent in payment_intent (as Stripe does)
// Anything else is resource_missing.
import { createHmac } from 'node:crypto';
import http from 'node:http';

export const FAKE_STRIPE_BASE = 'https://api.stripe.test';
const THREE_DS_TOKEN = /^ctoken_fake_3ds(?:_[A-Za-z0-9]+)?$/;
const DAY = 86_400;

/** Stripe-Signature header for a raw body, as Stripe computes it. https://docs.stripe.com/webhooks#verify-manually */
export function stripeSignatureHeader(secret, raw, timestampSeconds = Math.floor(Date.now() / 1000), extra = []) {
  const signature = createHmac('sha256', secret).update(timestampSeconds + '.').update(raw).digest('hex');
  return ['t=' + timestampSeconds, 'v1=' + signature, ...extra].join(',');
}

/** Parse Stripe's bracketed form encoding (metadata[k]=v, expand[]=x) into nested objects and arrays. */
export function parseForm(text) {
  const result = {};
  for (const [key, value] of new URLSearchParams(text)) {
    const path = key.replace(/\]/g, '').split('[');
    let node = result;
    path.forEach((part, index) => {
      const last = index === path.length - 1;
      const next = path[index + 1];
      if (last) {
        if (part === '') node.push(value);
        else node[part] = value;
        return;
      }
      if (node[part] === undefined) node[part] = next === '' ? [] : {};
      node = node[part];
    });
  }
  return result;
}

const error = (status, body, headers = {}) => ({ status, body: { error: body }, headers });

/**
 * @param {{secretKey: string, apiVersion: string, now?: () => number}} options
 */
export async function startFakeStripe({ secretKey, apiVersion, now = () => Date.now() }) {
  const state = {
    intents: new Map(), charges: new Map(), refunds: [], idempotency: new Map(), requests: [], tokenUses: new Map(),
    lose: [], fail: [], hiddenFromSearch: new Set(), available: true, counter: 0,
  };
  const seconds = () => Math.floor(now() / 1000);
  const nextId = prefix => prefix + '_fake' + String(++state.counter).padStart(6, '0');

  const view = (intent, expand = []) => {
    const charge = intent.latest_charge ? state.charges.get(intent.latest_charge) : null;
    const inline = expand.includes('latest_charge') || expand.includes('data.latest_charge');
    return { ...intent, metadata: { ...intent.metadata }, latest_charge: charge && inline ? { ...charge } : intent.latest_charge };
  };

  function createIntent(form) {
    const amount = Number(form.amount);
    if (!/^\d+$/.test(form.amount ?? '') || amount < 50 || amount > 99_999_999) {
      return error(400, { type: 'invalid_request_error', code: 'parameter_invalid_integer', param: 'amount', message: 'Invalid integer' });
    }
    if (!/^[a-z]{3}$/.test(form.currency ?? '')) return error(400, { type: 'invalid_request_error', param: 'currency', message: 'Invalid currency' });
    const reference = form.payment_method ?? form.confirmation_token;
    const known = /^pm_fake_(visa|ok_\w+|3ds|decline|insufficient|auth_required)$/.test(reference ?? '') || reference === 'ctoken_fake_ok' ||
      THREE_DS_TOKEN.test(reference ?? '');
    if (!known) return error(400, { type: 'invalid_request_error', code: 'resource_missing', param: 'payment_method', message: 'No such PaymentMethod: ' + reference });
    const created = seconds();
    const intent = {
      id: nextId('pi'), object: 'payment_intent', amount, amount_capturable: 0, amount_received: 0, currency: form.currency,
      capture_method: form.capture_method ?? 'automatic_async', created, status: 'requires_payment_method', metadata: form.metadata ?? {},
      latest_charge: null, cancellation_reason: null, canceled_at: null, next_action: null, livemode: false,
      payment_method: reference.startsWith('pm_') ? reference : nextId('pm'),
    };
    intent.client_secret = intent.id + '_secret_synthetic';
    state.intents.set(intent.id, intent);
    if (THREE_DS_TOKEN.test(reference)) state.tokenUses.set(reference, intent.id);
    if (/decline|insufficient|auth_required/.test(reference)) {
      const code = reference.endsWith('auth_required') ? 'authentication_required' : 'card_declined';
      const declineCode = reference.endsWith('insufficient') ? 'insufficient_funds' : code === 'card_declined' ? 'generic_decline' : undefined;
      return error(402, { type: 'card_error', code, decline_code: declineCode, message: 'Your card was declined. ' + intent.client_secret,
        payment_intent: view(intent) });
    }
    if (reference.endsWith('3ds') || THREE_DS_TOKEN.test(reference)) {
      intent.status = 'requires_action';
      intent.next_action = { type: 'use_stripe_sdk', use_stripe_sdk: {} };
      return { status: 200, body: view(intent, form.expand ?? []) };
    }
    const charge = {
      id: nextId('ch'), object: 'charge', amount, amount_captured: 0, amount_refunded: 0, captured: false, currency: form.currency,
      payment_intent: intent.id, payment_method_details: { type: 'card', card: { brand: 'visa', last4: '4242', capture_before: created + 7 * DAY } },
    };
    state.charges.set(charge.id, charge);
    Object.assign(intent, { status: form.capture_method === 'manual' ? 'requires_capture' : 'succeeded', latest_charge: charge.id, amount_capturable: amount });
    return { status: 200, body: view(intent, form.expand ?? []) };
  }

  const unexpected = () => error(400, { type: 'invalid_request_error', code: 'payment_intent_unexpected_state',
    message: "This PaymentIntent's status is incompatible." });

  function capture(intent, form) {
    if (intent.status !== 'requires_capture') return unexpected();
    const charge = state.charges.get(intent.latest_charge);
    if (charge.payment_method_details.card.capture_before <= seconds()) {
      return error(400, { type: 'invalid_request_error', code: 'charge_expired_for_capture', message: 'expired' });
    }
    Object.assign(intent, { status: 'succeeded', amount_received: intent.amount, amount_capturable: 0 });
    Object.assign(charge, { amount_captured: intent.amount, captured: true });
    return { status: 200, body: view(intent, form.expand ?? []) };
  }

  function cancel(intent, form) {
    if (!['requires_payment_method', 'requires_capture', 'requires_confirmation', 'requires_action'].includes(intent.status)) return unexpected();
    Object.assign(intent, { status: 'canceled', amount_capturable: 0, canceled_at: seconds(), cancellation_reason: form.cancellation_reason ?? null });
    return { status: 200, body: view(intent, form.expand ?? []) };
  }

  function createRefund(form) {
    const intent = state.intents.get(form.payment_intent);
    if (!intent) return error(400, { type: 'invalid_request_error', code: 'resource_missing', param: 'payment_intent', message: 'No such payment_intent' });
    const charge = intent.latest_charge && state.charges.get(intent.latest_charge);
    if (intent.status !== 'succeeded' || !charge) {
      return error(400, { type: 'invalid_request_error', message: 'This PaymentIntent does not have a successful charge to refund.' });
    }
    const remaining = charge.amount_captured - charge.amount_refunded;
    if (remaining <= 0) return error(400, { type: 'invalid_request_error', code: 'charge_already_refunded', message: 'already refunded' });
    const amount = form.amount === undefined ? remaining : Number(form.amount);
    if (!Number.isInteger(amount) || amount <= 0 || amount > remaining) {
      return error(400, { type: 'invalid_request_error', param: 'amount', message: 'Refund amount is greater than unrefunded amount on charge' });
    }
    charge.amount_refunded += amount;
    const refund = { id: nextId('re'), object: 'refund', amount, currency: intent.currency, charge: charge.id, payment_intent: intent.id,
      created: seconds(), metadata: form.metadata ?? {}, reason: form.reason ?? null, status: 'succeeded' };
    state.refunds.push(refund);
    return { status: 200, body: { ...refund } };
  }

  function paymentMethod(id) {
    if (/^pm_fake_(visa|ok_\w+|3ds|decline|insufficient|auth_required)$/.test(id)) {
      return { status: 200, body: { id, object: 'payment_method', type: 'card', customer: null, card: { brand: 'visa', last4: '4242' } } };
    }
    if (id === 'pm_fake_sepa') return { status: 200, body: { id, object: 'payment_method', type: 'sepa_debit', customer: null } };
    return error(404, { type: 'invalid_request_error', code: 'resource_missing', param: 'payment_method', message: 'No such PaymentMethod: ' + id });
  }

  function confirmationToken(id) {
    const base = { id, object: 'confirmation_token', created: seconds(), expires_at: seconds() + 12 * 3600, payment_intent: null,
      setup_intent: null, use_stripe_sdk: true, payment_method_preview: { type: 'card', card: { brand: 'visa', last4: '4242' } } };
    if (id === 'ctoken_fake_ok') return { status: 200, body: base };
    if (id === 'ctoken_fake_expired') return { status: 200, body: { ...base, expires_at: seconds() - 60 } };
    if (id === 'ctoken_fake_used') return { status: 200, body: { ...base, payment_intent: 'pi_fake_used' } };
    if (THREE_DS_TOKEN.test(id)) return { status: 200, body: { ...base, payment_intent: state.tokenUses.get(id) ?? null } };
    return error(404, { type: 'invalid_request_error', code: 'resource_missing', message: 'No such confirmationtoken: ' + id });
  }

  function search(query) {
    const match = /^metadata\['([a-z_]+)'\]:'([^']*)'$/.exec(query.get('query') ?? '');
    if (!match) return error(400, { type: 'invalid_request_error', code: 'search_invalid_query', message: 'bad query' });
    const expand = query.getAll('expand[]');
    const data = [...state.intents.values()]
      .filter(intent => intent.metadata[match[1]] === match[2] && !state.hiddenFromSearch.has(intent.id))
      .sort((a, b) => b.created - a.created).slice(0, Number(query.get('limit') ?? 10)).map(intent => view(intent, expand));
    return { status: 200, body: { object: 'search_result', url: '/v1/payment_intents/search', has_more: false, data } };
  }

  function listRefunds(query) {
    const limit = Number(query.get('limit') ?? 10);
    let list = state.refunds.filter(refund => !query.get('payment_intent') || refund.payment_intent === query.get('payment_intent')).reverse();
    const after = query.get('starting_after');
    if (after) list = list.slice(list.findIndex(refund => refund.id === after) + 1);
    return { status: 200, body: { object: 'list', url: '/v1/refunds', has_more: list.length > limit, data: list.slice(0, limit).map(refund => ({ ...refund })) } };
  }

  function route(method, path, query, form) {
    let match;
    if (method === 'POST' && path === '/v1/payment_intents') return createIntent(form);
    if (method === 'GET' && path === '/v1/payment_intents/search') return search(query);
    if ((match = /^\/v1\/payment_intents\/([^/]+)(\/capture|\/cancel)?$/.exec(path))) {
      const intent = state.intents.get(decodeURIComponent(match[1]));
      if (!intent) return error(404, { type: 'invalid_request_error', code: 'resource_missing', message: 'No such payment_intent' });
      if (method === 'GET' && !match[2]) return { status: 200, body: view(intent, query.getAll('expand[]')) };
      if (method === 'POST' && match[2] === '/capture') return capture(intent, form);
      if (method === 'POST' && match[2] === '/cancel') return cancel(intent, form);
    }
    if (method === 'POST' && path === '/v1/refunds') return createRefund(form);
    if (method === 'GET' && path === '/v1/refunds') return listRefunds(query);
    if (method === 'GET' && (match = /^\/v1\/payment_methods\/([^/]+)$/.exec(path))) return paymentMethod(decodeURIComponent(match[1]));
    if (method === 'GET' && (match = /^\/v1\/confirmation_tokens\/([^/]+)$/.exec(path))) return confirmationToken(decodeURIComponent(match[1]));
    return error(404, { type: 'invalid_request_error', message: 'Unrecognized request URL' });
  }

  const server = http.createServer((request, response) => {
    const chunks = [];
    request.on('data', chunk => chunks.push(chunk));
    request.on('end', () => {
      const url = new URL(request.url, 'http://127.0.0.1');
      const text = Buffer.concat(chunks).toString('utf8');
      const form = parseForm(text);
      const key = request.headers['idempotency-key'];
      const record = { method: request.method, path: url.pathname, query: url.search, form, idempotencyKey: key,
        version: request.headers['stripe-version'], authorization: request.headers.authorization, contentType: request.headers['content-type'] };
      state.requests.push(record);
      const send = ({ status, body, headers = {} }) => {
        const lost = state.lose.findIndex(predicate => predicate(record));
        if (lost >= 0) {
          state.lose.splice(lost, 1);
          request.socket.destroy();
          return;
        }
        response.writeHead(status, { 'content-type': 'application/json', ...headers });
        response.end(JSON.stringify(body));
      };
      const failure = state.fail.findIndex(entry => entry.predicate(record));
      if (failure >= 0) {
        const [entry] = state.fail.splice(failure, 1);
        return send(entry.result);
      }
      if (request.headers.authorization !== 'Bearer ' + secretKey) {
        return send(error(401, { type: 'invalid_request_error', message: 'Invalid API Key provided: ' + String(request.headers.authorization).slice(7, 20) }));
      }
      // API v1 idempotency: a replay returns the stored response; other parameters under the same key are an
      // idempotency_error. https://docs.stripe.com/error-low-level#idempotency
      if (request.method === 'POST' && key) {
        const fingerprint = request.method + ' ' + url.pathname + ' ' + text;
        const stored = state.idempotency.get(key);
        if (stored && stored.fingerprint !== fingerprint) {
          return send(error(400, { type: 'idempotency_error', message: 'Keys for idempotent requests can only be used with the same parameters they were first used with.' }));
        }
        if (stored) return send({ ...stored.result, headers: { 'idempotent-replayed': 'true' } });
        const result = route(request.method, url.pathname, url.searchParams, form);
        state.idempotency.set(key, { fingerprint, result: { status: result.status, body: result.body } });
        return send(result);
      }
      return send(route(request.method, url.pathname, url.searchParams, form));
    });
  });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  const origin = 'http://127.0.0.1:' + server.address().port;
  // A port nothing listens on, for a genuine connection refusal while "unavailable".
  const closed = http.createServer();
  await new Promise(resolve => closed.listen(0, '127.0.0.1', resolve));
  const refusedOrigin = 'http://127.0.0.1:' + closed.address().port;
  await new Promise(resolve => closed.close(resolve));

  return {
    baseUrl: FAKE_STRIPE_BASE,
    state,
    /** fetch for the adapter: the https base URL is served by this local server (or refused while unavailable). */
    fetch: (url, init) => globalThis.fetch(String(url).replace(FAKE_STRIPE_BASE, state.available ? origin : refusedOrigin), init),
    setAvailable: available => { state.available = available; },
    /** Process the next matching request, then drop the connection without a response. */
    loseResponse: predicate => state.lose.push(predicate),
    /** Answer the next matching request with this response instead of processing it. */
    failNext: (predicate, result) => state.fail.push({ predicate, result }),
    hideFromSearch: intentId => state.hiddenFromSearch.add(intentId),
    completeAction: intentId => {
      const intent = state.intents.get(intentId);
      const charge = { id: nextId('ch'), object: 'charge', amount: intent.amount, amount_captured: 0, amount_refunded: 0, captured: false,
        currency: intent.currency, payment_intent: intent.id, payment_method_details: { type: 'card', card: { capture_before: seconds() + 7 * DAY } } };
      state.charges.set(charge.id, charge);
      Object.assign(intent, { status: 'requires_capture', next_action: null, latest_charge: charge.id, amount_capturable: intent.amount });
    },
    expire: intentId => Object.assign(state.intents.get(intentId), { status: 'canceled', cancellation_reason: 'automatic', amount_capturable: 0 }),
    shortenCaptureWindow: (intentId, captureBeforeSeconds) => {
      state.charges.get(state.intents.get(intentId).latest_charge).payment_method_details.card.capture_before = captureBeforeSeconds;
    },
    requestsTo: (method, path) => state.requests.filter(entry => entry.method === method && entry.path === path),
    close: () => new Promise(resolve => { server.closeAllConnections?.(); server.close(() => resolve()); }),
  };
}

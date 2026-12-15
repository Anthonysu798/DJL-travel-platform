// A local fake of the Duffel API (node:http on 127.0.0.1) serving synthetic responses shaped from Duffel's documented
// schemas: offer requests and offers, orders, order cancellations, places suggestions, stays search, fetch-all-rates,
// quotes and bookings, with the documented error envelope ({errors: [{type, code, title, message}], meta}).
// Nothing here is a real Duffel payload, customer or credential; every id, name and amount is invented.
//
// The adapter only accepts an https base URL, so tests give it https://api.duffel.test and the returned `fetch`
// rewrites that origin to this server; requests still travel over real HTTP with real headers and bodies.
//
// Scenario offers (ids are fixed so contract fixtures can name them):
//   flights: off_0000Refundable (refund allowed, GBP 75.00 penalty), off_0000Nonrefund, off_0000Lost (the order is
//            created, then the connection is dropped before the response), off_0000Garbled (the order is created, then the
//            201 body is cut off mid-JSON), off_0000Rejected (422 offer_no_longer_available)
//   stays:   srr_0000Alpha (rat_0000Tiered: two refund tiers; rat_0000Deposit: a deposit rate DJL does not sell),
//            srr_0000Beta (rat_0000Flat: nonrefundable), srr_0000Gamma (rat_0000Lost, rat_0000Rejected; not listed by search)
import { createHmac, randomBytes } from 'node:crypto';
import http from 'node:http';

export const FAKE_DUFFEL_ORIGIN = 'https://api.duffel.test';
const DAY = 86_400_000;
const isoDate = time => new Date(time).toISOString().slice(0, 10);

/** Synthetic traveler details for create requests (example.com, a 555-01xx number reserved for fiction). */
export const syntheticOrder = Object.freeze({
  travelers: Object.freeze([Object.freeze({ givenName: 'Avery', familyName: 'Example', bornOn: '1990-04-12', gender: 'f', title: 'ms' })]),
  contact: Object.freeze({ email: 'traveler@example.com', phoneNumber: '+14165550123' }),
});

/** A synthetic test-mode token (never a real one): the documented duffel_test_ prefix and random bytes. */
export const syntheticDuffelToken = (mode = 'sandbox') => (mode === 'live' ? 'duffel_live_' : 'duffel_test_') + randomBytes(18).toString('hex');

/** Sign a webhook body the documented way: X-Duffel-Signature: t=<unix>,v1=<hex HMAC-SHA256 of "t.body">. */
export function signDuffelWebhook(secret, raw, now = new Date()) {
  const t = String(Math.floor(now.getTime() / 1000));
  const v1 = createHmac('sha256', secret).update(t + '.').update(raw).digest('hex');
  return { 'X-Duffel-Signature': 't=' + t + ',v1=' + v1 };
}

const error = (status, type, code) => ({ status, body: { errors: [{ type, code, title: 'Synthetic ' + code,
  message: 'Synthetic error for ' + code, documentation_url: 'https://duffel.com/docs/api/overview/response-handling' }],
meta: { status, request_id: 'req_synthetic' } } });

/**
 * @param {{token: string, now?: () => Date, liveMode?: boolean}} options
 */
export async function startFakeDuffel({ token, now = () => new Date(), liveMode = false }) {
  let available = true;
  let sequence = 0;
  const nextId = prefix => prefix + '_0000' + String(++sequence).padStart(6, '0') + 'Syn';
  const failures = [];
  const requests = [];
  const orders = [];
  const bookings = [];
  const cancellations = new Map();
  const quotes = new Map();
  const base = now().getTime();
  const departure = isoDate(base + 60 * DAY);
  const back = isoDate(base + 67 * DAY);
  const checkIn = isoDate(base + 60 * DAY);
  const checkOut = isoDate(base + 63 * DAY);

  // ------------------------------------------------------------------ flights
  const place = (code, name, zone) => ({ type: 'airport', iata_code: code, name, time_zone: zone, city_name: name });
  const yyz = place('YYZ', 'Synthetic Toronto Airport', 'America/Toronto');
  const bze = place('BZE', 'Synthetic Belize Airport', 'America/Belize');
  const slice = (origin, destination, date) => ({
    origin, destination, duration: 'PT4H45M',
    segments: [{ origin, destination, departing_at: date + 'T09:30:00', arriving_at: date + 'T13:15:00',
      marketing_carrier: { iata_code: 'ZZ', name: 'Synthetic Air' }, marketing_carrier_flight_number: '0101',
      passengers: [{ passenger_id: 'pas_0000Synthetic1', cabin_class: 'economy' }] }],
  });
  const flightOffer = (id, total, baseAmount, refund) => ({
    id, live_mode: liveMode, total_amount: total, total_currency: 'GBP', base_amount: baseAmount, base_currency: 'GBP',
    tax_amount: (Number(total) - Number(baseAmount)).toFixed(2), tax_currency: 'GBP',
    expires_at: new Date(base + DAY).toISOString(), owner: { name: 'Synthetic Air', iata_code: 'ZZ' },
    slices: [slice(yyz, bze, departure), slice(bze, yyz, back)],
    passengers: [{ id: 'pas_0000Synthetic1', type: 'adult' }],
    conditions: { refund_before_departure: refund, change_before_departure: null },
    payment_requirements: { requires_instant_payment: true, payment_required_by: null, price_guarantee_expires_at: null },
    passenger_identity_documents_required: false,
  });
  const flightOffers = new Map([
    ['off_0000Refundable', flightOffer('off_0000Refundable', '420.50', '380.00', { allowed: true, penalty_amount: '75.00', penalty_currency: 'GBP' })],
    ['off_0000Nonrefund', flightOffer('off_0000Nonrefund', '455.00', '410.00', { allowed: false, penalty_amount: null, penalty_currency: null })],
    ['off_0000Lost', flightOffer('off_0000Lost', '470.00', '420.00', { allowed: true, penalty_amount: '0.00', penalty_currency: 'GBP' })],
    ['off_0000Garbled', flightOffer('off_0000Garbled', '475.00', '425.00', { allowed: true, penalty_amount: '0.00', penalty_currency: 'GBP' })],
    ['off_0000Rejected', flightOffer('off_0000Rejected', '480.00', '430.00', null)],
  ]);
  const listedFlights = ['off_0000Refundable', 'off_0000Nonrefund'];

  // ------------------------------------------------------------------ stays
  const tier = (amount, days) => ({ refund_amount: amount, currency: 'USD', before: new Date(base + days * DAY).toISOString() });
  const rate = (id, total, options = {}) => ({
    id, name: 'Synthetic ' + id.slice(9) + ' rate', total_amount: total, total_currency: 'USD',
    base_amount: options.base ?? (Number(total) - 40).toFixed(2), base_currency: 'USD', tax_amount: '30.00', tax_currency: 'USD',
    fee_amount: '10.00', fee_currency: 'USD', due_at_accommodation_amount: options.due ?? '25.00', due_at_accommodation_currency: 'USD',
    payment_type: options.paymentType ?? 'pay_now', available_payment_methods: ['balance'], board_type: 'room_only',
    expires_at: new Date(base + DAY).toISOString(), cancellation_timeline: options.timeline ?? [], quantity_available: 3,
  });
  const accommodation = (id, name, rooms) => ({
    id, name, rating: 4, location: { address: { city_name: 'Synthetic City', country_code: 'BZ', line_one: '1 Example Street' },
      geographic_coordinates: { latitude: 17.25, longitude: -88.76 } }, rooms,
  });
  const result = (id, acc) => ({ id, check_in_date: checkIn, check_out_date: checkOut, rooms: 1,
    guests: [{ type: 'adult' }, { type: 'adult' }], expires_at: new Date(base + DAY).toISOString(),
    cheapest_rate_total_amount: '0.00', cheapest_rate_currency: 'USD', accommodation: acc });
  const tiered = rate('rat_0000Tiered', '640.00', { timeline: [tier('640.00', 20), tier('320.00', 40)] });
  const stayResults = new Map([
    ['srr_0000Alpha', result('srr_0000Alpha', accommodation('acc_0000Alpha', 'Synthetic Harbour Hotel', [
      { name: 'Synthetic King Room', rates: [tiered, rate('rat_0000Deposit', '500.00', { paymentType: 'deposit' })] }]))],
    ['srr_0000Beta', result('srr_0000Beta', accommodation('acc_0000Beta', 'Synthetic Garden Inn', [
      { name: 'Synthetic Twin Room', rates: [rate('rat_0000Flat', '700.00')] }]))],
    ['srr_0000Gamma', result('srr_0000Gamma', accommodation('acc_0000Gamma', 'Synthetic Reef Lodge', [
      { name: 'Synthetic Suite', rates: [rate('rat_0000Lost', '810.00', { timeline: [tier('810.00', 30)] }), rate('rat_0000Rejected', '820.00')] }]))],
  ]);
  const listedStays = ['srr_0000Alpha', 'srr_0000Beta'];
  const rateOwner = rateId => [...stayResults.values()].find(entry => entry.accommodation.rooms.some(room => room.rates.some(item => item.id === rateId)));

  // ------------------------------------------------------------------ helpers
  const page = (items, url) => {
    const limit = Math.min(200, Math.max(1, Number(url.searchParams.get('limit') ?? 50)));
    const offset = url.searchParams.get('after') ? Number(Buffer.from(url.searchParams.get('after'), 'base64url').toString()) : 0;
    const slice = items.slice(offset, offset + limit);
    const after = offset + limit < items.length ? Buffer.from(String(offset + limit)).toString('base64url') : null;
    return { status: 200, body: { meta: { limit, after }, data: slice } };
  };
  const order = (offer, passengers, metadata) => ({
    id: nextId('ord'), live_mode: liveMode, type: 'instant', booking_reference: 'SYN' + String(sequence).padStart(3, '0'),
    total_amount: offer.total_amount, total_currency: offer.total_currency, base_amount: offer.base_amount, base_currency: 'GBP',
    tax_amount: offer.tax_amount, tax_currency: 'GBP', offer_id: offer.id, slices: offer.slices, owner: offer.owner,
    passengers: passengers.map(passenger => ({ id: passenger.id, given_name: passenger.given_name, family_name: passenger.family_name })),
    // One electronic ticket per passenger (https://duffel.com/docs/api/v2/orders, documents); synthetic 999 numbers.
    documents: passengers.map((passenger, index) => ({ type: 'electronic_ticket', passenger_ids: [passenger.id],
      unique_identifier: '999' + String(sequence * 10 + index).padStart(10, '0') })),
    metadata, cancelled_at: null, cancellation: null, created_at: now().toISOString(),
    payment_status: { awaiting_payment: false, paid_at: now().toISOString() }, available_actions: ['cancel'],
  });

  function route(method, url, body) {
    const path = url.pathname;
    let match;
    if (method === 'GET' && path === '/air/airlines') return { status: 200, body: { meta: { after: null }, data: [{ id: 'arl_0000Synthetic', name: 'Synthetic Air' }] } };
    if (method === 'POST' && path === '/air/offer_requests') {
      const data = body?.data;
      if (!Array.isArray(data?.slices) || !Array.isArray(data?.passengers)) return error(422, 'validation_error', 'validation_required');
      return { status: 201, body: { data: { id: nextId('orq'), live_mode: liveMode, slices: data.slices, offers: [],
        passengers: data.passengers.map(() => ({ id: 'pas_0000Synthetic1', type: 'adult' })) } } };
    }
    if (method === 'GET' && path === '/air/offers') {
      if (!url.searchParams.get('offer_request_id')) return error(422, 'validation_error', 'validation_required');
      const items = listedFlights.map(id => flightOffers.get(id));
      if (url.searchParams.get('sort') === 'total_amount') items.sort((a, b) => Number(a.total_amount) - Number(b.total_amount));
      return page(items, url);
    }
    if (method === 'GET' && (match = /^\/air\/offers\/([^/]+)$/.exec(path))) {
      const offer = flightOffers.get(decodeURIComponent(match[1]));
      return offer ? { status: 200, body: { data: offer } } : error(404, 'invalid_request_error', 'not_found');
    }
    if (method === 'POST' && path === '/air/orders') {
      const data = body?.data ?? {};
      const offer = flightOffers.get(data.selected_offers?.[0]);
      if (!offer) return error(422, 'invalid_state_error', 'offer_no_longer_available');
      if (offer.id === 'off_0000Rejected') return error(422, 'airline_error', 'offer_no_longer_available');
      const passengers = Array.isArray(data.passengers) ? data.passengers : [];
      const required = ['id', 'given_name', 'family_name', 'gender', 'title', 'born_on', 'email', 'phone_number'];
      if (!passengers.length || passengers.some(passenger => required.some(field => typeof passenger?.[field] !== 'string'))) {
        return error(422, 'validation_error', 'validation_required');
      }
      const payment = data.payments?.[0];
      if (payment?.type !== 'balance' || payment.amount !== offer.total_amount) return error(422, 'invalid_state_error', 'payment_amount_does_not_match_order_amount');
      if (payment.currency !== offer.total_currency) return error(422, 'invalid_state_error', 'payment_currency_does_not_match_order_currency');
      // Duffel allows one booking per offer request; the fake shares offers across searches, so it keys on the booking.
      if (orders.some(item => item.offer_id === offer.id && item.metadata?.djl_booking_id === data.metadata?.djl_booking_id)) {
        return error(422, 'invalid_state_error', 'order_creation_already_attempted');
      }
      const created = order(offer, passengers, data.metadata ?? null);
      orders.unshift(created);
      if (offer.id === 'off_0000Lost') return { destroy: true };
      // A truncated body: the order exists but the answer cannot be read.
      if (offer.id === 'off_0000Garbled') return { status: 201, body: JSON.stringify({ data: created }).slice(0, 60) };
      return { status: 201, body: { data: created } };
    }
    if (method === 'GET' && path === '/air/orders') {
      let items = [...orders];
      if (url.searchParams.get('offer_id')) items = items.filter(item => item.offer_id === url.searchParams.get('offer_id'));
      return page(items, url);
    }
    if (method === 'GET' && (match = /^\/air\/orders\/([^/]+)$/.exec(path))) {
      const found = orders.find(item => item.id === decodeURIComponent(match[1]));
      return found ? { status: 200, body: { data: found } } : error(404, 'invalid_request_error', 'not_found');
    }
    if (method === 'POST' && path === '/air/order_cancellations') {
      const found = orders.find(item => item.id === body?.data?.order_id);
      if (!found) return error(404, 'invalid_request_error', 'not_found');
      const offer = flightOffers.get(found.offer_id);
      const rule = offer.conditions.refund_before_departure;
      const refund = rule?.allowed ? (Number(offer.total_amount) - Number(rule.penalty_amount)).toFixed(2) : '0.00';
      const pending = { id: nextId('ore'), live_mode: liveMode, order_id: found.id, refund_amount: refund, refund_currency: 'GBP',
        refund_to: 'balance', expires_at: new Date(now().getTime() + 3_600_000).toISOString(), confirmed_at: null,
        created_at: now().toISOString(), airline_credits: [] };
      cancellations.set(pending.id, pending);
      return { status: 201, body: { data: pending } };
    }
    if (method === 'POST' && (match = /^\/air\/order_cancellations\/([^/]+)\/actions\/confirm$/.exec(path))) {
      const pending = cancellations.get(decodeURIComponent(match[1]));
      if (!pending) return error(404, 'invalid_request_error', 'not_found');
      const found = orders.find(item => item.id === pending.order_id);
      if (found.cancelled_at) return error(422, 'airline_error', 'already_cancelled');
      pending.confirmed_at = now().toISOString();
      found.cancelled_at = pending.confirmed_at;
      found.cancellation = pending;
      return { status: 200, body: { data: pending } };
    }
    if (method === 'GET' && path === '/places/suggestions') {
      const query = url.searchParams.get('query') ?? '';
      return { status: 200, body: { data: /belize|synthetic/i.test(query)
        ? [{ type: 'city', name: 'Synthetic City', iata_code: 'BZE', airports: [{ ...bze, latitude: 17.539, longitude: -88.308 }] }]
        : [] } };
    }
    if (method === 'POST' && path === '/stays/search') {
      const data = body?.data ?? {};
      if (!data.check_in_date || !data.check_out_date || !data.rooms || !Array.isArray(data.guests)) return error(422, 'validation_error', 'validation_required');
      if (data.check_out_date <= data.check_in_date) return error(422, 'validation_error', 'check_out_not_after_check_in');
      if (!data.location && !data.accommodation) return error(422, 'validation_error', 'validation_required');
      return { status: 200, body: { data: { created_at: now().toISOString(), results: listedStays.map(id => stayResults.get(id)) } } };
    }
    if (method === 'POST' && (match = /^\/stays\/search_results\/([^/]+)\/actions\/fetch_all_rates$/.exec(path))) {
      const found = stayResults.get(decodeURIComponent(match[1]));
      return found ? { status: 200, body: { data: found } } : error(404, 'invalid_request_error', 'not_found');
    }
    if (method === 'POST' && path === '/stays/quotes') {
      const rateId = body?.data?.rate_id;
      const owner = rateOwner(rateId);
      if (!owner || rateId === 'rat_0000Rejected') return error(422, 'invalid_state_error', 'rate_unavailable');
      const room = owner.accommodation.rooms.find(item => item.rates.some(candidate => candidate.id === rateId));
      const chosen = room.rates.find(candidate => candidate.id === rateId);
      const quote = { id: nextId('quo'), live_mode: liveMode, rate_id: rateId, check_in_date: owner.check_in_date, check_out_date: owner.check_out_date,
        rooms: owner.rooms, guests: owner.guests, accommodation: { ...owner.accommodation, rooms: [{ ...room, rates: [chosen] }] } };
      for (const field of ['total_amount', 'total_currency', 'base_amount', 'base_currency', 'tax_amount', 'tax_currency', 'fee_amount',
        'fee_currency', 'due_at_accommodation_amount', 'due_at_accommodation_currency']) quote[field] = chosen[field];
      quotes.set(quote.id, quote);
      return { status: 201, body: { data: quote } };
    }
    if (method === 'POST' && path === '/stays/bookings') {
      const data = body?.data ?? {};
      const quote = quotes.get(data.quote_id);
      if (!quote) return error(404, 'invalid_request_error', 'not_found');
      if (!Array.isArray(data.guests) || !data.guests.length || !data.email || !data.phone_number) return error(422, 'validation_error', 'validation_required');
      if (data.payment !== undefined) return error(422, 'validation_error', 'card_missing');
      if (bookings.some(item => item.quote_id === quote.id)) return error(422, 'validation_error', 'booking_exists_for_specified_quote');
      const booking = { id: nextId('bok'), quote_id: quote.id, status: 'confirmed', reference: 'SYNREF' + sequence, rooms: quote.rooms,
        check_in_date: quote.check_in_date, check_out_date: quote.check_out_date, confirmed_at: now().toISOString(), cancelled_at: null,
        guests: data.guests, email: data.email, phone_number: data.phone_number, metadata: data.metadata ?? null,
        accommodation: quote.accommodation };
      bookings.unshift(booking);
      if (quote.rate_id === 'rat_0000Lost') return { destroy: true };
      return { status: 201, body: { data: booking } };
    }
    if (method === 'GET' && path === '/stays/bookings') return page(bookings, url);
    if (method === 'GET' && (match = /^\/stays\/bookings\/([^/]+)$/.exec(path))) {
      const found = bookings.find(item => item.id === decodeURIComponent(match[1]));
      return found ? { status: 200, body: { data: found } } : error(404, 'invalid_request_error', 'not_found');
    }
    if (method === 'POST' && (match = /^\/stays\/bookings\/([^/]+)\/actions\/cancel$/.exec(path))) {
      const found = bookings.find(item => item.id === decodeURIComponent(match[1]));
      if (!found) return error(404, 'invalid_request_error', 'not_found');
      if (found.status === 'cancelled') return error(422, 'invalid_state_error', 'already_cancelled');
      found.status = 'cancelled';
      found.cancelled_at = now().toISOString();
      return { status: 200, body: { data: found } };
    }
    return error(404, 'invalid_request_error', 'not_found');
  }

  const server = http.createServer((request, response) => {
    const chunks = [];
    request.on('data', chunk => chunks.push(chunk));
    request.on('end', () => {
      const url = new URL(request.url, 'http://fake.local');
      const raw = Buffer.concat(chunks).toString();
      let body;
      try { body = raw ? JSON.parse(raw) : undefined; } catch { body = undefined; }
      requests.push({ method: request.method, path: url.pathname, search: url.search, headers: request.headers, body });
      let outcome;
      const failure = failures.findIndex(item => item.method === request.method && url.pathname.startsWith(item.path));
      if (failure >= 0) outcome = failures.splice(failure, 1)[0].outcome;
      else if (!available) outcome = error(503, 'api_error', 'service_unavailable');
      else if (request.headers.authorization !== 'Bearer ' + token) outcome = error(401, 'authentication_error', 'access_token_not_found');
      else if (request.headers['duffel-version'] !== 'v2') outcome = error(400, 'invalid_request_error', 'missing_version_header');
      else if (!/application\/json/.test(request.headers.accept ?? '')) outcome = error(406, 'invalid_request_error', 'unsupported_format');
      else if (request.method === 'POST' && !/application\/json/.test(request.headers['content-type'] ?? '')) {
        outcome = error(400, 'invalid_request_error', 'missing_content_type_header');
      } else outcome = route(request.method, url, body);
      if (outcome.destroy) return request.socket.destroy();
      const payload = typeof outcome.body === 'string' ? outcome.body : JSON.stringify(outcome.body ?? {});
      response.writeHead(outcome.status, { 'content-type': 'application/json', 'x-request-id': 'req_synthetic', ...(outcome.headers ?? {}) });
      response.end(payload);
    });
  });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  const local = 'http://127.0.0.1:' + server.address().port;
  return {
    origin: FAKE_DUFFEL_ORIGIN,
    // Rewrites only the fake origin; any other URL is refused so a test can never reach the network.
    fetch: (url, init) => {
      const target = String(url);
      if (!target.startsWith(FAKE_DUFFEL_ORIGIN + '/')) return Promise.reject(Object.assign(new Error('blocked'), { code: 'ECONNREFUSED' }));
      return globalThis.fetch(local + target.slice(FAKE_DUFFEL_ORIGIN.length), init);
    },
    requests, orders, bookings,
    setAvailable: value => { available = value; },
    /** The next request matching method and path prefix gets this outcome: {status, body, headers} or {destroy: true}
     *  (the connection drops without a response). The request never reaches a route, so nothing is created. */
    failNext: (method, path, outcome) => failures.push({ method, path, outcome }),
    dates: { departure, back, checkIn, checkOut },
    close: () => new Promise(resolve => { server.closeAllConnections?.(); server.close(() => resolve()); }),
  };
}

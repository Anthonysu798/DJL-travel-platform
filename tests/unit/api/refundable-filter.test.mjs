// PM decision 3: the catalog refundable=true filter follows the cancellation tier in force at the request instant.
// Cars ("Free cancellation only") keep tier free; hotels and flights ("Refundable only") keep free or fee; late and
// none are dropped. An offer without a computable tier keeps the cancel-capability rule. Server-side only.
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { after, before, describe, test } from 'node:test';
import { loadConfig } from '../../../services/api/src/config.mjs';
import { createRequestHandler } from '../../../services/api/src/http/handler.mjs';
import { composeRoutes } from '../../../services/api/src/http/router.mjs';
import { cancellationTerms, offerAt, searchOffers } from '../../../services/api/src/integrations/travel/catalog.mjs';
import { assertKindModule, kindModule } from '../../../services/api/src/integrations/travel/kinds/index.mjs';
import { catalogPage, currentTier, defaultRefundableTiers, refundableFilter } from '../../../services/api/src/modules/catalog/page.mjs';
import { apiRoutes } from '../../../services/api/src/routes/index.mjs';
import { catalogQuery } from '../../../services/api/src/validation/requests.mjs';
import { close, listen, localEnv, send } from '../platform/support.mjs';

const ms = value => new Date(Date.parse(value));
const before1ms = value => new Date(Date.parse(value) - 1);
const ids = items => items.map(offer => offer.id);
const synthetic = (id, kind, tier, capabilities = ['book', 'receipt', 'cancel']) =>
  ({ id, kind, capabilities, details: tier === undefined ? {} : { cancellation: { tier } } });
const only = { refundable: 'true' };

// Rental: pick-up 2027-02-06 10:00 Toronto (15:00Z); free until 2027-02-05T15:00Z, then late until pick-up.
const carQuery = { pickup: 'YYZ', pickupDate: '2027-02-06', pickupTime: '10:00', dropoffDate: '2027-02-09', dropoffTime: '10:00' };
const carFreeEnds = '2027-02-05T15:00:00Z';
const refundableCars = ['car-refundable', 'car-reprice', 'car-sold-out', 'car-timeout', 'car-unavailable', 'car-risk-hold',
  'car-refund-outage', 'car-suv', 'car-minivan', 'car-premium', 'car-electric-midsize'];
// Stay from 2027-02-06: the fee deadline is 15:00 local on 2027-02-05 in each property's zone (Belize, which keeps
// UTC-6 all year: 21:00Z; Toronto: 20:00Z; Tokyo: 06:00Z). Western Canadian offsets come from the host's tz data, so
// the expected sets are derived from each offer's own terms rather than hard-coded.
const stay = { startDate: '2027-02-06', endDate: '2027-02-07', limit: '50' };
const belizeFeeEnds = '2027-02-05T21:00:00Z';
const belizeRefundable = ['hotel-refund', 'hotel-reprice', 'hotel-sold-out', 'hotel-timeout', 'hotel-unavailable', 'hotel-long-name', 'hotel-refund-outage'];
const refundableHotels = 16;
// Oracle: the refundable stays whose fee deadline (from the supplier terms) is still ahead at `now`.
const hotelsAhead = now => ids(searchOffers('hotel', stay).filter(offer => offer.capabilities.includes('cancel') &&
  cancellationTerms(offer).deadline.getTime() > now.getTime())).sort();
// Flights YYZ-BZE on 2027-02-07: day departures 09:30 Toronto (fee until 2027-02-06T14:30Z); the overnight departs
// 22:30 Toronto (fee until 2027-02-07T03:30Z).
const route = { origin: 'YYZ', destination: 'BZE', startDate: '2027-02-07' };
const dayFeeEnds = '2027-02-06T14:30:00Z';
const overnightFeeEnds = '2027-02-07T03:30:00Z';
const refundableFlights = ['flight-overnight', 'flight-risk-decline', 'flight-premium', 'flight-return-unavailable', 'flight-business', 'flight-risk'];

describe('refundableFilter rule', () => {
  test('cars keep only tier free; late and none are dropped', () => {
    const tiers = kindModule('car').refundableTiers;
    assert.deepEqual(tiers, ['free']);
    const items = [synthetic('free', 'car', 'free'), synthetic('late', 'car', 'late'), synthetic('none', 'car', 'none', ['book', 'receipt'])];
    assert.deepEqual(ids(refundableFilter(items, only, { tiers })), ['free']);
  });

  test('hotels and flights keep free or fee; none (and late) are dropped', () => {
    assert.deepEqual(defaultRefundableTiers, ['free', 'fee']);
    for (const kind of ['hotel', 'flight']) {
      assert.equal(kindModule(kind).refundableTiers, undefined, kind + ' uses the default tiers');
      const items = ['free', 'fee', 'late', 'none'].map(tier => synthetic(kind + '-' + tier, kind, tier));
      assert.deepEqual(ids(refundableFilter(items, only)), [kind + '-free', kind + '-fee']);
    }
  });

  test('the tier wins over the capability: a cancellable rate past its deadline is dropped', () => {
    const items = [synthetic('cancellable-none', 'hotel', 'none'), synthetic('cancellable-fee', 'hotel', 'fee')];
    assert.deepEqual(ids(refundableFilter(items, only, { now: new Date('2026-12-07T12:00:00Z') })), ['cancellable-fee']);
  });

  test('without a computable tier the capability rule applies', () => {
    const now = new Date('2026-12-07T12:00:00Z');
    const cancellable = synthetic('cancellable', 'hotel', undefined);
    const prepaid = synthetic('prepaid', 'hotel', undefined, ['book', 'receipt']);
    // No clock: nothing to compute from.
    assert.deepEqual(ids(refundableFilter([cancellable, prepaid], only)), ['cancellable']);
    assert.equal(currentTier(cancellable, undefined), undefined);
    assert.equal(currentTier(cancellable, new Date('nope')), undefined);
    // A clock but unreadable terms (no stay dates) or an unknown kind: still the capability rule.
    assert.equal(currentTier(cancellable, now), undefined);
    const unknownKind = { ...synthetic('boat', 'boat', undefined), kind: 'boat' };
    assert.equal(currentTier(unknownKind, now), undefined);
    assert.deepEqual(ids(refundableFilter([cancellable, prepaid, unknownKind], only, { now })), ['cancellable', 'boat']);
    // An unknown tier value is not trusted either.
    assert.deepEqual(ids(refundableFilter([synthetic('odd', 'hotel', 'partial')], only)), ['odd']);
    assert.deepEqual(ids(refundableFilter([synthetic('odd', 'hotel', 'partial', ['book'])], only)), []);
  });

  test('a kind may narrow refundableTiers to free, never widen it to late or none', () => {
    const car = kindModule('car');
    assert.equal(assertKindModule({ ...car, refundableTiers: ['free', 'fee'] }).kind, 'car');
    for (const tiers of [['late'], ['free', 'none'], [], 'free', ['partial']]) {
      assert.throws(() => assertKindModule({ ...car, refundableTiers: tiers }), /refundableTiers must name free or fee only/, String(tiers));
    }
  });

  test('refundable absent or false keeps every offer', () => {
    const items = ['free', 'fee', 'late', 'none'].map(tier => synthetic(tier, 'car', tier));
    assert.equal(refundableFilter(items, {}).length, 4);
    assert.equal(refundableFilter(items, { refundable: 'false' }).length, 4);
  });
});

describe('catalogPage refundable=true with the request clock', () => {
  test('cars: free kept up to the last millisecond of the free window, dropped from its end (late), prepaid never', () => {
    const query = { ...carQuery, ...only };
    const early = before1ms(carFreeEnds);
    catalogQuery('car', query, early);
    assert.deepEqual(ids(catalogPage('car', query, { now: early }).items), refundableCars);
    assert.ok(catalogPage('car', query, { now: early }).items.every(offer => offerAt(offer, early).details.cancellation.tier === 'free'));
    // Exactly at the boundary every refundable rate is tier late: none is a free-cancellation rate any more.
    const boundary = ms(carFreeEnds);
    assert.equal(offerAt(catalogPage('car', carQuery, { now: boundary }).items[0], boundary).details.cancellation.tier, 'late');
    assert.deepEqual(ids(catalogPage('car', query, { now: boundary }).items), []);
    assert.deepEqual(ids(catalogPage('car', query, { now: ms('2027-02-06T14:59:59.999Z') }).items), []);
    // Without the filter all 13 rates are listed in each window.
    assert.equal(catalogPage('car', carQuery, { now: boundary }).items.length, 13);
    assert.equal(catalogPage('car', carQuery, { now: early }).items.length, 13);
  });

  test('hotels: fee kept until each property deadline, none dropped (Belize 21:00Z boundary)', () => {
    const query = { ...stay, ...only };
    const early = before1ms(belizeFeeEnds);
    catalogQuery('hotel', query, early);
    const keptEarly = ids(catalogPage('hotel', query, { now: early }).items).sort();
    assert.deepEqual(keptEarly, hotelsAhead(early));
    for (const id of belizeRefundable) assert.ok(keptEarly.includes(id), id + ' kept before its deadline');
    for (const id of ['hotel-toronto-harbourfront', 'hotel-tokyo-garden', 'hotel-nonrefundable']) assert.ok(!keptEarly.includes(id), id);
    const keptAt = ids(catalogPage('hotel', query, { now: ms(belizeFeeEnds) }).items).sort();
    assert.deepEqual(keptAt, hotelsAhead(ms(belizeFeeEnds)));
    for (const id of belizeRefundable) assert.ok(!keptAt.includes(id), id + ' dropped at its deadline');
    assert.ok(keptAt.includes('hotel-vancouver-coal-harbour'), 'Vancouver 15:00 is after 21:00Z');
    assert.deepEqual(ids(catalogPage('hotel', query, { now: ms('2027-02-06T00:00:00Z') }).items), []);
    // A day earlier every refundable stay is still in its fee tier, as before.
    const dayBefore = ms('2027-02-04T12:00:00Z');
    const kept = catalogPage('hotel', query, { now: dayBefore }).items;
    assert.equal(kept.length, refundableHotels);
    assert.ok(kept.every(offer => offerAt(offer, dayBefore).details.cancellation.tier === 'fee'));
    assert.ok(!ids(kept).includes('hotel-nonrefundable') && !ids(kept).includes('hotel-tofino-shore'));
  });

  test('flights: fee kept until 24 hours before departure, none dropped, per departure time', () => {
    const query = { ...route, ...only };
    catalogQuery('flight', query, before1ms(dayFeeEnds));
    assert.deepEqual(ids(catalogPage('flight', query, { now: before1ms(dayFeeEnds) }).items), refundableFlights);
    assert.deepEqual(ids(catalogPage('flight', query, { now: ms(dayFeeEnds) }).items), ['flight-overnight']);
    assert.deepEqual(ids(catalogPage('flight', query, { now: before1ms(overnightFeeEnds) }).items), ['flight-overnight']);
    assert.deepEqual(ids(catalogPage('flight', query, { now: ms(overnightFeeEnds) }).items), []);
    assert.equal(catalogPage('flight', route, { now: ms(overnightFeeEnds) }).items.length, 7);
  });

  // Reviewer regression: the filter moves with the clock, so the cursor offer itself can pass its deadline between
  // two page requests. The next page must continue after it, never fail as NOT_FOUND.
  test('a cursor offer whose deadline passes between pages still pages on (hotels, cars)', () => {
    const query = { ...stay, ...only, sort: 'price_desc', limit: '3' };
    const firstAt = ms('2027-02-05T05:00:00Z');
    const first = catalogPage('hotel', query, { now: firstAt });
    const cursorOffer = first.items.find(offer => offer.id === first.nextCursor);
    const cursorEnds = cancellationTerms(cursorOffer).deadline;
    // The full refundable list at a later instant, minus everything up to and including the cursor position.
    const ordered = ids(catalogPage('hotel', { ...stay, sort: 'price_desc' }, { now: firstAt }).items);
    const after = now => ordered.slice(ordered.indexOf(first.nextCursor) + 1).filter(id => hotelsAhead(now).includes(id));
    for (const now of [before1ms(cursorEnds.toISOString()), cursorEnds, new Date(cursorEnds.getTime() + 3_600_000)]) {
      const next = catalogPage('hotel', { ...query, cursor: first.nextCursor }, { now });
      assert.deepEqual(ids(next.items), after(now).slice(0, 3), now.toISOString());
      assert.equal(next.nextCursor, after(now).length > 3 ? next.items.at(-1).id : null, now.toISOString());
      assert.ok(next.items.every(offer => offerAt(offer, now).details.cancellation.tier === 'fee'));
    }
    // Cars share one free window: at its end the page after a free-rate cursor is empty, not unavailable.
    const carPage = { ...carQuery, ...only, limit: '4' };
    const carsFirst = catalogPage('car', carPage, { now: before1ms(carFreeEnds) });
    assert.equal(carsFirst.nextCursor, 'car-timeout');
    assert.deepEqual(catalogPage('car', { ...carPage, cursor: carsFirst.nextCursor }, { now: ms(carFreeEnds) }), { items: [], nextCursor: null });
    // An id that is not in the (clock-independent) result list is still unavailable.
    assert.throws(() => catalogPage('hotel', { ...query, cursor: 'hotel-missing' }, { now: firstAt }), { code: 'NOT_FOUND', status: 404 });
    assert.throws(() => catalogPage('flight', { ...route, ...only, cabin: 'business', cursor: 'flight-direct' }, { now: firstAt }),
      { code: 'NOT_FOUND', status: 404 }, 'a cursor outside the kind filters stays unavailable');
  });

  test('a page without a clock keeps the capability rule for explicit dates', () => {
    assert.deepEqual(ids(catalogPage('car', { ...carQuery, ...only }).items), refundableCars);
  });
});

describe('GET /v1/{cars,hotels,flights}?refundable=true over HTTP with a pinned server clock', () => {
  let server;
  let port;
  let clock = new Date('2026-12-07T12:00:00Z');
  before(async () => {
    const config = { ...loadConfig(localEnv()), now: () => clock };
    const routes = composeRoutes(apiRoutes({ config, security: { securityRoute: async () => null } }));
    server = createServer(createRequestHandler({ route: routes, config, legacyLogger: { error() {}, warn() {} } }));
    port = await listen(server);
  });
  after(() => close(server));
  const get = async (path, query) => {
    const response = await send(port, { path: path + '?' + new URLSearchParams(query) });
    assert.equal(response.status, 200, response.text);
    return response.json.items;
  };

  test('cars: free rates up to the boundary, none at and after it; each listed tier matches', async () => {
    clock = before1ms(carFreeEnds);
    const free = await get('/v1/cars', { ...carQuery, ...only });
    assert.deepEqual(ids(free), refundableCars);
    assert.ok(free.every(offer => offer.details.cancellation.tier === 'free'));
    clock = ms(carFreeEnds);
    assert.deepEqual(await get('/v1/cars', { ...carQuery, ...only }), []);
    const all = await get('/v1/cars', carQuery);
    assert.deepEqual([...new Set(all.map(offer => offer.details.cancellation.tier))].sort(), ['late', 'none']);
  });

  test('hotels: fee kept, none dropped at the Belize deadline', async () => {
    clock = before1ms(belizeFeeEnds);
    const kept = await get('/v1/hotels', { ...stay, ...only });
    assert.deepEqual(ids(kept).sort(), hotelsAhead(clock));
    assert.ok(ids(kept).includes('hotel-refund'));
    assert.ok(kept.every(offer => offer.details.cancellation.tier === 'fee'));
    clock = ms(belizeFeeEnds);
    const afterDeadline = await get('/v1/hotels', { ...stay, ...only });
    assert.deepEqual(ids(afterDeadline).sort(), hotelsAhead(clock));
    assert.ok(!ids(afterDeadline).includes('hotel-refund'));
    const all = await get('/v1/hotels', stay);
    assert.equal(all.find(offer => offer.id === 'hotel-refund').details.cancellation.tier, 'none');
  });

  test('flights: fee kept, none dropped at 24 hours before departure', async () => {
    clock = before1ms(dayFeeEnds);
    assert.deepEqual(ids(await get('/v1/flights', { ...route, ...only })), refundableFlights);
    clock = ms(dayFeeEnds);
    const kept = await get('/v1/flights', { ...route, ...only });
    assert.deepEqual(ids(kept), ['flight-overnight']);
    assert.equal(kept[0].details.cancellation.tier, 'fee');
    assert.equal((await get('/v1/flights', route)).length, 7);
  });

  test('the configured clock port (DJL_FIXED_CLOCK) dates browsing defaults over HTTP', async () => {
    const config = loadConfig(localEnv({ DJL_FIXED_CLOCK: '2028-06-15T12:00:00Z' }));
    const routes = composeRoutes(apiRoutes({ config, security: { securityRoute: async () => null } }));
    const pinned = createServer(createRequestHandler({ route: routes, config, legacyLogger: { error() {}, warn() {} } }));
    const pinnedPort = await listen(pinned);
    try {
      const hotel = await send(pinnedPort, { path: '/v1/offers/hotel-refund' });
      assert.equal(hotel.status, 200);
      assert.deepEqual([hotel.json.details.startDate, hotel.json.details.cancellation.tier], ['2028-07-20', 'fee']);
      const car = await send(pinnedPort, { path: '/v1/offers/car-refundable' });
      assert.deepEqual([car.json.details.pickupLocal, car.json.details.cancellation.tier], ['2028-07-20T10:00:00', 'free']);
      const flights = await send(pinnedPort, { path: '/v1/flights?refundable=true' });
      assert.deepEqual(ids(flights.json.items), refundableFlights);
      assert.ok(flights.json.items.every(offer => offer.details.startDate === '2028-07-20'));
      const hotels = await send(pinnedPort, { path: '/v1/hotels?refundable=true&limit=50' });
      assert.equal(hotels.json.items.length, refundableHotels);
    } finally {
      await close(pinned);
    }
  });
});

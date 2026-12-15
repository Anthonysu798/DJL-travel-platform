import { ServiceError, unavailable } from '../../errors.mjs';
import { offerAt, searchOffers } from '../../integrations/travel/catalog.mjs';
import { kindModule } from '../../integrations/travel/kinds/index.mjs';
import { cancellationTiers } from '../../integrations/travel/shared/cancellation.mjs';

export const maxPageSize = 50;
export const defaultPageSize = 20;

// Sort orders shared by every kind. A missing value sorts as zero; ties fall back to the offer id.
export const sorts = Object.freeze({
  price: (first, second) => first.totalMinor - second.totalMinor,
  price_desc: (first, second) => second.totalMinor - first.totalMinor,
  rating: (first, second) => (second.details.rating ?? 0) - (first.details.rating ?? 0),
  duration: (first, second) => (first.details.durationMinutes ?? 0) - (second.details.durationMinutes ?? 0),
});
export const sortKeys = Object.freeze(['recommended', ...Object.keys(sorts)]);

// Tiers the refundable=true filter keeps unless a kind names its own (cars: free only).
export const defaultRefundableTiers = Object.freeze(['free', 'fee']);

/**
 * The CancellationTier in force at `now` for an offer: its details.cancellation when already set, otherwise computed
 * with the same rule as offer responses (offerAt). Undefined when it cannot be computed (no clock, or terms that
 * cannot be read), so the caller falls back to the cancel capability.
 */
export function currentTier(offer, now) {
  const given = offer?.details?.cancellation?.tier;
  if (cancellationTiers.includes(given)) return given;
  if (!(now instanceof Date) || !Number.isFinite(now.getTime())) return undefined;
  try {
    const tier = offerAt(offer, now)?.details?.cancellation?.tier;
    return cancellationTiers.includes(tier) ? tier : undefined;
  } catch {
    return undefined;
  }
}

/**
 * refundable=true keeps offers whose current tier is one of the kind's refundable tiers (cars: free; hotels and
 * flights: free or fee), so a rate inside its late window or past its deadline (late, none) is dropped. An offer
 * without a computable tier keeps the capability rule (cancellable rates stay).
 */
export function refundableFilter(items, query, { now, tiers = defaultRefundableTiers } = {}) {
  if (query.refundable !== 'true') return items;
  return items.filter(offer => {
    const tier = currentTier(offer, now);
    return tier === undefined ? offer.capabilities.includes('cancel') : tiers.includes(tier);
  });
}

function pageSize(value) {
  const size = Number(value ?? defaultPageSize);
  if (!Number.isInteger(size) || size < 1 || size > maxPageSize) {
    throw new ServiceError('INVALID_PAGE', 400, 'Enter a page size from 1 to 50.');
  }
  return size;
}

/**
 * One page of catalog offers for a kind. `query` is the validated catalog query (see validation/requests.mjs);
 * `now` is the request clock (browsing defaults and the refundable filter's current tier).
 * Cursor paging is by offer id, so a page is stable while the filter, sort and clock stay the same. The cursor is
 * found before the refundable filter, whose result moves with the clock: a cursor offer whose deadline passed between
 * two pages still continues after its own position instead of failing as unavailable.
 */
export function catalogPage(kind, query, { now } = {}) {
  return catalogPageOf(kind, searchOffers(kind, query, { now }), query, { now });
}

/**
 * The same page over offers already found: the synthetic catalog's search (catalogPage), or a sandbox or live
 * supplier's travel.search (routes/catalog.mjs). Filters, sort, cursor and refundable rules are the platform's.
 */
export function catalogPageOf(kind, found, query, { now } = {}) {
  const module = kindModule(kind);
  let items = [...found];
  for (const filter of module.filters) items = filter(items, query);
  if (Object.hasOwn(sorts, query.sort)) {
    items.sort((first, second) => sorts[query.sort](first, second) || first.id.localeCompare(second.id));
  }
  const size = pageSize(query.limit);
  const cursor = query.cursor ? items.findIndex(offer => offer.id === query.cursor) : -1;
  if (query.cursor && cursor < 0) throw unavailable();
  const rest = refundableFilter(items.slice(cursor + 1), query, { now, tiers: module.refundableTiers ?? defaultRefundableTiers });
  const page = rest.slice(0, size);
  return { items: page, nextCursor: rest.length > size ? page.at(-1).id : null };
}

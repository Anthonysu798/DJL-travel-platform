import { ServiceError, unavailable } from '../../../errors.mjs';
import { car } from './car.mjs';
import { flight } from './flight.mjs';
import { hotel } from './hotel.mjs';
import { cancellationTiers } from '../shared/cancellation.mjs';

// Tiers a kind's refundableTiers may name (the refundable=true filter in modules/catalog/page.mjs).
const refundableTierValues = Object.freeze(cancellationTiers.filter(tier => tier === 'free' || tier === 'fee'));

// Every product kind the platform sells. Adding a kind is one module plus one entry here.
const registered = [hotel, flight, car];

// The interface each kind module must implement (checked at load and by unit tests).
export const kindInterface = Object.freeze({
  kind: 'string', collection: 'string', fixtures: 'object', searchFields: 'object', quoteFields: 'object', quoteRules: 'object',
  quoteRequiresEndDate: 'boolean', maxSpanDays: 'number', spanMessage: 'string', cancellationFeeMinor: 'number', fulfilledStatus: 'string',
  fulfillDelayMs: 'number', requiredTravelerFields: 'object', soldOutMessage: 'string', filters: 'object',
  parseSearch: 'function', search: 'function', offerFor: 'function', cancellationTerms: 'function', partySize: 'function', deadlineZone: 'function',
});

// Shared quote fields every kind reads; anything else a kind quotes needs a rule in its quoteRules.
export const sharedQuoteFields = Object.freeze(['quantity', 'startDate', 'endDate']);

export function assertKindModule(module) {
  const missing = Object.entries(kindInterface).filter(([name, type]) => typeof module?.[name] !== type).map(([name]) => name);
  if (missing.length) throw new Error(`Travel kind ${module?.kind ?? '(unnamed)'} is missing: ${missing.join(', ')}`);
  assertQuoteRules(module);
  const tiers = module.refundableTiers;
  // The refundable filter never keeps late or none (PM decision 3): a kind may narrow it to free, never widen it.
  if (tiers !== undefined && (!Array.isArray(tiers) || !tiers.length || tiers.some(tier => !refundableTierValues.includes(tier)))) {
    throw new Error(`Travel kind ${module.kind} refundableTiers must name free or fee only`);
  }
  return module;
}

// Optional members a kind may add: decorateDetails(details, totals), assertNotStarted(details, now),
// sortKeys (subset of the shared sort keys), travelerRules ({ passengerName: { min, max, message } }),
// quoteDateFields ({ startDate?, endDate? } naming the kind's own date fields that stand in for the shared ones)
// quoteRequiredFields ({ field: { code, message } } for kind fields a quote cannot omit) and refundableTiers (the
// CancellationTier values the catalog's refundable=true filter keeps; default free and fee).
// search(input, { now }) and offerFor(record, input, { now }) date absent browsing values from `now` (today + 35 days
// in the kind's local zone) and never read the wall clock.
function assertQuoteRules(module) {
  const unruled = module.quoteFields.filter(field => !sharedQuoteFields.includes(field) && !Object.hasOwn(module.quoteRules, field));
  const stray = Object.keys(module.quoteRules).filter(field => !module.quoteFields.includes(field));
  const aliased = Object.values(module.quoteDateFields ?? {}).filter(field => !Object.hasOwn(module.quoteRules, field));
  const required = Object.keys(module.quoteRequiredFields ?? {}).filter(field => !Object.hasOwn(module.quoteRules, field));
  if (unruled.length || stray.length || aliased.length || required.length) {
    throw new Error(`Travel kind ${module.kind} quote rules do not match its quote fields`);
  }
}

function buildRegistry(modules) {
  const byKind = new Map();
  const byCollection = new Map();
  const byOfferId = new Map();
  for (const module of modules.map(assertKindModule)) {
    if (byKind.has(module.kind) || byCollection.has(module.collection)) throw new Error(`Duplicate travel kind ${module.kind}`);
    byKind.set(module.kind, module);
    byCollection.set(module.collection, module);
    for (const record of module.fixtures) {
      if (byOfferId.has(record.id)) throw new Error(`Duplicate offer fixture ${record.id}`);
      byOfferId.set(record.id, { module, record });
    }
  }
  return { byKind, byCollection, byOfferId };
}

const registry = buildRegistry(registered);

export const unsupportedKind = () => new ServiceError('UNSUPPORTED_KIND', 400, 'This product type is not supported.');

// Fails closed: an unknown kind is never treated as another kind.
export function kindModule(kind) {
  const module = typeof kind === 'string' ? registry.byKind.get(kind) : undefined;
  if (!module) throw unsupportedKind();
  return module;
}

export function registeredKinds() {
  return [...registry.byKind.values()];
}

export function kindForCollection(collection) {
  return registry.byCollection.get(collection);
}

// Resolves a fixture offer id to its kind and record. Unknown ids read as an unavailable record.
export function offerRecord(id) {
  const entry = typeof id === 'string' ? registry.byOfferId.get(id) : undefined;
  if (!entry) throw unavailable();
  return entry;
}

// Union of quote body fields across kinds, so a body is checked before its offer is resolved.
export function quoteFieldUnion() {
  return [...new Set(registeredKinds().flatMap(module => module.quoteFields))];
}

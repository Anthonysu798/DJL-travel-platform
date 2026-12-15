// Canonical capability vocabulary. Adapters declare what they can do with these names only, and
// clients show an action only when the offer and the provider both carry the capability it needs.
import { ProviderRejectedError } from './errors.mjs';
import { registeredKinds } from './travel/kinds/index.mjs';

/**
 * Product kinds the platform knows about, derived from the travel kind registry (travel/kinds/index.mjs) so
 * a new kind module is the single place a kind is added. A kind is usable only when a supplier declares it.
 */
export const PRODUCT_KINDS = Object.freeze(registeredKinds().map(module => module.kind));

export const TRAVEL_CAPABILITIES = Object.freeze([
  'search', 'reprice', 'book', 'hold', 'receipt', 'cancel', 'cancel_quote', 'refund', 'partial_refund',
  'change', 'webhooks', 'reconcile_list', 'pay_later',
]);

export const PAYMENT_CAPABILITIES = Object.freeze([
  'authorize', 'capture', 'void', 'refund', 'partial_refund', 'step_up', 'webhooks', 'reconcile_list', 'pay_later',
]);

// Reserved vocabulary. The key provider port (integrations/keys/port.mjs) declares no capabilities() today; these
// names are not methods of that port.
export const KEY_CAPABILITIES = Object.freeze(['wrap', 'unwrap', 'derive', 'rotate']);

export const VOCABULARIES = Object.freeze({
  travel: new Set(TRAVEL_CAPABILITIES),
  payments: new Set(PAYMENT_CAPABILITIES),
  keys: new Set(KEY_CAPABILITIES),
});

// Traveler and staff actions mapped to the capabilities that must all be present to show them.
export const ACTION_REQUIREMENTS = Object.freeze({
  book: Object.freeze(['book']),
  hold: Object.freeze(['hold']),
  receipt: Object.freeze(['receipt']),
  cancel: Object.freeze(['cancel']),
  cancellation_quote: Object.freeze(['cancel', 'cancel_quote']),
  refund: Object.freeze(['refund']),
  partial_refund: Object.freeze(['refund', 'partial_refund']),
  change: Object.freeze(['change']),
});

function vocabulary(name) {
  const set = VOCABULARIES[name];
  if (!set) throw new TypeError('Unknown capability vocabulary.');
  return set;
}

/** Non-canonical capability names in `list` (empty when every entry is canonical). */
export function unknownCapabilities(vocabularyName, list) {
  const set = vocabulary(vocabularyName);
  if (!Array.isArray(list)) return ['<not-an-array>'];
  return list.filter(item => typeof item !== 'string' || !set.has(item)).map(item => typeof item === 'string' ? item : '<invalid>');
}

/** Return a frozen, de-duplicated, ordered copy of a canonical list; throw on any unknown name. */
export function normalizeCapabilities(vocabularyName, list) {
  const unknown = unknownCapabilities(vocabularyName, list);
  if (unknown.length) throw new TypeError('Non-canonical ' + vocabularyName + ' capabilities: ' + unknown.join(', '));
  const order = [...vocabulary(vocabularyName)];
  return Object.freeze(order.filter(name => list.includes(name)));
}

/**
 * Build a translator from a provider's documented feature names to canonical capabilities.
 * Features absent from the mapping are ignored, so an undocumented feature never surfaces an action.
 * @param {'travel'|'payments'|'keys'} vocabularyName
 * @param {Record<string, string|string[]>} mapping provider feature -> canonical capability name(s)
 */
export function capabilityMapper(vocabularyName, mapping) {
  const set = vocabulary(vocabularyName);
  const table = new Map();
  for (const [feature, targets] of Object.entries(mapping)) {
    const list = Array.isArray(targets) ? targets : [targets];
    for (const target of list) if (!set.has(target)) throw new TypeError('Mapping targets a non-canonical capability: ' + target);
    table.set(feature, list);
  }
  return features => normalizeCapabilities(vocabularyName,
    [...new Set((Array.isArray(features) ? features : []).flatMap(feature => table.get(feature) ?? []))]);
}

/** True when every capability required by the action is present. Unknown actions are never allowed. */
export function allowsAction(action, capabilities) {
  const required = ACTION_REQUIREMENTS[action];
  if (!required || !Array.isArray(capabilities)) return false;
  return required.every(name => capabilities.includes(name));
}

/**
 * Actions to expose for an offer or booking: the offer's own capabilities intersected with what the
 * provider supports for that kind. Missing inputs fail closed to no actions.
 */
export function visibleActions({ offerCapabilities, providerCapabilities }) {
  if (!Array.isArray(offerCapabilities) || !Array.isArray(providerCapabilities)) return [];
  const effective = offerCapabilities.filter(name => providerCapabilities.includes(name));
  return Object.keys(ACTION_REQUIREMENTS).filter(action => allowsAction(action, effective));
}

/** Throw NOT_SUPPORTED unless `kind` is a known kind that the supplier declares. Never falls through. */
export function assertSupportedKind(kind, supportedKinds) {
  if (typeof kind !== 'string' || !PRODUCT_KINDS.includes(kind) || !Array.isArray(supportedKinds) || !supportedKinds.includes(kind)) {
    throw new ProviderRejectedError('NOT_SUPPORTED', { operation: 'kind' });
  }
  return kind;
}

/** Throw NOT_SUPPORTED unless the capability is declared. */
export function requireCapability(capabilities, capability, operation) {
  if (!Array.isArray(capabilities) || !capabilities.includes(capability)) {
    throw new ProviderRejectedError('NOT_SUPPORTED', { operation });
  }
}

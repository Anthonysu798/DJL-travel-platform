import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { test } from 'node:test';
import { forbiddenChains } from './support/import-graph.mjs';

// Domain code reaches suppliers and payments only through the provider registry (via modules/providers.mjs).
// It never imports a synthetic adapter module, directly or through another module, except behind the registry.
// Catalog browsing (travel/catalog.mjs via modules/catalog/page.mjs) is not covered yet: it moves behind
// travel.search once the registry declares every catalog kind.
const src = path => fileURLToPath(new URL('../../../services/api/src/' + path, import.meta.url));
const domainModules = ['modules/bookings/service.mjs', 'modules/servicing/service.mjs', 'modules/providers.mjs',
  'workers/orders.mjs', 'workers/inbox.mjs', 'workers/decisions.mjs', 'routes/webhooks.mjs'];
const synthetic = /[\\/]integrations[\\/](?:travel|payments)[\\/](?:mock[^\\/]*|response-loss)\.mjs$/;
const registry = /[\\/]integrations[\\/]registry\.mjs$/;

test('domain modules reach synthetic adapters only through the provider registry', () => {
  // The walk stops at the registry, so anything found is a path that bypasses it.
  const offenders = domainModules.flatMap(path => forbiddenChains(src(path), (specifier, target) => registry.test(target) || synthetic.test(target))
    .filter(chain => !registry.test(chain.at(-1))).map(chain => chain.join(' -> ')));
  assert.deepEqual(offenders, []);
});

test('the boundary check catches a direct and a transitive synthetic import', () => {
  const sources = {
    '/repo/services/api/src/modules/a.mjs': "import { x } from './b.mjs';\nimport { r } from '../integrations/registry.mjs';",
    '/repo/services/api/src/modules/b.mjs': "import { mockPayments } from '../integrations/payments/mock.mjs';",
    '/repo/services/api/src/integrations/registry.mjs': "import * as travel from './travel/mock.mjs';",
  };
  const io = { read: file => sources[file], exists: file => Object.hasOwn(sources, file) };
  const chains = forbiddenChains('/repo/services/api/src/modules/a.mjs', (specifier, target) => registry.test(target) || synthetic.test(target), io)
    .filter(chain => !registry.test(chain.at(-1)));
  assert.deepEqual(chains.map(chain => chain.at(-1)), ['/repo/services/api/src/integrations/payments/mock.mjs']);
});

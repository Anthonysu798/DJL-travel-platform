import { ServiceError } from '../errors.mjs';
import { domainProviders } from '../modules/providers.mjs';
import { webhookBody } from '../validation/requests.mjs';

const syntheticPath = /^\/internal\/mock-webhooks\/(travel|payment)$/;
const providerPath = /^\/internal\/provider-webhooks\/(travel|payment)$/;
const portOf = source => (source === 'travel' ? 'travel' : 'payments');
const SYNTHETIC_IDS = Object.freeze({ travel: 'mock', payments: 'mock' });

// Signed provider callbacks into the inbox (workers/inbox.mjs acceptWebhook). The configured provider verifies
// its own signature over the raw bytes (port verifyWebhook); an adapter without one rejects every callback.
//
// POST /internal/provider-webhooks/{travel|payment} is the endpoint registered with a provider. It serves the port's
// selected adapter in every mode: verifyWebhook checks the raw body first, then parseWebhook translates the
// provider's event into the inbox envelope (an adapter without parseWebhook, such as the mock, sends the DJL envelope
// itself). POST /internal/mock-webhooks/{source} is the synthetic route the local tooling signs; it answers only while
// that port runs the synthetic provider.
export function webhookRoutes({ database, config, inbox, providers = domainProviders(config, database) }) {
  const adapterFor = source => (source === 'travel' ? providers.travel : providers.payments);
  const verifier = source => {
    const port = adapterFor(source);
    return (raw, headers) => typeof port.verifyWebhook === 'function' && port.verifyWebhook(raw, headers) === true;
  };
  const synthetic = source => (config?.providers?.[portOf(source)] ?? SYNTHETIC_IDS[portOf(source)]) === SYNTHETIC_IDS[portOf(source)];

  async function envelope({ request, source, body, raw, now }) {
    webhookBody(body);
    const verify = verifier(source);
    return {
      status: 202,
      body: await inbox.acceptWebhook(database, { source, raw, body, now, verify: bytes => verify(bytes, request.headers) }),
    };
  }

  async function providerEvent({ request, source, raw, now }) {
    const adapter = adapterFor(source);
    if (typeof adapter.parseWebhook !== 'function') return null;
    // workers/inbox.mjs acceptProviderWebhook, injected by the composition root (server.mjs); without it, fail closed.
    if (typeof inbox.acceptProviderWebhook !== 'function') throw new ServiceError('PROVIDER_UNAVAILABLE', 503, 'The provider is temporarily unavailable.');
    const verify = verifier(source);
    const accept = inbox.acceptProviderWebhook;
    return {
      status: 202,
      body: await accept(database, { source, raw, now, verify: bytes => verify(bytes, request.headers),
        parse: bytes => adapter.parseWebhook(bytes, request.headers) }),
    };
  }

  return async function webhooks({ request, method, path, body, raw, now }) {
    if (method !== 'POST') return null;
    const mock = syntheticPath.exec(path);
    if (mock) {
      if (!synthetic(mock[1])) throw new ServiceError('NOT_FOUND', 404);
      return envelope({ request, source: mock[1], body, raw, now });
    }
    const provider = providerPath.exec(path);
    if (!provider) return null;
    return (await providerEvent({ request, source: provider[1], raw, now })) ?? envelope({ request, source: provider[1], body, raw, now });
  };
}

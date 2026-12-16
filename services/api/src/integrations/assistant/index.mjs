// Support assistant port. reply({messages, context, signal}) -> {text, topic?, suggestCase?, refused?}.
// DJL_ASSISTANT_PROVIDER selects mock (default), anthropic, openai or deepseek; DJL_ASSISTANT_API_KEY (or
// DJL_ASSISTANT_API_KEY_FILE) holds the provider key; DJL_ASSISTANT_MODEL and DJL_ASSISTANT_BASE_URL are optional.
// A live provider that fails or refuses falls back to the mock answer, so the traveler always gets grounded help.
import { readSecret } from '../../config/secrets.mjs';
import { mockAssistant } from './mock.mjs';
import { anthropicAssistant } from './anthropic.mjs';
import { openAiCompatibleAssistant } from './openai-compatible.mjs';
import { topicFor, wantsPerson } from './prompt.mjs';

export const ASSISTANT_PROVIDERS = Object.freeze(['mock', 'anthropic', 'openai', 'deepseek']);

export async function createAssistant(env = process.env) {
  const provider = env.DJL_ASSISTANT_PROVIDER || 'mock';
  if (!ASSISTANT_PROVIDERS.includes(provider)) throw new Error('ASSISTANT_PROVIDER_INVALID');
  const fallback = mockAssistant();
  if (provider === 'mock') return fallback;
  const problems = [];
  const apiKey = readSecret(env, 'DJL_ASSISTANT_API_KEY', { missing: n => problems.push(n), invalid: n => problems.push(n) });
  if (!apiKey || problems.length) throw new Error('ASSISTANT_KEY_MISSING');
  const options = { provider, apiKey, model: env.DJL_ASSISTANT_MODEL, baseUrl: env.DJL_ASSISTANT_BASE_URL };
  const live = provider === 'anthropic' ? await anthropicAssistant(options) : openAiCompatibleAssistant(options);
  return {
    provider,
    async reply(input) {
      const question = input.messages.filter(m => m.role === 'user').at(-1)?.text ?? '';
      try {
        const answer = await live.reply(input);
        if (answer.text && !answer.refused) {
          const topic = topicFor(question);
          return { text: answer.text.slice(0, 2000), topic, suggestCase: topic === 'other' || wantsPerson(question) };
        }
      } catch {
        // Provider outage or refusal: answer from the help topics instead.
      }
      return { ...(await fallback.reply(input)), degraded: true };
    },
  };
}

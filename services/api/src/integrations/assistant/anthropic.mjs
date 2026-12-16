// Claude through the official Anthropic SDK. Loaded only when DJL_ASSISTANT_PROVIDER=anthropic, so the default
// install carries no extra dependency: run `npm --prefix services/api install @anthropic-ai/sdk` before selecting it.
import { systemPrompt } from './prompt.mjs';

export async function anthropicAssistant({ apiKey, model = 'claude-opus-5-5' }) {
  let Anthropic;
  try {
    ({ default: Anthropic } = await import('@anthropic-ai/sdk'));
  } catch {
    throw new Error('ASSISTANT_SDK_MISSING');
  }
  const client = new Anthropic({ apiKey, timeout: 30_000, maxRetries: 1 });
  return {
    provider: 'anthropic',
    async reply({ messages, context }) {
      const response = await client.beta.messages.create({
        model,
        max_tokens: 16000,
        // Short support answers do well at low effort; thinking stays adaptive (always on for this model).
        output_config: { effort: 'low' },
        // A policy decline is re-run on the fallback model the API picks for the refusal category.
        betas: ['server-side-fallback-2026-07-01'],
        fallbacks: 'default',
        system: [{ type: 'text', text: systemPrompt(context), cache_control: { type: 'ephemeral' } }],
        messages: messages.map(m => ({ role: m.role, content: m.text })),
      });
      if (response.stop_reason === 'refusal') return { text: '', refused: true };
      const text = response.content.filter(b => b.type === 'text').map(b => b.text).join('\n').trim();
      return { text };
    },
  };
}

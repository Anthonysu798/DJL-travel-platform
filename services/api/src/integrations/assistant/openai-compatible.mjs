// OpenAI and DeepSeek share the Chat Completions shape. Plain fetch, server-side only; the key never reaches a client.
import { systemPrompt } from './prompt.mjs';

const presets = {
  openai: { baseUrl: 'https://api.openai.com/v1', model: 'gpt-4o-mini' },
  deepseek: { baseUrl: 'https://api.deepseek.com', model: 'deepseek-chat' },
};

export function openAiCompatibleAssistant({ provider, apiKey, model, baseUrl }) {
  const preset = presets[provider];
  const endpoint = (baseUrl || preset.baseUrl).replace(/\/$/, '') + '/chat/completions';
  return {
    provider,
    async reply({ messages, context, signal }) {
      const response = await fetch(endpoint, {
        method: 'POST',
        signal,
        headers: { 'content-type': 'application/json', authorization: 'Bearer ' + apiKey },
        body: JSON.stringify({
          model: model || preset.model,
          max_tokens: 600,
          messages: [{ role: 'system', content: systemPrompt(context) }, ...messages.map(m => ({ role: m.role, content: m.text }))],
        }),
      });
      if (!response.ok) throw new Error('ASSISTANT_PROVIDER_' + response.status);
      const body = await response.json();
      return { text: String(body?.choices?.[0]?.message?.content ?? '').trim() };
    },
  };
}

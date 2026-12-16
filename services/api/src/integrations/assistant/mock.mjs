// Deterministic local assistant: answers from the published help topics and the traveler's own booking summary.
// Same port as the live adapters, so the support desk works end to end without any provider key.
import { helpTopics, topicFor, wantsPerson } from './prompt.mjs';

export function mockAssistant() {
  return {
    provider: 'mock',
    async reply({ messages, context }) {
      const question = messages.filter(m => m.role === 'user').at(-1)?.text ?? '';
      const topic = topicFor(question);
      const attention = context.trips.find(t => !['confirmed', 'ticketed', 'cancelled', 'declined'].includes(t.status));
      if (wantsPerson(question)) {
        return {
          text: 'I can bring in a support agent. Open a case below and pick the booking it is about; an agent replies in the case thread, and you can add details there at any time.',
          topic, suggestCase: true,
        };
      }
      if (topic === 'other') {
        const intro = attention
          ? `Your booking ${attention.title} is ${attention.status.replaceAll('_', ' ')}, so start there: open it from My trips to see what it needs. `
          : '';
        return {
          text: intro + 'I can help with receipts, cancellations, pending payments, refunds, flight check-in and car returns. Ask about one of those, or open a case and an agent will take it from here.',
          topic, suggestCase: true,
        };
      }
      const help = helpTopics.find(t => t.id === topic);
      const related = topic === 'pending' && attention ? ` Right now ${attention.title} is ${attention.status.replaceAll('_', ' ')}.` : '';
      return { text: help.body + related, topic, suggestCase: topic === 'refund' || topic === 'pending' };
    },
  };
}

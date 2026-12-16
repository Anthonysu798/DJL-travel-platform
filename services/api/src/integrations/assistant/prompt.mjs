// What every assistant adapter knows: the published help topics and a minimal, identifier-free summary of the
// traveler's own bookings. Nothing else about the account leaves the server, and the assistant never acts: it
// explains, and when a person is needed it proposes a support case the traveler opens themselves.
import { readFileSync } from 'node:fs';

const help = JSON.parse(readFileSync(new URL('../../../../../packages/i18n/booking-help.json', import.meta.url), 'utf8'));

export const TOPICS = Object.freeze(['receipt', 'cancellation', 'pending', 'refund', 'checkIn', 'carReturn', 'other']);
export const helpTopics = Object.freeze(Object.entries(help).map(([id, { title, body }]) => Object.freeze({ id, title, body })));

/** @param {{trips: Array<{title:string, kind:string, status:string, date:string}>}} context */
export function systemPrompt(context) {
  const trips = context.trips.length
    ? context.trips.map((t, i) => `${i + 1}. ${t.title} (${t.kind}, ${t.date || 'no date'}) - status ${t.status}`).join('\n')
    : 'The traveler has no bookings yet.';
  return [
    'You are the DJL Travel support assistant on the traveler website. Answer in two to four short sentences, in the',
    'language the traveler writes in, in plain words. Only use the help topics and booking summary below. Never invent',
    'prices, refund dates, policies, phone numbers or email addresses, and never claim you changed a booking: you cannot',
    'act on bookings. Cancellations happen from the trip page (My trips > the trip > Cancel). When the traveler needs a',
    'person, or the topics do not answer the question, tell them to open a support case with the button under your answer.',
    'This is a test environment: payments and refunds are simulated and never move real money.',
    '',
    'Help topics:',
    ...helpTopics.map(t => `- ${t.title}: ${t.body}`),
    '',
    'The traveler\'s bookings (most relevant first):',
    trips,
  ].join('\n');
}

const keywords = [
  ['refund', /refund|money back|reimburs|reembols|rembours|退款/i],
  ['cancellation', /cancel|anul|annul|取消/i],
  ['pending', /pending|waiting|stuck|processing|held|pendiente|en attente|处理中/i],
  ['receipt', /receipt|invoice|confirmation|recibo|reçu|facture|收据/i],
  ['checkIn', /check[ -]?in|boarding|seat|登机/i],
  ['carReturn', /return (the |a )?car|drop[ -]?off|rental|devolver|restituer|还车/i],
];
const humanWords = /human|person|agent|someone|representative|complain|urgent|case|ticket|escalat/i;

/** The help topic a question is about, or 'other'. Shared by the mock and the case suggestion of live adapters. */
export function topicFor(text) {
  return keywords.find(([, pattern]) => pattern.test(text))?.[0] ?? 'other';
}
export function wantsPerson(text) {
  return humanWords.test(text);
}

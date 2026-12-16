// Traveler support desk: cases and their conversation, and the assistant's booking context. Owner-scoped
// throughout; another traveler's case or booking reads as unavailable, never as forbidden.
import { randomBytes } from 'node:crypto';
import { ServiceError, unavailable } from '../../errors.mjs';
import { invalid, isPlainObject, optionalEnum, recordId, requiredString, strictFields } from '../../validation/schema.mjs';
import { TOPICS } from '../../integrations/assistant/prompt.mjs';

const hidden = /[\p{Cc}\p{Cf}]/u;
const messageMax = 2000;

/** Free text with line breaks kept and every other control or format character refused. */
function messageText(value, field = 'message') {
  if (typeof value !== 'string') throw invalid('INVALID_REQUEST', 'Write a message.', field);
  const text = value.replace(/\r\n?/g, '\n').trim();
  if (!text || text.length > messageMax || hidden.test(text.replace(/[\n\t]/g, ''))) {
    throw invalid('INVALID_REQUEST', `Write a message of up to ${messageMax} characters.`, field);
  }
  return text;
}

export function openCaseBody(body) {
  strictFields(body, ['topic', 'subject', 'message', 'bookingId', 'priority']);
  return {
    topic: optionalEnum(body.topic, TOPICS, { field: 'topic', message: 'Choose what the case is about.' }) ?? 'other',
    subject: requiredString(body.subject, { field: 'subject', min: 3, max: 120, message: 'Write a subject of 3 to 120 characters.' }),
    message: messageText(body.message),
    bookingId: body.bookingId === undefined || body.bookingId === null || body.bookingId === '' ? null : String(body.bookingId),
    priority: optionalEnum(body.priority, ['normal', 'urgent'], { field: 'priority' }) ?? 'normal',
  };
}
export function replyBody(body) {
  strictFields(body, ['message']);
  return { message: messageText(body.message) };
}
export function assistantBody(body) {
  strictFields(body, ['messages']);
  if (!Array.isArray(body.messages) || body.messages.length < 1 || body.messages.length > 20) {
    throw invalid('INVALID_REQUEST', 'Send between 1 and 20 messages.', 'messages');
  }
  const messages = body.messages.map((m, i) => {
    if (!isPlainObject(m) || !['user', 'assistant'].includes(m.role) || Object.keys(m).some(k => !['role', 'text'].includes(k))) {
      throw invalid('INVALID_REQUEST', 'Each message needs a role and text.', 'messages');
    }
    return { role: m.role, text: messageText(m.text, 'messages[' + i + ']') };
  });
  if (messages[0].role !== 'user' || messages.at(-1).role !== 'user') {
    throw invalid('INVALID_REQUEST', 'The conversation must start and end with the traveler.', 'messages');
  }
  return { messages };
}

const caseColumns = `c.id, c.reference, c.topic, c.subject, c.priority, c.status, c.version, c.booking_id, c.created_at, c.updated_at,
  b.offer->>'title' AS booking_title, b.kind AS booking_kind,
  (SELECT count(*) FROM support_messages m WHERE m.case_id = c.id)::int AS message_count,
  (SELECT m.author FROM support_messages m WHERE m.case_id = c.id ORDER BY m.id DESC LIMIT 1) AS last_author,
  (SELECT left(m.body, 160) FROM support_messages m WHERE m.case_id = c.id ORDER BY m.id DESC LIMIT 1) AS last_body`;

function present(row, messages) {
  return {
    id: row.id,
    reference: row.reference,
    topic: row.topic,
    subject: row.subject,
    priority: row.priority,
    status: row.status,
    version: row.version,
    bookingId: row.booking_id ?? null,
    bookingTitle: row.booking_title ?? null,
    createdAt: new Date(row.created_at).toISOString(),
    updatedAt: new Date(row.updated_at).toISOString(),
    messageCount: row.message_count,
    ...(row.last_author ? { lastMessage: { author: row.last_author, body: row.last_body } } : {}),
    ...(messages ? { messages: messages.map(m => ({ id: String(m.id), author: m.author, body: m.body, createdAt: new Date(m.created_at).toISOString() })) } : {}),
  };
}

async function readCase(c, owner, id, lock = false) {
  const caseId = recordId(id);
  const { rows } = await c.query(`SELECT ${caseColumns} FROM support_cases c LEFT JOIN travel_bookings b ON b.id = c.booking_id
    WHERE c.id = $1 AND c.owner_id = $2${lock ? ' FOR UPDATE OF c' : ''}`, [caseId, owner]);
  if (!rows.length) throw unavailable();
  return rows[0];
}
async function withMessages(c, row) {
  const { rows } = await c.query('SELECT id, author, body, created_at FROM support_messages WHERE case_id = $1 ORDER BY id', [row.id]);
  return present(row, rows);
}

export async function listCases(c, owner) {
  const { rows } = await c.query(`SELECT ${caseColumns} FROM support_cases c LEFT JOIN travel_bookings b ON b.id = c.booking_id
    WHERE c.owner_id = $1 ORDER BY c.updated_at DESC, c.id DESC LIMIT 50`, [owner]);
  return { items: rows.map(row => present(row)) };
}

export async function getCase(c, owner, id) {
  return withMessages(c, await readCase(c, owner, id));
}

export async function openCase(c, owner, input, now) {
  if (input.bookingId) {
    const booking = recordId(input.bookingId);
    const { rowCount } = await c.query('SELECT 1 FROM travel_bookings WHERE id = $1 AND owner_id = $2', [booking, owner]);
    if (!rowCount) throw new ServiceError('INVALID_REQUEST', 400, 'Choose one of your own bookings.', { field: 'bookingId' });
    input = { ...input, bookingId: booking };
  }
  let id;
  for (let attempt = 0; !id; attempt++) {
    const reference = 'DJL-' + randomBytes(3).toString('hex').toUpperCase();
    const { rows } = await c.query(`INSERT INTO support_cases(reference, owner_id, booking_id, topic, subject, priority, created_at, updated_at)
      VALUES ($1,$2,$3,$4,$5,$6,$7,$7) ON CONFLICT (reference) DO NOTHING RETURNING id`,
      [reference, owner, input.bookingId, input.topic, input.subject, input.priority, now]);
    id = rows[0]?.id;
    if (!id && attempt > 4) throw new ServiceError('SERVICE_BUSY', 503, 'Try again in a moment.');
  }
  await c.query(`INSERT INTO support_messages(case_id, author, body, created_at) VALUES ($1,'traveler',$2,$3), ($1,'system',$4,$3)`,
    [id, input.message, now, 'We received your case. Replies from the support team appear in this thread, and you can add details here at any time.']);
  return getCase(c, owner, id);
}

export async function replyToCase(c, owner, id, { message }, now) {
  const row = await readCase(c, owner, id, true);
  if (row.status === 'closed') throw new ServiceError('CASE_CLOSED', 409, 'This case is closed. Open a new case to continue.');
  await c.query(`INSERT INTO support_messages(case_id, author, body, created_at) VALUES ($1,'traveler',$2,$3)`, [row.id, message, now]);
  await c.query(`UPDATE support_cases SET status = 'open', version = version + 1, updated_at = $2 WHERE id = $1`, [row.id, now]);
  return getCase(c, owner, row.id);
}

export async function closeCase(c, owner, id, now) {
  const row = await readCase(c, owner, id, true);
  if (row.status !== 'closed') {
    await c.query(`INSERT INTO support_messages(case_id, author, body, created_at) VALUES ($1,'system','You closed this case.',$2)`, [row.id, now]);
    await c.query(`UPDATE support_cases SET status = 'closed', version = version + 1, updated_at = $2 WHERE id = $1`, [row.id, now]);
  }
  return getCase(c, owner, row.id);
}

/** The assistant's view of the traveler's bookings: titles, kinds, statuses and dates only, never identifiers. */
export async function assistantContext(c, owner) {
  const { rows } = await c.query(`SELECT kind, status, offer->>'title' AS title,
      offer->'details'->>'origin' AS origin, offer->'details'->>'destination' AS destination,
      left(coalesce(offer->'details'->>'startDate', offer->'details'->>'departureDate', ''), 10) AS date
    FROM travel_bookings WHERE owner_id = $1 ORDER BY created_at DESC LIMIT 8`, [owner]);
  return {
    trips: rows.map(r => ({
      title: r.origin && r.destination ? `${r.origin} → ${r.destination} · ${r.title}` : r.title,
      kind: r.kind, status: r.status, date: r.date,
    })),
  };
}

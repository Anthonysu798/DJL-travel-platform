// In-memory stand-in for the synthetic provider ledger tables (mock_supplier_orders,
// mock_payment_intents, mock_payment_refunds, mock_provider_health, mock_booking_faults) so the
// contract harness can exercise the real mock adapters without PostgreSQL. It understands exactly
// the statements those adapters issue and throws on anything else, so an adapter change that
// needs new SQL fails loudly here instead of passing silently.
import { randomUUID } from 'node:crypto';

const clone = row => row && structuredClone(row);
const normalize = sql => sql.replace(/\s+/g, ' ').trim();

export function memoryPool() {
  const state = {
    health: new Map([['travel', true], ['payments', true], ['refunds', true]]),
    orders: new Map(), intents: new Map(), refunds: new Map(), faults: new Map(),
  };
  const statements = [];
  const handlers = [
    [/^SELECT available FROM mock_provider_health WHERE provider=\$1$/, ([name]) =>
      state.health.has(name) ? [{ available: state.health.get(name) }] : []],
    [/^SELECT \* FROM mock_supplier_orders WHERE booking_id=\$1$/, ([id]) => state.orders.has(id) ? [state.orders.get(id)] : []],
    [/^INSERT INTO mock_supplier_orders\(booking_id,offer_id,scenario,provider_ref,status,created_at,party_size\) VALUES\(\$1,\$2,\$3,\$4,'accepted',\$5,\$6\) ON CONFLICT\(booking_id\) DO NOTHING RETURNING \*$/,
      ([bookingId, offerId, scenario, providerRef, createdAt, partySize]) => {
        if (state.orders.has(bookingId)) return [];
        const row = { booking_id: bookingId, offer_id: offerId, scenario, provider_ref: providerRef, status: 'accepted', created_at: new Date(createdAt),
          party_size: partySize };
        state.orders.set(bookingId, row);
        return [row];
      }],
    [/^UPDATE mock_supplier_orders SET status='cancelled' WHERE booking_id=\$1 RETURNING \*$/, ([id]) => {
      const row = state.orders.get(id);
      if (!row) return [];
      row.status = 'cancelled';
      return [row];
    }],
    [/^SELECT \* FROM mock_payment_intents WHERE booking_id=\$1(?: FOR UPDATE)?$/, ([id]) => state.intents.has(id) ? [state.intents.get(id)] : []],
    [/^INSERT INTO mock_payment_intents\(booking_id,provider_ref,amount_minor,currency,status,expires_at,idempotency_key\) VALUES\(\$1,\$2,\$3,\$4,'authorized',\$5,\$6\) ON CONFLICT\(booking_id\) DO UPDATE SET provider_ref=EXCLUDED\.provider_ref,amount_minor=EXCLUDED\.amount_minor,currency=EXCLUDED\.currency, status='authorized',expires_at=EXCLUDED\.expires_at,idempotency_key=EXCLUDED\.idempotency_key WHERE mock_payment_intents\.status='voided' AND COALESCE\(mock_payment_intents\.idempotency_key,mock_payment_intents\.booking_id::text\)<>EXCLUDED\.idempotency_key RETURNING \*$/,
      ([bookingId, providerRef, amountMinor, currency, expiresAt, idempotencyKey]) => {
        const existing = state.intents.get(bookingId);
        // ON CONFLICT DO UPDATE ... WHERE: only a voided row under another key is replaced; otherwise nothing is returned.
        if (existing && !(existing.status === 'voided' && (existing.idempotency_key ?? existing.booking_id) !== idempotencyKey)) return [];
        if (!Number.isInteger(amountMinor) || amountMinor <= 0) throw Object.assign(new Error('check constraint'), { code: '23514' });
        const row = { booking_id: bookingId, provider_ref: providerRef, amount_minor: amountMinor, currency, status: 'authorized',
          expires_at: new Date(expiresAt), idempotency_key: idempotencyKey };
        state.intents.set(bookingId, row);
        return [row];
      }],
    [/^UPDATE mock_payment_intents SET status='captured' WHERE booking_id=\$1 AND \(status='captured' OR \(status='authorized' AND expires_at > \$2\)\) RETURNING \*$/,
      ([id, now]) => {
        const row = state.intents.get(id);
        if (!row || !(row.status === 'captured' || (row.status === 'authorized' && row.expires_at > new Date(now)))) return [];
        row.status = 'captured';
        return [row];
      }],
    [/^UPDATE mock_payment_intents SET status='voided' WHERE booking_id=\$1 AND status<>'captured' RETURNING \*$/, ([id]) => {
      const row = state.intents.get(id);
      if (!row || row.status === 'captured') return [];
      row.status = 'voided';
      return [row];
    }],
    [/^SELECT \* FROM mock_payment_refunds WHERE refund_id=\$1$/, ([id]) => state.refunds.has(id) ? [state.refunds.get(id)] : []],
    [/^SELECT COALESCE\(\(SELECT refund_outage FROM mock_booking_faults WHERE booking_id=\$1\), \(SELECT scenario='refund_processor_unavailable' FROM mock_supplier_orders WHERE booking_id=\$1\), false\) AS refund_outage$/,
      ([id]) => [{ refund_outage: state.faults.has(id) ? state.faults.get(id) : state.orders.get(id)?.scenario === 'refund_processor_unavailable' }]],
    [/^SELECT COALESCE\(SUM\(amount_minor\),0\)::integer AS sum FROM mock_payment_refunds WHERE booking_id=\$1$/, ([id]) =>
      [{ sum: [...state.refunds.values()].filter(row => row.booking_id === id).reduce((total, row) => total + row.amount_minor, 0) }]],
    [/^INSERT INTO mock_payment_refunds\(refund_id,booking_id,amount_minor,currency\) VALUES\(\$1,\$2,\$3,\$4\) RETURNING \*$/,
      ([refundId, bookingId, amountMinor, currency]) => {
        if (state.refunds.has(refundId)) throw Object.assign(new Error('duplicate key'), { code: '23505' });
        const row = { refund_id: refundId, booking_id: bookingId, amount_minor: amountMinor, currency };
        state.refunds.set(refundId, row);
        return [row];
      }],
  ];

  function run(sql, params = []) {
    const text = normalize(sql);
    statements.push(text);
    for (const [pattern, handler] of handlers) {
      if (pattern.test(text)) {
        const rows = handler(params).map(clone);
        return { rows, rowCount: rows.length };
      }
    }
    throw new Error('memory pool: unsupported statement: ' + text.slice(0, 80));
  }

  // Transactions snapshot the whole state and restore it on ROLLBACK.
  let snapshot;
  const connection = {
    async query(sql, params) {
      const text = normalize(sql);
      if (text === 'BEGIN') { snapshot = structuredClone(state); return { rows: [], rowCount: 0 }; }
      if (text === 'COMMIT') { snapshot = undefined; return { rows: [], rowCount: 0 }; }
      if (text === 'ROLLBACK') {
        if (snapshot) Object.assign(state, snapshot);
        snapshot = undefined;
        return { rows: [], rowCount: 0 };
      }
      return run(sql, params);
    },
    release() {},
  };

  return {
    async query(sql, params) { return run(sql, params); },
    async connect() { return connection; },
    async end() {},
    // Test controls.
    statements,
    setAvailable(provider, available) { state.health.set(provider, available); },
    setRefundOutage(bookingId, outage) { state.faults.set(bookingId, outage); },
    newId: () => randomUUID(),
  };
}

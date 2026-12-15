import assert from 'node:assert/strict';
import { test } from 'node:test';
import { carFacts, counterTime, staffProjection, zonePlace } from '../../../services/api/src/security/staff.mjs';

// Rows shaped like the staff case/refund SQL output (security/staff.mjs caseSql/refundSql).
const carColumns = {
  kind: 'car', car_pickup_location: 'YYZ', car_pickup_local: '2027-02-06 10:00', car_pickup_zone: 'America/Toronto', car_dropoff_location: 'YUL',
  car_dropoff_local: '2027-02-09 10:00', car_dropoff_zone: 'America/Toronto', car_vehicle_class: 'economy', car_supplier: 'Maple Drive',
};
const caseRow = {
  id: 'case-1', booking_id: 'b1', title: 'Kia Rio or similar', status: 'confirmed', version: 2, booking_version: 4, assignee: 'support',
  team: 'coast', total_minor: 30171, currency: 'USD', remaining_minor: 30171, note_count: 0, active: true, signal: 'eligible',
  traveler_fields: { passengerName: { sealed: true } }, ...carColumns,
};
const facts = { pickup: 'YYZ · Sat, Feb 6, 2027 · 10:00 (Toronto time)', dropoff: 'YUL · Tue, Feb 9, 2027 · 10:00 (Toronto time)', vehicleClass: 'economy', supplier: 'Maple Drive' };

test('car facts: pick-up, drop-off, class and supplier only, in the counters\' local time', () => {
  assert.deepEqual(carFacts(caseRow), facts);
  assert.deepEqual(carFacts({ ...caseRow, kind: 'hotel' }), {});
  assert.deepEqual(carFacts({ kind: 'car' }), {}, 'a car without its rental row shows no facts rather than failing');
  assert.deepEqual(carFacts(undefined), {});
});

test('counter times read as a human date, a 24-hour time and a place, never an ISO date, an IANA id or "local"', () => {
  assert.equal(counterTime('YYZ', '2027-01-11 10:00', 'America/Toronto'), 'YYZ · Mon, Jan 11, 2027 · 10:00 (Toronto time)');
  assert.equal(counterTime('JFK', '2027-12-31 23:00', 'America/New_York'), 'JFK · Fri, Dec 31, 2027 · 23:00 (New York time)');
  assert.equal(counterTime('LHR', '2027-03-28 07:00', 'Europe/London'), 'LHR · Sun, Mar 28, 2027 · 07:00 (London time)');
  // The wall time is never shifted: a time in a DST gap at the counter is shown as stored.
  assert.equal(counterTime('YYZ', '2027-03-14 02:30', 'America/Toronto'), 'YYZ · Sun, Mar 14, 2027 · 02:30 (Toronto time)');
  assert.equal(zonePlace('America/Toronto'), 'Toronto time');
  for (const zone of [undefined, null, '', 'UTC; DROP', '../etc', 42]) assert.equal(zonePlace(zone), 'local time', String(zone));
  // A malformed local value falls back to the counter code alone rather than inventing a date.
  for (const local of [undefined, '', '2027-01-11T10:00', '2027-01-11 10:00:00']) assert.equal(counterTime('YYZ', local, 'America/Toronto'), 'YYZ', String(local));
  const row = carFacts({ kind: 'car', car_pickup_location: 'YVR', car_pickup_local: '2027-07-01 07:00', car_pickup_zone: 'America/Vancouver',
    car_dropoff_location: 'YYC', car_dropoff_local: '2027-07-04 21:30', car_dropoff_zone: 'America/Edmonton', car_vehicle_class: 'suv', car_supplier: 'Northbound Rentals' });
  assert.deepEqual([row.pickup, row.dropoff], ['YVR · Thu, Jul 1, 2027 · 07:00 (Vancouver time)', 'YYC · Sun, Jul 4, 2027 · 21:30 (Edmonton time)']);
  for (const text of [row.pickup, row.dropoff, facts.pickup, facts.dropoff]) {
    assert.doesNotMatch(text, /\d{4}-\d{2}-\d{2}|America\/|\blocal\b|UTC/);
  }
});

test('case, risk and refund projections add car facts and never the driver name, age band or contact', () => {
  const support = staffProjection.caseRow(caseRow, 'support', 'cases');
  assert.deepEqual({ pickup: support.fields.pickup, dropoff: support.fields.dropoff, vehicleClass: support.fields.vehicleClass, supplier: support.fields.supplier }, facts);
  assert.equal(support.fields.contact, 'Masked');
  const risk = staffProjection.caseRow(caseRow, 'risk_analyst', 'risk');
  assert.equal(risk.fields.kind, 'car');
  assert.equal(risk.fields.vehicleClass, 'economy');
  const refund = staffProjection.refundRow({ id: 'r1', status: 'pending', version: 1, amount_minor: 1000, currency: 'USD', booking_id: 'b1',
    reason_code: 'service_adjustment', remaining_minor: 30171, ...carColumns });
  assert.equal(refund.fields.supplier, 'Maple Drive');
  assert.equal(refund.fields.pickup, facts.pickup);
  for (const item of [support, risk, refund]) {
    const text = JSON.stringify(item);
    for (const forbidden of ['passengerName', 'driverAge', '21_24', 'traveler_fields', 'sealed', '@']) assert.ok(!text.includes(forbidden), forbidden);
  }
  const hotel = staffProjection.caseRow({ ...caseRow, kind: 'hotel', car_pickup_location: null }, 'support', 'cases');
  assert.equal('pickup' in hotel.fields, false);
});

test('the projection SQL joins the rental row on the nullable side and formats local times in SQL', () => {
  for (const sql of [staffProjection.caseSql, staffProjection.refundSql]) {
    assert.match(sql, /LEFT JOIN travel_car_rentals cr ON cr\.booking_id=b\.id/);
    assert.match(sql, /to_char\(cr\.pickup_local,'YYYY-MM-DD HH24:MI'\) car_pickup_local/);
    assert.match(sql, /cr\.pickup_time_zone car_pickup_zone/);
    assert.match(sql, /cr\.dropoff_time_zone car_dropoff_zone/);
    assert.doesNotMatch(sql, /driver_age_band|traveler_fields/);
  }
});

// Handoff: staff screens label cases and refunds by product, so case and refund rows carry kind (the SQL already
// selects b.kind). Still minimal: kind is the only addition, never driver data.
test('case and refund rows carry the booking kind for every product, and nothing else about the traveler', () => {
  const refundBase = { id: 'r1', status: 'pending', version: 1, amount_minor: 1000, currency: 'USD', booking_id: 'b1',
    reason_code: 'service_adjustment', remaining_minor: 30171 };
  for (const kind of ['car', 'hotel', 'flight']) {
    const columns = kind === 'car' ? carColumns : { kind };
    for (const role of ['support', 'manager']) {
      const row = staffProjection.caseRow({ ...caseRow, ...columns, kind }, role, 'cases');
      assert.equal(row.fields.kind, kind, role + ' ' + kind);
    }
    const refund = staffProjection.refundRow({ ...refundBase, ...columns, kind, driver_age_band: '21_24', passenger_name: 'Synthetic Driver' });
    assert.equal(refund.fields.kind, kind);
    for (const item of [refund, staffProjection.caseRow({ ...caseRow, ...columns, kind }, 'support', 'cases')]) {
      const text = JSON.stringify(item);
      for (const forbidden of ['passengerName', 'Synthetic Driver', 'driverAge', 'driver_age', '21_24', 'traveler_fields', 'sealed', '@']) {
        assert.ok(!text.includes(forbidden), kind + ': ' + forbidden);
      }
      assert.ok(!('contactEmail' in item.fields) && !('driverAgeBand' in item.fields));
    }
  }
  // The case row's field set is exactly the documented minimal projection plus kind.
  const hotel = staffProjection.caseRow({ ...caseRow, kind: 'hotel', car_pickup_location: null }, 'support', 'cases');
  assert.deepEqual(Object.keys(hotel.fields).sort(),
    ['amountMinor', 'assignee', 'bookingId', 'contact', 'currency', 'kind', 'notes', 'remainingMinor', 'team']);
  assert.equal(hotel.fields.contact, 'Masked');
  for (const sql of [staffProjection.caseSql, staffProjection.refundSql]) assert.match(sql, /b\.kind/);
});

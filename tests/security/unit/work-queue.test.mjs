import assert from 'node:assert/strict';
import { test } from 'node:test';
import { setTimeout as delay } from 'node:timers/promises';
import { createWorkQueue } from '../../../services/api/src/security/work-queue.mjs';
import { hashQueue } from '../../../services/api/src/security/travelers.mjs';

function gate() {
  let open;
  const promise = new Promise(resolve => { open = resolve; });
  return { promise, open };
}

test('never runs more than maxConcurrent tasks and starts queued tasks in order', async () => {
  const queue = createWorkQueue({ maxConcurrent: 2, maxQueue: 10 });
  const gates = Array.from({ length: 6 }, gate);
  const started = [];
  const results = gates.map((g, index) => queue.run(async () => { started.push(index); await g.promise; return index; }));
  await delay(5);
  assert.deepEqual(started, [0, 1]);
  assert.deepEqual(queue.stats(), { active: 2, waiting: 4, peak: 2 });
  gates[1].open();
  await delay(5);
  assert.deepEqual(started, [0, 1, 2]);
  for (const g of gates) g.open();
  assert.deepEqual(await Promise.all(results), [0, 1, 2, 3, 4, 5]);
  assert.deepEqual(queue.stats(), { active: 0, waiting: 0, peak: 2 });
});

test('refuses work beyond the queue bound with 503 SERVICE_BUSY and a Retry-After', async () => {
  const queue = createWorkQueue({ maxConcurrent: 1, maxQueue: 1 });
  const hold = gate();
  const first = queue.run(() => hold.promise);
  const second = queue.run(() => 'second');
  await assert.rejects(queue.run(() => 'third'), error =>
    error.status === 503 && error.code === 'SERVICE_BUSY' && error.headers['Retry-After'] === '1');
  hold.open();
  await first;
  assert.equal(await second, 'second');
});

test('queued work that waits too long is dropped from the queue and refused', async () => {
  const queue = createWorkQueue({ maxConcurrent: 1, maxQueue: 5, queueTimeoutMs: 20 });
  const hold = gate();
  const first = queue.run(() => hold.promise);
  let ran = false;
  await assert.rejects(queue.run(() => { ran = true; }), { code: 'SERVICE_BUSY' });
  assert.equal(queue.stats().waiting, 0);
  hold.open();
  await first;
  await delay(5);
  assert.equal(ran, false);
});

test('a failing or throwing task releases its slot', async () => {
  const queue = createWorkQueue({ maxConcurrent: 1, maxQueue: 2 });
  await assert.rejects(queue.run(async () => { throw new Error('boom'); }), /boom/);
  await assert.rejects(queue.run(() => { throw new Error('sync'); }), /sync/);
  assert.equal(await queue.run(() => 'next'), 'next');
  assert.equal(queue.stats().active, 0);
  await assert.rejects(queue.run('not a function'), TypeError);
});

test('rejects invalid bounds', () => {
  assert.throws(() => createWorkQueue({ maxConcurrent: 0 }), TypeError);
  assert.throws(() => createWorkQueue({ maxQueue: -1 }), TypeError);
  assert.throws(() => createWorkQueue({ queueTimeoutMs: 0 }), TypeError);
});

test('the password hashing queue allows at most two derivations at once', async () => {
  const gates = Array.from({ length: 5 }, gate);
  const runs = gates.map(g => hashQueue.run(() => g.promise));
  await delay(5);
  assert.equal(hashQueue.stats().active, 2);
  assert.equal(hashQueue.stats().waiting, 3);
  for (const g of gates) g.open();
  await Promise.all(runs);
  assert.ok(hashQueue.stats().peak <= 2);
});

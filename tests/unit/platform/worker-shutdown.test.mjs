import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { describe, test } from 'node:test';
import { createLogger } from '../../../services/api/src/observability/logger.mjs';
import { apiInstruments, createMetrics } from '../../../services/api/src/observability/metrics.mjs';
import { createLoop, loopIntervals, onShutdown, startBackgroundWork } from '../../../services/api/src/worker.mjs';
import { logSink, until } from './support.mjs';

const deferred = () => {
  let resolve;
  const promise = new Promise(done => { resolve = done; });
  return { promise, resolve };
};

describe('background loops', () => {
  test('a loop never overlaps itself and stop() waits for the run in flight', async () => {
    let active = 0;
    let maxActive = 0;
    let runs = 0;
    const gate = deferred();
    const loop = createLoop({ name: 'work', intervalMs: 1, async task() {
      active += 1;
      maxActive = Math.max(maxActive, active);
      runs += 1;
      if (runs === 2) await gate.promise;
      active -= 1;
    } });
    loop.start();
    await until(() => runs === 2);
    assert.equal(loop.busy, true);
    let stopped = false;
    const stopping = loop.stop().then(() => { stopped = true; });
    await new Promise(resolve => setTimeout(resolve, 20));
    assert.equal(stopped, false, 'stop resolves only after the in-flight run');
    gate.resolve();
    await stopping;
    assert.equal(loop.busy, false);
    const finalRuns = runs;
    await new Promise(resolve => setTimeout(resolve, 20));
    assert.equal(runs, finalRuns, 'no run starts after stop');
    assert.equal(maxActive, 1);
  });

  test('failures are logged by code with the loop name and counted; the loop keeps running', async () => {
    const sink = logSink();
    const log = createLogger({ service: 'worker', write: sink.write });
    const metrics = createMetrics();
    const instruments = apiInstruments(metrics);
    let calls = 0;
    const work = startBackgroundWork(null, {}, { log, instruments, tasks: [
      { name: 'work', intervalMs: 1, failureCode: 'WORKER_UNAVAILABLE', async task() {
        calls += 1;
        if (calls === 1) throw Object.assign(new Error('connect ECONNREFUSED password=canary'), { code: 'ECONNREFUSED' });
      } },
    ] });
    await until(() => calls >= 3);
    await work.stop();
    const failure = sink.lines.find(line => line.code === 'WORKER_UNAVAILABLE');
    assert.equal(failure.level, 'error');
    assert.equal(failure.worker, 'work');
    assert.deepEqual(failure.error, { name: 'Error', code: 'ECONNREFUSED' });
    assert.ok(!sink.raw().includes('canary'));
    const text = metrics.render();
    assert.match(text, /^djl_worker_ticks_total\{worker="work",result="error"\} 1$/m);
    assert.match(text, /^djl_worker_ticks_total\{worker="work",result="ok"\} [2-9]\d*$/m);
    assert.equal(work.loops.length, 1);
  });

  test('the real loop set keeps the previous cadence', () => {
    assert.deepEqual(loopIntervals, { work: 350, operations: 15_000, heartbeat: 15_000 });
  });
});

describe('graceful shutdown', () => {
  const setup = (steps, options = {}) => {
    const signals = new EventEmitter();
    const sink = logSink();
    const exits = [];
    const handle = onShutdown({ signals, steps, log: createLogger({ service: 'worker', write: sink.write }), exit: code => exits.push(code), ...options });
    return { signals, sink, exits, handle };
  };

  test('SIGTERM drains the loops, then closes the pool, then exits 0', async () => {
    const order = [];
    const gate = deferred();
    let ticks = 0;
    const loop = createLoop({ name: 'work', intervalMs: 1, async task() { ticks += 1; if (ticks === 1) await gate.promise; } });
    loop.start();
    await until(() => ticks === 1);
    const { signals, exits, sink } = setup([
      async () => { await loop.stop(); order.push('loops'); },
      async () => { order.push('database'); },
    ]);
    signals.emit('SIGTERM', 'SIGTERM');
    await new Promise(resolve => setTimeout(resolve, 15));
    assert.deepEqual(order, [], 'waits for the tick in flight');
    gate.resolve();
    await until(() => exits.length === 1);
    assert.deepEqual(order, ['loops', 'database']);
    assert.deepEqual(exits, [0]);
    assert.equal(ticks, 1, 'no new tick started during the drain');
    assert.deepEqual(sink.lines.map(line => line.code), ['SHUTDOWN_STARTED', 'SHUTDOWN_COMPLETE']);
    assert.equal(sink.lines[0].reason, 'SIGTERM');
  });

  test('a second signal while draining forces exit 1 once', async () => {
    const gate = deferred();
    const { signals, exits, sink } = setup([() => gate.promise]);
    signals.emit('SIGTERM', 'SIGTERM');
    signals.emit('SIGINT', 'SIGINT');
    assert.deepEqual(exits, [1]);
    gate.resolve();
    await new Promise(resolve => setTimeout(resolve, 5));
    assert.deepEqual(exits, [1], 'the late completion does not exit again');
    assert.ok(sink.lines.some(line => line.code === 'SHUTDOWN_FORCED'));
  });

  test('a failing step or an overrun drain exits 1', async () => {
    const failing = setup([() => { throw new Error('pool end failed'); }]);
    await failing.handle.trigger('SIGTERM');
    assert.deepEqual(failing.exits, [1]);
    assert.ok(failing.sink.lines.some(line => line.code === 'SHUTDOWN_FAILED'));

    const hung = setup([() => new Promise(() => {})], { timeoutMs: 10 });
    hung.handle.trigger('SIGTERM');
    await until(() => hung.exits.length === 1);
    assert.deepEqual(hung.exits, [1]);
    assert.ok(hung.sink.lines.some(line => line.code === 'SHUTDOWN_TIMEOUT'));
  });

  test('dispose() removes the signal handlers', () => {
    const { signals, handle } = setup([]);
    assert.equal(signals.listenerCount('SIGTERM'), 1);
    handle.dispose();
    assert.equal(signals.listenerCount('SIGTERM'), 0);
    assert.equal(signals.listenerCount('SIGINT'), 0);
  });
});

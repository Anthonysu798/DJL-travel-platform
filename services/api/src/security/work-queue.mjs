// Bounded concurrency queue for expensive work such as password hashing.
//
// At most maxConcurrent tasks run at once. Up to maxQueue more wait in FIFO
// order for at most queueTimeoutMs. Anything beyond that is refused at once
// with a 503 so a burst cannot exhaust memory or the libuv thread pool.

import { serviceBusy } from './throttle.mjs';

export function createWorkQueue({ maxConcurrent = 2, maxQueue = 32, queueTimeoutMs = 10_000 } = {}) {
  if (!Number.isSafeInteger(maxConcurrent) || maxConcurrent < 1) throw new TypeError('maxConcurrent must be a positive integer.');
  if (!Number.isSafeInteger(maxQueue) || maxQueue < 0) throw new TypeError('maxQueue must be a non-negative integer.');
  if (!Number.isSafeInteger(queueTimeoutMs) || queueTimeoutMs < 1) throw new TypeError('queueTimeoutMs must be a positive integer.');

  let active = 0;
  let peak = 0;
  const waiting = [];

  function release() {
    active -= 1;
    const next = waiting.shift();
    if (next) next.start();
  }

  function run(task) {
    if (typeof task !== 'function') return Promise.reject(new TypeError('task must be a function.'));
    const execute = () => {
      active += 1;
      peak = Math.max(peak, active);
      let result;
      try {
        result = Promise.resolve(task());
      } catch (error) {
        result = Promise.reject(error);
      }
      return result.finally(release);
    };
    if (active < maxConcurrent) return execute();
    if (waiting.length >= maxQueue) return Promise.reject(serviceBusy(1));
    return new Promise((resolve, reject) => {
      const ticket = {
        start() {
          clearTimeout(timer);
          execute().then(resolve, reject);
        },
      };
      const timer = setTimeout(() => {
        const index = waiting.indexOf(ticket);
        if (index >= 0) waiting.splice(index, 1);
        reject(serviceBusy(Math.max(1, Math.ceil(queueTimeoutMs / 1000))));
      }, queueTimeoutMs);
      timer.unref?.();
      waiting.push(ticket);
    });
  }

  return {
    run,
    stats: () => ({ active, waiting: waiting.length, peak }),
  };
}

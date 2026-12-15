// Long-running regression, on demand only. The API must stay up for eight
// hours. Three disposable travelers, real elapsed time, no clock overrides.
// Output contains only UTC timestamps, step labels and status codes.
import { randomUUID } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';
import { apiOrigin } from '../browser/lib/origins.mjs';

const origin = apiOrigin();
if (process.env.DJL_CLEAN_UI !== '1' || process.argv[2] !== '--real-clock' ||
    !origin.startsWith('http://127.0.0.1:') || new URL(origin).port === '4300') {
  throw Error('This test requires an isolated loopback API and --real-clock');
}
const log = (...args) => console.log(new Date().toISOString(), ...args);
const minute = 60_000;
const absolute = 8 * 60 * minute;
const sessions = new Set();
let phase = 'check profile';

async function request(method, path, { token, body, expect } = {}) {
  const response = await fetch(origin + '/v1/' + path, {
    method, redirect:'error', cache:'no-store', signal:AbortSignal.timeout(12_000),
    headers:{
      'X-DJL-Require-Profile':'mock',
      ...(token ? {Authorization:'Bearer ' + token} : {}),
      ...(body ? {'Content-Type':'application/json'} : {}),
    },
    body:body ? JSON.stringify(body) : undefined,
  });
  const data = response.status === 204 ? {} : await response.json();
  if (response.status !== expect) {
    log('UNEXPECTED', phase, 'expected', expect, 'received', response.status);
    throw Error('Wrong status');
  }
  return data;
}

async function start() {
  const {token, role, audience} = await request('POST','travelers',{
    body:{email:randomUUID()+'@example.invalid',password:randomUUID()}, expect:201,
  });
  if (!/^[a-f0-9]{64}$/.test(token) || role !== 'traveler' || audience !== 'traveler') throw Error('Wrong scope');
  sessions.add(token);
  return token;
}

async function verify(token, status) {
  const result = await request('GET','session',{token, expect:status});
  if (status === 200 && (result.role !== 'traveler' || result.audience !== 'traveler')) throw Error('Wrong scope');
  if (status === 401 && (result.alias || result.token || result.role)) throw Error('Unexpected session data');
  if (status === 401) sessions.delete(token);
  log('PASS', phase, status);
}

try {
  if ((await request('GET','capabilities',{expect:200})).profile !== 'mock') throw Error('Wrong profile');
  phase = 'initial session';
  const active = await start(), zero = Date.now();
  const beforeIdle = await start(), idle = await start();
  await verify(active,200);
  await verify(beforeIdle,200);
  await verify(idle,200);
  const idleStart = Date.now();
  const at = async when => { if (Date.now() < when) await delay(when-Date.now()); };
  const seen = async (n) => {
    phase = 'active minute ' + n;
    await at(zero + n * minute);
    await verify(active,200);
  };
  await seen(10);
  phase = 'idle before 15 minutes';
  await at(idleStart + 15*minute - 20_000);
  await verify(beforeIdle,200);
  await request('DELETE','session',{token:beforeIdle,expect:200});
  phase = 'revoked session';
  await verify(beforeIdle,401);
  phase = 'idle after 15 minutes';
  await at(idleStart + 15*minute + 5000);
  await verify(idle,401);
  await request('GET','trips',{token:idle,expect:401});
  log('PASS expired traveler cannot read trips');
  for (let n=20; n<480; n+=10) await seen(n);
  phase = 'just before eight hours';
  await at(zero + absolute - 20_000);
  await verify(active,200);
  phase = 'over eight hours despite activity';
  await at(zero + absolute + 5000);
  await verify(active,401);
  await request('GET','notifications',{token:active,expect:401});
  log('PASS absolute limit, protected notifications refused');
} catch {
  log('FAIL', phase);
  process.exitCode=1;
} finally {
  for (const token of sessions) {
    await request('DELETE','session',{token,expect:200}).catch(()=>{});
  }
}

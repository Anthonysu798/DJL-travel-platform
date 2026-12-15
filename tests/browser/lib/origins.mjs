// Loopback origins of the running local stack. Browser suites never target other hosts.
const loopback = /^http:\/\/(?:127\.0\.0\.1|localhost|\[::1\]):([1-9][0-9]{0,4})$/;

function port(value, fallback) {
  const number = Number(value ?? fallback);
  if (!Number.isInteger(number) || number < 1024 || number > 65535) throw new Error('Invalid local port: ' + value);
  return number;
}

export function checkedOrigin(value, name) {
  const match = loopback.exec(String(value ?? ''));
  if (!match || Number(match[1]) > 65535) throw new Error(name + ' must be a loopback http origin such as http://127.0.0.1:3000.');
  return value;
}

export function webOrigin(env = process.env) {
  return checkedOrigin(env.DJL_WEB_ORIGIN || `http://127.0.0.1:${port(env.DJL_LOCAL_WEB_PORT, 3000)}`, 'DJL_WEB_ORIGIN');
}

// Staff passkeys are bound to the localhost relying party, so the staff app is always reached by name.
export function staffOrigin(env = process.env) {
  const origin = env.DJL_STAFF_ORIGIN || `http://localhost:${port(env.DJL_LOCAL_STAFF_PORT, 3001)}`;
  if (!/^http:\/\/localhost:/.test(origin)) throw new Error('DJL_STAFF_ORIGIN must use http://localhost:<port> for the passkey relying party.');
  return checkedOrigin(origin, 'DJL_STAFF_ORIGIN');
}

export function apiOrigin(env = process.env) {
  return checkedOrigin(env.API_ORIGIN || `http://127.0.0.1:${port(env.DJL_LOCAL_API_PORT, 4300)}`, 'API_ORIGIN');
}

#!/usr/bin/env python3
"""Run the bundled synthetic demonstration in its own extracted directory."""
import argparse
import http.client
import json
import os
from pathlib import Path
import re
import socket
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
PORTS = {'DB': 55491, 'WEB': 3091, 'STAFF': 3092}
RECORD = 'internal-demo.json'
READY = 'prepared.json'


def validate(spec):
    if (not isinstance(spec, dict) or spec.get('profile') != 'mock' or spec.get('mode') != 'debug'
            or type(spec.get('number')) is not int or not 1 <= spec['number'] <= 2100000000
            or type(spec.get('apiPort')) is not int or not 1024 <= spec['apiPort'] <= 65535
            or spec['apiPort'] in (*PORTS.values(), 4300, 55439, 3000, 3001)
            or not isinstance(spec.get('source'), dict)
            or not re.fullmatch(r'mock-[a-f0-9]{16}', str(spec['source'].get('build', '')))):
        raise ValueError('Expected a numbered, local, mock-only handoff.')


def environment(spec, base, offline=False):
    validate(spec)
    keep = ['PATH','HOME','LANG','LC_ALL','LC_CTYPE','TMPDIR','USER','LOGNAME','SHELL']
    env = {key: base[key] for key in keep if key in base}
    env.update({f'DJL_LOCAL_{key}_PORT': str(port) for key, port in {**PORTS, 'API':spec['apiPort']}.items()})
    env.update(DJL_INSTANCE=f"internal-{spec['number']}", DJL_ENVIRONMENT='local',
               DJL_TRAVEL_MODE='mock', DJL_PAYMENT_MODE='mock', DJL_PLATFORM_ENABLED='1',
               DJL_DISCOVERY_ENABLED='1', DJL_LOCAL_WEB_MODE='built', NEXT_TELEMETRY_DISABLED='1',
               PYTHONDONTWRITEBYTECODE='1', npm_config_userconfig=os.devnull,
               npm_config_update_notifier='false', CI='true')
    if offline:
        env['npm_config_offline'] = 'true'
    return env


def mark_prepared(state, spec):
    with (state / READY).open('x') as file:
        json.dump(spec, file, sort_keys=True)


def assert_prepared(state, spec):
    record = state / READY
    if (record.is_symlink() or not record.is_file() or json.loads(record.read_text()) != spec):
        raise ValueError('Prepare a fresh copy of this exact handoff before starting it.')


def verify_profile(capabilities, payment):
    expected = dict(flights=True, stays=True, cars=True, counterRentals=False)
    if (not isinstance(capabilities, dict) or capabilities.get('profile') != 'mock'
            or any(capabilities.get(k) is not v for k,v in expected.items())
            or payment != {'provider':'mock'}):
        raise ValueError('Unexpected booking or payment mode. Keep the clients closed.')


def get(port, path):
    # Direct loopback connection. No proxy, fallback host, redirect or browser cookies.
    connection = http.client.HTTPConnection('127.0.0.1', port, timeout=12)
    try:
        connection.request('GET', path, headers={'X-DJL-Require-Profile':'mock'})
        response = connection.getresponse()
        if response.status != 200 or response.headers.get_content_type() != 'application/json':
            raise ValueError('A local service failed its readiness check.')
        return json.loads(response.read(16384))
    finally:
        connection.close()


def recorded_pid(path):
    if path.resolve() != path or not path.is_file() or path.stat().st_size > 4096:
        raise ValueError('Missing service state for this extraction.')
    # postmaster.pid contains the process ID followed by other metadata.
    with path.open(encoding='utf-8') as record:
        pid = record.readline().strip()
    if not re.fullmatch(r'[1-9][0-9]{0,9}', pid) or int(pid) > 2147483647:
        raise ValueError('Invalid service state for this extraction.')
    return int(pid)


def owns_listener(group, directory, port):
    # npm owns the process group. Its child (node or next) binds the port.
    # A healthy mock on the same port from a different checkout is insufficient.
    def fields(*options):
        return subprocess.check_output(
            ['lsof', '-nP', *options], text=True, stderr=subprocess.DEVNULL, timeout=6,
        ).splitlines()
    try:
        cwd = fields('-a', '-p', str(group), '-d', 'cwd', '-Fn')
        if [field[1:] for field in cwd if field.startswith('n')] != [str(directory)]:
            return False
        listeners = fields(f'-iTCP:{port}', '-sTCP:LISTEN', '-Fpgfn')
        groups = {field[1:] for field in listeners if field.startswith('g')}
        addresses = {field[1:] for field in listeners if field.startswith('n')}
        return groups == {str(group)} and addresses == {f'127.0.0.1:{port}'}
    except (OSError, subprocess.SubprocessError):
        return False


def assert_running(spec):
    state = ROOT / 'artifacts/local/instances' / f"internal-{spec['number']}"
    for record, folder, port in (
        (state/'postgres/postmaster.pid', state/'postgres', PORTS['DB']),
        (state/'api.pid', ROOT/'services/api', spec['apiPort']),
        (state/'web.pid', ROOT/'apps/web', PORTS['WEB']),
        (state/'staff.pid', ROOT/'apps/staff', PORTS['STAFF']),
    ):
        if not owns_listener(recorded_pid(record), folder, port):
            raise ValueError(f'Cannot verify port {port} for this extraction. Check its services and lsof.')


def check(spec):
    assert_running(spec)
    api = spec['apiPort']
    verify_profile(get(api, '/v1/capabilities'), get(api, '/v1/payment-config'))
    if get(api, '/readyz').get('status') != 'ready':
        raise ValueError('Local API not ready.')
    for app in ('WEB', 'STAFF'):
        if get(PORTS[app], '/healthz').get('status') != 'ok':
            raise ValueError('Local gateway not ready.')
    print(f"Internal mock demonstration {spec['number']} · {spec['source']['build']} · No real bookings or charges")
    print(f"API http://127.0.0.1:{api} · Travel http://127.0.0.1:{PORTS['WEB']} · Staff http://localhost:{PORTS['STAFF']}/staff")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['prepare', 'start', 'check', 'stop'])
    parser.add_argument('--offline', action='store_true', help='Use an existing npm package cache when preparing.')
    args = parser.parse_args()
    os.umask(0o077)
    record = ROOT / RECORD
    if not record.is_file() or record.is_symlink():
        raise ValueError('Run this inside a fresh extraction of the internal handoff archive.')
    spec = json.loads(record.read_text())
    env = environment(spec, os.environ, args.offline)
    state = ROOT / 'artifacts/local/instances' / env['DJL_INSTANCE']
    if state.resolve() != state:
        raise ValueError('Refusing redirected runtime state.')

    def stack(action):
        flags = ['--preserve-fixtures'] if action == 'start' else []
        subprocess.run([sys.executable, 'infra/local/stack.py', action, *flags], cwd=ROOT, env=env, check=True)

    if args.action == 'stop':
        if state.exists():
            stack('stop')
        print('Stopped this demonstration. Local data and pending attempts retained.')
        return

    source = subprocess.check_output([sys.executable, 'infra/local/build-id.py', '--json'], cwd=ROOT, env=env)
    if json.loads(source) != spec['source']:
        raise ValueError('The source differs from the packaged build. Extract a fresh copy.')
    if args.action == 'prepare':
        if (state / READY).exists():
            assert_prepared(state, spec)
            print('This exact handoff was already prepared.')
            return
        # Never replace a developer installation. Only a pristine source
        # extraction is allowed to run npm ci in these directories.
        for folder in ('apps/web','apps/staff','services/api'):
            if any(os.path.lexists(ROOT / folder / name) for name in ('node_modules','.next')):
                raise ValueError('Existing dependencies detected. Use a fresh extraction in a new directory.')
        stack('install')
        stack('build')
        mark_prepared(state, spec)
        print('Local services built. Run python3 infra/local/demo.py start')
        return
    assert_prepared(state, spec)
    if args.action == 'check':
        check(spec)
        return
    for port in (*PORTS.values(), spec['apiPort']):
        with socket.socket() as sock:
            if sock.connect_ex(('127.0.0.1', port)) == 0:
                raise ValueError(f'Port {port} is occupied. Check the existing demo or stop its own instance first.')
    try:
        stack('start')
        check(spec)
    except BaseException:
        stack('stop')
        raise


if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError, subprocess.CalledProcessError, http.client.HTTPException) as error:
        if type(error) is ValueError:
            raise SystemExit(str(error)) from None
        raise SystemExit('Local demonstration failed. Check dependencies, loopback ports and the private service logs.') from None

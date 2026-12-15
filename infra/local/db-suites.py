#!/usr/bin/env python3
"""Run the disposable database suites and browser-privacy on a disposable copy of this checkout (PM decisions 43, 51a).

These are the test-all.py rows of kind needs-disposable-stack that need their own PostgreSQL rather than the clean
check: api-integration-db, security-db, reviewer-db and browser-privacy. The command:
  1. copies the checkout to a temporary folder (clean-check.py's ignore list; the web and staff node_modules are cloned,
     the API's and the browser suites' linked read-only),
     so the copy gets its own artifacts/local with fresh synthetic credentials
  2. starts the copy's own PostgreSQL cluster and stack on free ports (never 55439, 4300, 3000 or 3001)
  3. runs, each logged, a failure recorded while the independent steps still run:
       db, migrate, tests/integration/run-backend-local.py, tests/security/run-local.py, tests/reviewer/run-local.py,
       stack.py build, stack.py start, node tests/browser/privacy.mjs (DJL_PRIVACY_ISOLATED=1), and always stack.py stop
  4. writes artifacts/local/evidence/<run-id>/summary.json (run id db-suites-<UTC stamp>) with one log per step under
     logs/ and the privacy screenshots under privacy/, then removes the copy (keep it with --keep-copy)
It never touches the live stack: DATABASE_URL, PG*, API_ORIGIN and DJL_STAFF_ORIGIN are removed from the environment,
the copy's own stack settings are checked to point at the copy's ports before any step that uses them, and the live
ports and the live web and staff BUILD_IDs are compared before and after (a change fails the run). Logs are scrubbed
of the copy's synthetic credentials. Never writes docs/qa. SIGTERM, SIGHUP and SIGALRM (a CI cancel, a closed terminal,
a `perl -e 'alarm N; exec @ARGV'` time limit) end the run like Ctrl-C: the copy is still stopped, reported and removed.

  python3 infra/local/db-suites.py              every step
  python3 infra/local/db-suites.py --list       print the plan and run nothing
  python3 infra/local/db-suites.py --no-privacy only the database steps (no build, start or browser-privacy)
"""
from __future__ import annotations

import argparse, datetime, json, os, re, shutil, signal, socket, subprocess, sys, tempfile, time
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[2]
LIVE_PORTS = {'DB': 55439, 'API': 4300, 'WEB': 3000, 'STAFF': 3001}
from source_tree import ignore

# The web and staff builds (next.config output: standalone) copy every traced node_modules file into .next/standalone by
# its path relative to the copy; through a link those paths lead out of the copy and the build writes outside it (wave 2k:
# EACCES on macOS, and an earlier scratch runner left a stray Users/ folder). So their node_modules are cloned (APFS
# clonefile with cp -c: no data copied; elsewhere cp --reflink=auto); the API's and the browser suites' are linked.
CLONED_MODULES = ('apps/web', 'apps/staff')
LINKED_MODULES = ('services/api', 'tests/browser')
REMOVED_ENV = re.compile(r'^(?:.*DATABASE_URL|PG[A-Z]+|DJL_QA_PUBLISH|DJL_QA_OUTPUT|DJL_QA_RUN|DJL_QA_BATCH|API_ORIGIN|DJL_STAFF_ORIGIN'
                         r'|DJL_LOCAL_[A-Z]+_PORT|DJL_PRIVACY_ISOLATED|DJL_CLEAN_UI)$')
# Signals that would otherwise end Python at once (no `finally`), leaving the copy's PostgreSQL and servers running and
# its synthetic credentials in the temporary folder (wave 2k independent review).
STOP_SIGNALS = ('SIGTERM', 'SIGHUP', 'SIGALRM')


def stop_on_signals(summary: dict, state: dict) -> None:
    """Make STOP_SIGNALS interrupt the run like Ctrl-C, so main()'s cleanup runs. The first one raises
    KeyboardInterrupt; any later one, or one that arrives while the cleanup already runs (state['stopping']), is only
    recorded, so the cleanup is never cut short. Every one fails the verdict."""
    def interrupt(signum, _frame):
        summary['interrupted'] = True
        summary.setdefault('signals', []).append(signal.Signals(signum).name)
        if not state.get('stopping'):
            state['stopping'] = True
            raise KeyboardInterrupt
    for name in STOP_SIGNALS:
        signal.signal(getattr(signal, name), interrupt)


def plan(privacy: bool = True) -> list[dict]:
    """Every step in order. `row` is the test-all.py row the step stands for; `needs` names steps that must pass first."""
    stack = lambda action: ['python3', 'infra/local/stack.py', action]
    steps = [
        {'step': 'db', 'command': stack('db'), 'timeout': 300},
        {'step': 'migrate', 'command': stack('migrate'), 'timeout': 300, 'needs': ['db']},
        {'step': 'api-integration-db', 'row': 'api-integration-db', 'command': ['python3', 'tests/integration/run-backend-local.py'],
         'timeout': 1800, 'needs': ['migrate']},
        {'step': 'security-db', 'row': 'security-db', 'command': ['python3', 'tests/security/run-local.py'], 'timeout': 1800, 'needs': ['migrate']},
        {'step': 'reviewer-db', 'row': 'reviewer-db', 'command': ['python3', 'tests/reviewer/run-local.py'], 'timeout': 1800, 'needs': ['migrate']},
    ]
    if privacy:
        steps += [
            {'step': 'build', 'command': stack('build'), 'timeout': 1200},
            {'step': 'start', 'command': stack('start'), 'timeout': 600, 'needs': ['build']},
            {'step': 'browser-privacy', 'row': 'browser-privacy', 'command': ['node', 'tests/browser/privacy.mjs'], 'timeout': 900,
             'needs': ['start'], 'privacy': True},
        ]
    return steps + [{'step': 'stop', 'command': stack('stop'), 'timeout': 300, 'always': True}]


def choose_ports(source=None, attempts: int = 20) -> dict[str, int]:
    """Four distinct free loopback ports, none of them a live stack port."""
    def system(n):
        sockets = [socket.socket() for _ in range(n)]
        try:
            for s in sockets:
                s.bind(('127.0.0.1', 0))
            return [s.getsockname()[1] for s in sockets]
        finally:
            for s in sockets:
                s.close()
    source = source or system
    for _ in range(attempts):
        found = source(4)
        if len(set(found)) == 4 and not set(found) & set(LIVE_PORTS.values()) and all(1024 <= p <= 65535 for p in found):
            return dict(zip(['DB', 'API', 'WEB', 'STAFF'], found))
    raise SystemExit('Could not find four free ports apart from the live stack ports.')


def clean_env(base: dict, ports: dict[str, int], *, platform: bool = False) -> dict:
    """The environment every step gets: nothing that could point at the live stack, the copy's ports, a locale for PostgreSQL."""
    if set(ports.values()) & set(LIVE_PORTS.values()):
        raise SystemExit('Refusing a live stack port for the disposable stack.')
    # Start with local tool paths and switches, never the parent service
    # namespace, credential settings, provider modes, media root or tenant.
    env = {k: v for k, v in base.items() if not REMOVED_ENV.match(k)
           and (not k.startswith(('DJL_', 'NEXT_PUBLIC_DJL_')) or k in ('DJL_CHROME','DJL_FLUTTER'))}
    env.update(DJL_ENVIRONMENT='local', DJL_TRAVEL_MODE='mock', DJL_PAYMENT_MODE='mock')
    if platform:
        env.update(DJL_PLATFORM_ENABLED='1', DJL_DISCOVERY_ENABLED='1')
    env.update({'PYTHONDONTWRITEBYTECODE': '1', 'NEXT_TELEMETRY_DISABLED': '1', 'DJL_LOCAL_WEB_MODE': 'built',
                **{f'DJL_LOCAL_{name}_PORT': str(port) for name, port in ports.items()}})
    # PostgreSQL on macOS will not start from a shell with no locale (see stack.py pg_env and clean-check.py).
    if not env.get('LC_ALL'):
        env['LC_ALL'] = env.get('LANG') or 'en_US.UTF-8'
    return env


def assert_isolated(settings: dict, ports: dict[str, int], copy: Path) -> None:
    """The copy's stack settings must point at the copy's own database and API, never at the live stack."""
    db = urlsplit(settings.get('DATABASE_URL', ''))
    api = urlsplit(settings.get('API_ORIGIN', ''))
    problems = []
    if db.hostname != '127.0.0.1' or db.port != ports['DB'] or db.port == LIVE_PORTS['DB']:
        problems.append(f'DATABASE_URL port {db.port}, expected {ports["DB"]}')
    if api.scheme != 'http' or api.hostname != '127.0.0.1' or api.port != ports['API'] or api.port == LIVE_PORTS['API']:
        problems.append(f'API_ORIGIN port {api.port}, expected {ports["API"]}')
    if (settings.get('DJL_LOCAL_MODE') != 'synthetic' or settings.get('DJL_ENVIRONMENT','local') != 'local'
        or any(settings.get('DJL_' + mode + '_MODE', 'mock') != 'mock' for mode in ['TRAVEL','PAYMENT'])):
        problems.append('stack is not synthetic')
    if Path(settings.get('DJL_DB_SUITES_STATE', '')).resolve() != (copy / 'artifacts/local').resolve():
        problems.append('stack state is not the copy\'s artifacts/local')
    if problems:
        raise SystemExit('Refusing to run against a non-disposable stack: ' + '; '.join(problems))


# The copy's stack settings, computed in a child process so its port variables are the ones stack.py reads. Synthetic
# credentials stay in memory and in the child environments; they are never printed or logged.
STACK_ENV = ("import json,runpy,sys;m=runpy.run_path('infra/local/stack.py');m['setup']();e=m['env']();"
             "e['DJL_DB_SUITES_STATE']=str(m['state']);sys.stdout.write(json.dumps(e))")


def stack_settings(copy: Path, env: dict) -> dict:
    return json.loads(subprocess.check_output([sys.executable, '-c', STACK_ENV], cwd=copy, env=env, text=True, timeout=60))


def counts(text: str) -> dict:
    """node --test totals in a log (summed over every run in it), and the last PASS/FAIL summary line."""
    total = {key: sum(int(n) for n in re.findall(rf'^ℹ {key} (\d+)$', text, re.M)) for key in ('tests', 'pass', 'fail', 'skipped')}
    runs = len(re.findall(r'^ℹ tests \d+$', text, re.M))
    lines = [line.strip() for line in text.splitlines() if re.match(r'^\s*(PASS|FAIL)\b', line)]
    result = {**({'nodeTestRuns': runs, **total} if runs else {})}
    if lines:
        result['last'] = lines[-1][:200]
    if 'ISOLATED_RESTORE_VERIFIED' in text:
        result['restore'] = 'ISOLATED_RESTORE_VERIFIED'
    return result


def copy_secrets(copy: Path) -> list[str]:
    folder = copy / 'artifacts/local'
    found = []
    if folder.is_dir():
        for path in folder.iterdir():
            if path.is_file() and not path.is_symlink() and path.stat().st_size <= 256:
                value = path.read_text(errors='ignore').strip()
                if re.fullmatch(r'[0-9a-f]{32,128}', value):
                    found.append(value)
    return found


def redact(text: str, secrets: list[str]) -> str:
    for secret in secrets:
        text = text.replace(secret, '[redacted]')
    return text


def verdict(summary: dict) -> bool:
    """The run passed only when every step passed, the live stack is unchanged, nothing still listens on the disposable
    ports, and nothing interrupted, refused or broke the run."""
    return (bool(summary.get('results')) and all(r['result'] == 'pass' for r in summary['results'])
            and summary.get('liveUnchanged') is True and not summary.get('stillListening')
            and not any(summary.get(key) for key in ('interrupted', 'refused', 'error')))


def evidence_dir(base: Path, stamp: str) -> Path:
    base.mkdir(parents=True, exist_ok=True, mode=0o700)
    for attempt in range(1, 100):
        folder = base / (f'db-suites-{stamp}' if attempt == 1 else f'db-suites-{stamp}-{attempt}')
        try:
            folder.mkdir(mode=0o700)
            return folder
        except FileExistsError:
            continue
    raise SystemExit(f'Too many db-suites runs started at {stamp}')


def clone_tree(source: Path, dest: Path) -> None:
    """Copy a folder as real files, cheaply: a copy-on-write clone where the file system has one. Links inside stay links."""
    command = ['cp', '-cR'] if sys.platform == 'darwin' else ['cp', '-a', '--reflink=auto']
    subprocess.run([*command, str(source), str(dest)], check=True, timeout=900)


def copy_checkout(source: Path, dest: Path) -> None:
    shutil.copytree(source, dest, ignore=ignore)
    for folder in CLONED_MODULES:
        if (source / folder / 'node_modules').is_dir():
            clone_tree(source / folder / 'node_modules', dest / folder / 'node_modules')
    for folder in LINKED_MODULES:
        if (source / folder / 'node_modules').is_dir():
            (dest / folder / 'node_modules').symlink_to(source / folder / 'node_modules')


def workdir() -> Path:
    """A fresh temporary folder by its real path (macOS reaches its temporary folder through the /var -> /private/var
    link), so every path computed inside the copy is the one the file system uses."""
    return Path(tempfile.mkdtemp(prefix='djl-db-suites-')).resolve()


def live_state() -> dict:
    state = {}
    for name, port in LIVE_PORTS.items():
        with socket.socket() as s:
            s.settimeout(1)
            state[name] = 'listening' if s.connect_ex(('127.0.0.1', port)) == 0 else 'stopped'
    for app in ('web', 'staff'):
        path = ROOT / 'apps' / app / '.next/BUILD_ID'
        state[f'{app}BuildId'] = path.read_text().strip() if path.is_file() else None
    return state


def build_id(folder: Path, env: dict) -> str:
    try:
        return subprocess.check_output(['python3', 'infra/local/build-id.py'], cwd=folder, env=env, text=True, timeout=120).strip()
    except Exception:  # noqa: BLE001
        return 'unknown'


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--list', action='store_true', help='print the plan and run nothing')
    parser.add_argument('--no-privacy', action='store_true', help='skip build, start and browser-privacy')
    parser.add_argument('--platform', action='store_true', help='enable the internal discovery and account features on the copy')
    parser.add_argument('--keep-copy', action='store_true', help='keep the disposable copy (its path is in summary.json)')
    args = parser.parse_args(argv)
    steps = plan(privacy=not args.no_privacy)
    if args.list:
        for item in steps:
            print(f'{item["step"]:20} {(item.get("row") or "-"):20} {" ".join(item["command"])}')
        return 0

    stamp = datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')
    out = evidence_dir(ROOT / 'artifacts/local/evidence', stamp)
    logs = out / 'logs'
    logs.mkdir()
    ports = choose_ports()
    env = clean_env(os.environ, ports, platform=args.platform)
    live_before = live_state()
    work = workdir()
    copy = work / 'source'
    results: list[dict] = []
    summary = {'runId': out.name, 'startedUTC': stamp, 'ports': ports, 'copy': str(copy), 'evidence': str(out.relative_to(ROOT)),
               'build': build_id(ROOT, env), 'platformEnabled': args.platform, 'results': results, 'liveBefore': live_before}
    print(f'DB-SUITES {out.name}: disposable copy on ports {ports}; evidence {out.relative_to(ROOT)}', flush=True)

    def record(item: dict, result: str, code: int | None, seconds: float, log: Path | None, detail: dict | None = None, reason: str = ''):
        row = {'step': item['step'], 'row': item.get('row'), 'command': ' '.join(item['command']), 'result': result, 'exit': code,
               'seconds': round(seconds, 1), 'log': str(log.relative_to(ROOT)) if log else None, **({'counts': detail} if detail else {}),
               **({'reason': reason} if reason else {})}
        results.append(row)
        extra = f' {json.dumps(detail)}' if detail else ''
        print(f'{result.upper():4} {item["step"]} ({row["seconds"]}s){" exit " + str(code) if code is not None else ""}'
              f'{" - " + reason if reason else ""}{extra}', flush=True)

    def run(item: dict, extra_env: dict | None = None) -> bool:
        log = logs / f'{item["step"]}.log'
        started = time.monotonic()
        code = None
        try:
            with log.open('w') as handle:
                handle.write('$ ' + ' '.join(item['command']) + '\n')
                handle.flush()
                try:
                    code = subprocess.run(item['command'], cwd=copy, env={**env, **(extra_env or {})}, stdout=handle,
                                          stderr=subprocess.STDOUT, timeout=item['timeout']).returncode
                except subprocess.TimeoutExpired:
                    code = 124
                    handle.write(f'timed out after {item["timeout"]}s\n')
        finally:
            # Also when the step was interrupted (code None): its log is scrubbed and the step reported as failed.
            text = redact(log.read_text(errors='replace'), copy_secrets(copy))
            log.write_text(text)
            record(item, 'pass' if code == 0 else 'fail', code, time.monotonic() - started, log, counts(text) or None,
                   reason='' if code is not None else 'interrupted')
        return code == 0

    passed: set[str] = set()
    stopping: dict = {}
    try:
        stop_on_signals(summary, stopping)
        started = time.monotonic()
        copy_checkout(ROOT, copy)
        summary['copyBuild'] = build_id(copy, env)
        record({'step': 'copy', 'command': ['copy', 'checkout', 'to', str(copy)]}, 'pass', 0, time.monotonic() - started, None)
        # Before the first step: the copy's stack settings point at the copy's own database, API and state folder.
        assert_isolated(stack_settings(copy, env), ports, copy)
        summary['isolation'] = 'checked: DATABASE_URL and API_ORIGIN on the disposable ports, state in the copy'
        for item in steps:
            if item.get('always'):
                continue
            missing = [need for need in item.get('needs', []) if need not in passed]
            if missing:
                record(item, 'skip', None, 0, None, reason=f'needs {", ".join(missing)}')
                continue
            extra = None
            if item.get('privacy'):
                # privacy.mjs runs with the copy's full stack environment (checked again), isolated and unpublished.
                settings = stack_settings(copy, env)
                assert_isolated(settings, ports, copy)
                extra = {k: v for k, v in settings.items() if not k.startswith('DJL_DB_SUITES_') and k != 'DJL_QA_PUBLISH'}
                extra.update(DJL_PRIVACY_ISOLATED='1', DJL_QA_OUTPUT=str(out / 'privacy'), DJL_QA_RUN=out.name)
            if run(item, extra):
                passed.add(item['step'])
    except KeyboardInterrupt:
        summary['interrupted'] = True
    except SystemExit as error:          # an isolation refusal: nothing else runs, the copy is still stopped
        summary['refused'] = str(error)
        print(f'REFUSED {error}', flush=True)
    except Exception as error:           # noqa: BLE001 - a broken step fails the run, which still stops the copy and reports
        summary['error'] = f'{type(error).__name__}: {redact(str(error), copy_secrets(copy))[:300]}'
        print(f'ERROR {summary["error"]}', flush=True)
    finally:
        stopping['stopping'] = True      # a signal from here on is recorded, never allowed to cut the cleanup short
        if copy.is_dir():
            for item in steps:
                if item.get('always'):
                    run(item)
            # Nothing may still listen on the disposable ports once the copy is stopped.
            leftover = []
            for name, port in ports.items():
                with socket.socket() as s:
                    s.settimeout(1)
                    if s.connect_ex(('127.0.0.1', port)) == 0:
                        leftover.append(f'{name} {port}')
            summary['stillListening'] = leftover
        summary['liveAfter'] = live_state()
        summary['liveUnchanged'] = summary['liveAfter'] == live_before
        if not args.keep_copy:
            shutil.rmtree(work, ignore_errors=True)
            summary['copyRemoved'] = True
        summary['finishedUTC'] = datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')
        failed = [r['step'] for r in results if r['result'] != 'pass']
        summary['failed'] = failed
        summary['passed'] = verdict(summary)
        (out / 'summary.json').write_text(json.dumps(summary, indent=2) + '\n')
        print(f'SUMMARY {out.relative_to(ROOT)}/summary.json: {"PASS" if summary["passed"] else "FAIL"}'
              f'{"; failed or skipped: " + ", ".join(failed) if failed else ""}'
              f'{"" if summary["liveUnchanged"] else "; the live stack changed during the run"}'
              f'{"; still listening: " + ", ".join(summary["stillListening"]) if summary.get("stillListening") else ""}', flush=True)
    return 0 if summary['passed'] else 1


if __name__ == '__main__':
    sys.exit(main())

#!/usr/bin/env python3
"""Run every test suite that can run in this checkout and print one table of results.

Default suites need no running services: design tokens, tracker, contract drift, QA platform
units, API unit tests (also with PostgreSQL unreachable) and contract tests, security units, web and
staff vitest and typecheck, Flutter tests (in a temporary copy) with the mobile release-configuration
check, and the secret boundary scan.
  --browser   adds browser suites against the RUNNING local stack (web 3000, staff 3001, API 4300)
  --staff     adds staff journeys on the running stack with fresh qa_<run>_* aliases (implies --browser)
  --cars      runs the car rental journeys on the running stack on their own (with CARS_ENABLED_BY_DEFAULT
              they also ride with --browser (web journey) and --staff (staff records))
  --only a,b  runs only the named suites;  --list prints the plan
  --strict    also fails on a skip for a missing tool or precondition, on a suite with no tests (missing
              script or folder), and on any suite named with --only that did not run
Suites that need a disposable stack are listed as skipped, and each reason names the command that runs them:
infra/local/db-suites.py (the database suites and browser-privacy on a disposable copy with its own PostgreSQL) or
infra/local/clean-check.py (the clean-check staff and flight journeys). The runner-self-test row runs --self-test.
The table reports each suite's duration; summary.json adds the total and the slowest suites.

Output: artifacts/local/test-runs/<UTC>/ (summary.json, one log per suite, browser screenshots).
Never writes docs/qa: browser output is redirected, DJL_QA_PUBLISH is removed, and a hash of
docs/qa taken before and after the run fails the run if anything there changed.
Never starts, stops, migrates, seeds or resets the stack.
"""
from __future__ import annotations

import argparse, datetime, hashlib, json, os, re, runpy, shutil, subprocess, sys, tempfile, time
import urllib.error, urllib.request
from urllib.parse import urlsplit
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable

ROOT = Path(__file__).resolve().parents[2]
SKIP_KINDS = {
    'not-selected': 'not selected for this run',
    'tool-missing': 'required tool is not on PATH',
    'missing-precondition': 'a precondition is not met',
    'no-tests': 'no tests exist yet',
    'needs-disposable-stack': 'requires the disposable clean-check stack',
    'manual': 'interactive or one-off rehearsal',
    'not-enabled': 'feature not enabled for testing yet',
}
# Car rentals (docs/integrations/car-rentals-spec.md, contract v1.2) ship on the running stack: GET /v1/cars, web
# /cars and staff car facts. Enabled, the web journey runs with --browser and the staff records with
# --staff (each suite's `needs`); --cars runs both on their own. Set False to park the group again.
CARS_ENABLED_BY_DEFAULT = True
CARS_REASON = ('car journeys are not enabled yet; the PM enables them with --cars once GET /v1/cars, '
               'web /cars and staff car facts ship on the running stack')
# Under --strict these skips fail the run: a selected suite that could not run, or whose tests are missing.
STRICT_SKIPS = {'tool-missing', 'missing-precondition', 'no-tests'}
# The commands that run the needs-disposable-stack rows (PM decision 51a); every such skip reason names one.
DB_SUITES = 'python3 infra/local/db-suites.py'
CLEAN_CHECK = 'python3 infra/local/clean-check.py'


@dataclass
class Suite:
    name: str
    command: list[str]
    tier: str = 'default'            # default | browser | staff | cars | disposable | manual
    cwd: str = '.'
    timeout: int = 900
    stack_env: bool = False          # run with the local stack environment from stack.py
    precondition: Callable[[], tuple[str, str] | None] | None = None
    runner: Callable[['Suite', dict, Path], tuple[int, str]] | None = None
    stack_check: Callable[[dict], tuple[str, str] | None] | None = None  # extra check after the stack preflight
    reason: str = ''                 # fixed skip reason for disposable/manual suites
    note: str = ''
    needs: str = ''                  # cars tier: the flag group it rides with when enabled (browser | staff)


@dataclass
class Result:
    suite: str
    command: str
    result: str                      # pass | fail | skip
    reason: str = ''
    kind: str = ''
    seconds: float = 0.0
    log: str = ''
    detail: dict = field(default_factory=dict)


def tool(name: str):
    return lambda: None if shutil.which(name) else ('tool-missing', f'{name} not on PATH')


def exists(path: str, why: str):
    return lambda: None if (ROOT / path).exists() else ('missing-precondition', why)


def test_file(path: str, why: str):
    """A suite whose test file is not written yet is skipped as no-tests (never a failure)."""
    return lambda: None if (ROOT / path).is_file() else ('no-tests', why)


def has_tests(pattern: str, base: str = '.'):
    def check():
        return None if any((ROOT / base).glob(pattern)) else ('no-tests', f'no files match {base}/{pattern}')
    return check


def all_of(*checks):
    def check():
        for item in checks:
            failed = item()
            if failed:
                return failed
        return None
    return check


def mobile_coverage_minimum(env: dict | None = None, check_sh: Path | None = None) -> float:
    """The V11-MOB.1 line-coverage gate: MOBILE_COVERAGE_MIN, else apps/mobile/tool/check.sh's default, else 80."""
    value = (env if env is not None else os.environ).get('MOBILE_COVERAGE_MIN')
    if value is None:
        script = check_sh if check_sh is not None else ROOT / 'apps/mobile/tool/check.sh'
        found = re.search(r'MOBILE_COVERAGE_MIN:-([0-9]+(?:\.[0-9]+)?)', script.read_text()) if script.is_file() else None
        value = found.group(1) if found else '80'
    try:
        minimum = float(value)
    except ValueError:
        raise ValueError(f'MOBILE_COVERAGE_MIN must be a number, not {value!r}') from None
    if not 0 <= minimum <= 100:
        raise ValueError(f'MOBILE_COVERAGE_MIN must be between 0 and 100, not {value}')
    return minimum


def mobile_gate(analyze: int, test: int, coverage: float | None, minimum: float, release: int = 0) -> tuple[int, str]:
    """The mobile row's verdict, in the order apps/mobile/tool/check.sh applies them: analyze, the release
    configuration check and its self-test (V11-MOB.3, PM decision 41), test, coverage."""
    if analyze:
        return analyze, 'flutter analyze reported issues (see log)'
    if release:
        return release, 'release configuration check failed (tool/verify_release_config.dart, see log)'
    if test:
        return test, 'flutter test failed (see log)'
    if coverage is None:
        return 1, 'flutter test wrote no lib/ coverage (coverage/lcov.info)'
    if coverage < minimum:
        return 1, f'lib line coverage {coverage:.1f}% is below the {minimum:g}% gate'
    return 0, f'analyze clean; release config check passed; lib line coverage {coverage:.1f}% (gate {minimum:g}%)'


# Build outputs and caches left out of the temporary copy of apps/mobile/android and apps/mobile/ios.
NATIVE_COPY_IGNORE = ('build', '.gradle', '.kotlin', '.cxx', 'Pods', '.symlinks', 'ephemeral', 'DerivedData',
                      'xcuserdata', 'local.properties', 'Generated.xcconfig', 'flutter_export_environment.sh')


def flutter_runner(suite: Suite, env: dict, log: Path, source: Path | None = None) -> tuple[int, str]:
    """Run flutter analyze, flutter test --coverage and the coverage gate in a temporary copy (apps/mobile untouched).

    The same gate as apps/mobile/tool/check.sh (V11-MOB.1): analyze must be clean, the static release-configuration
    check and its mutation self-test must pass (V11-MOB.3, PM decision 41: no debug signing fallback, cleartext and the
    ATS local-network exception only in debug builds), every test must pass, and lib/ line coverage (generated
    *.g.dart excluded) must reach MOBILE_COVERAGE_MIN (default 80). The release check reads the real apps/mobile
    android/ and ios/ files (read-only; its self-test mutates its own temporary copies).

    The copy holds lib, test, integration_test, assets, the pubspec and analysis files, and android/ and ios/ (some tests
    read native files such as AndroidManifest.xml, styles.xml, MainActivity.kt and AppDelegate.swift by relative path,
    as they do under check.sh), without build outputs and caches (NATIVE_COPY_IGNORE). Everything is copied, never
    symlinked, so the run cannot write into apps/mobile.
    """
    source = source or ROOT
    minimum = mobile_coverage_minimum(env, source / 'apps/mobile/tool/check.sh')
    with tempfile.TemporaryDirectory(prefix='djl-flutter-') as work:
        mobile = Path(work) / 'apps/mobile'
        mobile.mkdir(parents=True)
        # integration_test/ too: check.sh's `flutter analyze` covers it (the device journeys are not run here).
        for name in ['lib', 'test', 'integration_test', 'assets']:
            if (source / 'apps/mobile' / name).exists():
                shutil.copytree(source / 'apps/mobile' / name, mobile / name)
        for name in ['pubspec.yaml', 'pubspec.lock', 'analysis_options.yaml']:
            if (source / 'apps/mobile' / name).exists():
                shutil.copy2(source / 'apps/mobile' / name, mobile / name)
        # android/ and ios/ too: tests read native files by relative path (decisions 67, 102, 116, 122, 123).
        # symlinks=False copies a link's target, so nothing in the copy points back into apps/mobile.
        for name in ['android', 'ios']:
            if (source / 'apps/mobile' / name).is_dir():
                shutil.copytree(source / 'apps/mobile' / name, mobile / name, symlinks=False,
                                ignore=shutil.ignore_patterns(*NATIVE_COPY_IGNORE, 'key.properties', '*.jks', '*.keystore', '*.p12', '*.mobileprovision'), ignore_dangling_symlinks=True)
        shutil.copytree(source / 'packages/contracts/generated/dart', Path(work) / 'packages/contracts/generated/dart',
                        ignore=shutil.ignore_patterns('.dart_tool', 'build'))
        shutil.copytree(source / 'packages/i18n', Path(work) / 'packages/i18n',
                        ignore=shutil.ignore_patterns('.dart_tool', 'build'))
        with log.open('a') as out:
            def step(*command: str) -> int:
                out.write(f'$ {" ".join(command)}\n')
                out.flush()
                return subprocess.run(list(command), cwd=mobile, env=env, stdout=out, stderr=subprocess.STDOUT,
                                      timeout=suite.timeout).returncode
            pub = step('flutter', 'pub', 'get', '--offline')
            if pub:
                return pub, 'flutter pub get --offline failed (see log)'
            analyze = step('flutter', 'analyze', '--no-pub')
            release = 0
            checker = source / 'apps/mobile/tool/verify_release_config.dart'
            if not analyze:
                if not checker.is_file():
                    out.write(f'missing {checker.relative_to(source)}\n')
                    release = 1
                else:
                    release = (step('dart', str(checker), str(source / 'apps/mobile'))
                               or step('dart', str(checker), str(source / 'apps/mobile'), '--self-test'))
            test = step('flutter', 'test', '--no-pub', '--coverage', '--concurrency=3') if not (analyze or release) else 0
            coverage = lib_line_coverage(mobile / 'coverage/lcov.info') if not (analyze or release or test) else None
            code, detail = mobile_gate(analyze, test, coverage, minimum, release)
            out.write(detail + '\n')
        return code, detail


def lib_line_coverage(path: Path) -> float | None:
    """lib/ line coverage from DA records, generated *.g.dart excluded (the awk rule in apps/mobile/tool/check.sh)."""
    if not path.exists():
        return None
    total = hit = 0
    counted = False
    for line in path.read_text().splitlines():
        if line.startswith('SF:'):
            name = line[3:]
            counted = bool(re.search(r'(^|/)lib/', name)) and not name.endswith('.g.dart')
        elif line.startswith('DA:') and counted:
            parts = line[3:].split(',')
            total += 1
            if len(parts) > 1 and int(parts[1] or 0) > 0:
                hit += 1
    return 100.0 * hit / total if total else None


def suites() -> list[Suite]:
    node_test = ['node', '--test']  # Node expands the quoted globs itself
    web_bin, staff_bin = 'apps/web/node_modules/.bin', 'apps/staff/node_modules/.bin'
    instance = os.environ.get('DJL_INSTANCE', '')
    state = f'artifacts/local/instances/{instance}' if re.fullmatch(r'[A-Za-z0-9-]{1,40}', instance) else 'artifacts/local'
    return [
        # PM decision 51(c): this runner's own unit tests are a strict default row.
        Suite('runner-self-test', ['python3', 'infra/local/test-all.py', '--self-test'], timeout=600,
              note='test-all.py --self-test (also covers db-suites.py and the stack.py helpers it uses)'),
        Suite('design-tokens', ['python3', 'packages/design-tokens/verify.py']),
        Suite('tracker', ['python3', 'infra/local/validate-tracker.py']),
        Suite('handoff-unit', ['python3', '-B', '-m', 'unittest', 'discover', '-s', 'tests/native', '-p', 'test_*.py']),
        Suite('contract-drift', ['python3', 'packages/contracts/generate.py', '--check']),
        Suite('qa-platform-unit', node_test + ['tests/browser/lib/*.test.mjs'],
              precondition=all_of(tool('node'), has_tests('*.test.mjs', 'tests/browser/lib'))),
        Suite('api-unit', ['npm', '--prefix', 'services/api', 'run', 'test:unit'],
              precondition=all_of(tool('npm'), has_tests('**/*.test.mjs', 'tests/unit'))),
        # PM decision 34 (V11-SPINE.3): the same unit suite with DATABASE_URL and PG* at 127.0.0.1:1 and a preloaded
        # guard that fails any test file opening a PostgreSQL connection.
        Suite('api-unit-no-db', ['npm', '--prefix', 'services/api', 'run', 'test:unit:no-db'],
              precondition=all_of(tool('npm'), test_file('services/api/scripts/test-unit-no-db.mjs',
                                                         'services/api/scripts/test-unit-no-db.mjs (npm run test:unit:no-db) is not written yet'),
                                  has_tests('**/*.test.mjs', 'tests/unit')),
              note='V11-SPINE.3: unit suite with PostgreSQL unreachable; any connection attempt fails its test file'),
        Suite('api-contract', ['npm', '--prefix', 'services/api', 'test'],
              precondition=all_of(tool('npm'), exists('services/api/node_modules', 'run npm ci in services/api'))),
        Suite('security-unit', node_test + ['tests/security/unit/**/*.test.mjs', 'tests/security/traveler-factor.test.mjs'],
              precondition=all_of(tool('node'), has_tests('**/*.test.mjs', 'tests/security/unit'))),
        Suite('web-vitest', ['node_modules/.bin/vitest', 'run', '--maxWorkers=3'], cwd='apps/web', precondition=exists(f'{web_bin}/vitest', 'run npm ci in apps/web')),
        Suite('web-typecheck', [f'{web_bin}/tsc', '-p', 'apps/web', '--noEmit', '--incremental', 'false'],
              precondition=exists(f'{web_bin}/tsc', 'run npm ci in apps/web')),
        Suite('staff-vitest', ['node_modules/.bin/vitest', 'run', '--maxWorkers=3'], cwd='apps/staff', precondition=exists(f'{staff_bin}/vitest', 'run npm ci in apps/staff')),
        Suite('staff-typecheck', [f'{staff_bin}/tsc', '-p', 'apps/staff', '--noEmit', '--incremental', 'false'],
              precondition=exists(f'{staff_bin}/tsc', 'run npm ci in apps/staff')),
        Suite('mobile-flutter', ['flutter', 'analyze', '+', 'verify_release_config', '+', 'test', '--coverage', '+', 'coverage gate',
                                 '(temporary copy of apps/mobile)'],
              timeout=3600, precondition=all_of(tool('flutter'), tool('dart')), runner=flutter_runner,
              note='V11-MOB.1: analyze clean, tests pass, lib/ line coverage at least MOBILE_COVERAGE_MIN (check.sh default 80); '
                   'V11-MOB.3: tool/verify_release_config.dart and its --self-test pass'),
        Suite('secret-boundary', ['python3', 'tests/integration/bundle-boundary.py'],
              precondition=all_of(exists('apps/web/.next/static', 'web app has no .next/static output yet'),
                                  exists('apps/staff/.next/static', 'staff app has no .next/static output yet'),
                                  exists(f'{state}/mock-key', 'local synthetic keys not created (stack never started)'))),
        # Browser suites against the running stack.
        Suite('browser-focus-after-filter', ['node', 'tests/browser/focus-after-filter.mjs'], tier='browser', stack_env=True),
        Suite('browser-traveler', ['node', 'tests/browser/traveler.mjs'], tier='browser', stack_env=True),
        Suite('browser-language', ['node', 'tests/browser/traveler-language.mjs'], tier='browser', stack_env=True),
        Suite('browser-navigation', ['node', 'tests/browser/traveler-navigation.mjs'], tier='browser', stack_env=True),
        Suite('browser-itinerary', ['node', 'tests/browser/itinerary-navigation.mjs'], tier='browser', stack_env=True),
        Suite('browser-sign-up', ['node', 'tests/browser/sign-up.mjs'], tier='browser', stack_env=True,
              note='creates one synthetic traveler account per run'),
        Suite('browser-responsive', ['node', 'tests/reviewer/responsive-browser.mjs'], tier='browser', stack_env=True),
        Suite('browser-a11y', ['node', 'tests/browser/a11y.mjs'], tier='browser', stack_env=True, timeout=1800),
        # Wave 2g (PM decisions 18, 19 and 23).
        Suite('browser-cancellation-cards', ['node', 'tests/browser/cancellation-cards.mjs'], tier='browser', stack_env=True, timeout=600,
              precondition=test_file('tests/browser/cancellation-cards.mjs', 'tests/browser/cancellation-cards.mjs is not written yet'),
              note='hotel and flight fee cards shown again from the router cache 1 s before and after the deadline (page clock); flight-direct policy; reads only'),
        Suite('api-purchase-replay', ['node', 'tests/browser/purchase-replay.mjs'], tier='browser', stack_env=True, timeout=300,
              precondition=test_file('tests/browser/purchase-replay.mjs', 'tests/browser/purchase-replay.mjs is not written yet'),
              note='decision 23 over HTTP: a bought key replays or answers 409 before field validation; a new key keeps the 400s; two synthetic travelers, the stay is cancelled'),
        Suite('staff-live', ['node', 'tests/browser/staff-live.mjs'], tier='staff', stack_env=True, timeout=1200),
        # Car rentals: placeholder group, skipped with CARS_REASON until enabled (see CARS_ENABLED_BY_DEFAULT).
        Suite('cars-browser-journey', ['node', 'tests/browser/cars.mjs'], tier='cars', stack_env=True, timeout=1200,
              precondition=test_file('tests/browser/cars.mjs', 'tests/browser/cars.mjs (search, detail, checkout, trip, cancel) is not written yet'),
              stack_check=cars_api_check, needs='browser',
              note='web /cars at 1440 and 390: validation, keyboard search, filters and Clear filters, detail, checkout, trip, free and late cancel, fixtures, cleanup of its own bookings'),
        Suite('cars-staff-records', ['node', 'tests/browser/staff-cars.mjs'], tier='cars', stack_env=True, timeout=1200,
              precondition=test_file('tests/browser/staff-cars.mjs', 'tests/browser/staff-cars.mjs (car facts on case, risk and refund records) is not written yet'),
              stack_check=cars_api_check, needs='staff',
              note='staff risk, case and refund records (refund outage) show Booking type Car rental and car facts, never driver data; wrong roles denied; qa aliases'),
        # Listed so a reader sees what was not run, and why.
        Suite('api-integration-db', ['python3', 'tests/integration/run-backend-local.py'], tier='disposable',
              reason=f'creates and drops its own djl_mock_* databases; run {DB_SUITES} (disposable copy with its own PostgreSQL)'),
        Suite('security-db', ['python3', 'tests/security/run-local.py'], tier='disposable',
              reason=f'creates its own djl_mock_* database; run {DB_SUITES} (disposable copy with its own PostgreSQL)'),
        Suite('reviewer-db', ['python3', 'tests/reviewer/run-local.py'], tier='disposable',
              reason=f'creates its own djl_mock_* database; run {DB_SUITES} (disposable copy with its own PostgreSQL)'),
        Suite('clean-check', ['python3', 'infra/local/clean-check.py'], tier='disposable',
              reason=f'builds and starts a disposable copy of the whole stack and publishes a staff batch to docs/qa; run {CLEAN_CHECK}'),
        Suite('browser-privacy', ['node', 'tests/browser/privacy.mjs'], tier='disposable',
              reason=f'asserts DJL_PRIVACY_ISOLATED=1 and isolated web/DB ports; run {DB_SUITES} (disposable copy and stack)'),
        Suite('browser-flight-and-retry', ['node', 'tests/browser/flight-and-retry.mjs'], tier='disposable',
              reason=f'asserts DJL_CLEAN_UI=1 and a non-55439 database; run {CLEAN_CHECK}'),
        Suite('browser-staff-clean', ['node', 'tests/browser/staff.mjs'], tier='disposable',
              reason=f'enrolls seeded fixture aliases, so only on the clean-check stack (staff-live covers the live stack); run {CLEAN_CHECK}'),
        Suite('browser-loading', ['python3', 'tests/reviewer/run-browser-loading.py'], tier='manual',
              reason='starts its own delayed API and next dev server on free ports'),
        Suite('browser-cross-client', ['node', 'tests/browser/cross-client.mjs', '<book-hotel|check-hotel|check-flight>'], tier='manual',
              reason='multi-step rehearsal paired with native clients; needs an action argument'),
    ]


def cars_api_check(env: dict, status_of: Callable[[str], int] | None = None) -> tuple[str, str] | None:
    """The running API must expose GET /v1/cars before car journeys can run against it.

    A validation error (400) or a page (200) both prove the route exists; 404 means the API runs a
    build without car rentals.
    """
    api = env.get('API_ORIGIN', 'http://127.0.0.1:4300')
    if status_of is None:
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))

        def status_of(url: str) -> int:
            try:
                with opener.open(url, timeout=30) as response:
                    return response.status
            except urllib.error.HTTPError as error:
                return error.code
            except Exception:  # noqa: BLE001
                return 0
    code = status_of(api + '/v1/cars')
    if code in (200, 400, 401, 422):
        return None
    if code == 404:
        return ('missing-precondition', f'{api} has no GET /v1/cars yet; the running API predates car rentals')
    return ('missing-precondition', f'{api}/v1/cars answered HTTP {code or "no response"}')


def cars_enabled(args) -> bool:
    return CARS_ENABLED_BY_DEFAULT or bool(getattr(args, 'cars', False))


def selected(suite: Suite, args) -> tuple[str, str] | None:
    """Return (kind, reason) when the suite is not part of this run.

    Disposable and manual suites are listed for the reader and never run here, not even with --only:
    they either need the disposable clean-check stack (and would touch seeded fixtures on the live
    one), start their own servers, or need arguments this runner cannot supply.
    """
    if suite.tier == 'disposable':
        return ('needs-disposable-stack', suite.reason)
    if suite.tier == 'manual':
        return ('manual', suite.reason)
    if suite.tier == 'cars' and not cars_enabled(args):
        return ('not-enabled', CARS_REASON)
    if args.only:
        return None if suite.name in args.only else ('not-selected', 'not in --only')
    if suite.tier == 'cars':
        if getattr(args, 'cars', False) or (suite.needs == 'browser' and (args.browser or args.staff)) or (suite.needs == 'staff' and args.staff):
            return None
        return ('not-selected', f'pass --{suite.needs} or --cars to run car journeys against the running stack')
    if suite.tier == 'browser' and not (args.browser or args.staff):
        return ('not-selected', 'pass --browser to run against the running stack')
    if suite.tier == 'staff' and not args.staff:
        return ('not-selected', 'pass --staff to run staff journeys with qa aliases')
    return None


def next_assets(html: str, limit: int = 12) -> list[str]:
    """Same-origin Next.js static asset paths a page loads (scripts and styles), in page order."""
    seen: list[str] = []
    for path in re.findall(r'''["'](/_next/static/[A-Za-z0-9_./@~-]+\.(?:js|css))["']''', html):
        if path not in seen:
            seen.append(path)
    return seen[:limit]


def asset_failure(origin: str, html: str, status_of: Callable[[str], int]) -> str | None:
    """Describe the first failing static asset, so a dev server serving a replaced .next folder is named as the cause."""
    broken = [(path, code) for path in next_assets(html) if (code := status_of(origin + path)) != 200]
    if not broken:
        return None
    return (f'{origin} serves HTML but {len(broken)} /_next asset(s) fail (first: HTTP {broken[0][1]}); '
            'the dev server needs a restart (stack.py restart-web); tests did not change it')


def preflight_stack(env: dict) -> tuple[str, str] | None:
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))

    def status_of(url: str) -> int:
        try:
            with opener.open(url, timeout=60) as response:
                return response.status
        except urllib.error.HTTPError as error:
            return error.code
        except Exception:  # noqa: BLE001
            return 0

    api = env.get('API_ORIGIN', 'http://127.0.0.1:4300')
    web = 'http://127.0.0.1:' + env.get('DJL_LOCAL_WEB_PORT', '3000')
    staff = env.get('DJL_STAFF_ORIGIN', 'http://localhost:3001')
    checks = [(api + '/health', None), (web + '/', web), (staff + '/staff', staff)]
    for url, app_origin in checks:
        try:
            with opener.open(url, timeout=60) as response:
                body = response.read()
                if response.status != 200:
                    return ('missing-precondition', f'{url} returned {response.status}')
                if app_origin is None and json.loads(body).get('mode') != 'synthetic':
                    return ('missing-precondition', 'API is not in synthetic mode')
        except Exception as error:  # noqa: BLE001 - any failure means the stack is not usable
            return ('missing-precondition', f'stack not reachable at {url} ({type(error).__name__}); start it with stack.py start')
        if app_origin is not None:
            failure = asset_failure(app_origin, body.decode('utf-8', 'replace'), status_of)
            if failure:
                return ('missing-precondition', failure)
    return None


def tree_hash(folder: Path) -> dict[str, str]:
    hashes = {}
    if folder.exists():
        for path in sorted(folder.rglob('*')):
            if path.is_file() and not path.is_symlink():
                hashes[path.relative_to(folder).as_posix()] = hashlib.sha256(path.read_bytes()).hexdigest()
    return hashes


def tree_changes(before: dict[str, str], after: dict[str, str]) -> list[str]:
    return sorted({k for k in before.keys() | after.keys() if before.get(k) != after.get(k)})


def base_env(run_dir: Path, stamp: str) -> dict:
    env = {k: v for k, v in os.environ.items() if k != 'DJL_QA_PUBLISH'}
    env.update(PYTHONDONTWRITEBYTECODE='1', DJL_QA_RUN=stamp, DJL_QA_OUTPUT=str(run_dir / 'browser'), NEXT_TELEMETRY_DISABLED='1')
    return env


def stack_env(env: dict) -> dict:
    # Read-only use of stack.py: env() derives the local synthetic settings; it never starts services.
    stack = runpy.run_path(str(ROOT / 'infra/local/stack.py'))
    merged = {**stack['env'](), **{k: env[k] for k in ('PYTHONDONTWRITEBYTECODE', 'DJL_QA_RUN', 'DJL_QA_OUTPUT', 'NEXT_TELEMETRY_DISABLED')}}
    merged.pop('DJL_QA_PUBLISH', None)
    return merged


def strict_failures(results: list[Result], args) -> list[Result]:
    """Rows that fail a --strict run: a skip of a strict kind, or any suite named with --only that did not run."""
    if not getattr(args, 'strict', False):
        return []
    named = set(getattr(args, 'only', None) or [])
    return [r for r in results if r.result == 'skip' and (r.kind in STRICT_SKIPS or r.suite in named)]


def unrun_state(suite: Suite, skip: tuple[str, str]) -> str:
    """A selected suite that needs the running stack fails when that stack is unusable; others are skipped."""
    return 'fail' if suite.stack_env and skip[0] == 'missing-precondition' else 'skip'


def run_suite(suite: Suite, env: dict, log: Path) -> tuple[int, str]:
    if suite.runner:
        return suite.runner(suite, env, log)
    with log.open('w') as out:
        completed = subprocess.run(suite.command, cwd=ROOT / suite.cwd, env=env, stdout=out, stderr=subprocess.STDOUT,
                                   timeout=suite.timeout)
    return completed.returncode, summarize_log(log.read_text(errors='replace'))


def summarize_log(text: str) -> str:
    counts = re.findall(r'^(?:ℹ |# )(tests|pass|fail|skipped) (\d+)$', text, re.M)
    if counts:
        latest = dict(counts[-4:])
        return ', '.join(f'{k} {latest[k]}' for k in ('tests', 'pass', 'fail') if k in latest)
    vitest = re.findall(r'Tests\s+(.+?)\s*$', text, re.M)
    if vitest:
        return 'vitest: ' + re.sub(r'\x1b\[[0-9;]*m', '', vitest[-1]).strip()
    ran = re.findall(r'^Ran (\d+) tests? in [0-9.]+s$', text, re.M)
    if ran:
        verdict = re.findall(r'^(OK(?: \([^)]*\))?|FAILED \([^)]*\))$', text, re.M)
        return f'unittest: {ran[-1]} tests, {verdict[-1] if verdict else "no verdict"}'
    lines = [re.sub(r'\x1b\[[0-9;]*m', '', line).strip() for line in text.splitlines()]
    for clean in reversed(lines):
        if (re.match(r'^[A-Za-z]*(Error|Exception)\b.*:', clean) or re.match(r'^[a-z]+\.[A-Za-z]+: ', clean)
                or clean.startswith(('PASS', 'FAIL', 'Valid tracker'))):
            return clean[:160]
    return ''


def duration(seconds: float, ran: bool = True) -> str:
    if not ran:
        return '-'
    if seconds < 60:
        return f'{seconds:.1f}s'
    minutes, rest = divmod(round(seconds), 60)
    return f'{minutes}m{rest:02d}s'


def table(results: list[Result]) -> str:
    rows = [('suite', 'command', 'result', 'time', 'reason / detail')]
    for r in results:
        command = r.command if len(r.command) <= 60 else r.command[:57] + '...'
        rows.append((r.suite, command, r.result.upper() if r.result != 'pass' else 'pass',
                     duration(r.seconds, bool(r.log)), r.reason.strip()))
    widths = [max(len(row[i]) for row in rows) for i in range(4)]
    lines = []
    for index, row in enumerate(rows):
        cells = [row[i].rjust(widths[i]) if i == 3 else row[i].ljust(widths[i]) for i in range(4)]
        lines.append('  '.join(cells) + '  ' + row[4])
        if index == 0:
            lines.append('  '.join('-' * w for w in widths) + '  ' + '-' * 16)
    return '\n'.join(lines)


def durations(results: list[Result], wall_seconds: float, top: int = 5) -> dict:
    """Per-suite durations for summary.json: total of the suites that ran, wall time, slowest first."""
    ran = [r for r in results if r.log]
    slowest = sorted(ran, key=lambda r: r.seconds, reverse=True)[:top]
    return {'suitesSeconds': round(sum(r.seconds for r in ran), 1), 'wallSeconds': round(wall_seconds, 1),
            'perSuite': {r.suite: round(r.seconds, 1) for r in ran},
            'slowest': [{'suite': r.suite, 'seconds': round(r.seconds, 1)} for r in slowest]}


def new_run_dir(base: Path, stamp: str) -> Path:
    """A fresh output folder for this run; a second run in the same second gets <stamp>-2, -3, ..."""
    base.mkdir(parents=True, exist_ok=True, mode=0o700)
    for attempt in range(1, 100):
        folder = base / (stamp if attempt == 1 else f'{stamp}-{attempt}')
        try:
            folder.mkdir(mode=0o700)
            return folder
        except FileExistsError:
            continue
    raise SystemExit(f'Too many test runs started at {stamp}')


def build_id() -> str:
    try:
        return subprocess.check_output(['python3', 'infra/local/build-id.py'], cwd=ROOT, text=True,
                                       env={**os.environ, 'PYTHONDONTWRITEBYTECODE': '1'}, timeout=120).strip()
    except Exception:  # noqa: BLE001
        return 'unknown'


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--browser', action='store_true', help='also run browser suites against the running stack')
    parser.add_argument('--staff', action='store_true', help='also run staff-live with fresh qa aliases (implies --browser)')
    parser.add_argument('--cars', action='store_true', help='run the car rental journeys (web and staff) against the running stack')
    parser.add_argument('--only', type=lambda s: [x.strip() for x in s.split(',') if x.strip()], help='comma-separated suite names')
    parser.add_argument('--list', action='store_true', help='print the plan without running anything')
    parser.add_argument('--strict', action='store_true', help='also fail when a selected suite is skipped for a missing tool, a '
                        'precondition or missing tests, or when a suite named with --only does not run')
    parser.add_argument('--self-test', action='store_true', help='run this runner\'s own unit tests')
    args = parser.parse_args(argv)
    if args.self_test:
        return self_test()
    plan = suites()
    known = {s.name for s in plan}
    if args.only and set(args.only) - known:
        parser.error('unknown suite(s): ' + ', '.join(sorted(set(args.only) - known)))
    if args.staff:
        # a11y also scans signed-in staff pages with its own short-lived qa run.
        for suite in plan:
            if suite.name == 'browser-a11y':
                suite.command = suite.command + ['--staff']
    if args.list:
        for suite in plan:
            skip = selected(suite, args)
            state = 'run' if not skip else 'skip: ' + skip[1]
            print(f'{suite.name:28} {suite.tier:10} {" ".join(suite.command)}\n{"":28} {state}')
        return 0

    run_started = time.monotonic()
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')
    run_dir = new_run_dir(ROOT / 'artifacts/local/test-runs', stamp)
    env = base_env(run_dir, stamp)
    docs_before = tree_hash(ROOT / 'docs/qa')
    results: list[Result] = []
    stack_ready: tuple[str, str] | None | str = 'unchecked'
    for suite in plan:
        command = ' '.join(suite.command)
        skip = selected(suite, args) or (suite.precondition() if suite.precondition else None)
        suite_env = env
        if not skip and suite.stack_env:
            try:
                suite_env = stack_env(env)
            except (SystemExit, Exception) as error:  # noqa: BLE001
                skip = ('missing-precondition', f'stack environment unavailable: {error}')
            if not skip:
                if stack_ready == 'unchecked':
                    stack_ready = preflight_stack(suite_env)
                skip = stack_ready
            if not skip and suite.stack_check:
                skip = suite.stack_check(suite_env)
        if skip:
            state = unrun_state(suite, skip)
            results.append(Result(suite.name, command, state, skip[1], skip[0]))
            print(f'{state.upper()} {suite.name}: {skip[1]}', flush=True)
            continue
        log = run_dir / f'{suite.name}.log'
        print(f'RUN  {suite.name} ...', flush=True)
        started = time.monotonic()
        try:
            code, detail = run_suite(suite, suite_env, log)
        except subprocess.TimeoutExpired:
            code, detail = 124, f'timed out after {suite.timeout}s'
        except Exception as error:  # noqa: BLE001 - one broken runner fails its row, never the whole run
            code, detail = 2, f'runner error: {type(error).__name__}: {str(error)[:200]}'
            with log.open('a') as out:
                out.write(detail + '\n')
        seconds = time.monotonic() - started
        result = Result(suite.name, command, 'pass' if code == 0 else 'fail', detail or f'exit {code}', '', seconds,
                        str(log.relative_to(ROOT)))
        results.append(result)
        print(f'{"PASS" if code == 0 else "FAIL"} {suite.name} ({seconds:.0f}s) {detail}', flush=True)

    changed = tree_changes(docs_before, tree_hash(ROOT / 'docs/qa'))
    results.append(Result('docs-qa-unchanged', 'sha256 of docs/qa before and after', 'fail' if changed else 'pass',
                          f'{len(changed)} evidence file(s) changed during the run' if changed else f'{len(docs_before)} files unchanged',
                          detail={'changed': changed[:50]}))
    timing = durations(results, time.monotonic() - run_started)
    strict = strict_failures(results, args)
    summary = {'build': build_id(), 'startedUTC': stamp, 'platform': sys.platform, 'outputs': str(run_dir.relative_to(ROOT)),
               'browser': bool(args.browser or args.staff), 'staff': bool(args.staff), 'cars': cars_enabled(args),
               'durations': timing, 'strict': bool(args.strict), 'strictFailures': [r.suite for r in strict],
               'results': [r.__dict__ for r in results]}
    (run_dir / 'summary.json').write_text(json.dumps(summary, indent=2) + '\n')
    print('\n' + table(results))
    failed = [r for r in results if r.result == 'fail']
    print(f'\nTime: {duration(timing["suitesSeconds"])} in suites, {duration(timing["wallSeconds"])} wall. Slowest: '
          + (', '.join(f'{row["suite"]} {duration(row["seconds"])}' for row in timing['slowest']) or 'none'))
    print(f'{len(results) - len(failed)} of {len(results)} rows not failing; {len(failed)} failed'
          + (f'; {len(strict)} strict skip(s)' if strict else '') + f'. Logs: {run_dir.relative_to(ROOT)}')
    for row in strict:
        print(f'STRICT {row.suite}: did not run ({row.kind}: {row.reason})')
    return 1 if failed or strict else 0


def load_db_suites():
    """infra/local/db-suites.py as a module (its file name has a dash), for the self-test."""
    import importlib.util
    spec = importlib.util.spec_from_file_location('djl_db_suites_under_test', ROOT / 'infra/local/db-suites.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def self_test() -> int:
    import unittest

    class RunnerTests(unittest.TestCase):
        def args(self, **kw):
            base = dict(only=None, browser=False, staff=False, cars=False)
            base.update(kw)
            return argparse.Namespace(**base)

        def test_default_selection(self):
            plan = {s.name: s for s in suites()}
            self.assertIsNone(selected(plan['api-unit'], self.args()))
            self.assertEqual(selected(plan['browser-a11y'], self.args())[0], 'not-selected')
            self.assertIsNone(selected(plan['browser-a11y'], self.args(browser=True)))
            self.assertEqual(selected(plan['staff-live'], self.args(browser=True))[0], 'not-selected')
            self.assertIsNone(selected(plan['staff-live'], self.args(staff=True)))
            self.assertIsNone(selected(plan['browser-a11y'], self.args(staff=True)))

        def test_disposable_and_manual_suites_always_explain_skip(self):
            for suite in suites():
                if suite.tier in ('disposable', 'manual'):
                    kind, reason = selected(suite, self.args(browser=True, staff=True))
                    self.assertIn(kind, ('needs-disposable-stack', 'manual'))
                    self.assertTrue(reason)

        def test_only_overrides_tiers(self):
            plan = {s.name: s for s in suites()}
            self.assertIsNone(selected(plan['staff-live'], self.args(only=['staff-live'])))
            self.assertEqual(selected(plan['api-unit'], self.args(only=['staff-live']))[0], 'not-selected')

        def test_only_never_runs_disposable_or_manual_suites(self):
            for suite in suites():
                if suite.tier in ('disposable', 'manual'):
                    kind, reason = selected(suite, self.args(only=[suite.name]))
                    self.assertIn(kind, ('needs-disposable-stack', 'manual'), suite.name)
                    self.assertTrue(reason)

        def test_never_runs_evidence_writers_or_stack_mutations(self):
            for suite in suites():
                text = ' '.join(suite.command)
                if suite.tier in ('default', 'browser', 'staff', 'cars'):
                    self.assertNotIn('verify.py', text.replace('design-tokens/verify.py', ''))
                    self.assertNotRegex(text, r'stack\.py (start|stop|restart|reset|migrate|seed)')
                    self.assertNotIn('clean-check', text)

        def test_env_never_publishes(self):
            os.environ['DJL_QA_PUBLISH'] = '1'
            try:
                env = base_env(Path('/tmp/x'), 'S')
            finally:
                del os.environ['DJL_QA_PUBLISH']
            self.assertNotIn('DJL_QA_PUBLISH', env)
            self.assertEqual(env['DJL_QA_OUTPUT'], '/tmp/x/browser')
            self.assertEqual(env['PYTHONDONTWRITEBYTECODE'], '1')

        def test_tree_changes(self):
            self.assertEqual(tree_changes({'a': '1', 'b': '2'}, {'a': '1', 'b': '3', 'c': '4'}), ['b', 'c'])
            self.assertEqual(tree_changes({'a': '1'}, {}), ['a'])
            self.assertEqual(tree_changes({}, {}), [])

        def test_log_summaries(self):
            self.assertEqual(summarize_log('ℹ tests 3\nℹ pass 3\nℹ fail 0\n'), 'tests 3, pass 3, fail 0')
            self.assertEqual(summarize_log(' Tests  12 passed (12)\n'), 'vitest: 12 passed (12)')
            self.assertEqual(summarize_log('noise\nPASS staff-live: 3/3\n'), 'PASS staff-live: 3/3')
            self.assertEqual(summarize_log(''), '')
            self.assertEqual(summarize_log('Traceback\n  File x\nAssertionError: Import icons in a.ts\n'), 'AssertionError: Import icons in a.ts')
            self.assertEqual(summarize_log('x\nlocator.click: Timeout 30000ms exceeded.\nCall log:\n  name: 1\n'), 'locator.click: Timeout 30000ms exceeded.')

        def test_lib_line_coverage_matches_check_sh(self):
            with tempfile.TemporaryDirectory() as work:
                path = Path(work) / 'lcov.info'
                path.write_text('SF:lib/a.dart\nDA:1,1\nDA:2,0\nDA:3,4\nend_of_record\n'
                                'SF:lib/b.g.dart\nDA:1,0\nDA:2,0\nend_of_record\n'      # generated: excluded
                                'SF:test/helper.dart\nDA:1,0\nend_of_record\n'           # not lib/: excluded
                                'SF:/abs/apps/mobile/lib/c.dart\nDA:7,0\nend_of_record\n')
                self.assertAlmostEqual(lib_line_coverage(path), 50.0)
                path.write_text('SF:test/only.dart\nDA:1,1\nend_of_record\n')
                self.assertIsNone(lib_line_coverage(path))
                self.assertIsNone(lib_line_coverage(Path(work) / 'missing'))

        def test_mobile_gate_verdicts(self):
            self.assertEqual(mobile_gate(0, 0, 80.0, 80), (0, 'analyze clean; release config check passed; lib line coverage 80.0% (gate 80%)'))
            # Decision 41: a failing release-configuration check fails the row, after analyze and before tests.
            self.assertEqual(mobile_gate(0, 0, 95.0, 80, release=1),
                             (1, 'release configuration check failed (tool/verify_release_config.dart, see log)'))
            self.assertEqual(mobile_gate(2, 0, 95.0, 80, release=1)[1], 'flutter analyze reported issues (see log)')
            code, detail = mobile_gate(0, 0, 79.94, 80)
            self.assertEqual(code, 1)
            self.assertIn('79.9% is below the 80% gate', detail)
            self.assertEqual(mobile_gate(3, 0, 95.0, 80), (3, 'flutter analyze reported issues (see log)'))
            self.assertEqual(mobile_gate(0, 1, 95.0, 80)[0], 1)
            self.assertIn('flutter test failed', mobile_gate(0, 1, None, 80)[1])
            self.assertEqual(mobile_gate(0, 0, None, 80)[0], 1)

        def test_mobile_coverage_minimum(self):
            with tempfile.TemporaryDirectory() as work:
                script = Path(work) / 'check.sh'
                script.write_text('minimum="${MOBILE_COVERAGE_MIN:-85}"\n')
                self.assertEqual(mobile_coverage_minimum({}, script), 85.0)
                self.assertEqual(mobile_coverage_minimum({'MOBILE_COVERAGE_MIN': '72.5'}, script), 72.5)
                self.assertEqual(mobile_coverage_minimum({}, Path(work) / 'missing.sh'), 80.0)
                for bad in ('x', '101', '-1'):
                    with self.assertRaises(ValueError):
                        mobile_coverage_minimum({'MOBILE_COVERAGE_MIN': bad}, script)
            # The real gate script still defaults to the V11-MOB.1 threshold.
            self.assertEqual(mobile_coverage_minimum({}), 80.0)

        def test_flutter_runner_enforces_analyze_and_coverage_gate(self):
            """A fake flutter and dart on PATH: analyze, release check and test exit codes and lcov hits come from the environment."""
            fake = """#!/bin/sh
echo "fake flutter $*"
case "$1" in
  pub) exit 0 ;;
  analyze) [ "$2" = "--no-pub" ] || exit 64; echo "integration_test: $(ls integration_test 2>/dev/null)"
    exit "${FAKE_ANALYZE:-0}" ;;
  test)
    mkdir -p coverage
    { echo "SF:lib/main.dart"; i=1; while [ $i -le 10 ]; do
        if [ $i -le "${FAKE_HIT:-9}" ]; then echo "DA:$i,1"; else echo "DA:$i,0"; fi; i=$((i+1)); done
      echo "end_of_record"; } > coverage/lcov.info
    exit "${FAKE_TEST:-0}" ;;
esac
exit 65
"""
            fake_dart = """#!/bin/sh
echo "fake dart $*"
case "$*" in
  *verify_release_config.dart*--self-test*) exit "${FAKE_RELEASE_SELF:-0}" ;;
  *verify_release_config.dart*) exit "${FAKE_RELEASE:-0}" ;;
esac
exit 66
"""
            with tempfile.TemporaryDirectory() as work:
                root = Path(work) / 'src'
                for folder in ('apps/mobile/lib', 'apps/mobile/test', 'apps/mobile/tool', 'apps/mobile/integration_test',
                               'packages/contracts/generated/dart', 'packages/i18n'):
                    (root / folder).mkdir(parents=True)
                (root / 'apps/mobile/integration_test/journey_test.dart').write_text('void main() {}\n')
                (root / 'apps/mobile/pubspec.yaml').write_text('name: fake\n')
                (root / 'apps/mobile/tool/check.sh').write_text('minimum="${MOBILE_COVERAGE_MIN:-80}"\n')
                (root / 'apps/mobile/tool/verify_release_config.dart').write_text('void main() {}\n')
                bin_dir = Path(work) / 'bin'
                bin_dir.mkdir()
                (bin_dir / 'flutter').write_text(fake)
                (bin_dir / 'flutter').chmod(0o755)
                (bin_dir / 'dart').write_text(fake_dart)
                (bin_dir / 'dart').chmod(0o755)
                suite = Suite('mobile-flutter', ['flutter'], timeout=60)

                def run(name, **extra):
                    env = {'PATH': f'{bin_dir}{os.pathsep}{os.environ.get("PATH", "")}', **extra}
                    log = Path(work) / f'{name}.log'
                    return (*flutter_runner(suite, env, log, source=root), log.read_text())

                code, detail, log = run('ok')
                self.assertEqual((code, detail), (0, 'analyze clean; release config check passed; lib line coverage 90.0% (gate 80%)'))
                self.assertLess(log.index('flutter analyze --no-pub'), log.index('flutter test --no-pub --coverage'))
                # Decision 41, the order of tool/check.sh: analyze, the release check on the real apps/mobile, its
                # self-test, then the tests.
                checker = str(root / 'apps/mobile/tool/verify_release_config.dart')
                check_line = f'fake dart {checker} {root / "apps/mobile"}\n'
                self.assertIn(check_line, log)
                self.assertLess(log.index('flutter analyze --no-pub'), log.index(check_line))
                self.assertLess(log.index(check_line), log.index(f'fake dart {checker} {root / "apps/mobile"} --self-test'))
                self.assertLess(log.index('--self-test'), log.index('flutter test --no-pub --coverage'))
                for flag in ('FAKE_RELEASE', 'FAKE_RELEASE_SELF'):
                    code, detail, log = run('release-' + flag, **{flag: '1'})
                    self.assertEqual((code, detail), (1, 'release configuration check failed (tool/verify_release_config.dart, see log)'), flag)
                    self.assertNotIn('fake flutter test', log, flag)
                (root / 'apps/mobile/tool/verify_release_config.dart').unlink()
                code, detail, log = run('release-missing')
                self.assertEqual(code, 1)
                self.assertIn('missing apps/mobile/tool/verify_release_config.dart', log)
                (root / 'apps/mobile/tool/verify_release_config.dart').write_text('void main() {}\n')
                # Review regression: check.sh analyzes integration_test/ too, so the copy must include it.
                self.assertIn('integration_test: journey_test.dart', log)
                code, detail, _ = run('low', FAKE_HIT='7')
                self.assertEqual(code, 1)
                self.assertIn('70.0% is below the 80% gate', detail)
                self.assertEqual(run('low-allowed', FAKE_HIT='7', MOBILE_COVERAGE_MIN='65')[0], 0)
                code, detail, log = run('analyze', FAKE_ANALYZE='1')
                self.assertEqual((code, detail), (1, 'flutter analyze reported issues (see log)'))
                self.assertNotIn('fake flutter test', log)
                code, detail, _ = run('tests', FAKE_TEST='1')
                self.assertEqual((code, detail), (1, 'flutter test failed (see log)'))
            plan = {s.name: s for s in suites()}
            self.assertIs(plan['mobile-flutter'].runner, flutter_runner)
            self.assertIn('analyze', plan['mobile-flutter'].command)
            self.assertIn('verify_release_config', plan['mobile-flutter'].command)
            self.assertTrue((ROOT / 'apps/mobile/tool/verify_release_config.dart').is_file())

        def test_flutter_runner_copies_native_folders_without_caches(self):
            """b3c regression: tests read android/ and ios/ files by relative path (decisions 67, 102, 116, 122, 123),
            so the temporary copy holds both folders, as real files, without build outputs and caches."""
            fake = """#!/bin/sh
echo "fake flutter $*"
case "$1" in
  pub|analyze) exit 0 ;;
  test)
    echo "BEGIN-FILES"; find android ios \\( -type f -o -type l \\) | LC_ALL=C sort; echo "END-FILES"
    echo "BEGIN-LINKS"; find android ios -type l; echo "END-LINKS"
    cat android/app/src/main/kotlin/travel/djl/app/MainActivity.kt ios/Runner/AppDelegate.swift
    cat android/app/src/main/AndroidManifest.xml android/app/src/main/res/values/styles.xml
    echo "LINKED: $(cat android/linked.txt)"
    echo "mutated" >> android/app/src/main/AndroidManifest.xml
    echo "mutated" >> android/linked.txt
    mkdir -p coverage
    printf 'SF:lib/main.dart\\nDA:1,1\\nend_of_record\\n' > coverage/lcov.info
    exit 0 ;;
esac
exit 65
"""
            fake_dart = '#!/bin/sh\necho "fake dart $*"\nexit 0\n'
            kept = ['android/app/src/main/AndroidManifest.xml', 'android/app/src/debug/AndroidManifest.xml',
                    'android/app/src/main/kotlin/travel/djl/app/MainActivity.kt',
                    'android/app/src/main/res/values/styles.xml', 'android/app/src/main/res/xml/backup_rules.xml',
                    'android/app/build.gradle.kts', 'android/settings.gradle.kts', 'android/linked.txt',
                    'ios/Runner/AppDelegate.swift', 'ios/Runner/Info.plist', 'ios/Flutter/Debug.xcconfig',
                    'ios/Runner.xcodeproj/project.pbxproj']
            ignored = ['android/build/outputs/app.apk', 'android/app/build/intermediates/x.bin',
                       'android/.gradle/8.14/checksums.bin', 'android/.kotlin/sessions/s.salive',
                       'android/app/.cxx/cmake.txt', 'android/local.properties', 'ios/Pods/Manifest.lock',
                       'ios/Flutter/ephemeral/flutter_lldbinit', 'ios/Flutter/Generated.xcconfig',
                       'ios/Flutter/flutter_export_environment.sh', 'ios/DerivedData/Build/x.o',
                       'ios/Runner.xcodeproj/xcuserdata/me.xcuserdatad/x.plist', 'ios/build/ios/x.app']
            # Every ignored name has a synthetic entry (ios/.symlinks is made as a link below).
            for name in NATIVE_COPY_IGNORE:
                self.assertTrue(any(f'/{name}/' in f'/{path}' or path.endswith('/' + name)
                                    for path in ignored + ['ios/.symlinks/plugins/plugin_a']), name)
            with tempfile.TemporaryDirectory() as work:
                root = Path(work) / 'src'
                mobile_src = root / 'apps/mobile'
                for folder in ('lib', 'test', 'tool'):
                    (mobile_src / folder).mkdir(parents=True)
                (root / 'packages/contracts/generated/dart').mkdir(parents=True)
                (root / 'packages/i18n').mkdir(parents=True)
                (mobile_src / 'pubspec.yaml').write_text('name: fake\n')
                (mobile_src / 'tool/check.sh').write_text('minimum="${MOBILE_COVERAGE_MIN:-80}"\n')
                (mobile_src / 'tool/verify_release_config.dart').write_text('void main() {}\n')
                outside = Path(work) / 'outside.txt'
                outside.write_text('target\n')
                for path in kept + ignored:
                    target = mobile_src / path
                    target.parent.mkdir(parents=True, exist_ok=True)
                    if path == 'android/linked.txt':
                        target.symlink_to(outside)
                    else:
                        target.write_text(f'original {path}\n')
                # ios/.symlinks/plugins/<name> are links into the pub cache: left out, never followed.
                (mobile_src / 'ios/.symlinks/plugins').mkdir(parents=True)
                pub_cache = Path(work) / 'pub-cache/plugin_a'
                (pub_cache / 'ios').mkdir(parents=True)
                (pub_cache / 'ios/plugin_a.podspec').write_text('fake\n')
                (mobile_src / 'ios/.symlinks/plugins/plugin_a').symlink_to(pub_cache, target_is_directory=True)
                before = tree_hash(mobile_src)
                bin_dir = Path(work) / 'bin'
                bin_dir.mkdir()
                for name, body in (('flutter', fake), ('dart', fake_dart)):
                    (bin_dir / name).write_text(body)
                    (bin_dir / name).chmod(0o755)
                env = {'PATH': f'{bin_dir}{os.pathsep}{os.environ.get("PATH", "")}'}
                log = Path(work) / 'native.log'
                code, detail = flutter_runner(Suite('mobile-flutter', ['flutter'], timeout=60), env, log, source=root)
                text = log.read_text()
                self.assertEqual(code, 0, text)
                listed = text.split('BEGIN-FILES\n', 1)[1].split('END-FILES', 1)[0].split()
                self.assertEqual(sorted(listed), sorted(kept))
                for path in ignored + ['ios/.symlinks/plugins/plugin_a', 'ios/.symlinks/plugins/plugin_a/ios/plugin_a.podspec']:
                    self.assertNotIn(path, listed)
                # The native files the b3c tests read are there with their content; a link is copied as its target.
                for path in ('android/app/src/main/kotlin/travel/djl/app/MainActivity.kt', 'ios/Runner/AppDelegate.swift',
                             'android/app/src/main/AndroidManifest.xml', 'android/app/src/main/res/values/styles.xml'):
                    self.assertIn(f'original {path}\n', text)
                self.assertIn('LINKED: target\n', text)
                # Copied, never symlinked: no links in the copy, and its writes never reach the source tree.
                self.assertEqual(text.split('BEGIN-LINKS\n', 1)[1].split('END-LINKS', 1)[0].strip(), '')
                self.assertEqual(tree_hash(mobile_src), before)
                self.assertEqual(outside.read_text(), 'target\n')
                self.assertEqual((mobile_src / 'android/app/src/main/AndroidManifest.xml').read_text(),
                                 'original android/app/src/main/AndroidManifest.xml\n')
                # A checkout without native folders still runs.
                shutil.rmtree(mobile_src / 'android')
                shutil.rmtree(mobile_src / 'ios')
                code, _ = flutter_runner(Suite('mobile-flutter', ['flutter'], timeout=60), env,
                                         Path(work) / 'no-native.log', source=root)
                self.assertEqual(code, 0)

        def test_no_database_unit_row(self):
            """Decision 34: a default (strict) row runs the unit suite with PostgreSQL unreachable."""
            plan = {s.name: s for s in suites()}
            suite = plan['api-unit-no-db']
            self.assertEqual(suite.command, ['npm', '--prefix', 'services/api', 'run', 'test:unit:no-db'])
            self.assertEqual(suite.tier, 'default')
            self.assertFalse(suite.stack_env)
            self.assertIsNone(selected(suite, self.args()))
            self.assertIsNone(suite.precondition())
            scripts = json.loads((ROOT / 'services/api/package.json').read_text())['scripts']
            self.assertEqual(scripts['test:unit:no-db'], 'node scripts/test-unit-no-db.mjs')
            # Without its script the row is no-tests, which a strict run fails.
            self.assertEqual(test_file('services/api/scripts/__missing__.mjs', 'x')()[0], 'no-tests')
            self.assertIn('no-tests', STRICT_SKIPS)

        def test_table_shape(self):
            text = table([Result('a', 'cmd', 'pass', 'ok', seconds=2, log='a.log'), Result('b', 'x' * 80, 'skip', 'why', 'manual')])
            self.assertIn('SKIP', text)
            self.assertIn('...', text)
            header, rule, ran, skipped = text.splitlines()
            self.assertIn('time', header)
            self.assertIn('2.0s', ran)
            self.assertTrue(ran.rstrip().endswith('ok'))
            self.assertRegex(skipped, r'SKIP\s+-\s+why$')

        def test_durations(self):
            self.assertEqual(duration(0.04), '0.0s')
            self.assertEqual(duration(59.94), '59.9s')
            self.assertEqual(duration(61), '1m01s')
            self.assertEqual(duration(725.4), '12m05s')
            self.assertEqual(duration(3, ran=False), '-')
            results = [Result('a', 'c', 'pass', seconds=10, log='a.log'), Result('b', 'c', 'fail', seconds=30.04, log='b.log'),
                       Result('c', 'c', 'skip', 'why'), Result('d', 'c', 'pass', seconds=5, log='d.log')]
            timing = durations(results, 50, top=2)
            self.assertEqual(timing['suitesSeconds'], 45.0)
            self.assertEqual(timing['wallSeconds'], 50)
            self.assertEqual(timing['perSuite'], {'a': 10, 'b': 30.0, 'd': 5})
            self.assertEqual([row['suite'] for row in timing['slowest']], ['b', 'a'])

        def test_car_rows_run_their_own_scripts_on_the_running_stack(self):
            plan = {s.name: s for s in suites()}
            self.assertEqual(plan['cars-staff-records'].command, ['node', 'tests/browser/staff-cars.mjs'])
            self.assertEqual(plan['cars-browser-journey'].command, ['node', 'tests/browser/cars.mjs'])
            for name in ('cars-staff-records', 'cars-browser-journey'):
                self.assertTrue(plan[name].stack_env)
                self.assertIs(plan[name].stack_check, cars_api_check)
            self.assertIn('Booking type Car rental', plan['cars-staff-records'].note)
            self.assertIn('late cancel', plan['cars-browser-journey'].note)
            # A row without its script is reported as missing tests, never as a pass.
            self.assertEqual(test_file('tests/browser/__missing__.mjs', 'x')()[0], 'no-tests')
            self.assertIsNone(test_file('tests/browser/staff-cars.mjs', 'x')())

        def test_wave_2g_rows_ride_with_browser_and_staff_only(self):
            plan = {s.name: s for s in suites()}
            commands = {'browser-cancellation-cards': ['node', 'tests/browser/cancellation-cards.mjs'],
                        'api-purchase-replay': ['node', 'tests/browser/purchase-replay.mjs']}
            for name, command in commands.items():
                suite = plan[name]
                self.assertEqual(suite.command, command)
                self.assertEqual(suite.tier, 'browser')
                self.assertTrue(suite.stack_env and suite.precondition)
                self.assertIsNone(suite.precondition(), name)
                # Allowed with --browser, --staff or --only; never in a default run or with --cars alone.
                self.assertIsNone(selected(suite, self.args(browser=True)))
                self.assertIsNone(selected(suite, self.args(staff=True)))
                self.assertIsNone(selected(suite, self.args(only=[name])))
                self.assertEqual(selected(suite, self.args())[0], 'not-selected')
                self.assertEqual(selected(suite, self.args(cars=True))[0], 'not-selected')

        def test_cars_group_rides_with_browser_and_staff_when_enabled(self):
            global CARS_ENABLED_BY_DEFAULT
            plan = {s.name: s for s in suites()}
            cars = [s for s in plan.values() if s.tier == 'cars']
            self.assertEqual({s.name: s.needs for s in cars}, {'cars-browser-journey': 'browser', 'cars-staff-records': 'staff'})
            self.assertTrue(CARS_ENABLED_BY_DEFAULT)
            journey, records = plan['cars-browser-journey'], plan['cars-staff-records']
            # Default runs never touch the stack.
            for suite in cars:
                self.assertEqual(selected(suite, self.args())[0], 'not-selected', suite.name)
                self.assertTrue(suite.stack_env and suite.stack_check and suite.precondition)
                self.assertIsNone(selected(suite, self.args(cars=True)))
                self.assertIsNone(selected(suite, self.args(only=[suite.name])))
                self.assertEqual(selected(suite, self.args(cars=True, only=['api-unit']))[0], 'not-selected')
            self.assertIsNone(selected(journey, self.args(browser=True)))
            self.assertEqual(selected(records, self.args(browser=True))[0], 'not-selected')
            self.assertIn('--staff', selected(records, self.args(browser=True))[1])
            for suite in cars:
                self.assertIsNone(selected(suite, self.args(staff=True)))
                self.assertIsNone(selected(suite, self.args(browser=True, staff=True)))
            # Enabling cars alone never selects other browser or staff suites.
            self.assertEqual(selected(plan['browser-a11y'], self.args(cars=True))[0], 'not-selected')
            self.assertEqual(selected(plan['staff-live'], self.args(cars=True))[0], 'not-selected')
            # Parked again, the group is skipped with its reason whatever the flags.
            CARS_ENABLED_BY_DEFAULT = False
            try:
                for suite in cars:
                    for args in (self.args(), self.args(browser=True, staff=True), self.args(only=[suite.name])):
                        self.assertEqual(selected(suite, args), ('not-enabled', CARS_REASON), suite.name)
                    self.assertIsNone(selected(suite, self.args(cars=True)))
            finally:
                CARS_ENABLED_BY_DEFAULT = True
            self.assertIn('not-enabled', SKIP_KINDS)
            self.assertNotIn('not-enabled', STRICT_SKIPS)

        def test_cars_api_check(self):
            env = {'API_ORIGIN': 'http://127.0.0.1:4300'}
            self.assertIsNone(cars_api_check(env, lambda url: 400))
            self.assertIsNone(cars_api_check(env, lambda url: 200))
            missing = cars_api_check(env, lambda url: 404)
            self.assertEqual(missing[0], 'missing-precondition')
            self.assertIn('no GET /v1/cars', missing[1])
            self.assertIn('no response', cars_api_check(env, lambda url: 0)[1])
            seen = []
            cars_api_check(env, lambda url: seen.append(url) or 400)
            self.assertEqual(seen, ['http://127.0.0.1:4300/v1/cars'])
            # An enabled cars suite on an API without cars fails rather than passing silently.
            plan = {s.name: s for s in suites()}
            self.assertEqual(unrun_state(plan['cars-browser-journey'], missing), 'fail')
            # Enabled before the journey files exist: skipped as no-tests, not failed.
            kind, reason = test_file('tests/browser/__no_such_cars_test__.mjs', 'not written yet')()
            self.assertEqual((kind, unrun_state(plan['cars-browser-journey'], (kind, reason))), ('no-tests', 'skip'))
            self.assertIsNone(test_file('infra/local/test-all.py', 'x')())

        def test_asset_preflight_names_a_broken_dev_server(self):
            html = ('<link href="/_next/static/css/a.css" rel="stylesheet"><script src="/_next/static/chunks/main.js"></script>'
                    '<script src="/_next/static/chunks/main.js"></script><script src="https://cdn.example/x.js"></script>')
            self.assertEqual(next_assets(html), ['/_next/static/css/a.css', '/_next/static/chunks/main.js'])
            self.assertIsNone(asset_failure('http://o', html, lambda url: 200))
            failure = asset_failure('http://o', html, lambda url: 500 if url.endswith('.js') else 200)
            self.assertIn('1 /_next asset(s) fail (first: HTTP 500)', failure)
            self.assertIn('restart', failure)
            self.assertIsNone(asset_failure('http://o', '<html></html>', lambda url: 500))

        def test_selected_stack_suites_fail_on_an_unusable_stack(self):
            plan = {s.name: s for s in suites()}
            self.assertEqual(unrun_state(plan['staff-live'], ('missing-precondition', 'assets fail')), 'fail')
            self.assertEqual(unrun_state(plan['staff-live'], ('not-selected', 'pass --staff')), 'skip')
            self.assertEqual(unrun_state(plan['secret-boundary'], ('missing-precondition', 'no .next')), 'skip')

        def test_clean_check_keeps_its_cli_arguments(self):
            # Regression: clean-check.py rebound `args` to the psql command list, so the later `args.mobile`
            # raised AttributeError after evidence was published, with or without --mobile.
            import ast
            tree = ast.parse((ROOT / 'infra/local/clean-check.py').read_text())
            bound = [node.lineno for node in ast.walk(tree) if isinstance(node, ast.Assign)
                     for target in node.targets if isinstance(target, ast.Name) and target.id == 'args']
            self.assertEqual(len(bound), 1, f'clean-check.py assigns args on lines {bound}; only parse_args() may')
            uses = [node.value.id for node in ast.walk(tree) if isinstance(node, ast.Attribute) and node.attr == 'mobile'
                    and isinstance(node.value, ast.Name)]
            self.assertEqual(uses, ['args'])

        def test_strict_kinds(self):
            self.assertEqual(STRICT_SKIPS, {'tool-missing', 'missing-precondition', 'no-tests'})
            self.assertTrue(STRICT_SKIPS <= set(SKIP_KINDS))

        def test_run_dirs_never_collide(self):
            with tempfile.TemporaryDirectory() as work:
                base = Path(work) / 'runs'
                first, second, third = (new_run_dir(base, 'S') for _ in range(3))
                self.assertEqual([first.name, second.name, third.name], ['S', 'S-2', 'S-3'])
                self.assertTrue(all(folder.is_dir() for folder in (first, second, third)))

        def test_stack_gives_postgres_a_locale(self):
            """stack.py db()/stop(): initdb and pg_ctl get LC_ALL (from LANG, else en_US.UTF-8) when it is unset."""
            import importlib.util
            from unittest import mock
            spec = importlib.util.spec_from_file_location('djl_stack_under_test', ROOT / 'infra/local/stack.py')
            stack = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(stack)
            self.assertEqual(stack.pg_env({'PATH': '/bin'}), {'PATH': '/bin', 'LC_ALL': 'en_US.UTF-8'})
            self.assertEqual(stack.pg_env({'LANG': 'fr_CA.UTF-8'})['LC_ALL'], 'fr_CA.UTF-8')
            self.assertEqual(stack.pg_env({'LC_ALL': '', 'LANG': 'de_DE.UTF-8'})['LC_ALL'], 'de_DE.UTF-8')
            self.assertEqual(stack.pg_env({'LC_ALL': 'C', 'LANG': 'de_DE.UTF-8'})['LC_ALL'], 'C')   # an explicit choice is kept
            base = {'LANG': 'x'}
            stack.pg_env(base)
            self.assertEqual(base, {'LANG': 'x'})                                                     # never mutates its input
            with tempfile.TemporaryDirectory() as work:
                calls = []
                fake_subprocess = mock.MagicMock()
                fake_subprocess.DEVNULL = subprocess.DEVNULL
                fake_subprocess.run.side_effect = lambda args, **kw: calls.append((args, kw)) or mock.Mock(returncode=3)
                fake_subprocess.check_output.return_value = 'djl_mock\n'
                state = Path(work)
                with mock.patch.object(stack, 'state', state), mock.patch.object(stack, 'pgdata', state / 'postgres'), \
                        mock.patch.object(stack, 'setup', lambda: None), mock.patch.object(stack, 'secret', lambda *a: 'f' * 64), \
                        mock.patch.object(stack, 'env', lambda: {}), mock.patch.object(stack, 'subprocess', fake_subprocess), \
                        mock.patch.object(stack, 'run', lambda args, **kw: calls.append((args, kw)) or (
                            (state / 'postgres').mkdir(exist_ok=True) if args[0] == 'initdb' else None)), \
                        mock.patch.dict(os.environ, {'LANG': 'en_CA.UTF-8'}, clear=False):
                    os.environ.pop('LC_ALL', None)
                    stack.db()
                    (state / 'postgres').mkdir(exist_ok=True)
                    (state / 'postgres/postmaster.pid').write_text('1')
                    stack.stop()
                tools = [(str(args[0]), args[-1] if args[0] == 'pg_ctl' else '', kw.get('env', {}).get('LC_ALL')) for args, kw in calls
                         if str(args[0]) in ('initdb', 'pg_ctl')]
                self.assertEqual(tools, [('initdb', '', 'en_CA.UTF-8'), ('pg_ctl', 'status', 'en_CA.UTF-8'),
                                         ('pg_ctl', 'start', 'en_CA.UTF-8'), ('pg_ctl', 'stop', 'en_CA.UTF-8')])

        def test_stack_qa_cleanup_holds_command(self):
            """stack.py qa-cleanup-holds runs only the cleanup script with the local env; it never starts, migrates or seeds."""
            import importlib.util
            from unittest import mock
            spec = importlib.util.spec_from_file_location('djl_stack_cleanup_under_test', ROOT / 'infra/local/stack.py')
            stack = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(stack)
            script = str(ROOT / 'infra/local/qa-cleanup-holds.mjs')
            self.assertEqual(stack.qa_cleanup_command(), ['node', script])
            self.assertEqual(stack.qa_cleanup_command(True, 0), ['node', script, '--dry-run', '--min-age-minutes', '0'])
            with self.assertRaises(SystemExit):
                stack.qa_cleanup_command(False, 10081)
            calls = []
            forbidden = lambda *a, **k: self.fail('qa-cleanup-holds must not start, migrate or seed anything')
            with mock.patch.object(stack, 'run', lambda args, **kw: calls.append((args, kw))), \
                    mock.patch.object(stack, 'env', lambda: {'DJL_LOCAL_MODE': 'synthetic'}), mock.patch.object(stack, 'setup', lambda: None), \
                    mock.patch.object(stack, 'db', forbidden), mock.patch.object(stack, 'seed', forbidden), \
                    mock.patch.object(stack, 'migrate', forbidden), mock.patch.object(stack, 'serve', forbidden), \
                    mock.patch.object(sys, 'argv', ['stack.py', 'qa-cleanup-holds', '--dry-run']):
                stack.main()
            self.assertEqual(calls, [(['node', script, '--dry-run'], {'env': {'DJL_LOCAL_MODE': 'synthetic'}})])
            with mock.patch.object(sys, 'argv', ['stack.py', 'status', '--dry-run']), mock.patch('sys.stderr'):
                with self.assertRaises(SystemExit):
                    stack.main()
            # The runner never runs the cleanup: only QA-final does, once, on purpose.
            self.assertFalse(any('qa-cleanup' in ' '.join(s.command) for s in suites()))

        def test_evidence_index_counts_tasks_per_release_gate(self):
            """evidence-index.py counts tasks per release gate and links each gate report it finds (wave 2l), never under docs/qa here."""
            import importlib.util, io, tempfile
            from unittest import mock
            spec = importlib.util.spec_from_file_location('djl_evidence_index_under_test', ROOT / 'infra/local/evidence-index.py')
            index = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(index)
            task = lambda task_id, status='verified': {'id': task_id, 'status': status}
            prd = {'tasks': [task('BASE'), task('HANDOFF'), task('LIVE', 'planned'), task('V11-A'), task('V11-B'),
                             task('V12-A', 'planned'), task('V12-B', 'in_progress'), task('V12-C')],
                   'release_gates': {'mock': {'requires': ['HANDOFF'], 'status': 'verified'},
                                     'v11': {'requires': ['V11-A', 'V11-B'], 'status': 'verified'},
                                     'live': {'requires': ['LIVE'], 'status': 'planned'},
                                     'v12': {'requires': ['V12-A', 'V12-B', 'V12-C'], 'status': 'planned'}},
                   'computer_use_cases': [{'id': 'CU-1', 'name': 'Hotel', 'surfaces': ['ios'], 'result': 'pass'}]}
            grouped = index.gate_tasks(prd)
            self.assertEqual(list(grouped), ['mock', 'v11', 'v12', 'live'])
            self.assertEqual({gate: [t['id'] for t in tasks] for gate, tasks in grouped.items()},
                             {'mock': ['BASE', 'HANDOFF'], 'v11': ['V11-A', 'V11-B'], 'v12': ['V12-A', 'V12-B', 'V12-C'], 'live': ['LIVE']})
            with tempfile.TemporaryDirectory() as work:
                qa_dir = Path(work) / 'qa'
                (qa_dir / 'screenshots/ios/CU-1').mkdir(parents=True)
                (qa_dir / 'screenshots/ios/CU-1/booked.png').write_bytes(b'png')
                (qa_dir / 'v11-gate.md').write_text('# V11\n')
                text = index.render(prd, qa_dir)
                self.assertIn('| mock | 2 of 2 | verified | this page (cases below) |', text)
                self.assertIn('| v11 | 2 of 2 | verified | [V11 gate report](v11-gate.md) |', text)
                self.assertIn('| v12 | 1 of 3 | planned | none yet |', text)
                self.assertIn('| live | 0 of 1 | planned | none yet |', text)
                # Denied: no single "mock tasks" count over every task any more, and no link to a report that is not there.
                self.assertNotIn('mock tasks', text)
                self.assertNotIn('v12-gate.md', text)
                self.assertIn('[ios (1)](screenshots/ios/CU-1/)', text)
                # --print writes nothing; --output writes only that file; the default is the QA folder's README.md.
                out = Path(work) / 'index.md'
                (Path(work) / 'prd.json').write_text(json.dumps(prd))
                with mock.patch('sys.stdout', new_callable=io.StringIO) as printed:
                    self.assertEqual(index.main(['--prd', str(Path(work) / 'prd.json'), '--qa-dir', str(qa_dir), '--print']), 0)
                self.assertEqual(printed.getvalue(), text)
                self.assertFalse((qa_dir / 'README.md').exists())
                index.main(['--prd', str(Path(work) / 'prd.json'), '--qa-dir', str(qa_dir), '--output', str(out)])
                self.assertEqual(out.read_text(), text)
                self.assertFalse((qa_dir / 'README.md').exists())
                index.main(['--prd', str(Path(work) / 'prd.json'), '--qa-dir', str(qa_dir)])
                self.assertEqual((qa_dir / 'README.md').read_text(), text)
            # The real tracker: one row per gate it defines, every task counted once.
            real = json.loads((ROOT / 'PRD.json').read_text())
            counted = index.gate_tasks(real)
            self.assertEqual(sorted(t['id'] for tasks in counted.values() for t in tasks), sorted(t['id'] for t in real['tasks']))
            self.assertTrue({'mock', 'v11', 'v12', 'live'} <= set(counted))

        def test_strict_failures(self):
            rows = [Result('a', 'c', 'pass', seconds=1, log='a.log'), Result('b', 'c', 'skip', 'x', 'no-tests'),
                    Result('c', 'c', 'skip', 'x', 'needs-disposable-stack'), Result('d', 'c', 'skip', 'x', 'not-selected'),
                    Result('e', 'c', 'skip', 'x', 'tool-missing'), Result('f', 'c', 'skip', 'x', 'not-enabled'),
                    Result('g', 'c', 'fail', 'x', 'missing-precondition')]
            names = lambda args: [r.suite for r in strict_failures(rows, args)]
            self.assertEqual(names(argparse.Namespace(strict=False, only=['c', 'f'])), [])
            self.assertEqual(names(argparse.Namespace(strict=True, only=None)), ['b', 'e'])
            # Named with --only and not run: a disposable, manual or parked suite fails a strict run too.
            self.assertEqual(names(argparse.Namespace(strict=True, only=['a', 'c', 'f'])), ['b', 'c', 'e', 'f'])

        def test_strict_run_fails_on_missing_suites_in_a_scratch_tree(self):
            """Regression (wave 2c): --only cars-browser-journey --strict exited 0 when tests/browser/cars.mjs was missing."""
            with tempfile.TemporaryDirectory() as work:
                (Path(work) / 'infra/local').mkdir(parents=True)
                (Path(work) / 'docs/qa').mkdir(parents=True)
                script = Path(work) / 'infra/local/test-all.py'
                shutil.copy2(Path(__file__), script)

                def run(*argv):
                    done = subprocess.run([sys.executable, str(script), *argv], cwd=work, capture_output=True, text=True,
                                          timeout=120, env={**os.environ, 'PYTHONDONTWRITEBYTECODE': '1'})
                    return done.returncode, done.stdout + done.stderr

                code, text = run('--only', 'cars-browser-journey,cars-staff-records', '--strict')
                self.assertEqual(code, 1, text)
                self.assertIn('STRICT cars-browser-journey: did not run (no-tests', text)
                self.assertIn('STRICT cars-staff-records: did not run (no-tests', text)
                summary = json.loads(next((Path(work) / 'artifacts/local/test-runs').glob('*/summary.json')).read_text())
                self.assertTrue(summary['strict'])
                self.assertEqual(summary['strictFailures'], ['cars-browser-journey', 'cars-staff-records'])
                code, text = run('--only', 'qa-platform-unit', '--strict')          # missing test folder
                self.assertEqual(code, 1, text)
                self.assertIn('STRICT qa-platform-unit', text)
                code, text = run('--only', 'api-integration-db', '--strict')        # named, never runs here
                self.assertEqual(code, 1, text)
                self.assertIn('STRICT api-integration-db: did not run (needs-disposable-stack', text)
                # Without --strict the same rows are reported as skips and the run does not fail.
                code, text = run('--only', 'cars-browser-journey,api-integration-db')
                self.assertEqual(code, 0, text)
                self.assertNotIn('STRICT', text)

        def test_a_runner_error_fails_its_row_and_the_run_still_reports(self):
            """Review regression: MOBILE_COVERAGE_MIN=abc raised ValueError out of main(), leaving no summary.json."""
            with tempfile.TemporaryDirectory() as work:
                (Path(work) / 'infra/local').mkdir(parents=True)
                (Path(work) / 'docs/qa').mkdir(parents=True)
                (Path(work) / 'bin').mkdir()
                (Path(work) / 'bin/flutter').write_text('#!/bin/sh\nexit 0\n')
                (Path(work) / 'bin/flutter').chmod(0o755)
                script = Path(work) / 'infra/local/test-all.py'
                shutil.copy2(Path(__file__), script)
                env = {**os.environ, 'PYTHONDONTWRITEBYTECODE': '1', 'MOBILE_COVERAGE_MIN': 'abc',
                       'PATH': f'{Path(work) / "bin"}{os.pathsep}{os.environ.get("PATH", "")}'}
                done = subprocess.run([sys.executable, str(script), '--only', 'mobile-flutter'], cwd=work,
                                      capture_output=True, text=True, timeout=120, env=env)
                text = done.stdout + done.stderr
                self.assertEqual(done.returncode, 1, text)
                self.assertNotIn('Traceback', text)
                self.assertIn('FAIL mobile-flutter', text)
                summary = json.loads(next((Path(work) / 'artifacts/local/test-runs').glob('*/summary.json')).read_text())
                row = next(r for r in summary['results'] if r['suite'] == 'mobile-flutter')
                self.assertEqual(row['result'], 'fail')
                self.assertIn('runner error: ValueError: MOBILE_COVERAGE_MIN must be a number', row['reason'])
                self.assertIn('runner error: ValueError', (Path(work) / row['log']).read_text())
                self.assertIn('docs-qa-unchanged', [r['suite'] for r in summary['results']])

        def test_runner_self_test_is_a_strict_default_row(self):
            """PM decision 51(c): --self-test runs as a default row, so a strict run fails when the runner's own tests fail."""
            plan = {s.name: s for s in suites()}
            row = plan['runner-self-test']
            self.assertEqual(row.command, ['python3', 'infra/local/test-all.py', '--self-test'])
            self.assertEqual((row.tier, row.stack_env, row.precondition, row.runner), ('default', False, None, None))
            self.assertIsNone(selected(row, self.args()))
            self.assertIsNone(selected(row, self.args(browser=True, staff=True)))
            self.assertEqual(selected(row, self.args(only=['api-unit']))[0], 'not-selected')
            self.assertIsNone(selected(row, self.args(only=['runner-self-test'])))
            # --self-test returns before any suite is planned, so the row never runs itself again.
            self.assertLess(Path(__file__).read_text().index('return self_test()'), Path(__file__).read_text().index('plan = suites()\n    known'))
            self.assertEqual(summarize_log('....\n------\nRan 33 tests in 12.507s\n\nOK\n'), 'unittest: 33 tests, OK')
            self.assertEqual(summarize_log('F.\nRan 2 tests in 0.1s\n\nFAILED (failures=1)\n'), 'unittest: 2 tests, FAILED (failures=1)')
            self.assertEqual(summarize_log('Ran 1 test in 0.0s\n\nOK (skipped=1)\n'), 'unittest: 1 tests, OK (skipped=1)')

        def test_disposable_rows_name_the_command_that_runs_them(self):
            """PM decision 51(a): every needs-disposable-stack skip reason names db-suites.py or clean-check.py, and
            db-suites.py runs exactly the four database and privacy rows with the same commands."""
            plan = {s.name: s for s in suites()}
            disposable = {name: s for name, s in plan.items() if s.tier == 'disposable'}
            db_rows = {'api-integration-db', 'security-db', 'reviewer-db', 'browser-privacy'}
            for name, suite in disposable.items():
                kind, reason = selected(suite, self.args(browser=True, staff=True))
                self.assertEqual(kind, 'needs-disposable-stack', name)
                command = DB_SUITES if name in db_rows else CLEAN_CHECK
                self.assertIn('run ' + command, reason, name)
                self.assertTrue((ROOT / command.split()[1]).is_file(), command)
            db_suites = load_db_suites()
            steps = {step['row']: step['command'] for step in db_suites.plan() if step.get('row')}
            self.assertEqual(set(steps), db_rows)
            for row, command in steps.items():
                self.assertEqual(command, plan[row].command, row)
            # The clean-check rows are the ones clean-check.py runs.
            clean = (ROOT / 'infra/local/clean-check.py').read_text()
            for name in ('browser-flight-and-retry', 'browser-staff-clean'):
                self.assertIn("'" + plan[name].command[1] + "'", clean, name)

        def test_db_suites_never_touches_the_live_stack(self):
            """db-suites.py guards, allowed and denied: ports, environment, isolation check, plan order, logs and output."""
            db = load_db_suites()
            live = set(db.LIVE_PORTS.values())
            self.assertEqual(live, {55439, 4300, 3000, 3001})
            # Ports: a source that offers a live port (or a duplicate) is asked again.
            offers = iter([[55439, 50001, 50002, 50003], [50001, 50001, 50002, 50003], [50010, 50011, 50012, 50013]])
            self.assertEqual(db.choose_ports(lambda n: next(offers)), {'DB': 50010, 'API': 50011, 'WEB': 50012, 'STAFF': 50013})
            with self.assertRaises(SystemExit):
                db.choose_ports(lambda n: [4300, 3000, 3001, 55439], attempts=3)
            # Environment: nothing that could reach the live stack survives; the copy's ports and a locale are set.
            base = {'PATH': '/bin', 'LANG': 'en_CA.UTF-8', 'DATABASE_URL': 'postgresql://x@127.0.0.1:55439/djl_mock',
                    'DJL_BACKEND_TEST_DATABASE_URL': 'x', 'PGPASSWORD': 'p', 'PGPORT': '55439', 'API_ORIGIN': 'http://127.0.0.1:4300',
                    'DJL_STAFF_ORIGIN': 'http://localhost:3001', 'DJL_QA_PUBLISH': '1', 'DJL_LOCAL_DB_PORT': '55439', 'DJL_CLEAN_UI': '1'}
            ports = {'DB': 50010, 'API': 50011, 'WEB': 50012, 'STAFF': 50013}
            base.update(DJL_INSTANCE='preview', DJL_WEB_ORIGIN='https://example.invalid', DJL_TRAVEL_MODE='duffel',
                        DJL_PAYMENT_MODE='stripe', DJL_MEDIA_ROOT='/private/preview', DJL_STRIPE_SECRET_KEY='forbidden')
            env = db.clean_env(base, ports)
            self.assertNotIn('DJL_PLATFORM_ENABLED', env)
            demo = db.clean_env({**base,'DJL_MEDIA_BUCKET':'not-local'}, ports, platform=True)
            self.assertEqual((demo['DJL_PLATFORM_ENABLED'], demo['DJL_DISCOVERY_ENABLED']), ('1','1'))
            self.assertEqual((demo['DJL_TRAVEL_MODE'], demo['DJL_PAYMENT_MODE']), ('mock','mock'))
            self.assertNotIn('DJL_MEDIA_BUCKET', demo)
            self.assertEqual((env['DJL_ENVIRONMENT'],env['DJL_TRAVEL_MODE'],env['DJL_PAYMENT_MODE']),('local','mock','mock'))
            for key in ['DJL_INSTANCE','DJL_WEB_ORIGIN','DJL_MEDIA_ROOT','DJL_STRIPE_SECRET_KEY']:
                self.assertNotIn(key,env)
            for key in ('DATABASE_URL', 'DJL_BACKEND_TEST_DATABASE_URL', 'PGPASSWORD', 'PGPORT', 'API_ORIGIN', 'DJL_STAFF_ORIGIN',
                        'DJL_QA_PUBLISH', 'DJL_CLEAN_UI'):
                self.assertNotIn(key, env, key)
            self.assertEqual([env[f'DJL_LOCAL_{k}_PORT'] for k in ('DB', 'API', 'WEB', 'STAFF')], ['50010', '50011', '50012', '50013'])
            self.assertEqual((env['LC_ALL'], env['PATH'], env['DJL_LOCAL_WEB_MODE']), ('en_CA.UTF-8', '/bin', 'built'))
            self.assertEqual(base['DATABASE_URL'], 'postgresql://x@127.0.0.1:55439/djl_mock')            # input untouched
            with self.assertRaises(SystemExit):
                db.clean_env(base, {**ports, 'DB': 55439})
            # Isolation check on the copy's stack settings.
            copy = Path('/tmp/djl-copy/source')
            good = {'DATABASE_URL': 'postgresql://djl_local:pw@127.0.0.1:50010/djl_mock', 'API_ORIGIN': 'http://127.0.0.1:50011',
                    'DJL_LOCAL_MODE': 'synthetic', 'DJL_DB_SUITES_STATE': str(copy / 'artifacts/local')}
            db.assert_isolated(good, ports, copy)
            for bad in ({'DATABASE_URL': 'postgresql://djl_local:pw@127.0.0.1:55439/djl_mock'}, {'API_ORIGIN': 'http://127.0.0.1:4300'},
                        {'DJL_DB_SUITES_STATE': str(ROOT / 'artifacts/local')}, {'DJL_LOCAL_MODE': 'live'},
                        {'API_ORIGIN': 'http://other.invalid:50011'}, {'DJL_PAYMENT_MODE':'stripe'}):
                with self.assertRaises(SystemExit, msg=str(bad)):
                    db.assert_isolated({**good, **bad}, ports, copy)
            # The child-process settings read the port variables (the old scratch runner read them in-process and
            # computed DATABASE_URL and API_ORIGIN for the live ports).
            self.assertIn("runpy.run_path('infra/local/stack.py')", db.STACK_ENV)
            # Plan: the database steps need migrate; the privacy step needs start; stop is last and always runs.
            steps = db.plan()
            self.assertEqual([s['step'] for s in steps], ['db', 'migrate', 'api-integration-db', 'security-db', 'reviewer-db', 'build',
                                                          'start', 'browser-privacy', 'stop'])
            self.assertTrue(steps[-1].get('always'))
            self.assertEqual({s['step']: s.get('needs') for s in steps if s.get('row')},
                             {'api-integration-db': ['migrate'], 'security-db': ['migrate'], 'reviewer-db': ['migrate'], 'browser-privacy': ['start']})
            self.assertEqual([s['step'] for s in db.plan(privacy=False)], ['db', 'migrate', 'api-integration-db', 'security-db', 'reviewer-db', 'stop'])
            for step in steps:
                self.assertNotRegex(' '.join(step['command']), r'reset-local|clean-check|verify\.py|DJL_QA_PUBLISH')
            # Logs: node --test totals summed, PASS lines and the restore marker kept; the copy's credentials redacted.
            log = ('ℹ tests 24\nℹ pass 24\nℹ fail 0\nISOLATED_RESTORE_VERIFIED\nℹ tests 4\nℹ pass 4\nℹ fail 0\n'
                   'PASS expired finance step-up\n')
            self.assertEqual(db.counts(log), {'nodeTestRuns': 2, 'tests': 28, 'pass': 28, 'fail': 0, 'skipped': 0,
                                              'last': 'PASS expired finance step-up', 'restore': 'ISOLATED_RESTORE_VERIFIED'})
            self.assertEqual(db.counts('nothing'), {})
            self.assertEqual(db.redact('pw=' + 'ab' * 32 + ' ok', ['ab' * 32]), 'pw=[redacted] ok')
            with tempfile.TemporaryDirectory() as work:
                state = Path(work) / 'artifacts/local'
                state.mkdir(parents=True)
                (state / 'db-password').write_text('cd' * 32 + '\n')
                (state / 'api.log').write_text('not a credential\n')
                self.assertEqual(db.copy_secrets(Path(work)), ['cd' * 32])
                first, second = db.evidence_dir(Path(work) / 'ev', 'S'), db.evidence_dir(Path(work) / 'ev', 'S')
                self.assertEqual([first.name, second.name], ['db-suites-S', 'db-suites-S-2'])
            # The two disposable launchers use one source-only policy. Check
            # the actual exclusion behavior as well as the shared import.
            from source_tree import ignore
            self.assertIs(db.ignore, ignore)
            self.assertIn('from source_tree import ignore', (ROOT / 'infra/local/clean-check.py').read_text())
            samples = ['fixtures.mjs', '.env.example', '.env.qa', 'release.jks', 'key.properties',
                       'artifacts', 'outputs', 'node_modules', 'coverage', 'Generated.xcconfig']
            self.assertEqual(ignore(ROOT, samples), samples[2:])
            # The copy's stack settings, computed for real on a scratch tree holding only stack.py (run 1 of the wave 2k
            # db-suites failed here: env() ran before setup() had created the copy's artifacts/local).
            with tempfile.TemporaryDirectory() as work:
                tree = Path(work) / 'source'
                (tree / 'infra/local').mkdir(parents=True)
                shutil.copy2(ROOT / 'infra/local/stack.py', tree / 'infra/local/stack.py')
                settings = db.stack_settings(tree, db.clean_env(os.environ, ports))
                db.assert_isolated(settings, ports, tree)
                self.assertEqual(urlsplit(settings['DATABASE_URL']).port, 50010)
                self.assertTrue((tree / 'artifacts/local/db-password').is_file())
            # node_modules: the Next.js apps get real (cloned) files, since their standalone build copies traced files by
            # their path relative to the copy and a link leads outside it; the others are links. Clone keeps inner links.
            self.assertEqual((db.CLONED_MODULES, db.LINKED_MODULES), (('apps/web', 'apps/staff'), ('services/api', 'tests/browser')))
            with tempfile.TemporaryDirectory() as work:
                source = Path(work) / 'src'
                (source / 'apps/web/node_modules/pkg').mkdir(parents=True)
                (source / 'apps/web/node_modules/pkg/index.js').write_text('x')
                (source / 'apps/web/node_modules/.bin').mkdir()
                (source / 'apps/web/node_modules/.bin/pkg').symlink_to('../pkg/index.js')
                (source / 'tests/browser/node_modules').mkdir(parents=True)
                db.copy_checkout(source, Path(work) / 'copy')
                copied = Path(work) / 'copy'
                self.assertFalse((copied / 'apps/web/node_modules').is_symlink())
                self.assertEqual((copied / 'apps/web/node_modules/pkg/index.js').read_text(), 'x')
                self.assertTrue((copied / 'apps/web/node_modules/.bin/pkg').is_symlink())
                self.assertTrue((copied / 'tests/browser/node_modules').is_symlink())
            # The copy lives at its real path (macOS /var is a link to /private/var).
            work = db.workdir()
            try:
                self.assertEqual(work, work.resolve())
                self.assertTrue(work.is_dir() and work.name.startswith('djl-db-suites-'))
            finally:
                shutil.rmtree(work, ignore_errors=True)
            # Verdict: every step passed, live stack unchanged, nothing left listening, no error, refusal or interruption.
            ok = {'results': [{'step': 'db', 'result': 'pass'}], 'liveUnchanged': True, 'stillListening': []}
            self.assertTrue(db.verdict(ok))
            for bad in ({'results': []}, {'results': [{'step': 'db', 'result': 'skip'}]}, {'liveUnchanged': False},
                        {'stillListening': ['DB 1']}, {'error': 'CalledProcessError: x'}, {'refused': 'x'}, {'interrupted': True}):
                self.assertFalse(db.verdict({**ok, **bad}), bad)
            # --list runs nothing and writes nothing.
            before = sorted(p.name for p in (ROOT / 'artifacts/local/evidence').glob('db-suites-*'))
            done = subprocess.run([sys.executable, str(ROOT / 'infra/local/db-suites.py'), '--list'], capture_output=True, text=True,
                                  timeout=60, env={**os.environ, 'PYTHONDONTWRITEBYTECODE': '1'})
            self.assertEqual(done.returncode, 0, done.stderr)
            self.assertIn('browser-privacy      browser-privacy      node tests/browser/privacy.mjs', done.stdout)
            self.assertEqual(sorted(p.name for p in (ROOT / 'artifacts/local/evidence').glob('db-suites-*')), before)

        def test_db_suites_stops_the_copy_after_a_failure_or_a_signal(self):
            """db-suites.py main(), with the copy, stack and steps faked: the always-run stop step runs, the verdict is
            written and the copy is removed when every step passes (allowed), when a step fails, and when SIGTERM or the
            SIGALRM of a `perl -e 'alarm N; exec @ARGV'` time limit arrives mid-step (denied). Before the wave 2k
            independent review a signal ended Python at once: the copy's PostgreSQL kept running, no summary.json."""
            import signal
            driver = r'''
import importlib.util, os, sys
from pathlib import Path
module, work, mode = sys.argv[1], Path(sys.argv[2]), sys.argv[3]
sys.path.insert(0, str(Path(module).resolve().parent))
spec = importlib.util.spec_from_file_location('djl_db_suites_driven', module)
db = importlib.util.module_from_spec(spec)
spec.loader.exec_module(db)
marks = work / 'marks'
marks.mkdir()
touch = lambda name: [sys.executable, '-c', f'open({str(marks / name)!r}, "w").close()']
secret = 'ab' * 32       # a synthetic credential of the copy, printed by the step that is interrupted
hang = [sys.executable, '-c', f'import os, time; print({secret!r}, flush=True); open({str(marks / "hang")!r}, "w").write(str(os.getpid())); time.sleep(120)']
# A signal while the copy is being stopped: the stop step itself signals db-suites, then finishes its work.
stop_and_signal = [sys.executable, '-c', 'import os, signal, time; os.kill(os.getppid(), signal.SIGTERM); time.sleep(0.5); '
                   f'open({str(marks / "stop")!r}, "w").close()']
db.ROOT = work
db.build_id = lambda folder, env: 'mock-test'
db.live_state = lambda: {'API': 'listening'}
def copy_checkout(source, dest):
    (dest / 'artifacts/local').mkdir(parents=True)
    (dest / 'artifacts/local/db-password').write_text(secret + '\n')
db.copy_checkout = copy_checkout
db.stack_settings = lambda copy, env: {}
db.assert_isolated = lambda settings, ports, copy: None
db.workdir = lambda: (work / 'tmp').mkdir() or work / 'tmp'
db.plan = lambda privacy=True: [
    {'step': 'db', 'command': [sys.executable, '-c', 'raise SystemExit(3)'] if mode == 'fail' else touch('db'), 'timeout': 60},
    {'step': 'api-integration-db', 'row': 'api-integration-db', 'command': hang if mode == 'signal' else touch('suite'),
     'timeout': 300, 'needs': ['db']},
    {'step': 'stop', 'command': stop_and_signal if mode == 'signal-in-stop' else touch('stop'), 'timeout': 60, 'always': True},
]
sys.exit(db.main([]))
'''
            def drive(mode: str, signum=None):
                with tempfile.TemporaryDirectory() as folder:
                    work = Path(folder)
                    (work / 'driver.py').write_text(driver)
                    child = subprocess.Popen([sys.executable, str(work / 'driver.py'), str(ROOT / 'infra/local/db-suites.py'), str(work), mode],
                                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                                             env={**os.environ, 'PYTHONDONTWRITEBYTECODE': '1'})
                    hung = None
                    if signum is not None:
                        deadline = time.monotonic() + 30
                        while not ((work / 'marks/hang').is_file() and (work / 'marks/hang').read_text()) and time.monotonic() < deadline:
                            time.sleep(0.05)
                        hung = int((work / 'marks/hang').read_text())
                        child.send_signal(signum)                 # the db-suites process only, as `kill` or an alarm would
                    try:
                        output, _ = child.communicate(timeout=60)
                    except subprocess.TimeoutExpired:
                        child.kill()
                        output, _ = child.communicate()
                    summaries = list((work / 'artifacts/local/evidence').glob('db-suites-*/summary.json'))
                    logs = {p.name: p.read_text() for p in (work / 'artifacts/local/evidence').glob('db-suites-*/logs/*.log')}
                    summary = json.loads(summaries[0].read_text()) if summaries else None
                    hang_alive = False
                    if hung:
                        try:
                            os.kill(hung, 0)
                            hang_alive = True
                            os.kill(hung, signal.SIGKILL)
                        except ProcessLookupError:
                            pass
                    return (child.returncode, output, summary, sorted(p.name for p in (work / 'marks').iterdir()),
                            (work / 'tmp').exists(), hang_alive, logs)

            code, output, summary, marks, copy_left, _, _ = drive('pass')
            self.assertEqual(code, 0, output)
            self.assertEqual(marks, ['db', 'stop', 'suite'])
            self.assertTrue(summary['passed'] and summary['copyRemoved'] and not copy_left, output)
            code, output, summary, marks, copy_left, _, _ = drive('fail')
            self.assertEqual(code, 1, output)
            self.assertEqual(marks, ['stop'], 'a failed step still stops the copy; its dependants are skipped')
            self.assertEqual((summary['passed'], summary['failed']), (False, ['db', 'api-integration-db']))
            self.assertFalse(copy_left)
            for signum in (signal.SIGTERM, signal.SIGALRM):
                code, output, summary, marks, copy_left, hang_alive, logs = drive('signal', signum)
                name = signal.Signals(signum).name
                self.assertEqual(code, 1, f'{name}: {output}')                # not killed by the signal (-15, -14)
                self.assertIn('stop', marks, f'{name}: the copy was not stopped')
                self.assertIsNotNone(summary, f'{name}: no summary.json')
                self.assertEqual((summary['interrupted'], summary['signals'], summary['passed']), (True, [name], False), name)
                self.assertFalse(copy_left, f'{name}: the copy was left behind')
                self.assertFalse(hang_alive, f'{name}: the interrupted step is still running')
                # The interrupted step is reported as failed, and its log is scrubbed like every other.
                step = next(r for r in summary['results'] if r['step'] == 'api-integration-db')
                self.assertEqual((step['result'], step['exit'], step['reason']), ('fail', None, 'interrupted'), name)
                self.assertIn('[redacted]', logs['api-integration-db.log'], name)
                self.assertNotIn('ab' * 32, ''.join(logs.values()), name)
            # A signal during the cleanup is recorded and fails the run, but never cuts the stop step short.
            code, output, summary, marks, copy_left, _, _ = drive('signal-in-stop')
            self.assertEqual(code, 1, output)
            self.assertEqual(marks, ['db', 'stop', 'suite'], output)
            self.assertEqual((summary['signals'], summary['passed']), (['SIGTERM'], False))
            self.assertEqual(next(r for r in summary['results'] if r['step'] == 'stop')['result'], 'pass')
            self.assertFalse(copy_left)

    result = unittest.TextTestRunner(verbosity=1).run(unittest.defaultTestLoader.loadTestsFromTestCase(RunnerTests))
    return 0 if result.wasSuccessful() else 1


if __name__ == '__main__':
    sys.exit(main())

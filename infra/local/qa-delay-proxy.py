#!/usr/bin/env python3
"""Test-only HTTP proxy in front of the local API, for client journeys that need a slow, failing or conflicting answer.

PM decision 51(b). It forwards every request to the API unchanged, except requests a rule matches. A rule can:
  - hold the request N ms before forwarding it (holdRequestMs); a request whose client gives up during the hold is
    dropped and never reaches the API
  - hold the API's answer N ms before passing it on (holdResponseMs); the API has already acted on the request
  - answer with an injected status instead of forwarding (status: 400-599; 429 and 503 carry Retry-After when
    retryAfter is set; the body is the API's error envelope with the API's own wording for RATE_LIMITED)
  - close the connection with no answer (drop: true), like a lost connection; nothing is forwarded
  - rewrite the answer of POST /v1/bookings to 409 IDEMPOTENCY_CONFLICT or 409 QUOTE_USED with the API's messages
    (rewrite). By default the purchase is forwarded first, so the API books it and only the answer is replaced (the
    log names the status that was replaced); with "forward": false the purchase never reaches the API.
A rule matches on method ("*" by default), path (exact, or a prefix when it ends with "*"; no query) and query values
(every listed key must have exactly that value). The first matching rule with uses left applies; "times" limits its
uses. A use is spent only by a request the proxy forwards or answers (an injected status, a 409 rewrite, or a drop,
whose closed connection is its answer), never by one whose client gave up during a hold; while a matched request is
held its use is reserved, so concurrent requests never exceed "times" (PM decision 57). Rules come from --rules FILE,
read again after every write to the file: each write, even one with identical content, loads the rules afresh and
restarts their use counts. Or from one rule built from the command-line flags. A missing or invalid file at start is an
error; an invalid edit later is logged and the previous rules stay, with their use counts; deleting the file later
clears the rules.

Every answer carries exactly one Server and one Date header: the API's own when it sent them, otherwise the proxy's
(PM decision 57).

  python3 infra/local/qa-delay-proxy.py --port 4399 --rules /path/rules.json
  python3 infra/local/qa-delay-proxy.py --port 4399 --method GET --path /v1/hotels --query refundable=true --status 429 --retry-after 5 --times 1
  rules.json: {"rules": [{"method": "GET", "path": "/v1/cars", "query": {"refundable": "true"}, "holdResponseMs": 8000}]}

Safety: it binds 127.0.0.1 unless --host 0.0.0.0 is given (a physical device on the LAN); no other address is
accepted. The upstream must be a loopback http origin (default API_ORIGIN when it is loopback, else
http://127.0.0.1:4300), so it is never a general proxy. It refuses to listen on the shared stack's ports. The log has
the time, method, path with ids replaced by [id], the rule's action and the status: never a query string, header,
cookie, token or body. The first stdout line is "LISTENING http://<host>:<port> -> <upstream>" (with --port 0 the
port is chosen by the system).
"""
from __future__ import annotations

import argparse, datetime, http.client, json, os, re, select, socket, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qsl, urlsplit

HOSTS = ('127.0.0.1', '0.0.0.0')
LOOPBACK = {'127.0.0.1', 'localhost', '::1'}
SHARED_PORTS = {3000, 3001, 4300, 55439}       # live web, staff, API and PostgreSQL: never listen on them
RULE_KEYS = {'method', 'path', 'query', 'holdRequestMs', 'holdResponseMs', 'status', 'retryAfter', 'drop', 'rewrite',
             'forward', 'times'}
MAX_HOLD_MS = 600_000
MAX_BODY = 1 << 20
HOP_BY_HOP = {'connection', 'keep-alive', 'proxy-authenticate', 'proxy-authorization', 'proxy-connection', 'te', 'trailer',
              'transfer-encoding', 'upgrade', 'content-length'}
# The API's own words (services/api/src/modules/bookings/service.mjs; security/throttle.mjs tooManyRequests;
# http/respond.mjs errorResponse for 5xx). tests/browser/lib/qa-delay-proxy.test.mjs pins them to the API source.
REWRITES = {
    'IDEMPOTENCY_CONFLICT': 'This purchase key already belongs to a different request.',
    'QUOTE_USED': 'This quote already belongs to a booking. Check My Trips.',
}
SERVER_ERROR_MESSAGE = 'The service is temporarily unavailable.'
UUID = re.compile(r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
SAFE_SEGMENT = re.compile(r'^[A-Za-z0-9._~-]{1,64}$')


class ConfigError(ValueError):
    pass


def rate_limited_message(seconds: int | None) -> str:
    if seconds is None:
        return 'Too many requests. Try again later.'
    return f'Too many requests. Try again in {seconds} second{"" if seconds == 1 else "s"}.'


def injected(status: int, retry_after: int | None) -> tuple[dict, dict]:
    """The API-shaped error envelope and headers for an injected status."""
    if status == 429:
        code, message = 'RATE_LIMITED', rate_limited_message(retry_after)
    elif status >= 500:
        code, message = ('PROVIDER_UNAVAILABLE' if status in (502, 503, 504) else 'REQUEST_FAILED'), SERVER_ERROR_MESSAGE
    else:
        code, message = 'QA_INJECTED', 'This action is unavailable.'
    headers = {'Retry-After': str(retry_after)} if retry_after is not None and status in (429, 503) else {}
    return {'error': {'code': code, 'message': message}}, headers


def safe_path(path: str) -> str:
    """The path for the log: no query, UUIDs and unusual segments replaced."""
    segments = UUID.sub('[id]', urlsplit(path).path).split('/')
    return '/'.join(s if not s or s == '[id]' or SAFE_SEGMENT.match(s) else '[x]' for s in segments)[:200] or '/'


def check_rule(rule: object, index: int) -> dict:
    where = f'rule {index + 1}'
    if not isinstance(rule, dict):
        raise ConfigError(f'{where} must be an object')
    unknown = set(rule) - RULE_KEYS
    if unknown:
        raise ConfigError(f'{where} has unknown key(s): {", ".join(sorted(unknown))}')
    method = rule.get('method', '*')
    if not isinstance(method, str) or not re.fullmatch(r'\*|[A-Z]{3,7}', method):
        raise ConfigError(f'{where}: method is "*" or an upper-case HTTP method')
    path = rule.get('path', '*')
    if not isinstance(path, str) or not (path == '*' or path.startswith('/')) or '?' in path:
        raise ConfigError(f'{where}: path starts with "/" (a trailing "*" makes it a prefix) and has no query')
    query = rule.get('query', {})
    if not isinstance(query, dict) or not all(isinstance(k, str) and isinstance(v, str) for k, v in query.items()):
        raise ConfigError(f'{where}: query maps names to exact string values')
    for key in ('holdRequestMs', 'holdResponseMs'):
        value = rule.get(key, 0)
        if not isinstance(value, int) or isinstance(value, bool) or not 0 <= value <= MAX_HOLD_MS:
            raise ConfigError(f'{where}: {key} is a whole number of ms from 0 to {MAX_HOLD_MS}')
    status = rule.get('status')
    if status is not None and (not isinstance(status, int) or isinstance(status, bool) or not 400 <= status <= 599):
        raise ConfigError(f'{where}: status is an error status from 400 to 599')
    retry = rule.get('retryAfter')
    if retry is not None:
        if status not in (429, 503):
            raise ConfigError(f'{where}: retryAfter needs status 429 or 503')
        if not isinstance(retry, int) or isinstance(retry, bool) or not 1 <= retry <= 86_400:
            raise ConfigError(f'{where}: retryAfter is whole seconds from 1 to 86400')
    drop = rule.get('drop', False)
    if not isinstance(drop, bool):
        raise ConfigError(f'{where}: drop is true or false')
    rewrite = rule.get('rewrite')
    forward = rule.get('forward', True)
    if not isinstance(forward, bool):
        raise ConfigError(f'{where}: forward is true or false')
    if 'forward' in rule and rewrite is None:
        raise ConfigError(f'{where}: forward applies to rewrite rules only')
    if rewrite is not None:
        if rewrite not in REWRITES:
            raise ConfigError(f'{where}: rewrite is one of {", ".join(sorted(REWRITES))}')
        if method not in ('*', 'POST') or path not in ('*', '/v1/bookings'):
            raise ConfigError(f'{where}: rewrite applies to POST /v1/bookings only')
        method, path = 'POST', '/v1/bookings'
    if sum(bool(x) for x in (status is not None, drop, rewrite is not None)) > 1:
        raise ConfigError(f'{where}: choose one of status, drop and rewrite')
    if not (rule.get('holdRequestMs') or rule.get('holdResponseMs') or status is not None or drop or rewrite is not None):
        raise ConfigError(f'{where} has no action (holdRequestMs, holdResponseMs, status, drop or rewrite)')
    times = rule.get('times')
    if times is not None and (not isinstance(times, int) or isinstance(times, bool) or times < 1):
        raise ConfigError(f'{where}: times is a whole number of uses, at least 1')
    return {'method': method, 'path': path, 'query': dict(query), 'holdRequestMs': rule.get('holdRequestMs', 0),
            'holdResponseMs': rule.get('holdResponseMs', 0), 'status': status, 'retryAfter': retry, 'drop': drop,
            'rewrite': rewrite, 'forward': forward, 'times': times}


def parse_rules(text: str) -> list[dict]:
    try:
        data = json.loads(text)
    except json.JSONDecodeError as error:
        raise ConfigError(f'rules file is not JSON ({error.msg})') from None
    if not isinstance(data, dict) or set(data) - {'rules'} or not isinstance(data.get('rules', []), list):
        raise ConfigError('rules file is {"rules": [...]}')
    return [check_rule(rule, i) for i, rule in enumerate(data.get('rules', []))]


def matches(rule: dict, method: str, target: str) -> bool:
    parts = urlsplit(target)
    if rule['method'] != '*' and rule['method'] != method:
        return False
    pattern = rule['path']
    if pattern != '*' and not (parts.path.startswith(pattern[:-1]) if pattern.endswith('*') else parts.path == pattern):
        return False
    values = dict(parse_qsl(parts.query, keep_blank_values=True))
    return all(values.get(key) == value for key, value in rule['query'].items())


def describe(rule: dict | None) -> str:
    if rule is None:
        return 'pass'
    bits = []
    if rule['holdRequestMs']:
        bits.append(f'hold-request {rule["holdRequestMs"]}ms')
    if rule['holdResponseMs']:
        bits.append(f'hold-answer {rule["holdResponseMs"]}ms')
    if rule['status'] is not None:
        bits.append(f'inject {rule["status"]}' + (f' Retry-After {rule["retryAfter"]}' if rule['retryAfter'] else ''))
    if rule['drop']:
        bits.append('drop')
    if rule['rewrite']:
        bits.append(f'rewrite 409 {rule["rewrite"]}' + ('' if rule['forward'] else ' (not forwarded)'))
    return ', '.join(bits) or 'match'


def file_signature(path: str):
    """What changes on every write to the rules file (inode, size and both timestamps), or None when it is missing."""
    try:
        info = os.stat(path)
    except FileNotFoundError:
        return None
    return (info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns)


class Use:
    """One matched request's claim on its rule. While the request is held the use is only reserved; commit() spends it
    once the request is forwarded or answered, release() returns it when the client gave up first. Either is final, and
    a claim on rules that have since been reloaded changes nothing."""

    def __init__(self, rules: 'Rules', generation: int, index: int, rule: dict):
        self.rules, self.generation, self.index, self.rule, self.settled = rules, generation, index, rule, False

    def commit(self):
        self.rules.settle(self, spent=True)

    def release(self):
        self.rules.settle(self, spent=False)


class Rules:
    """The active rules, re-read after every write to the file; uses are counted per rule and restart on each load."""

    def __init__(self, path: str | None, fixed: list[dict], log):
        self.path, self.log, self.lock = path, log, threading.Lock()
        self.rules, self.used, self.reserved, self.generation, self.signature = fixed, [0] * len(fixed), [0] * len(fixed), 0, None
        if path:
            self.reload(first=True)

    def load(self, rules: list[dict], note: str):
        self.rules, self.used, self.reserved = rules, [0] * len(rules), [0] * len(rules)
        self.generation += 1
        self.log(f'{note}: {len(rules)} rule(s), use counts reset' + ''.join(
            f'; {i + 1}: {r["method"]} {r["path"]}{" with query" if r["query"] else ""} -> {describe(r)}'
            + (f' x{r["times"]}' if r['times'] else '') for i, r in enumerate(rules)))

    def reload(self, first=False):
        signature = file_signature(self.path)
        if signature is None:
            # A mistyped --rules path must not start a proxy that silently injects nothing (a native journey would
            # then record a slow, failing or conflicting state it never saw). Deleting the file later clears the rules.
            if first:
                raise ConfigError('rules file not found (--rules)') from None
            if self.signature is not None:
                self.signature = None
                self.load([], 'rules file removed, rules cleared')
            return
        if signature == self.signature:
            return
        self.signature = signature
        try:
            with open(self.path, 'rb') as handle:
                raw = handle.read()
        except FileNotFoundError:
            if first:
                raise ConfigError('rules file not found (--rules)') from None
            self.signature = None
            self.load([], 'rules file removed, rules cleared')
            return
        try:
            rules = parse_rules(raw.decode('utf-8'))
        except (ConfigError, UnicodeDecodeError) as error:
            if first:
                raise ConfigError(str(error)) from None
            self.log(f'rules file invalid, keeping the previous rules: {error}')
            return
        # Every write loads the rules afresh, identical content included: re-saving the file re-arms "times".
        self.load(rules, 'rules loaded')

    def pick(self, method: str, target: str) -> Use | None:
        with self.lock:
            if self.path:
                self.reload()
            for index, rule in enumerate(self.rules):
                if matches(rule, method, target) and (rule['times'] is None
                                                       or self.used[index] + self.reserved[index] < rule['times']):
                    self.reserved[index] += 1
                    return Use(self, self.generation, index, rule)
        return None

    def settle(self, use: Use, spent: bool):
        with self.lock:
            if use.settled:
                return
            use.settled = True
            if use.generation != self.generation:
                return                       # the rules were reloaded meanwhile: their counts started again
            self.reserved[use.index] -= 1
            if spent:
                self.used[use.index] += 1


def client_gone(sock: socket.socket) -> bool:
    """True when the client closed its side (EOF or reset). Never consumes request bytes."""
    try:
        readable, _, _ = select.select([sock], [], [], 0)
        if not readable:
            return False
        return sock.recv(1, socket.MSG_PEEK) == b''
    except (OSError, ValueError):
        return True


def wait(ms: int, sock: socket.socket) -> bool:
    """Hold for ms; False as soon as the client goes away."""
    deadline = time.monotonic() + ms / 1000
    while True:
        left = deadline - time.monotonic()
        if left <= 0:
            return not client_gone(sock)
        if client_gone(sock):
            return False
        time.sleep(min(left, 0.05))


def make_handler(upstream: tuple[str, int], rules: Rules, log):
    class Handler(BaseHTTPRequestHandler):
        protocol_version = 'HTTP/1.1'
        server_version = 'djl-qa-delay-proxy'
        sys_version = ''

        def log_message(self, *args):        # the default log prints the full request line (with the query)
            pass

        def version_string(self) -> str:
            return self.server_version

        def body(self) -> bytes | None:
            if 'chunked' in self.headers.get('Transfer-Encoding', '').lower():
                chunks, size = [], 0
                while True:
                    length = int(self.rfile.readline().split(b';', 1)[0].strip() or b'0', 16)
                    if length == 0:
                        while self.rfile.readline() not in (b'\r\n', b'\n', b''):
                            pass
                        break
                    size += length
                    if size > MAX_BODY:
                        raise ValueError('request body too large')
                    chunks.append(self.rfile.read(length))
                    self.rfile.readline()
                return b''.join(chunks)
            length = int(self.headers.get('Content-Length') or 0)
            if length > MAX_BODY:
                raise ValueError('request body too large')
            return self.rfile.read(length) if length else None

        def reply(self, status: int, payload: bytes, headers: list[tuple[str, str]]):
            # Exactly one Server and one Date (PM decision 57): send_response would add the proxy's own next to the
            # API's. The API's first one of each is kept when it sent one; otherwise the proxy's is used.
            self.send_response_only(status)
            kept, passed = {}, []
            for name, value in headers:
                key = name.lower()
                if key in HOP_BY_HOP:
                    continue
                if key in ('server', 'date'):
                    kept.setdefault(key, value)
                else:
                    passed.append((name, value))
            self.send_header('Server', kept.get('server', self.version_string()))
            self.send_header('Date', kept.get('date', self.date_time_string()))
            for name, value in passed:
                self.send_header(name, value)
            self.send_header('Content-Length', str(len(payload)))
            self.send_header('Connection', 'close')
            self.end_headers()
            if self.command != 'HEAD':
                self.wfile.write(payload)
            self.close_connection = True

        def error_reply(self, status: int, envelope: dict, extra: dict):
            payload = json.dumps(envelope).encode()
            headers = [('Content-Type', 'application/json; charset=utf-8'), ('Cache-Control', 'private, no-store'),
                       ('X-Content-Type-Options', 'nosniff'), *extra.items()]
            self.reply(status, payload, headers)

        def target(self) -> str:
            # Only the path and query ever reach the upstream: an absolute-form target is reduced to them.
            parts = urlsplit(self.path)
            return (parts.path or '/') + (f'?{parts.query}' if parts.query else '')

        def forward(self, body: bytes | None) -> tuple[int, list[tuple[str, str]], bytes]:
            headers = {k: v for k, v in self.headers.items() if k.lower() not in HOP_BY_HOP and k.lower() != 'host'}
            headers['Host'] = f'{upstream[0]}:{upstream[1]}'
            if body is not None:
                headers['Content-Length'] = str(len(body))
            connection = http.client.HTTPConnection(*upstream, timeout=120)
            try:
                connection.request(self.command, self.target(), body=body, headers=headers)
                response = connection.getresponse()
                return response.status, response.getheaders(), response.read()
            finally:
                connection.close()

        def handle_any(self):
            label = f'{self.command} {safe_path(self.path)}'
            started = time.monotonic()
            note = lambda text: log(f'{label} {text} ({round((time.monotonic() - started) * 1000)} ms)')
            try:
                body = self.body()
            except (ValueError, OSError):
                self.error_reply(400, {'error': {'code': 'INVALID_REQUEST', 'message': 'This action is unavailable.'}}, {})
                note('refused: unreadable or oversized body')
                return
            use = rules.pick(self.command, self.target())
            try:
                self.apply(use, body, note)
            finally:
                if use:
                    use.release()            # a no-op once committed: only an unanswered request gives its use back

        def apply(self, use: Use | None, body: bytes | None, note):
            """Carry out the matched rule (or pass through). use.commit() marks the moment the request is forwarded
            or answered; returning before it leaves the use unspent (PM decision 57)."""
            rule = use.rule if use else None
            action = describe(rule)
            if rule and rule['holdRequestMs'] and not wait(rule['holdRequestMs'], self.connection):
                note(f'{action}: client gave up during the hold; not forwarded, use not spent')
                self.close_connection = True
                return
            if rule and rule['drop']:
                use.commit()                 # the closed connection is this rule's answer
                note(f'{action}: connection closed with no answer; not forwarded')
                self.close_connection = True
                return
            if rule and rule['status'] is not None:
                envelope, extra = injected(rule['status'], rule['retryAfter'])
                if rule['holdResponseMs'] and not wait(rule['holdResponseMs'], self.connection):
                    note(f'{action}: client gave up; injected answer discarded, use not spent')
                    return
                use.commit()
                self.error_reply(rule['status'], envelope, extra)
                note(f'{action}: answered {rule["status"]} (injected; not forwarded)')
                return
            upstream_status = None
            if not (rule and rule['rewrite'] and not rule['forward']):
                if use:
                    use.commit()             # the API acts on it from here on, whatever the client does next
                try:
                    upstream_status, headers, payload = self.forward(body)
                except OSError as error:
                    self.error_reply(502, {'error': {'code': 'PROVIDER_UNAVAILABLE', 'message': SERVER_ERROR_MESSAGE}}, {})
                    note(f'{action}: upstream unreachable ({type(error).__name__}); answered 502')
                    return
            if rule and rule['holdResponseMs'] and not wait(rule['holdResponseMs'], self.connection):
                note(f'{action}: upstream answered {upstream_status}; client gave up during the hold, answer discarded'
                     + ('' if upstream_status is not None else ', use not spent'))
                return
            if rule and rule['rewrite']:
                use.commit()
                self.error_reply(409, {'error': {'code': rule['rewrite'], 'message': REWRITES[rule['rewrite']]}}, {})
                note(f'{action}: answered 409 {rule["rewrite"]}'
                     + (f' in place of the API\'s {upstream_status}' if upstream_status is not None else ' (not forwarded)'))
                return
            self.reply(upstream_status, payload, headers)
            note(f'{action}: {upstream_status}')

        do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = do_HEAD = do_OPTIONS = handle_any

    return Handler


def loopback_origin(value: str) -> tuple[str, int]:
    parts = urlsplit(value)
    if parts.scheme != 'http' or parts.hostname not in LOOPBACK or parts.path not in ('', '/') or parts.query or parts.username:
        raise ConfigError(f'upstream must be a loopback http origin such as http://127.0.0.1:4300, not {value!r}')
    return ('127.0.0.1' if parts.hostname == 'localhost' else parts.hostname), parts.port or 80


def default_upstream(env=os.environ) -> str:
    origin = env.get('API_ORIGIN', '')
    try:
        loopback_origin(origin)
        return origin
    except ConfigError:
        return 'http://127.0.0.1:4300'


def cli_rule(options) -> list[dict]:
    flags = {'holdRequestMs': options.hold_request_ms, 'holdResponseMs': options.hold_response_ms, 'status': options.status,
             'retryAfter': options.retry_after, 'rewrite': options.rewrite, 'times': options.times}
    rule = {k: v for k, v in flags.items() if v is not None}
    if options.drop:
        rule['drop'] = True
    if options.no_forward:
        rule['forward'] = False
    if not rule:
        if options.method or options.path or options.query:
            raise ConfigError('a matcher (--method, --path, --query) needs an action flag')
        return []
    rule.update({k: v for k, v in (('method', options.method), ('path', options.path)) if v})
    if options.query:
        pairs = [item.split('=', 1) for item in options.query]
        if any(len(pair) != 2 or not pair[0] for pair in pairs):
            raise ConfigError('--query is name=value')
        rule['query'] = dict(pairs)
    return [check_rule(rule, 0)]


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--host', choices=HOSTS, default='127.0.0.1', help='127.0.0.1 (default) or 0.0.0.0 on request')
    parser.add_argument('--port', type=int, default=4399, help='listening port (0: any free port); default 4399')
    parser.add_argument('--upstream', default=None, help='loopback API origin; default API_ORIGIN when loopback, else http://127.0.0.1:4300')
    parser.add_argument('--rules', help='JSON rules file, read again whenever it changes')
    parser.add_argument('--log', help='append the request log here (default stderr)')
    parser.add_argument('--print-config', action='store_true', help='print the resolved address, upstream and rules as JSON and exit (binds nothing)')
    group = parser.add_argument_group('one rule from flags (ignored with --rules)')
    group.add_argument('--method')
    group.add_argument('--path')
    group.add_argument('--query', action='append', metavar='NAME=VALUE')
    group.add_argument('--hold-request-ms', type=int)
    group.add_argument('--hold-response-ms', type=int)
    group.add_argument('--status', type=int)
    group.add_argument('--retry-after', type=int)
    group.add_argument('--drop', action='store_true')
    group.add_argument('--rewrite', choices=sorted(REWRITES))
    group.add_argument('--no-forward', action='store_true', help='with --rewrite: answer 409 without sending the purchase')
    group.add_argument('--times', type=int)
    options = parser.parse_args(argv)

    lock = threading.Lock()

    def log(message: str):
        line = f'{datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z")} {UUID.sub("[id]", message)}\n'
        with lock:
            if options.log:
                with open(options.log, 'a') as handle:
                    handle.write(line)
            else:
                sys.stderr.write(line)
                sys.stderr.flush()

    try:
        upstream_origin = options.upstream or default_upstream()
        upstream = loopback_origin(upstream_origin)
        if not 0 <= options.port <= 65535 or options.port in SHARED_PORTS or options.port == upstream[1]:
            raise ConfigError(f'refusing port {options.port}: it belongs to the shared stack or the upstream')
        fixed = [] if options.rules else cli_rule(options)
        rules = Rules(options.rules, fixed, log)
    except ConfigError as error:
        parser.error(str(error))
    if options.print_config:
        print(json.dumps({'host': options.host, 'port': options.port, 'upstream': f'http://{upstream[0]}:{upstream[1]}',
                          'rulesFile': bool(options.rules), 'rules': rules.rules}, indent=2))
        return 0
    server = ThreadingHTTPServer((options.host, options.port), make_handler(upstream, rules, log))
    server.daemon_threads = True
    host, port = server.server_address[:2]
    print(f'LISTENING http://{host}:{port} -> {upstream_origin.rstrip("/")}', flush=True)
    log(f'listening on {host}:{port}, forwarding to {upstream[0]}:{upstream[1]}'
        + (' (all interfaces, on request)' if host == '0.0.0.0' else ''))
    try:
        server.serve_forever(poll_interval=0.2)
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


if __name__ == '__main__':
    sys.exit(main())

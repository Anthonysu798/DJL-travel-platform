from pathlib import Path
import os, runpy, shutil, socket, subprocess, tempfile, time, urllib.request

root = Path(__file__).resolve().parents[2]
stack = runpy.run_path(root / 'infra/local/stack.py')
source = runpy.run_path(root / 'infra/local/source_tree.py')
if stack['external']():
    raise SystemExit("The delayed-catalog check requires the local mock providers.")
http = urllib.request.build_opener(urllib.request.ProxyHandler({}))

def choose_ports():
    with socket.socket() as a, socket.socket() as b:
        a.bind(('127.0.0.1',0)); b.bind(('127.0.0.1',0))
        return [a.getsockname()[1], b.getsockname()[1]]

def wait_http(port, path, request_timeout=1, budget_seconds=120):
    deadline = time.monotonic() + budget_seconds
    while time.monotonic() < deadline:
        try:
            with http.open(f'http://127.0.0.1:{port}{path}',timeout=request_timeout) as res:
                if res.status == 200: return
        except OSError: time.sleep(.3)
    raise RuntimeError(f'Local delayed fixture unavailable at {path}')

api_port, web_port = choose_ports()
src = """
import { bookingApi } from './services/api/src/server.mjs';
import { mockConfig } from './services/api/src/config.mjs';
import { openDatabase } from './services/api/src/db.mjs';
const config = mockConfig();
const db = openDatabase(config.databaseUrl);
const server = bookingApi(db, config);
server.listen(config.port,'127.0.0.1');
process.on('SIGTERM',()=>server.close(()=>db.end()));
"""
with tempfile.TemporaryDirectory(prefix='djl-review-browser-delay-') as work:
    dst = Path(work)
    web_source = root / 'apps/web'
    checkout = dst / 'apps/web'
    shutil.copytree(web_source, checkout, ignore=source['ignore'])
    (checkout / 'node_modules').symlink_to(web_source / 'node_modules')
    # The navigation guard imports the shared browser session package even
    # on a guest page. Stage it with the client, theme and language assets.
    for package in ('contracts', 'design-tokens', 'i18n', 'browser-session'):
        shutil.copytree(root / 'packages' / package, dst / 'packages' / package,ignore=source['ignore'])
    api_env = {**stack['env'](),'DJL_MOCK_CATALOG_DELAY_MS':'4000','PORT':str(api_port)}
    ui_env = stack['service_env']('web', {**api_env,'API_ORIGIN':f'http://127.0.0.1:{api_port}','NEXT_TELEMETRY_DISABLED':'1'})
    with (dst/'logs.txt').open('w+') as logs:
        api = subprocess.Popen(['node','--input-type=module','-e',src],cwd=root,env=api_env,stdout=logs,stderr=logs)
        web = None
        try:
            wait_http(api_port,'/health')
            web = subprocess.Popen(['node',str(web_source/'node_modules/next/dist/bin/next'),'dev','--webpack','--hostname','127.0.0.1','--port',str(web_port)],cwd=checkout,env=ui_env,stdout=logs,stderr=logs)
            # The home page renders catalog data from the delayed API (4 s a call) and the first dev compile takes
            # about 15 s, so a 1 s probe never sees it answer: give each probe 30 s within the same overall budget.
            wait_http(web_port,'/',request_timeout=30,budget_seconds=180)
            subprocess.run(['node','tests/reviewer/browser-loading.mjs'],cwd=root,
                env={**os.environ,'DJL_REVIEW_WEB_PORT':str(web_port)},check=True)
        finally:
            for process in [web,api]:
                if process is not None:
                    process.terminate()
                    try: process.wait(timeout=10)
                    except subprocess.TimeoutExpired: process.kill();process.wait()

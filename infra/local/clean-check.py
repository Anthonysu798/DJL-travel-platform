"""Reproduce the checkout in a disposable directory and exercise the integrated stack.

This check publishes reviewed evidence: the staff browser runs write under docs/qa/screenshots/staff_web/<batch>
with DJL_QA_PUBLISH=1 set on purpose. DJL_QA_BATCH names the batch; the default is a fresh
clean-stack-<UTC stamp>, so a rerun never stops on an existing batch. A named batch that already holds files
is refused before anything is built. The browser suites publish inside the disposable copy (where the
publish guard recognises docs/qa) and the finished batch is then copied into this checkout's docs/qa. Pass --mobile to also run the
Flutter quality gate (apps/mobile/tool/check.sh) on the disposable copy.
"""
from pathlib import Path
import argparse, datetime, os, re, runpy, shutil, subprocess, tempfile, urllib.request
root=Path(__file__).resolve().parents[2]
from source_tree import ignore
disposable=runpy.run_path(str(root/'infra/local/db-suites.py'))
parser=argparse.ArgumentParser(description=__doc__,formatter_class=argparse.RawDescriptionHelpFormatter)
parser.add_argument('--mobile',action='store_true',help='Also run apps/mobile/tool/check.sh (analyze, tests, coverage gate) on the copy.')
parser.add_argument('--offline',action='store_true',help='Use cached npm and Flutter packages without contacting a registry.')
parser.add_argument('--platform',action='store_true',help='Exercise discovery and account features in local mock mode.')
args=parser.parse_args()
batch=os.environ.get('DJL_QA_BATCH') or 'clean-stack-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%d-%H%M%S')
if not re.fullmatch(r'[a-z0-9-]{1,48}',batch): raise ValueError('Invalid evidence batch name')
published=root/'docs/qa/screenshots/staff_web'/batch
if published.is_symlink() or (published.exists() and any(published.iterdir())):
    raise SystemExit(f'Evidence batch {batch} already holds files; choose a new DJL_QA_BATCH (or unset it for a fresh one).')
print('EVIDENCE_BATCH',batch,flush=True)
with tempfile.TemporaryDirectory(prefix='djl-clean-') as tmp:
    dest=Path(tmp)/'source';shutil.copytree(root,dest,ignore=ignore)
    ports=disposable['choose_ports']()
    env=disposable['clean_env'](os.environ,ports,platform=args.platform)
    if args.offline:
        env.update(npm_config_offline='true', npm_config_update_notifier='false', FLUTTER_SUPPRESS_ANALYTICS='true')
    settings=disposable['stack_settings'](dest,env)
    disposable['assert_isolated'](settings,ports,dest)
    print('CLEAN_BUILD',subprocess.check_output(['python3','infra/local/build-id.py'],cwd=dest,text=True).strip(),flush=True)
    def run(*args): subprocess.run(args,cwd=dest,env=env,check=True)
    def stack(cmd): run('python3','infra/local/stack.py',cmd)
    http=urllib.request.build_opener(urllib.request.ProxyHandler({}))
    try:
        stack('install');stack('generate');stack('check');stack('build');stack('start')
        for key,path in [('API','/health'),('API','/livez'),('API','/readyz'),('WEB','/'),('STAFF','/staff')]:
            with http.open(f"http://127.0.0.1:{ports[key]}{path}",timeout=90) as res:
                assert res.status==200 and len(res.read())>10
                print(f"PASS fresh {key} {path} HTTP {res.status}",flush=True)
        run('python3','infra/local/smoke.py','--fresh-staff-fixtures')
        run('python3','tests/integration/replica-canary.py','--clean-check')
        # The HTTP smoke creates a booking. Its opaque reference remains in the
        # isolated database; compare only aggregate state across a cold restart.
        pg={**env,'PGPASSWORD':(dest/'artifacts/local/db-password').read_text().strip()}
        ledger=['psql','-X','-qAt','-h','127.0.0.1','-p',str(ports['DB']),'-U','djl_local','-d','djl_mock','-c',"SELECT count(*),md5(string_agg(concat_ws('|',id::text,quote_id::text,status,supplier_state,payment_state,risk_state,total_minor::text,version::text),',' ORDER BY id)) FROM travel_bookings"]
        counts=subprocess.check_output(ledger,env=pg)
        stack('stop');stack('start')
        assert counts==subprocess.check_output(ledger,env=pg)
        print("PASS seeded and purchased ledger survived cold restart",flush=True)
        refused=subprocess.run(['python3','infra/local/stack.py','reset-local'],cwd=dest,env={**env,'DATABASE_URL':'external-target'},capture_output=True)
        assert refused.returncode!=0 and b'Unset DATABASE_URL' in refused.stderr
        run('npm','ci','--prefix','tests/browser','--no-audit','--no-fund')
        # stack.py must be loaded with the copy's environment and ports.
        # A runpy import in the parent would see the user's active preview.
        staff_env={**settings,'DJL_CLEAN_UI':'1',
            'DJL_QA_OUTPUT':str(dest/'docs/qa/screenshots/staff_web'/batch),'DJL_QA_PUBLISH':'1','DJL_QA_BATCH':batch}
        disposable['assert_isolated'](staff_env,ports,dest)
        subprocess.run(['node','tests/browser/staff.mjs'],cwd=dest,env=staff_env,check=True)
        subprocess.run(['node','tests/browser/flight-and-retry.mjs'],cwd=dest,env=staff_env,check=True)
        if published.exists() and any(published.iterdir()): raise SystemExit(f'Evidence batch {batch} appeared during the run; not overwriting it.')
        shutil.copytree(dest/'docs/qa/screenshots/staff_web'/batch,published,dirs_exist_ok=True)
        print(f'PASS published staff evidence to docs/qa/screenshots/staff_web/{batch}',flush=True)
        stack('reset-local')
        print('PASS reset refused external target and reseeded disposable checkout',flush=True)
        if args.mobile:
            flutter=os.environ.get('DJL_FLUTTER') or shutil.which('flutter')
            if not flutter: raise SystemExit('--mobile needs the Flutter SDK on PATH or DJL_FLUTTER')
            mobile_env={**env,'PATH':str(Path(flutter).resolve().parent)+os.pathsep+env.get('PATH',''),'FLUTTER_SUPPRESS_ANALYTICS':'true','CI':'true'}
            subprocess.run([flutter,'--suppress-analytics','--no-version-check','pub','get','--enforce-lockfile',
                            *(['--offline'] if args.offline else [])],cwd=dest/'apps/mobile',env=mobile_env,check=True)
            subprocess.run(['sh','tool/check.sh'],cwd=dest/'apps/mobile',env=mobile_env,check=True)
            print('PASS mobile analyze, tests and coverage gate on the disposable copy',flush=True)
    finally: stack('stop')

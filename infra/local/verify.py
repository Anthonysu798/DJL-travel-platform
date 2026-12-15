"""Run local verification suites and save only redacted verdicts and counts."""
import datetime,json,os,platform,re,subprocess,sys
from pathlib import Path
root=Path(__file__).resolve().parents[2];evidence=root/'docs/qa/service-checks.json'
logdir=root/'artifacts/local/verification';logdir.mkdir(parents=True,exist_ok=True,mode=0o700)
def stamp():return datetime.datetime.now(datetime.timezone.utc).isoformat(timespec='seconds')
suites=[
 ('tracker',['python3','infra/local/validate-tracker.py'],'All task IDs, criteria, gates and dependencies resolve without cycles.'),
 ('palette',['python3','packages/design-tokens/verify.py'],'All three clients use the shared palette; text contrast at least 4.5:1 and focus contrast at least 3:1.'),
 ('drift',['python3','packages/contracts/generate.py','--check'],'Checked-in bindings match the published OpenAPI contract.'),
 ('typescript',['apps/web/node_modules/.bin/tsc','--strict','--target','es2022','--moduleResolution','bundler','--module','esnext','--skipLibCheck','--noEmit','packages/contracts/generated/client.ts'],'Generated TypeScript compiles in strict mode.'),
 ('dart',[os.getenv('DJL_DART','dart'),'analyze','packages/contracts/generated/dart'],'Generated Dart models and transport analyze cleanly.'),
 ('providers',['npm','--prefix','services/api','test'],'Mock catalog, split collection, local flight times, return availability and payment token contract.'),
 ('bookings-and-recovery',['python3','tests/integration/run-backend-local.py'],'Real PostgreSQL booking and money invariants plus encrypted recovery, journal replay, retention holds and audit sink recovery.'),
 ('security',['python3','tests/security/run-local.py'],'WebAuthn, permissions, scope, approval, encryption, audit and risk-state assertions.'),
 ('independent-http',['python3','tests/reviewer/run-local.py'],'Independent API role, visibility, binding and canary assertions on a new reviewer database.'),
]
report={'build':json.loads(subprocess.check_output(['python3','infra/local/build-id.py','--json'],cwd=root)),'platform':platform.platform(),'timeUTC':stamp(),'fixture':'Synthetic roles, flights, hotels, separate disposable PostgreSQL databases; fixed clocks inside suites.','executor':'integration lead rerunning owner and independent reviewer suites','runs':[]}
for label,cmd,expected in suites:
    start=stamp();res=subprocess.run(cmd,cwd=root,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True)
    (logdir/(label+'.log')).write_text(res.stdout)
    counts=re.findall(r'(?:ℹ |# )(tests|pass|fail) (\d+)',res.stdout)
    actual='Command returned '+str(res.returncode)
    if counts:actual+='; '+', '.join(key+' '+value for key,value in counts[-3:])
    if 'No issues found!' in res.stdout:actual+='; no issues found'
    row={'suite':label,'command':' '.join(['dart' if i==0 and os.path.basename(arg)=='dart' else arg for i,arg in enumerate(cmd)]),'startedUTC':start,'result':'pass' if res.returncode==0 else 'fail','expected':expected,'actual':actual}
    for line in res.stdout.splitlines():
        if line.startswith('{"code":"ISOLATED_RESTORE_VERIFIED"'):row['restoration']=json.loads(line)
    report['runs'].append(row);print(label,row['result'],actual,flush=True)
    evidence.write_text(json.dumps(report,indent=2)+'\n')
sys.exit(any(r['result']!='pass' for r in report['runs']))

#!/usr/bin/env python3
"""Manage this checkout's isolated PostgreSQL cluster and loopback mock apps."""
from pathlib import Path
import argparse, hashlib, hmac, os, secrets, shlex, shutil, signal, socket, subprocess, sys, tempfile, time

root=Path(__file__).resolve().parents[2]
instance=os.environ.get("DJL_INSTANCE","")
if instance and (len(instance)>40 or not instance.isascii() or not instance.replace("-","").isalnum()):
    sys.exit("Invalid DJL_INSTANCE")
local=root/"artifacts/local"
state=local/"instances"/instance if instance else local
pgdata=state/"postgres"
def load_sandbox():
    # Read settings as data. Never execute shell commands or pass provider keys to a web build.
    folder=local/"provider-secrets"
    source=folder/"sandbox.env"
    def private(p):
        if p.is_symlink() or not p.exists() or p.stat().st_uid!=os.getuid() or p.stat().st_mode & 0o077:
            sys.exit(f"Missing or unsafe sandbox file permissions: {p.name}")
    private(folder)
    private(source)
    fields={"DJL_ENVIRONMENT":"local","DJL_TRAVEL_MODE":"duffel","DJL_PAYMENT_MODE":"stripe",
            "DJL_DUFFEL_BASE_URL":"https://api.duffel.com"}
    for name,file in [("DUFFEL_ACCESS_TOKEN","duffel-access-token"),("STRIPE_SECRET_KEY","stripe-secret-key"),
                      ("STRIPE_WEBHOOK_SECRET","stripe-webhook-secret")]:
        private(folder/file)
        fields["DJL_"+name+"_FILE"]=str(folder/file)
    values={}
    for line in source.read_text().splitlines():
        parts=shlex.split(line,comments=True)
        if not parts: continue
        key,sep,value=parts[0].partition("=")
        if len(parts)!=1 or not sep or key in values: sys.exit("Invalid sandbox settings")
        values[key]=value
    if (any(values.get(k)!=v for k,v in fields.items()) or
        values.keys()-fields.keys()-{"DJL_STRIPE_PUBLISHABLE_KEY","DJL_DUFFEL_STAYS"} or
        not values.get("DJL_STRIPE_PUBLISHABLE_KEY","").startswith("pk_test_") or
        values.get("DJL_DUFFEL_STAYS","off") not in ("on","off")):
        sys.exit("Sandbox requires local Duffel and Stripe test settings")
    os.environ.update(values)

def external():
    return os.getenv("DJL_TRAVEL_MODE","mock")!="mock" or os.getenv("DJL_PAYMENT_MODE","mock")!="mock"

def database_name():
    return "djl_mock_sandbox" if external() else "djl_mock"
def port(name,default):
    value=int(os.environ.get("DJL_LOCAL_"+name+"_PORT",default))
    if not 1024<=value<=65535: sys.exit("Invalid local port")
    return value
dbport=port("DB",55439)
apps={"api":("services/api",port("API",4300)),"web":("apps/web",port("WEB",3000)),"staff":("apps/staff",port("STAFF",3001))}

def run(args,**opts): return subprocess.run(args,check=True,**opts)
def pg_env(base=None):
    """Environment for initdb and pg_ctl. PostgreSQL on macOS refuses to start from a shell with no locale
    ("postmaster became multithreaded during startup"; its hint is to set LC_ALL), and agent or CI shells often
    have none, so when LC_ALL is unset use LANG, else en_US.UTF-8. A set LC_ALL is kept as it is."""
    settings=dict(os.environ if base is None else base)
    if not settings.get("LC_ALL"): settings["LC_ALL"]=settings.get("LANG") or "en_US.UTF-8"
    return settings
def setup():
    state.mkdir(parents=True,exist_ok=True,mode=0o700)
    if state.is_symlink() or state.resolve()!=state: sys.exit("Refusing redirected local state")
def secret(name,initial=None):
    p=state/name
    if p.is_symlink(): sys.exit("Refusing redirected synthetic credential")
    if not p.exists():
        fd, temporary=tempfile.mkstemp(dir=state,prefix=".pending-key-")
        try:
            with os.fdopen(fd,"w") as f:
                f.write(initial if initial is not None else secrets.token_hex(32))
            try: os.link(temporary,p)
            except FileExistsError: pass
        finally: os.unlink(temporary)
    value=p.read_text().strip()
    if len(value)!=64 or not all(c in "0123456789abcdef" for c in value):
        sys.exit("Invalid local synthetic credential")
    return value
def env():
    settings=os.environ.copy()
    legacy=(state/"mock-key").exists() and not (state/"idempotency-key").exists()
    key=secret("mock-key")
    def purpose(name,label):
        initial=hmac.new(bytes.fromhex(key),label.encode(),hashlib.sha256).hexdigest() if legacy else None
        return secret(name,initial)
    settings.update(DJL_LOCAL_IDENTITY_KEY=secret("staff-identity-key"),DJL_IDEMPOTENCY_KEY=purpose("idempotency-key","synthetic-djl-idempotency-v1"),DJL_WEBHOOK_KEY=purpose("webhook-key","synthetic-djl-webhook-v1"),DJL_LOOKUP_KEY=purpose("lookup-key","synthetic-djl-traveler-lookup-v1"))
    settings.update(DATABASE_URL=f"postgresql://djl_local:{secret('db-password')}@127.0.0.1:{dbport}/djl_mock",DJL_MOCK_KEY=key,DJL_LOCAL_MODE="synthetic",API_ORIGIN=f"http://127.0.0.1:{apps['api'][1]}",DJL_STAFF_ORIGIN=f"http://localhost:{apps['staff'][1]}",NEXT_TELEMETRY_DISABLED="1",PGCONNECT_TIMEOUT="4")
    if external():
        settings["DATABASE_URL"]=settings["DATABASE_URL"].rsplit("/",1)[0]+"/"+database_name()
    if instance: settings.setdefault("DJL_MEDIA_ROOT",str(state/"media"))
    return settings
def db():
    setup()
    if not (pgdata/"PG_VERSION").exists():
        if pgdata.exists(): sys.exit("Incomplete database directory; inspect it before retrying.")
        secret("db-password")
        run(["initdb","-D",pgdata,"-U","djl_local","--pwfile",state/"db-password","--auth-host=scram-sha-256","--auth-local=scram-sha-256","--encoding=UTF8","--no-locale"],env=pg_env())
        (pgdata/"postgresql.auto.conf").write_text(f"listen_addresses = '127.0.0.1'\nport = {dbport}\nunix_socket_directories = ''\n")
    if subprocess.run(["pg_ctl","-D",pgdata,"status"],stdout=subprocess.DEVNULL,env=pg_env()).returncode:
        run(["pg_ctl","-D",pgdata,"-l",state/"postgres.log","-w","start"],env=pg_env())
    settings=env();settings["PGPASSWORD"]=secret("db-password")
    base=["-h","127.0.0.1","-p",str(dbport),"-U","djl_local"]
    name=database_name()
    row=subprocess.check_output(["psql",*base,"-d","postgres","-Atc",f"SELECT datname FROM pg_database WHERE datname='{name}'"],env=settings,text=True)
    if not row.strip(): run(["createdb",*base,name],env=settings)
def seed(*,preserve_fixtures=False):
    migrate()
    if not external():
        flags = ["--preserve-fixtures"] if preserve_fixtures else []
        run(["node",root/"infra/local/seed.mjs",*flags],env=env())
    if os.getenv("DJL_PLATFORM_ENABLED")=="1" or os.getenv("DJL_DISCOVERY_ENABLED")=="1":
        run(["node",root/"services/api/scripts/publish-discovery.mjs","bootstrap"],env=env())
def service_env(name,settings):
    if name=="api": return settings
    # Web gateways only need their upstream origin and local build environment.
    keys=["PATH","HOME","TMPDIR","LANG","LC_ALL","API_ORIGIN","DJL_STAFF_ORIGIN","NEXT_TELEMETRY_DISABLED"]
    safe={key:settings[key] for key in keys if key in settings}
    pair = (settings.get("DJL_TRAVEL_MODE", "mock"), settings.get("DJL_PAYMENT_MODE", "mock"))
    safe["DJL_REQUIRE_PROFILE"] = {("mock", "mock"): "mock", ("duffel", "stripe"): "sandbox"}.get(pair, "unavailable")
    if name=="web":
        if settings.get("DJL_MEDIA_ORIGIN"): safe["DJL_MEDIA_ORIGIN"]=settings["DJL_MEDIA_ORIGIN"]
        if settings.get("DJL_PLATFORM_ENABLED")=="1": safe["NEXT_PUBLIC_DJL_PLATFORM"]="1"
        if settings.get("DJL_PAYMENT_MODE")=="stripe": safe["NEXT_PUBLIC_DJL_SANDBOX"]="1"
        if settings.get("DJL_PAYMENT_MODE")=="stripe": safe["DJL_WEB_STRIPE"]="1"
        if settings.get("DJL_TRAVEL_MODE")=="duffel":
            safe["NEXT_PUBLIC_DJL_DUFFEL"]="stays" if settings.get("DJL_DUFFEL_STAYS")=="on" else "flights"
    return safe
def appcmd(name,action,settings):
    folder,port=apps[name]
    run(["npm","run",action],cwd=root/folder,env={**service_env(name,settings),"PORT":str(port)})
def install():
    for folder,_ in apps.values():
        run(["npm","ci","--no-audit","--no-fund"],cwd=root/folder)
def migrate():
    db();appcmd("api","migrate",env())
def alive(name):
    f=state/(name+".pid")
    if not f.exists(): return False
    pid=int(f.read_text())
    try: os.kill(pid,0)
    except ProcessLookupError: return False
    # Verify this PID still owns the service group; never signal a reused process.
    try:
        cmd=subprocess.check_output(["ps","-p",str(pid),"-o","command="],text=True).strip()
        if os.getpgid(pid)!=pid or not ("npm" in cmd or "node" in cmd): return False
        procdir=Path(f"/proc/{pid}/cwd")
        if procdir.exists(): cwd=procdir.resolve()
        else:
            files=subprocess.check_output(["lsof","-a","-p",str(pid),"-d","cwd","-Fn"],text=True)
            cwd=Path(next(line[1:] for line in files.splitlines() if line.startswith("n")))
        return cwd.resolve()==(root/apps[name][0]).resolve()
    except (ProcessLookupError,subprocess.CalledProcessError): return False
def settings_web_built():
    return os.environ.get("DJL_LOCAL_WEB_MODE")=="built"
def serve(name):
    if alive(name): return
    folder,port=apps[name]
    with socket.socket() as s:
        if s.connect_ex(("127.0.0.1",port))==0: sys.exit(f"Port {port} is in use by another process")
    cmd=["npm","run","start"] if name=="api" else ["npm","run","start" if settings_web_built() else "dev","--","--port",str(port)]
    with (state/(name+".log")).open("ab") as log:
        proc=subprocess.Popen(cmd,cwd=root/folder,env={**service_env(name,env()),"PORT":str(port)},stdin=subprocess.DEVNULL,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
    (state/(name+".pid")).write_text(str(proc.pid))
    for _ in range(120):
        if proc.poll() is not None: sys.exit(f"{name} stopped. See artifacts/local/{name}.log")
        with socket.socket() as s:
            if s.connect_ex(("127.0.0.1",port))==0: print(f"{name} on http://127.0.0.1:{port}",flush=True);return
        time.sleep(.5)
    sys.exit(f"{name} startup timed out")
def stop_apps(names):
    for name in names:
        if alive(name):
            pid=int((state/(name+".pid")).read_text());os.killpg(pid,signal.SIGTERM)
            for _ in range(40):
                if not alive(name): break
                time.sleep(.1)
            if alive(name):
                # Some npm wrappers outlive their Next child. Signal only the
                # recorded, cwd-verified service group before attempting restart.
                os.killpg(pid,signal.SIGKILL)
                for _ in range(40):
                    if not alive(name): break
                    time.sleep(.1)
                if alive(name): sys.exit(f"Could not stop this checkout's {name} service")
def stop():
    stop_apps(reversed(apps))
    if (pgdata/"postmaster.pid").exists(): run(["pg_ctl","-D",pgdata,"-m","fast","-w","stop"],env=pg_env())
def qa_cleanup_command(dry_run=False,min_age_minutes=None):
    command=["node",str(root/"infra/local/qa-cleanup-holds.mjs")]
    if dry_run: command.append("--dry-run")
    if min_age_minutes is not None:
        if not 0<=min_age_minutes<=10080: sys.exit("Choose --min-age-minutes from 0 to 10080")
        command+=["--min-age-minutes",str(min_age_minutes)]
    return command
def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action",choices="install db migrate seed retention start api restart-api restart-web stop status reset-local generate check config-check build qa-cleanup-holds".split())
    parser.add_argument("--dry-run",action="store_true",help="qa-cleanup-holds: report what would be declined, change nothing")
    parser.add_argument("--min-age-minutes",type=int,default=None,help="qa-cleanup-holds: only holds at least this old (default 30)")
    parser.add_argument("--probe",action="store_true",help="config-check: also one read-only health call to each sandbox provider")
    parser.add_argument("--sandbox",action="store_true",help="use the isolated Duffel and Stripe test profile")
    parser.add_argument("--preserve-fixtures",action="store_true",help="mock start: initialize missing demo bookings without replacing existing samples")
    options=parser.parse_args();a=options.action
    if options.preserve_fixtures and (a!="start" or options.sandbox):
        parser.error("--preserve-fixtures applies only to local mock start")
    if a!="qa-cleanup-holds" and (options.dry_run or options.min_age_minutes is not None): parser.error("--dry-run and --min-age-minutes apply to qa-cleanup-holds only")
    if a!="config-check" and options.probe: parser.error("--probe applies to config-check only")
    setup()
    if options.sandbox:
        if a not in ("start","api","restart-api","restart-web","config-check","build","migrate","db"):
            parser.error("unsupported sandbox action")
        load_sandbox()
        if a in ("start","api") and any(alive(n) for n in (apps if a=="start" else ["api"])):
            sys.exit("Stop the previous stack before switching profiles.")
    # Refresh the public airport index outside the web process. A supplier outage
    # leaves the previous complete snapshot usable for lookup and maps.
    if options.sandbox and a in ("start", "restart-web", "build"):
        index=root/"packages/travel-data/duffel-airports.json"
        if not index.exists() or time.time()-index.stat().st_mtime>86400:
            result=subprocess.run(["node",root/"services/api/scripts/sync-airports.mjs"])
            if result.returncode and not index.exists(): sys.exit("Airport directory unavailable")
            if result.returncode: print("Using the last successful airport directory import",file=sys.stderr)
    if a=="install": install()
    elif a=="db": db()
    elif a=="migrate": migrate()
    elif a=="seed": seed()
    elif a=="retention": migrate();run(["node",root/"services/api/src/retention.mjs"],env=env())
    elif a in ("api","start"):
        seed(preserve_fixtures=options.preserve_fixtures)
        for name in (apps if a=="start" else ["api"]): serve(name)
    elif a=="restart-api":
        stop_apps(["api"]);seed();serve("api")
    elif a=="restart-web":
        if settings_web_built() and any(not (root/apps[n][0]/".next/BUILD_ID").is_file() for n in ("web","staff")):
            sys.exit("Build both websites before selecting built mode")
        stop_apps(["staff","web"])
        for name in ("web","staff"): serve(name)
    elif a=="stop": stop()
    elif a=="status":
        for name,(_,port) in apps.items():
            with socket.socket() as s: print(name,port,"listening" if s.connect_ex(("127.0.0.1",port))==0 else "stopped")
    elif a=="reset-local":
        if os.getenv("DATABASE_URL"): sys.exit("Unset DATABASE_URL before reset-local")
        if pgdata.is_symlink() or pgdata.resolve()!=state/"postgres" or not (pgdata/"PG_VERSION").is_file(): sys.exit("No owned local cluster")
        stop();shutil.rmtree(pgdata);seed()
    elif a=="generate":
        run(["python3",root/"packages/contracts/build-contract.py"]);run(["python3",root/"packages/contracts/generate.py"])
        run(["python3",root/"packages/design-tokens/generate.py"])
        run(["python3",root/"packages/i18n/generate-help.py"])
    elif a=="build":
        for name in ["web","staff"]: appcmd(name,"build",env())
    elif a=="qa-cleanup-holds":
        # One-shot: decline held bookings left by earlier QA runs (audited, fixture_qa_cleanup): car risk_hold and
        # high_velocity holds of car QA runs, flight and car risk_hold holds of torn-down qa staff runs (PM decisions 52, 65).
        # Never starts, migrates or seeds anything; the database must already be running.
        run(qa_cleanup_command(options.dry_run,options.min_age_minutes),env=env())
    elif a=="config-check":
        # The API configuration check with the environment the stack starts the API with (provider modes, no secrets printed).
        sys.exit(subprocess.run(["node",root/"services/api/src/config/check.mjs",*(["--probe"] if options.probe else [])],env=env()).returncode)
    elif a=="check":
        run(["python3",root/"infra/local/validate-tracker.py"]);run(["python3",root/"packages/contracts/generate.py","--check"])
        run(["python3",root/"packages/design-tokens/verify.py"])
        run(["python3",root/"packages/i18n/generate-help.py","--check"])
if __name__=="__main__": main()

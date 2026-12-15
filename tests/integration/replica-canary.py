"""Verify field encryption against a physical snapshot and a booted local hot standby."""
import argparse, json, os, runpy, secrets, socket, subprocess, tempfile
from pathlib import Path
from urllib.request import Request,build_opener,ProxyHandler
root=Path(__file__).resolve().parents[2];stack=runpy.run_path(root/'infra/local/stack.py')
parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--clean-check',action='store_true',required=True);parser.parse_args()
assert 'djl-clean-' in str(root) and stack['dbport']!=55439,'Run through the isolated clean-check harness'
port=stack['dbport'];origin='http://127.0.0.1:'+str(stack['apps']['api'][1])
http=build_opener(ProxyHandler({}))
def api(method,path,body=None,token=None):
    return json.load(http.open(Request(origin+'/v1/'+path,method=method,data=None if body is None else json.dumps(body).encode(),headers={'Content-Type':'application/json',**({'Authorization':'Bearer '+token} if token else {})}),timeout=6))
canary='Mock Canary '+secrets.token_hex(12);email='privacy.'+secrets.token_hex(12)+'@example.invalid'
profile={'saved':True,'name':canary,'email':email}
owner=api('POST','session',{'alias':'traveler_B','audience':'traveler'})['token']
assert api('PUT','account',profile,owner)==profile and api('GET','account',token=owner)==profile
env={**os.environ,'PGPASSWORD':stack['secret']('db-password')}
base=['-h','127.0.0.1','-U','djl_local']
def pg(p,sql):
    return subprocess.check_output(['psql','-XAtqv','ON_ERROR_STOP=1',*base,'-p',str(p),'-d','djl_mock','-c',sql],env=env).strip()
def scan(folder):
    patterns=[canary.encode(),email.encode()];overlap=max(map(len,patterns))
    count=0
    for parent,_,files in os.walk(folder):
        for filename in files:
            file=Path(parent)/filename
            if not file.is_file() or file.is_symlink():continue
            with file.open('rb') as reader:
                previous=b''
                while chunk:=reader.read(1024*1024):
                    data=previous+chunk
                    assert not any(v in data for v in patterns),'Private canary found in storage'
                    previous=data[-overlap:]
            count+=1
    return count
with tempfile.TemporaryDirectory(prefix='djl-physical-') as temp:
    replica=Path(temp)/'standby'
    subprocess.run(['pg_basebackup',*base,'-p',str(port),'-D',replica,'-R','--wal-method=stream','--checkpoint=fast','--no-sync'],env=env,check=True)
    before=scan(replica)
    with socket.socket() as sock:sock.bind(('127.0.0.1',0));replica_port=sock.getsockname()[1]
    with (replica/'postgresql.auto.conf').open('a') as conf:conf.write(f"\nport = {replica_port}\nlisten_addresses='127.0.0.1'\nunix_socket_directories=''\n")
    subprocess.run(['pg_ctl','-D',replica,'-l',Path(temp)/'standby.log','-w','start'],env=env,check=True)
    try:
        assert pg(replica_port,'SELECT pg_is_in_recovery()')==b't'
        query="SELECT md5(fields::text) FROM sec_accounts WHERE alias='traveler_B'"
        assert pg(replica_port,query)==pg(port,query) and len(pg(replica_port,query))==32
    finally:subprocess.run(['pg_ctl','-D',replica,'-w','-m','fast','stop'],env=env,check=True)
    after=scan(replica)
    print(f'PASS physical heap, index, WAL and backup scan ({before} files), booted read-only replica envelope equality, post-shutdown scan ({after} files), authorized profile round-trip.')
api('PUT','account',{'saved':False},owner);api('DELETE','session',token=owner)

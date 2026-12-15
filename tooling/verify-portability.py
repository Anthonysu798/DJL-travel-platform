#!/usr/bin/env python3
"""Relocate to a fresh host path. No local DB, env, private assets or dependency folders are copied."""
import os, shutil, subprocess, tempfile, sys
from pathlib import Path
source=Path(__file__).resolve().parents[1]
exclude=shutil.ignore_patterns('.git','node_modules','build','.dart_tool','.next','.symlinks','Pods','ephemeral','DerivedData','coverage','artifacts','outputs','*.tsbuildinfo','.env*','*.xcuserstate','xcuserdata','local.properties','Generated.xcconfig','flutter_export_environment.sh','*.jks','*.p12','*.key','key.properties','*.mobileprovision','.flutter-plugins*','__pycache__')
def stage(root):
    for rel in ['packages','tests','tooling','services/api','infra','apps/mobile','apps/travel_host','apps/web','apps/staff']:
        shutil.copytree(source/rel,root/rel,ignore=exclude,symlinks=True)
    for f in root.rglob('*'):
        if f.is_symlink() and not f.resolve().is_relative_to(root): raise RuntimeError('External symlink '+str(f.relative_to(root)))
    for f in ['.nvmrc','PRD.json']:
        shutil.copyfile(source/f,root/f)
def check(root):
    def run(path,*args):
        subprocess.run(args,cwd=root/path,check=True)
    run('.',sys.executable,'-B','packages/contracts/build-contract.py','--check')
    run('.',sys.executable,'-B','packages/contracts/generate.py','--check')
    run('.','node','services/api/scripts/publish-discovery.mjs','preview')
    run('services/api','npm','ci','--offline','--ignore-scripts','--no-audit','--no-fund')
    run('services/api','node','--input-type=module','-e',"await import('./src/server.mjs')")
    for app in ('apps/mobile','apps/travel_host'):
        run(app,'flutter','pub','get','--offline')
        run(app,'flutter','build','bundle','--debug','--no-pub')
    run('apps/travel_host','flutter','test','--no-pub','-r','expanded')
    run('.','node','--test','tests/contract/platform-examples.test.mjs')
    if '--web' in sys.argv:
        for app in ('apps/web','apps/staff'):
            run(app,'npm','ci','--offline','--ignore-scripts','--no-audit','--no-fund')
            run(app,'npm','run','typecheck')
            subprocess.run(['npm','run','build'],cwd=root/app,check=True,
                           env={**{k:os.environ[k] for k in ('PATH','HOME','TMPDIR') if k in os.environ},
                                'NEXT_TELEMETRY_DISABLED':'1','NEXT_PUBLIC_DJL_PLATFORM':'1'})
            print('PASS nested build',app,flush=True)
if __name__=='__main__':
    with tempfile.TemporaryDirectory(prefix='djl-host-') as tmp:
        root=Path(tmp)/'Sample Shop'/'products'/'travel'
        stage(root)
        check(root)
        print('PASS nested Flutter bundles, host isolation, contract generation and catalog preview')

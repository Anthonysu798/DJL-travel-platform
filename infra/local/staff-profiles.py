"""Provision dedicated visible Chromium QA sessions for eligible, unenrolled synthetic aliases."""
from pathlib import Path
import os,runpy,sys
root=Path(__file__).resolve().parents[2]
stack=runpy.run_path(root/'infra/local/stack.py')
os.chdir(root)
os.execvpe('node',['node','tests/browser/staff-profiles.mjs',*sys.argv[1:]],stack['env']())

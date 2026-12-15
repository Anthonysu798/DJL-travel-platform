#!/usr/bin/env python3
"""Provision, inspect or retire additive qa_<run>_* staff aliases on the running local stack.

Never touches seeded aliases, their passkeys or schema. Recovery codes are not printed.
  python3 infra/local/qa-staff.py dry-run
  python3 infra/local/qa-staff.py provision
  python3 infra/local/qa-staff.py cars [RUN]       add a held and a refund-outage qa car rental to the run
  python3 infra/local/qa-staff.py status [RUN]
  python3 infra/local/qa-staff.py teardown [RUN]   decline the run's held flight and car risk_hold, then deactivate it
  python3 infra/local/qa-staff.py list
"""
from pathlib import Path
import argparse, os, re, runpy, sys

root = Path(__file__).resolve().parents[2]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('command', choices=['dry-run', 'provision', 'cars', 'status', 'teardown', 'list'])
    parser.add_argument('run', nargs='?', help='6-hex QA run id (defaults to the last provisioned run)')
    parser.add_argument('--dry-run', dest='dry', action='store_true', help='Same as the dry-run command')
    args = parser.parse_args()
    command = 'dry-run' if args.dry else args.command
    if args.run and not re.fullmatch(r'[0-9a-f]{6}', args.run):
        sys.exit('A QA run id is exactly 6 lowercase hex characters.')
    if args.run and command not in ('status', 'teardown', 'cars'):
        sys.exit('Only status, teardown and cars take a run id.')
    # Read-only use of the stack helper: it supplies the local synthetic environment and never starts services here.
    stack = runpy.run_path(str(root / 'infra/local/stack.py'))
    env = {**stack['env'](), 'PYTHONDONTWRITEBYTECODE': '1'}
    os.chdir(root)
    os.execvpe('node', ['node', 'infra/local/qa-staff.mjs', command, *([args.run] if args.run else [])], env)


if __name__ == '__main__':
    main()

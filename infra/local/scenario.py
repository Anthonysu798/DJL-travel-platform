"""Set an isolated UI fault using the local operator environment, with no HTTP control endpoint."""
import argparse, runpy, subprocess, uuid
from pathlib import Path
root=Path(__file__).resolve().parents[2];stack=runpy.run_path(root/'infra/local/stack.py')
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('action',choices=['repeat-callback','expire-held-quote','refund-outage','restore-refunds','arm-response-loss','idle-staff-session','supersede-refund'])
parser.add_argument('target');args=parser.parse_args()
if args.action=='arm-response-loss':
    if args.target not in ('traveler_A','traveler_B'):parser.error('Specify a synthetic traveler alias')
elif args.action=='idle-staff-session':
    if args.target not in ('support','support_peer','manager','finance','risk_analyst','admin_A','admin_B','auditor'):parser.error('Specify a seeded synthetic staff alias')
else: args.target=str(uuid.UUID(args.target))
subprocess.run(['node',root/'infra/local/scenario.mjs',args.action,args.target],env=stack['env'](),check=True)

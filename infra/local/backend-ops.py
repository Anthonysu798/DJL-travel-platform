#!/usr/bin/env python3
"""Encrypted backup and guarded restore for the checkout's synthetic database."""
from pathlib import Path
import argparse
import re
import runpy
import subprocess
from urllib.parse import urlsplit, urlunsplit

root = Path(__file__).resolve().parents[2]
stack = runpy.run_path(root / "infra/local/stack.py")
parser = argparse.ArgumentParser(description=__doc__)
commands = parser.add_subparsers(dest="action", required=True)
commands.add_parser("backup").add_argument("label")
restore = commands.add_parser("restore")
restore.add_argument("label")
restore.add_argument("target", help="New isolated database suffix")
commands.add_parser("check").add_argument("--target", help="Check a specific restored database")
args = parser.parse_args()

def valid_component(value):
    if not re.fullmatch(r"[a-z0-9_]{1,32}", value):
        parser.error("Labels and target suffixes must use 1 to 32 lower-case letters, digits or underscores.")
    return value

stack["setup"]()
env = stack["env"]()
command = ["node", root / "infra/local/backend-ops.mjs", args.action]
if args.action in ("backup", "restore"):
    label = valid_component(args.label)
    folder = stack["state"] / "backups"
    folder.mkdir(mode=0o700, exist_ok=True)
    if folder.is_symlink() or folder.resolve() != folder:
        parser.error("Refusing redirected local backups.")
    backup = folder / (label + ".djl.enc")
    if backup.is_symlink():
        parser.error("Refusing a redirected backup file.")
    if args.action == "restore" and not backup.is_file():
        parser.error("The encrypted backup file is unavailable.")
    command.append(backup)
    key_file = stack["state"] / "backup-key"
    if key_file.is_symlink() or (args.action == "restore" and not key_file.is_file()):
        parser.error("The original local backup key is unavailable.")
    env["DJL_BACKUP_KEY"] = stack["secret"]("backup-key")
if args.action in ("restore", "check") and args.target:
    name = "djl_mock_restore_" + valid_component(args.target)
    source = urlsplit(env["DATABASE_URL"])
    env["DJL_BACKEND_TARGET_URL"] = urlunsplit(source._replace(path="/" + name))
    if args.action == "restore":
        env["PGPASSWORD"] = stack["secret"]("db-password")
        create = subprocess.run(["createdb", "-h", "127.0.0.1", "-p", str(stack["dbport"]), "-U", "djl_local", name], env=env)
        if create.returncode:
            raise SystemExit(create.returncode)
raise SystemExit(subprocess.run(command, cwd=root, env=env).returncode)

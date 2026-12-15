#!/usr/bin/env python3
"""Run defensive assertions against a disposable loopback mock database."""
from pathlib import Path
import runpy
import secrets
import subprocess
from urllib.parse import urlsplit, urlunsplit

root = Path(__file__).resolve().parents[2]
stack = runpy.run_path(root / "infra/local/stack.py")
env = stack["env"]()
parts = urlsplit(env["DATABASE_URL"])
name = "djl_mock_security_" + secrets.token_hex(4)
env["PGPASSWORD"] = stack["secret"]("db-password")
env["DJL_SECURITY_TEST_DATABASE_URL"] = urlunsplit(parts._replace(path="/" + name))
args = ["-h", "127.0.0.1", "-p", str(stack["dbport"]), "-U", "djl_local"]
subprocess.run(["createdb", *args, name], check=True, env=env)
try:
    subprocess.run(["node", "--test", "tests/security/controls.test.mjs"], check=True, cwd=root, env=env)
finally:
    subprocess.run(["dropdb", *args, name], check=True, env=env)

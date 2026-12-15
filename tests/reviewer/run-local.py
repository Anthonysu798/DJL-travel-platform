#!/usr/bin/env python3
"""Run the reviewer's access and leakage checks in a disposable loopback database."""
import runpy
import secrets
import subprocess
from pathlib import Path
from urllib.parse import urlsplit, urlunsplit

root = Path(__file__).resolve().parents[2]
stack = runpy.run_path(root / "infra/local/stack.py")
env = stack["env"]()
db = "djl_mock_reviewer_" + secrets.token_hex(6)
parts = urlsplit(env["DATABASE_URL"])
env["DATABASE_URL"] = urlunsplit(parts._replace(path="/" + db))
env["PGPASSWORD"] = stack["secret"]("db-password")
pg = ["-h", "127.0.0.1", "-p", str(stack["dbport"]), "-U", "djl_local"]
subprocess.run(["createdb", *pg, db], check=True, env=env)
try:
    subprocess.run(["node", "--test", "tests/reviewer/access.test.mjs"], check=True, cwd=root, env=env)
finally:
    subprocess.run(["dropdb", *pg, db], check=True, env=env)

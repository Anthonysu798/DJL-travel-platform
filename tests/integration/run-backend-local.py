#!/usr/bin/env python3
"""Run booking integration and encrypted restore against isolated mock databases."""
from pathlib import Path
import runpy
import secrets
import subprocess
from urllib.parse import urlsplit, urlunsplit

root = Path(__file__).resolve().parents[2]
stack = runpy.run_path(root / "infra/local/stack.py")
env = stack["env"]()
parts = urlsplit(env["DATABASE_URL"])
env["PGPASSWORD"] = stack["secret"]("db-password")
suffix = secrets.token_hex(4)
db_names = {
    "integration": f"djl_mock_backend_{suffix}",
    "source": f"djl_mock_backend_source_{suffix}",
    "restore": f"djl_mock_restore_{suffix}",
    "seed": f"djl_mock_seed_{suffix}",
}
args = ["-h", "127.0.0.1", "-p", str(stack["dbport"]), "-U", "djl_local"]
created = []
try:
    for name in db_names.values():
        subprocess.run(["createdb", *args, name], check=True, env=env)
        created.append(name)
    env["DJL_BACKEND_TEST_DATABASE_URL"] = urlunsplit(parts._replace(path="/" + db_names["integration"]))
    subprocess.run(["npm", "--prefix", "services/api", "run", "test:integration"], check=True, cwd=root, env=env)
    env["DJL_BACKEND_TEST_DATABASE_URL"] = urlunsplit(parts._replace(path="/" + db_names["source"]))
    env["DJL_BACKEND_RESTORE_DATABASE_URL"] = urlunsplit(parts._replace(path="/" + db_names["restore"]))
    subprocess.run(["npm", "--prefix", "services/api", "run", "test:restore"], check=True, cwd=root, env=env)
    env["DJL_SEED_TEST_DATABASE_URL"] = urlunsplit(parts._replace(path="/" + db_names["seed"]))
    subprocess.run(["npm", "--prefix", "services/api", "run", "test:seed"], check=True, cwd=root, env=env)
    # The platform test uses a private Unix socket, never this cluster.
    subprocess.run(["npm", "--prefix", "services/api", "run", "test:platform"], check=True, cwd=root, env=env)
finally:
    for name in created:
        subprocess.run(["dropdb", *args, name], check=True, env=env)

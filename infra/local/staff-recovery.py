#!/usr/bin/env python3
"""Display a one-use code in an operator terminal for a synthetic staff alias."""
from pathlib import Path
import runpy
import subprocess
import sys

local = Path(__file__).resolve().parent
if len(sys.argv) != 2 or not sys.stdout.isatty():
    sys.exit("Usage in an interactive terminal: python3 infra/local/staff-recovery.py STAFF_ALIAS")

stack = runpy.run_path(local / "stack.py")
subprocess.run(["node", local / "staff-recovery.mjs", sys.argv[1]], env=stack["env"](), check=True)

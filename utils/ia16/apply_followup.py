#!/usr/bin/env python3
"""Compatibility entry point for the established branch-only matrix executor."""
from pathlib import Path

script = Path(__file__).with_name("apply_core_completion.py")
code = compile(script.read_text(), str(script), "exec")
exec(code, {"__name__": "__main__", "__file__": str(script)})

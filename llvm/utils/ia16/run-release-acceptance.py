#!/usr/bin/env python3
"""Run every IA-16 release gate against one clean, pinned checkout."""
from __future__ import annotations

import sys
from pathlib import Path

_MODULE_DIR = Path(__file__).resolve().parent
if str(_MODULE_DIR) not in sys.path:
    sys.path.insert(0, str(_MODULE_DIR))

from _ia16_release_acceptance import main

__all__ = ["main"]

if __name__ == "__main__":
    raise SystemExit(main())

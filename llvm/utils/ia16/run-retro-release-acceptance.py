#!/usr/bin/env python3
"""Run the expanded IA-16/Pentium/MMX acceptance matrix."""
from __future__ import annotations

import importlib.util
import math
import sys
from pathlib import Path

_MODULE_DIR = Path(__file__).resolve().parent
if str(_MODULE_DIR) not in sys.path:
    sys.path.insert(0, str(_MODULE_DIR))

import _ia16_release_acceptance as implementation
import _ia16_release_acceptance_core as core

RETRO_CPUS = [
    "8086",
    "80186",
    "80286",
    "80386",
    "80486",
    "80586",
    "pentium-mmx",
]

core.MATRIX["cpus"] = list(RETRO_CPUS)
core.MATRIX_CELLS = math.prod(len(values) for values in core.MATRIX.values())
implementation.MATRIX = core.MATRIX
implementation.MATRIX_CELLS = core.MATRIX_CELLS


def _load_entry_module():
    path = _MODULE_DIR / "run-release-acceptance.py"
    spec = importlib.util.spec_from_file_location("_ia16_release_entry", path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load release runner: {path}")
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


_entry = _load_entry_module()


def _has_matrix_script(argv: list[str]) -> bool:
    return any(
        argument == "--matrix-script" or argument.startswith("--matrix-script=")
        for argument in argv
    )


def main(argv: list[str] | None = None) -> int:
    arguments = list(sys.argv[1:] if argv is None else argv)
    if not _has_matrix_script(arguments):
        source = _MODULE_DIR.parents[2].resolve()
        arguments.extend(
            ["--matrix-script", str(source / "ia16-tests/run-retro-matrix.py")]
        )
    return _entry.main(arguments)


if __name__ == "__main__":
    raise SystemExit(main())

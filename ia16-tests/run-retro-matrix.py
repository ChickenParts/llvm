#!/usr/bin/env python3
"""Run the IA-16 matrix through the Pentium and Pentium-MMX floors."""
from __future__ import annotations

import importlib.util
import sys
from pathlib import Path

RETRO_CPUS = (
    "8086",
    "80186",
    "80286",
    "80386",
    "80486",
    "80586",
    "pentium-mmx",
)
_MMX_CPUS = frozenset(("pentium-mmx", "pentium_mmx"))


def rewrite_clang_command(command: list[str]) -> None:
    """Enable the MMX dogfood corpus for native Pentium-MMX compiler cells.

    Clang accepts the Pentium-MMX CPU spellings directly. The matrix therefore
    leaves the declared CPU untouched and adds only the corpus switch that
    forces representative MMX code in hardware-floating-point cells.
    """
    if not command:
        return
    executable = Path(command[0]).name.lower()
    if executable not in {"clang", "clang.exe"}:
        return

    for index, argument in enumerate(command[1:], start=1):
        if not argument.startswith("-mcpu="):
            continue
        if argument.partition("=")[2] not in _MMX_CPUS:
            return
        if "-msoft-float" in command or "-DIA16_MATRIX_USE_MMX=1" in command:
            return
        command.insert(index + 1, "-DIA16_MATRIX_USE_MMX=1")
        return


def _load_base_module():
    path = Path(__file__).resolve().with_name("run-matrix.py")
    spec = importlib.util.spec_from_file_location("_ia16_base_matrix", path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load matrix runner: {path}")
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


_base = _load_base_module()
_base.DEFAULT_CPUS = RETRO_CPUS
_original_run_capture = _base.run_capture


def _run_capture(command: list[str], timeout: int):
    rewrite_clang_command(command)
    return _original_run_capture(command, timeout)


_base.run_capture = _run_capture


def main(argv: list[str] | None = None) -> int:
    return _base.main(argv)


if __name__ == "__main__":
    raise SystemExit(main())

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
_PENTIUM_CPUS = frozenset(
    ("80586", "i586", "pentium", "pentium-mmx", "pentium_mmx")
)
_MMX_CPUS = frozenset(("pentium-mmx", "pentium_mmx"))
_SYSTEM_DOGFOOD_HEADER = Path(__file__).resolve().with_name(
    "matrix-pentium-dogfood.h"
)
_MMX_DOGFOOD_HEADER = Path(__file__).resolve().with_name(
    "matrix-mmx-dogfood.h"
)


def _append_include(command: list[str], additions: list[str], header: Path) -> None:
    value = str(header)
    if value not in command:
        additions.extend(("-include", value))


def augment_clang_command(command: list[str]) -> None:
    """Make Pentium cells exercise public system and MMX interfaces."""
    if not command:
        return
    executable = Path(command[0]).name.lower()
    if executable not in {"clang", "clang.exe"}:
        return

    for index, argument in enumerate(command[1:], start=1):
        if not argument.startswith("-mcpu="):
            continue
        cpu = argument.partition("=")[2]
        if cpu not in _PENTIUM_CPUS:
            return

        additions: list[str] = []
        if "-DIA16_MATRIX_USE_PENTIUM=1" not in command:
            additions.append("-DIA16_MATRIX_USE_PENTIUM=1")
        _append_include(command, additions, _SYSTEM_DOGFOOD_HEADER)

        if cpu in _MMX_CPUS and "-msoft-float" not in command:
            if "-DIA16_MATRIX_USE_MMX=1" not in command:
                additions.append("-DIA16_MATRIX_USE_MMX=1")
            _append_include(command, additions, _MMX_DOGFOOD_HEADER)

        command[index + 1 : index + 1] = additions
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
    augment_clang_command(command)
    return _original_run_capture(command, timeout)


_base.run_capture = _run_capture


def main(argv: list[str] | None = None) -> int:
    for header in (_SYSTEM_DOGFOOD_HEADER, _MMX_DOGFOOD_HEADER):
        if not header.is_file():
            raise FileNotFoundError(f"retro dogfood header is missing: {header}")
    return _base.main(argv)


if __name__ == "__main__":
    raise SystemExit(main())

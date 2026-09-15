#!/usr/bin/env python3
"""Lane matrix for the bounded private-stack ISR runtime fixture.

The default matrix is:

    optimization (O0 / O2 / Oz)
  x memory_model (tiny / small)
  x incoming old-stack pointer variant (ordinary even, odd, 0xfffe, 0xffff)

That yields 3 * 2 * 4 = 24 lanes.  Lane selection is deliberately
independent of any compiler: this module only imports the standard library,
so the selector can be audited and exercised before the completed compiler
build is supplied by the caller.
"""

from __future__ import annotations

import json
import sys

OPTIMIZATIONS = ("O0", "O2", "Oz")
MEMORY_MODELS = ("tiny", "small")

# Incoming old-stack SP variants.  The wrapped/odd values exercise the
# per-word 16-bit wrap at the ordinary boundary and at 0xfffe / 0xffff plus an
# odd offset, matching the runtime contract's explicit wrap coverage.
STACK_POINTERS = (
    {"name": "ordinary", "sp": "0x0ffc", "value": 4092},
    {"name": "odd", "sp": "0x0ffd", "value": 4093},
    {"name": "wrapped-fffe", "sp": "0xfffe", "value": 65534},
    {"name": "wrapped-ffff", "sp": "0xffff", "value": 65535},
)


def _lane_id(opt: str, mm: str, sp_name: str, negative: bool) -> str:
    suffix = "-negative" if negative else ""
    return f"{opt.lower()}-{mm}-{sp_name}{suffix}"


def _make_lane(opt: str, mm: str, sp: dict, negative: bool) -> dict:
    return {
        "id": _lane_id(opt, mm, sp["name"], negative),
        "optimization": opt,
        "memory_model": mm,
        "stack_pointer": sp["sp"],
        "stack_pointer_value": sp["value"],
        "stack_pointer_name": sp["name"],
        "negative_control": negative,
        "target": "ia16",
        "arch": "8086",
        "timeout_seconds": 20,
        "source": "negative_control.c" if negative else "handler.c",
    }


def select_lanes(
    optimization: str | None = None,
    memory_model: str | None = None,
    stack_pointer: str | None = None,
    negative_control: bool = False,
) -> list[dict]:
    """Return the requested lanes.

    ``optimization`` matches ``O0``/``O2``/``Oz`` (case-insensitive).
    ``memory_model`` matches ``tiny``/``small``.
    ``stack_pointer`` matches either the symbolic name (``ordinary``,
    ``odd``, ``wrapped-fffe``, ``wrapped-ffff``) or the literal hex form
    (``0x0ffc``, ``0x0ffd``, ``0xfffe``, ``0xffff``).
    ``negative_control`` forces the negative-control source per lane.
    """
    lanes: list[dict] = []

    def norm(value: str | None) -> str | None:
        return value.strip().lower() if value else None

    opt_n = norm(optimization)
    mm_n = norm(memory_model)
    sp_n = norm(stack_pointer)

    for opt in OPTIMIZATIONS:
        if opt_n is not None and opt.lower() != opt_n:
            continue
        for mm in MEMORY_MODELS:
            if mm_n is not None and mm != mm_n:
                continue
            for sp in STACK_POINTERS:
                if sp_n is not None and sp_n not in (sp["name"], sp["sp"].lower()):
                    continue
                lanes.append(_make_lane(opt, mm, sp, negative_control))
    return lanes


def _main(argv: list[str]) -> int:
    if len(argv) == 2 and argv[1] == "--list-lanes":
        print(json.dumps(select_lanes(), sort_keys=True))
        return 0
    sys.stderr.write(
        "usage: lanes.py --list-lanes\n"
        "       lanes.py [--optimization O] [--memory-model M] "
        "[--stack-pointer SP] [--negative-control]\n"
    )
    return 2


if __name__ == "__main__":
    raise SystemExit(_main(sys.argv))

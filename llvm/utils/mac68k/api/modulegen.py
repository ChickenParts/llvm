#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Generate a classic Mac manager header, reference, and ABI manifest."""

from __future__ import annotations

import argparse
import pathlib
import sys
from collections.abc import Sequence

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

from mac68k_modulegen import (  # noqa: E402
    LoadedModule,
    ModuleError,
    check_outputs,
    load_module,
    render_outputs,
    validate_module,
    write_outputs,
)
from mac68k_modulegen.render import render_abi  # noqa: E402


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=pathlib.Path,
                        default=pathlib.Path(__file__).resolve().parents[1])
    parser.add_argument("--module", required=True)
    parser.add_argument("command", choices=("validate", "generate", "check", "dump"))
    args = parser.parse_args(argv)
    try:
        loaded = load_module(args.root.resolve(), args.module)
        outputs = render_outputs(loaded)
        if args.command == "validate":
            print(f"{loaded.module_id}: {len(loaded.routines)} routines, {len(outputs)} outputs")
        elif args.command == "generate":
            write_outputs(loaded, outputs)
            print("\n".join(str(loaded.root / path) for path in outputs))
        elif args.command == "check":
            check_outputs(loaded, outputs)
            print(f"{loaded.module_id}: generated outputs are current")
        else:
            print(render_abi(loaded), end="")
    except ModuleError as error:
        print(f"llvm-mac68k-modulegen: error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

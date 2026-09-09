#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Installed entry point for whole classic Macintosh SDK tooling."""

from __future__ import annotations

import pathlib
import sys
from collections.abc import Sequence


def _print_help(sdk_cli: object) -> None:
    parser = sdk_cli.build_parser()
    print(parser.format_help().rstrip())
    print(
        "\nAdditional command:\n"
        "  diff BASELINE CURRENT   compare generated unsupported.json ledgers\n"
        "\nRun 'llvm-mac68k-sdk diff --help' for comparison and "
        "regression-gate options."
    )


def main(argv: Sequence[str] | None = None) -> int:
    arguments = list(argv if argv is not None else sys.argv[1:])
    api_directory = pathlib.Path(__file__).resolve().parent / "api"
    sys.path.insert(0, str(api_directory))

    if arguments[:1] == ["diff"]:
        from mac68k_importer.sdk_gap import main as diff_main

        return diff_main(arguments[1:])

    # Keep the mature command parser and import pipeline in sdk_cli while the
    # final output policy remains a small composable generator layer.
    from mac68k_importer import sdk_cli
    from mac68k_importer.sdkgen_ledger import generate_from_path

    sdk_cli.generate_from_path = generate_from_path
    if arguments in (["--help"], ["-h"]):
        _print_help(sdk_cli)
        return 0
    return sdk_cli.main(arguments)


if __name__ == "__main__":
    raise SystemExit(main())

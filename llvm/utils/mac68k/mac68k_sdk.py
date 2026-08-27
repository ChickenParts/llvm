#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Installed entry point for whole classic Macintosh SDK generation."""

from __future__ import annotations

import pathlib
import sys
from collections.abc import Sequence


def main(argv: Sequence[str] | None = None) -> int:
    api_directory = pathlib.Path(__file__).resolve().parent / "api"
    sys.path.insert(0, str(api_directory))

    # Keep the mature command parser and import pipeline in sdk_cli while the
    # final output policy remains a small composable generator layer.
    from mac68k_importer import sdk_cli
    from mac68k_importer.sdkgen_ledger import generate_from_path

    sdk_cli.generate_from_path = generate_from_path
    return sdk_cli.main(argv)


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Installed entry point for the classic Macintosh interface importer."""

from __future__ import annotations

import pathlib
import sys
from collections.abc import Sequence


def main(argv: Sequence[str] | None = None) -> int:
    api_directory = pathlib.Path(__file__).resolve().parent / "api"
    sys.path.insert(0, str(api_directory))
    from mac68k_importer.cli import main as importer_main

    return importer_main(argv)


if __name__ == "__main__":
    raise SystemExit(main())

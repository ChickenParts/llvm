#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Unified verifier for single- and multi-segment classic Mac applications."""

from __future__ import annotations

import argparse
import pathlib
import sys

from mac68k_common import PackError
import mac68k_verify as single_segment
from mac68k_segment_code import verify_segmented_resource_fork
from mac68k_segment_container import read_container
from mac68k_resources import parse_resource_fork

_FORMAT_NAMES = {
    "macbinary": "MacBinary III",
    "macbinary2": "MacBinary II",
    "applesingle": "AppleSingle",
    "binhex": "BinHex 4.0",
    "appledouble": "AppleDouble",
    "resource-fork": "resource fork",
}


def verify(path: pathlib.Path) -> str:
    """Verify either the original CODE 0/1 image or an explicit segmented app."""

    container = read_container(path)
    resources = {
        (resource.resource_type, resource.resource_id): resource
        for resource in parse_resource_fork(container.resource_fork)
    }
    code_zero = resources.get((b"CODE", 0))
    if code_zero is None:
        raise PackError("missing resource b'CODE' 0")

    # The original layout has a 16-byte sizing header plus one eight-byte jump
    # table entry. Delegate it to the established verifier so all runtime-image,
    # relocation-table, SIZE, and container checks stay exactly the same.
    if len(code_zero.data) == 24:
        return single_segment.verify(path)

    segment_count, entry_count = verify_segmented_resource_fork(
        container.resource_fork
    )
    format_name = _FORMAT_NAMES.get(
        container.container_format, container.container_format
    )
    return (
        f"{path}: {format_name} {container.name!r}, "
        f"{segment_count} CODE segments, {entry_count} jump-table entries"
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=pathlib.Path)
    args = parser.parse_args(argv)
    try:
        print(verify(args.input))
    except PackError as error:
        parser.exit(1, f"llvm-mac68k-verify: error: {error}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())

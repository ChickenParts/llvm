#!/usr/bin/env python3
"""Create a minimal OMF object with the maximum representable far COMDEF."""
from __future__ import annotations

import argparse
from pathlib import Path


def record(record_type: int, content: bytes) -> bytes:
    length = len(content) + 1  # OMF record length includes the checksum byte.
    if length > 0xFFFF:
        raise ValueError("OMF record is too large")
    # The OMF parser deliberately accepts a zero checksum for synthetic tests.
    return bytes((record_type, length & 0xFF, length >> 8)) + content + b"\0"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("output", type=Path)
    args = parser.parse_args()

    theadr = bytes((1, ord("x")))
    # name="x", type index 0, far communal, element size and count both
    # 0xffffffff. The product is 0xfffffffe00000001 and must remain uint64_t.
    comdef = bytes(
        (
            1,
            ord("x"),
            0,
            0x61,
            0x88,
            0xFF,
            0xFF,
            0xFF,
            0xFF,
            0x88,
            0xFF,
            0xFF,
            0xFF,
            0xFF,
        )
    )
    modend = bytes((0,))
    args.output.write_bytes(
        record(0x80, theadr) + record(0xB0, comdef) + record(0x8A, modend)
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

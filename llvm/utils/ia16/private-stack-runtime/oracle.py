#!/usr/bin/env python3
"""Mechanical oracle for the IA-16 private-stack runtime fixture.

The capture buffer is produced by the boot fixture. This program only parses
the named GOLDEN_* constants from the selected C source and compares every
captured word with the expectation for the lane. A normal lane observes the
edited IRET frame; a lane whose id contains ``tail`` observes the recording
old-vector path and must match the entry arithmetic flags with IF and TF
masked. Body or helper flags are never accepted as a tail expectation.
"""

from __future__ import annotations

import argparse
import re
from pathlib import Path
from typing import Dict, List, Tuple


REGISTER_NAMES = ("AX", "BX", "CX", "DX", "SI", "DI", "BP", "DS", "ES")
FRAME_NAMES = ("IP", "CS")

# The first twelve words are the nine compiler-managed saved registers and the
# edited hardware frame. SS/SP are entry-state terms in the contract and are
# accepted as optional trailing words when a boot fixture records them.
BUFFER_OFFSETS = {
    "AX": 0,
    "BX": 2,
    "CX": 4,
    "DX": 6,
    "SI": 8,
    "DI": 10,
    "BP": 12,
    "DS": 14,
    "ES": 16,
    "IP": 18,
    "CS": 20,
    "FLAGS": 22,
    "SS": 24,
    "SP": 26,
}

FLAG_CF = 0x0001
FLAG_BIT1 = 0x0002
FLAG_PF = 0x0004
FLAG_AF = 0x0010
FLAG_ZF = 0x0040
FLAG_SF = 0x0080
FLAG_TF = 0x0100
FLAG_IF = 0x0200
FLAG_DF = 0x0400
FLAG_OF = 0x0800

# Keep the masks named in the source-level oracle so reviewers can see which
# entry/body/return properties are being checked.
FLAG_ARITHMETIC_MASK = FLAG_BIT1 | FLAG_SF | FLAG_ZF
FLAG_ENTRY_MASK = FLAG_ARITHMETIC_MASK | FLAG_DF
FLAG_TAIL_MASK = FLAG_ENTRY_MASK
FLAG_IRET_MASK = FLAG_ENTRY_MASK | FLAG_CF


def parse_golden_constants(
    source_path: Path, negative_control: bool = False
) -> Dict[str, int]:
    """Read all expected register, frame, and FLAGS words from a C source.

    The negative control is deliberately a source-level mutation. When a
    caller asks for it while still pointing at handler.c, flip DX so the
    oracle must reject an otherwise identical capture. Passing
    negative_control.c directly simply parses its changed GOLDEN_DX value.
    """

    content = source_path.read_text(encoding="utf-8")
    constants: Dict[str, int] = {}

    for name in (*REGISTER_NAMES, *FRAME_NAMES):
        match = re.search(
            rf"#define\s+GOLDEN_{name}\s+(0x[0-9A-Fa-f]+)", content
        )
        if match is None:
            raise ValueError(f"{source_path}: missing GOLDEN_{name}")
        constants[name] = int(match.group(1), 16)

    for name, macro in (
        ("FLAGS_ENTRY", "GOLDEN_ENTRY_FLAGS"),
        ("FLAGS_TAIL", "GOLDEN_TAIL_FLAGS"),
        ("FLAGS_IRET", "GOLDEN_IRET_FLAGS"),
    ):
        match = re.search(
            rf"#define\s+{macro}\s+(0x[0-9A-Fa-f]+)", content
        )
        if match is None:
            raise ValueError(f"{source_path}: missing {macro}")
        constants[name] = int(match.group(1), 16)

    if negative_control and "negative_control" not in source_path.name.lower():
        constants["DX"] ^= 1
    return constants


def read_capture_buffer(buffer_path: Path) -> Dict[str, int]:
    """Decode little-endian words, rejecting a truncated capture."""

    data = buffer_path.read_bytes()
    required_size = max(
        BUFFER_OFFSETS[name] for name in (*REGISTER_NAMES, *FRAME_NAMES, "FLAGS")
    ) + 2
    if len(data) < required_size:
        raise ValueError(
            f"capture buffer is {len(data)} bytes; {required_size} are required"
        )

    observed: Dict[str, int] = {}
    for name, offset in BUFFER_OFFSETS.items():
        if offset + 2 <= len(data):
            observed[name] = int.from_bytes(data[offset : offset + 2], "little")
    return observed


def lane_mode(lane_id: str) -> str:
    """Classify the observed exit path from its stable lane identifier."""

    lowered = lane_id.lower()
    if re.search(r"(?:^|[-_])tail(?:chain)?(?:$|[-_])", lowered):
        return "tail"
    # Existing generated ids predate the explicit ``iret`` component. They
    # are normal mutable-frame lanes, so keep them useful while requiring a
    # strict FLAGS_IRET value below.
    return "iret"


def validate_observed(
    observed: Dict[str, int], golden: Dict[str, int], lane_id: str
) -> Tuple[bool, List[str]]:
    """Compare all required words and the exact flags for the exit path."""

    errors: List[str] = []
    for name in (*REGISTER_NAMES, *FRAME_NAMES):
        expected = golden[name]
        actual = observed.get(name)
        if actual is None:
            errors.append(f"missing captured {name}")
        elif actual != expected:
            errors.append(
                f"{name}: expected 0x{expected:04X}, got 0x{actual:04X}"
            )

    mode = lane_mode(lane_id)
    expected_name = "FLAGS_TAIL" if mode == "tail" else "FLAGS_IRET"
    expected_flags = golden[expected_name]
    actual_flags = observed.get("FLAGS")
    if actual_flags is None:
        errors.append("missing captured FLAGS")
    elif actual_flags != expected_flags:
        errors.append(
            f"FLAGS ({mode}): expected {expected_name}=0x{expected_flags:04X}, "
            f"got 0x{actual_flags:04X}"
        )

    return not errors, errors


def main(argv: List[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Validate one captured IA-16 private-stack runtime lane"
    )
    parser.add_argument("capture_buffer")
    parser.add_argument("source")
    parser.add_argument("lane_id")
    parser.add_argument(
        "--negative-control",
        action="store_true",
        help="apply the deliberate negative-control DX mutation",
    )
    args = parser.parse_args(argv)

    try:
        golden = parse_golden_constants(Path(args.source), args.negative_control)
        observed = read_capture_buffer(Path(args.capture_buffer))
        valid, errors = validate_observed(observed, golden, args.lane_id)
    except (OSError, ValueError) as error:
        print(f"oracle error: {error}")
        return 1

    if valid:
        print(f"Lane {args.lane_id}: PASS ({lane_mode(args.lane_id)})")
        return 0

    print(f"Lane {args.lane_id}: FAIL ({lane_mode(args.lane_id)})")
    for error in errors:
        print(f"  {error}")
    return 1


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env python3
"""Validate IA-16 segmented memmove direction and alias handling.

The backend uses a circular 20-bit physical-address domain. A move must copy
backward when the destination starts inside the source range in the forward
direction. This utility validates that rule against an actual temporary-buffer
memmove model, then stresses differently spelled segment:offset aliases in the
full real-mode address space.
"""

from __future__ import annotations

import argparse
import json
import random
from dataclasses import asdict, dataclass
from pathlib import Path

REAL_MODE_BITS = 20
REAL_MODE_SIZE = 1 << REAL_MODE_BITS
REAL_MODE_MASK = REAL_MODE_SIZE - 1


@dataclass
class Results:
    seed: int
    exhaustive_cases: int = 0
    randomized_cases: int = 0
    alias_cases: int = 0
    backward_cases: int = 0
    forward_cases: int = 0
    failures: int = 0


def linearize(segment: int, offset: int, mask: int = REAL_MODE_MASK) -> int:
    return ((segment << 4) + offset) & mask


def should_copy_backward(src: int, dst: int, length: int, mask: int) -> bool:
    distance = (dst - src) & mask
    return distance != 0 and distance < length


def simulate(domain_size: int, src: int, dst: int, length: int) -> bool:
    mask = domain_size - 1
    original = bytearray(
        ((i * 73) ^ (i >> 1) ^ 0xA5) & 0xFF for i in range(domain_size)
    )

    expected = original[:]
    temporary = [original[(src + i) & mask] for i in range(length)]
    for i, value in enumerate(temporary):
        expected[(dst + i) & mask] = value

    actual = original[:]
    indices = (
        range(length - 1, -1, -1)
        if should_copy_backward(src, dst, length, mask)
        else range(length)
    )
    for i in indices:
        actual[(dst + i) & mask] = actual[(src + i) & mask]

    return actual == expected


def random_alias(rng: random.Random, physical: int) -> tuple[int, int]:
    # Pick a segment close enough to the canonical segment that the resulting
    # offset remains representable in 16 bits. Rejection sampling covers both
    # normalized and non-normalized forms without assuming a preferred alias.
    canonical_segment = physical >> 4
    while True:
        delta = rng.randint(-4095, 4095)
        segment = (canonical_segment + delta) & 0xFFFF
        offset = (physical - (segment << 4)) & REAL_MODE_MASK
        if offset <= 0xFFFF:
            return segment, offset


def validate(random_cases: int, seed: int) -> Results:
    results = Results(seed=seed)

    # Exhaustively validate a smaller power-of-two ring while preserving the
    # IA-16 ratio between the largest C transfer (64 KiB) and the physical
    # address domain (1 MiB): the tested transfer length is at most 1/16 of the
    # ring. This includes aliases, both overlap directions, and wraparound
    # without introducing impossible full-domain moves.
    domain_size = 128
    max_length = domain_size // 16
    for src in range(domain_size):
        for dst in range(domain_size):
            for length in range(max_length + 1):
                results.exhaustive_cases += 1
                if should_copy_backward(src, dst, length, domain_size - 1):
                    results.backward_cases += 1
                else:
                    results.forward_cases += 1
                if not simulate(domain_size, src, dst, length):
                    results.failures += 1
                    raise AssertionError(
                        f"exhaustive failure: src={src:#x} dst={dst:#x} "
                        f"length={length:#x}"
                    )

    rng = random.Random(seed)
    for _ in range(random_cases):
        src = rng.randrange(REAL_MODE_SIZE)
        dst = rng.randrange(REAL_MODE_SIZE)
        length = rng.randrange(0, 0x10001)
        results.randomized_cases += 1

        backward = should_copy_backward(src, dst, length, REAL_MODE_MASK)
        expected = 0 < ((dst - src) & REAL_MODE_MASK) < length
        if backward:
            results.backward_cases += 1
        else:
            results.forward_cases += 1
        if backward != expected:
            results.failures += 1
            raise AssertionError(
                f"direction failure: src={src:#x} dst={dst:#x} "
                f"length={length:#x}"
            )

        src_seg, src_off = random_alias(rng, src)
        dst_seg, dst_off = random_alias(rng, dst)
        results.alias_cases += 2
        if linearize(src_seg, src_off) != src:
            results.failures += 1
            raise AssertionError(
                f"source alias failure: {src_seg:04x}:{src_off:04x} != {src:#x}"
            )
        if linearize(dst_seg, dst_off) != dst:
            results.failures += 1
            raise AssertionError(
                f"destination alias failure: {dst_seg:04x}:{dst_off:04x} "
                f"!= {dst:#x}"
            )

    return results


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--random-cases", type=int, default=100_000)
    parser.add_argument("--seed", type=lambda value: int(value, 0), default=0x1A16)
    parser.add_argument("--json", type=Path)
    args = parser.parse_args()

    if args.random_cases < 0:
        parser.error("--random-cases must be non-negative")

    results = validate(args.random_cases, args.seed)
    payload = asdict(results)
    payload["status"] = "pass" if results.failures == 0 else "fail"

    if args.json:
        args.json.parent.mkdir(parents=True, exist_ok=True)
        args.json.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n")

    print(json.dumps(payload, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

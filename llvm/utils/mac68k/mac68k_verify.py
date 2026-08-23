#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Structural verifier for MacBinary applications emitted by llvm-mac68k-pack."""

from __future__ import annotations

import argparse
import pathlib
import struct
import sys

from mac68k_common import PackError, _RUNTIME_HEADER_SIZE, _RUNTIME_MAGIC, _RUNTIME_VERSION


def _align(value: int, alignment: int) -> int:
    return (value + alignment - 1) & -alignment


def _slice(data: bytes, offset: int, size: int, description: str) -> bytes:
    if offset < 0 or size < 0 or offset > len(data) or size > len(data) - offset:
        raise PackError(f"truncated {description}")
    return data[offset : offset + size]


def extract_resource_fork(macbinary: bytes) -> bytes:
    if len(macbinary) < 128:
        raise PackError("truncated MacBinary header")
    if macbinary[0] != 0 or not 1 <= macbinary[1] <= 63:
        raise PackError("invalid MacBinary file-name header")
    if macbinary[123] != 130 or macbinary[124] > 130:
        raise PackError("unsupported MacBinary version")
    data_length = struct.unpack_from(">I", macbinary, 83)[0]
    resource_length = struct.unpack_from(">I", macbinary, 87)[0]
    resource_offset = 128 + _align(data_length, 128)
    return _slice(macbinary, resource_offset, resource_length, "MacBinary resource fork")


def parse_resources(resource_fork: bytes) -> dict[tuple[bytes, int], bytes]:
    if len(resource_fork) < 256:
        raise PackError("truncated resource fork header")
    data_offset, map_offset, data_length, map_length = struct.unpack_from(
        ">IIII", resource_fork
    )
    _slice(resource_fork, data_offset, data_length, "resource data area")
    resource_map = _slice(resource_fork, map_offset, map_length, "resource map")
    if resource_map[:16] != resource_fork[:16]:
        raise PackError("resource map does not repeat the resource header")

    _attributes, type_offset, _name_offset = struct.unpack_from(">HHH", resource_map, 22)
    type_list = type_offset
    if type_list + 2 > len(resource_map):
        raise PackError("truncated resource type list")
    type_count = struct.unpack_from(">H", resource_map, type_list)[0] + 1
    resources: dict[tuple[bytes, int], bytes] = {}
    for type_index in range(type_count):
        entry = type_list + 2 + type_index * 8
        resource_type, count_minus_one, reference_offset = struct.unpack_from(
            ">4sHH", resource_map, entry
        )
        for reference_index in range(count_minus_one + 1):
            reference = type_list + reference_offset + reference_index * 12
            resource_id, _name, _attributes = struct.unpack_from(">hhB", resource_map, reference)
            relative_data_offset = int.from_bytes(
                _slice(resource_map, reference + 5, 3, "resource data offset"), "big"
            )
            block = data_offset + relative_data_offset
            length = struct.unpack(">I", _slice(resource_fork, block, 4, "resource length"))[0]
            payload = _slice(resource_fork, block + 4, length, "resource payload")
            key = (resource_type, resource_id)
            if key in resources:
                raise PackError(f"duplicate resource {resource_type!r} {resource_id}")
            resources[key] = payload
    return resources


def verify_runtime(code_one: bytes) -> tuple[int, int]:
    if len(code_one) < 4 + _RUNTIME_HEADER_SIZE:
        raise PackError("CODE 1 is too short")
    first_entry, entry_count = struct.unpack_from(">HH", code_one)
    if first_entry != 0 or entry_count != 1:
        raise PackError("unexpected CODE 1 Segment Manager header")
    runtime = code_one[4:]
    if runtime[:4] != _RUNTIME_MAGIC:
        raise PackError("CODE 1 has no classic Mac runtime header")
    version, image_size, table_offset, relocation_count = struct.unpack_from(
        ">IIII", runtime, 4
    )
    if version != _RUNTIME_VERSION:
        raise PackError(f"unsupported runtime version {version}")
    if image_size < _RUNTIME_HEADER_SIZE or image_size > len(runtime):
        raise PackError("invalid runtime image size")
    if table_offset != image_size:
        raise PackError("runtime relocation table does not follow the image")
    table_size = relocation_count * 2
    table = _slice(runtime, table_offset, table_size, "runtime relocation table")
    if table_offset + table_size != len(runtime):
        raise PackError("unexpected bytes after runtime relocation table")

    previous = -1
    for (offset,) in struct.iter_unpack(">H", table):
        if offset <= previous:
            raise PackError("runtime relocation offsets are not strictly increasing")
        if offset & 1 or offset + 4 > image_size:
            raise PackError(f"invalid runtime relocation offset 0x{offset:x}")
        previous = offset
    return image_size, relocation_count


def verify(path: pathlib.Path) -> str:
    try:
        macbinary = path.read_bytes()
    except OSError as error:
        raise PackError(f"{path}: {error.strerror}") from error
    resources = parse_resources(extract_resource_fork(macbinary))
    for key in ((b"CODE", 0), (b"CODE", 1), (b"SIZE", -1)):
        if key not in resources:
            raise PackError(f"missing resource {key[0]!r} {key[1]}")
    image_size, relocation_count = verify_runtime(resources[(b"CODE", 1)])
    name = macbinary[2 : 2 + macbinary[1]].decode("mac_roman", errors="replace")
    return (
        f"{path}: {name!r}, CODE 1 image {image_size} bytes, "
        f"{relocation_count} load-time rebases"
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

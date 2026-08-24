#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Structural verifier for classic Mac application transport containers."""

from __future__ import annotations

import argparse
import pathlib
import struct
import sys

from mac68k_applesingle import parse_applesingle
from mac68k_common import (
    PackError,
    _APPLESINGLE_FINDER_INFO,
    _APPLESINGLE_MAGIC,
    _MACBINARY_MIN_VERSION,
    _MAIN_CODE_ATTRIBUTES,
    _MACBINARY_VERSION,
    _RUNTIME_HEADER,
    _RUNTIME_HEADER_SIZE,
    _RUNTIME_MAGIC,
    _RUNTIME_VERSION,
)
from mac68k_formats import macbinary_crc


def _align(value: int, alignment: int) -> int:
    return (value + alignment - 1) & -alignment


def _slice(data: bytes, offset: int, size: int, description: str) -> bytes:
    if offset < 0 or size < 0 or offset > len(data) or size > len(data) - offset:
        raise PackError(f"truncated {description}")
    return data[offset : offset + size]


def extract_resource_fork(macbinary: bytes) -> bytes:
    if len(macbinary) < 128:
        raise PackError("truncated MacBinary header")
    header = macbinary[:128]
    if header[0] != 0 or not 1 <= header[1] <= 63:
        raise PackError("invalid MacBinary file-name header")
    if header[74] != 0 or header[82] != 0:
        raise PackError("invalid MacBinary compatibility bytes")
    if header[102:106] != b"mBIN":
        raise PackError("missing MacBinary III signature")
    if header[122] != _MACBINARY_VERSION:
        raise PackError(f"unsupported MacBinary version {header[122]}")
    if not _MACBINARY_MIN_VERSION <= header[123] <= _MACBINARY_VERSION:
        raise PackError(f"unsupported minimum MacBinary version {header[123]}")
    expected_crc = struct.unpack_from(">H", header, 124)[0]
    if expected_crc != macbinary_crc(header[:124]):
        raise PackError("MacBinary header CRC mismatch")
    if struct.unpack_from(">H", header, 99)[0] != 0:
        raise PackError("MacBinary comments are not supported by this verifier")
    if struct.unpack_from(">H", header, 120)[0] != 0:
        raise PackError("MacBinary secondary headers are not supported")

    data_length = struct.unpack_from(">I", header, 83)[0]
    resource_length = struct.unpack_from(">I", header, 87)[0]
    resource_offset = 128 + _align(data_length, 128)
    return _slice(macbinary, resource_offset, resource_length, "MacBinary resource fork")


def parse_resource_records(
    resource_fork: bytes,
) -> dict[tuple[bytes, int], tuple[bytes, int]]:
    if len(resource_fork) < 256:
        raise PackError("truncated resource fork header")
    data_offset, map_offset, data_length, map_length = struct.unpack_from(
        ">IIII", resource_fork
    )
    _slice(resource_fork, data_offset, data_length, "resource data area")
    resource_map = _slice(resource_fork, map_offset, map_length, "resource map")
    if len(resource_map) < 28:
        raise PackError("truncated resource map header")
    if resource_map[:16] != resource_fork[:16]:
        raise PackError("resource map does not repeat the resource header")

    _attributes, type_offset, _name_offset = struct.unpack_from(">HHH", resource_map, 22)
    type_list = type_offset
    if type_list + 2 > len(resource_map):
        raise PackError("truncated resource type list")
    type_count = struct.unpack_from(">H", resource_map, type_list)[0] + 1
    resources: dict[tuple[bytes, int], tuple[bytes, int]] = {}
    for type_index in range(type_count):
        entry = type_list + 2 + type_index * 8
        resource_type, count_minus_one, reference_offset = struct.unpack(
            ">4sHH", _slice(resource_map, entry, 8, "resource type entry")
        )
        for reference_index in range(count_minus_one + 1):
            reference = type_list + reference_offset + reference_index * 12
            ref_data = _slice(resource_map, reference, 12, "resource reference")
            resource_id, _name, attributes_and_offset = struct.unpack_from(">hHI", ref_data)
            attributes = attributes_and_offset >> 24
            relative_data_offset = attributes_and_offset & 0xFFFFFF
            block = data_offset + relative_data_offset
            length = struct.unpack(
                ">I", _slice(resource_fork, block, 4, "resource length")
            )[0]
            payload = _slice(resource_fork, block + 4, length, "resource payload")
            key = (resource_type, resource_id)
            if key in resources:
                raise PackError(f"duplicate resource {resource_type!r} {resource_id}")
            resources[key] = (payload, attributes)
    return resources


def parse_resources(resource_fork: bytes) -> dict[tuple[bytes, int], bytes]:
    return {
        key: payload
        for key, (payload, _attributes) in parse_resource_records(resource_fork).items()
    }


def verify_runtime(code_one: bytes) -> tuple[int, int]:
    if len(code_one) < 4 + _RUNTIME_HEADER_SIZE:
        raise PackError("CODE 1 is too short")
    first_entry, entry_count = struct.unpack_from(">HH", code_one)
    if first_entry != 0 or entry_count != 1:
        raise PackError("unexpected CODE 1 Segment Manager header")
    runtime = code_one[4:]
    magic, version, image_size, table_offset, relocation_count = _RUNTIME_HEADER.unpack_from(
        runtime
    )
    if magic != _RUNTIME_MAGIC:
        raise PackError("CODE 1 has no classic Mac runtime header")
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
        if offset < _RUNTIME_HEADER_SIZE or offset & 1 or offset + 4 > image_size:
            raise PackError(f"invalid runtime relocation offset 0x{offset:x}")
        previous = offset
    return image_size, relocation_count


def verify_code_zero(code_zero: bytes, code_one: bytes) -> int:
    if len(code_zero) != 24:
        raise PackError("unexpected CODE 0 size")
    above_a5, below_a5, jump_table_size, jump_table_offset = struct.unpack_from(
        ">IIII", code_zero
    )
    if (above_a5, below_a5, jump_table_size, jump_table_offset) != (40, 0, 8, 32):
        raise PackError("unexpected CODE 0 sizing header")
    entry_offset, instruction, segment, trap = struct.unpack_from(">HHHH", code_zero, 16)
    if instruction != 0x3F3C or segment != 1 or trap != 0xA9F0:
        raise PackError("unexpected CODE 0 jump-table entry")
    if not 4 + _RUNTIME_HEADER_SIZE <= entry_offset < len(code_one):
        raise PackError("CODE 0 entry offset does not point into the runtime image")
    return entry_offset


def _extract_container(
    data: bytes, *, fallback_name: str
) -> tuple[bytes, str, str]:
    if len(data) >= 4 and struct.unpack_from(">I", data)[0] == _APPLESINGLE_MAGIC:
        applefile = parse_applesingle(data)
        finder = applefile.entries.get(_APPLESINGLE_FINDER_INFO)
        if finder is not None and finder[:4] != b"APPL":
            raise PackError("AppleSingle Finder Info is not an APPL file")
        return (
            applefile.resource_fork,
            applefile.real_name or fallback_name,
            "AppleSingle",
        )

    if len(data) >= 106 and data[102:106] == b"mBIN":
        if len(data) < 128:
            raise PackError("truncated MacBinary header")
        name = data[2 : 2 + data[1]].decode("mac_roman", errors="replace")
        return extract_resource_fork(data), name, "MacBinary"

    return data, fallback_name, "resource fork"


def verify(path: pathlib.Path) -> str:
    try:
        data = path.read_bytes()
    except OSError as error:
        raise PackError(f"{path}: {error.strerror}") from error

    resource_fork, name, container = _extract_container(
        data, fallback_name=path.stem
    )
    records = parse_resource_records(resource_fork)
    for key in ((b"CODE", 0), (b"CODE", 1), (b"SIZE", -1)):
        if key not in records:
            raise PackError(f"missing resource {key[0]!r} {key[1]}")
    resources = {key: payload for key, (payload, _attributes) in records.items()}
    code_one_attributes = records[(b"CODE", 1)][1]
    if code_one_attributes & _MAIN_CODE_ATTRIBUTES != _MAIN_CODE_ATTRIBUTES:
        raise PackError("CODE 1 must be locked and preloaded")
    verify_code_zero(resources[(b"CODE", 0)], resources[(b"CODE", 1)])
    image_size, relocation_count = verify_runtime(resources[(b"CODE", 1)])
    if len(resources[(b"SIZE", -1)]) != 10:
        raise PackError("unexpected SIZE -1 resource length")
    return (
        f"{path}: {container} {name!r}, runtime image {image_size} bytes, "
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

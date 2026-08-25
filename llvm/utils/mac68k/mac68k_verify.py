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

from mac68k_appledouble import appledouble_header_path, parse_appledouble
from mac68k_applesingle import parse_applesingle
from mac68k_binhex import looks_like_binhex, parse_binhex
from mac68k_common import (
    PackError,
    _APPLEDOUBLE_MAGIC,
    _APPLESINGLE_FINDER_INFO,
    _APPLESINGLE_MAGIC,
    _MACBINARY_II_VERSION,
    _MACBINARY_MIN_VERSION,
    _MACBINARY_VERSION,
    _MAIN_CODE_ATTRIBUTES,
    _RUNTIME_HEADER,
    _RUNTIME_HEADER_SIZE,
    _RUNTIME_MAGIC,
    _RUNTIME_VERSION,
)
from mac68k_formats import macbinary_crc
from mac68k_resources import parse_resource_fork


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

    version = header[122]
    if version == _MACBINARY_II_VERSION:
        if header[102:106] != bytes(4):
            raise PackError("MacBinary II reserved signature bytes are not zero")
    elif version == _MACBINARY_VERSION:
        if header[102:106] != b"mBIN":
            raise PackError("missing MacBinary III signature")
    else:
        raise PackError(f"unsupported MacBinary version {version}")

    if not _MACBINARY_MIN_VERSION <= header[123] <= version:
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
    data_end = 128 + data_length
    resource_offset = 128 + _align(data_length, 128)
    resource_end = resource_offset + resource_length
    container_end = _align(resource_end, 128)

    _slice(macbinary, 128, data_length, "MacBinary data fork")
    if any(macbinary[data_end:resource_offset]):
        raise PackError("MacBinary data-fork padding is not zero")
    resource_fork = _slice(
        macbinary,
        resource_offset,
        resource_length,
        "MacBinary resource fork",
    )
    if len(macbinary) != container_end:
        if len(macbinary) < container_end:
            raise PackError("truncated MacBinary resource-fork padding")
        raise PackError("unexpected bytes after MacBinary resource fork")
    if any(macbinary[resource_end:container_end]):
        raise PackError("MacBinary resource-fork padding is not zero")
    return resource_fork


def parse_resource_records(
    resource_fork: bytes,
) -> dict[tuple[bytes, int], tuple[bytes, int]]:
    return {
        (resource.resource_type, resource.resource_id): (
            resource.data,
            resource.attributes,
        )
        for resource in parse_resource_fork(resource_fork)
    }


def parse_resources(resource_fork: bytes) -> dict[tuple[bytes, int], bytes]:
    return {
        key: payload
        for key, (payload, _attributes) in parse_resource_records(resource_fork).items()
    }


def verify_runtime(
    code_one: bytes, *, expected_entry_count: int = 1
) -> tuple[int, int]:
    if not 1 <= expected_entry_count <= 0xFFFF:
        raise PackError("expected CODE 1 entry count is invalid")
    if len(code_one) < 4 + _RUNTIME_HEADER_SIZE:
        raise PackError("CODE 1 is too short")
    first_entry, entry_count = struct.unpack_from(">HH", code_one)
    if first_entry != 0 or entry_count != expected_entry_count:
        raise PackError("unexpected CODE 1 Segment Manager header")
    runtime = code_one[4:]
    magic, version, image_size, table_offset, relocation_count = (
        _RUNTIME_HEADER.unpack_from(runtime)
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


def verify_code_zero(
    code_zero: bytes,
    code_one: bytes,
    *,
    image_size: int | None = None,
) -> int:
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

    runtime_end = len(code_one)
    if image_size is not None:
        runtime_end = 4 + image_size
        if runtime_end > len(code_one):
            raise PackError("runtime image extends beyond CODE 1")
    if not 4 + _RUNTIME_HEADER_SIZE <= entry_offset < runtime_end:
        raise PackError("CODE 0 entry offset does not point into the runtime image")
    return entry_offset


def _validate_finder_file_type(
    entries: dict[int, bytes], *, container: str
) -> None:
    finder = entries.get(_APPLESINGLE_FINDER_INFO)
    if finder is not None and finder[:4] != b"APPL":
        raise PackError(f"{container} Finder Info is not an APPL file")


def _extract_container(
    data: bytes, *, fallback_name: str
) -> tuple[bytes, str, str]:
    if looks_like_binhex(data):
        decoded = parse_binhex(data)
        if decoded.file_type != "APPL":
            raise PackError("BinHex Finder type is not APPL")
        return decoded.resource_fork, decoded.name or fallback_name, "BinHex 4.0"

    if len(data) >= 4:
        magic = struct.unpack_from(">I", data)[0]
        if magic == _APPLESINGLE_MAGIC:
            applefile = parse_applesingle(data)
            _validate_finder_file_type(applefile.entries, container="AppleSingle")
            return (
                applefile.resource_fork,
                applefile.real_name or fallback_name,
                "AppleSingle",
            )
        if magic == _APPLEDOUBLE_MAGIC:
            applefile = parse_appledouble(data)
            _validate_finder_file_type(applefile.entries, container="AppleDouble")
            return (
                applefile.resource_fork,
                applefile.real_name or fallback_name,
                "AppleDouble header",
            )

    if (
        len(data) >= 128
        and 1 <= data[1] <= 63
        and data[122] in (_MACBINARY_II_VERSION, _MACBINARY_VERSION)
    ):
        name = data[2 : 2 + data[1]].decode("mac_roman", errors="replace")
        revision = "II" if data[122] == _MACBINARY_II_VERSION else "III"
        return extract_resource_fork(data), name, f"MacBinary {revision}"

    return data, fallback_name, "resource fork"


def _extract_path(path: pathlib.Path, data: bytes) -> tuple[bytes, str, str]:
    fallback_name = path.name[2:] if path.name.startswith("._") else path.stem

    if path.suffix.lower() == ".hqx" and not looks_like_binhex(data):
        # Force a BinHex diagnostic instead of misidentifying a damaged .hqx
        # file as a raw resource fork.
        parse_binhex(data)

    # When the ordinary data-fork path is supplied, automatically discover its
    # conventional AppleDouble ``._name`` metadata sibling. Passing the header
    # path directly remains valid as well.
    if not path.name.startswith("._"):
        header_path = appledouble_header_path(path)
        if header_path.is_file():
            try:
                header_data = header_path.read_bytes()
            except OSError as error:
                raise PackError(f"{header_path}: {error.strerror}") from error
            if (
                len(header_data) >= 4
                and struct.unpack_from(">I", header_data)[0] == _APPLEDOUBLE_MAGIC
            ):
                applefile = parse_appledouble(header_data)
                _validate_finder_file_type(
                    applefile.entries, container="AppleDouble"
                )
                return (
                    applefile.resource_fork,
                    applefile.real_name or fallback_name,
                    f"AppleDouble pair ({header_path.name})",
                )

    return _extract_container(data, fallback_name=fallback_name)


def verify(path: pathlib.Path) -> str:
    try:
        data = path.read_bytes()
    except OSError as error:
        raise PackError(f"{path}: {error.strerror}") from error

    resource_fork, name, container = _extract_path(path, data)
    records = parse_resource_records(resource_fork)
    for key in ((b"CODE", 0), (b"CODE", 1), (b"SIZE", -1)):
        if key not in records:
            raise PackError(f"missing resource {key[0]!r} {key[1]}")
    resources = {key: payload for key, (payload, _attributes) in records.items()}
    code_one_attributes = records[(b"CODE", 1)][1]
    if code_one_attributes & _MAIN_CODE_ATTRIBUTES != _MAIN_CODE_ATTRIBUTES:
        raise PackError("CODE 1 must be locked and preloaded")
    image_size, relocation_count = verify_runtime(resources[(b"CODE", 1)])
    verify_code_zero(
        resources[(b"CODE", 0)],
        resources[(b"CODE", 1)],
        image_size=image_size,
    )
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

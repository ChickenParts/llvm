# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Classic resource-fork, runtime-image, and MacBinary serialization."""

from __future__ import annotations

import dataclasses
import datetime as _datetime
import os
import struct
from collections import OrderedDict
from typing import Iterable

from mac68k_common import (
    PackError,
    _JUMP_TABLE_ENTRY_SIZE,
    _JUMP_TABLE_OFFSET,
    _MACBINARY_BLOCK_SIZE,
    _MACBINARY_II_VERSION,
    _MACBINARY_MIN_VERSION,
    _MACBINARY_VERSION,
    _MAC_EPOCH,
    _MAIN_CODE_ATTRIBUTES,
    _NEAR_CODE_LIMIT,
    _RUNTIME_HEADER,
    _RUNTIME_HEADER_SIZE,
    _RUNTIME_MAGIC,
    _RUNTIME_VERSION,
    _SEGMENT_HEADER_SIZE,
)


@dataclasses.dataclass(frozen=True)
class Resource:
    resource_type: bytes
    resource_id: int
    data: bytes
    attributes: int = 0
    name: bytes | None = None

    def __post_init__(self) -> None:
        if len(self.resource_type) != 4:
            raise PackError("resource types must contain exactly four bytes")
        if not -0x8000 <= self.resource_id <= 0x7FFF:
            raise PackError(f"resource ID {self.resource_id} does not fit in a signed word")
        if not 0 <= self.attributes <= 0xFF:
            raise PackError("resource attributes must fit in one byte")
        if self.name is not None and len(self.name) > 255:
            raise PackError("resource names may contain at most 255 bytes")


def _align(value: int, alignment: int) -> int:
    return (value + alignment - 1) & ~(alignment - 1)


def build_runtime_image(image: bytes, relocation_offsets: Iterable[int]) -> bytes:
    """Wrap an ELF-linked image with the startup header and rebase table."""
    offsets = list(relocation_offsets)
    if len(offsets) != len(set(offsets)):
        raise PackError("runtime relocation offsets must be unique")
    offsets.sort()

    runtime_offsets: list[int] = []
    for offset in offsets:
        if offset < 0 or offset + 4 > len(image):
            raise PackError(f"runtime relocation offset 0x{offset:x} is outside the image")
        if offset & 1:
            raise PackError(f"runtime relocation offset 0x{offset:x} is not word aligned")
        runtime_offset = _RUNTIME_HEADER_SIZE + offset
        if runtime_offset > 0xFFFF:
            raise PackError("runtime relocation offset exceeds the 16-bit table format")
        runtime_offsets.append(runtime_offset)

    image_size = _RUNTIME_HEADER_SIZE + len(image)
    table_offset = image_size
    header = _RUNTIME_HEADER.pack(
        _RUNTIME_MAGIC,
        _RUNTIME_VERSION,
        image_size,
        table_offset,
        len(runtime_offsets),
    )
    table = b"".join(struct.pack(">H", offset) for offset in runtime_offsets)
    runtime = header + image + table
    if _SEGMENT_HEADER_SIZE + len(runtime) > _NEAR_CODE_LIMIT:
        raise PackError(
            "CODE 1 exceeds the near-model limit after adding the runtime header "
            "and load-time relocation table"
        )
    return runtime


def build_code_resources(payload: bytes, entry_offset: int) -> tuple[Resource, Resource]:
    if len(payload) + _SEGMENT_HEADER_SIZE > _NEAR_CODE_LIMIT:
        raise PackError("CODE 1 exceeds the near-model segment limit")
    if not _SEGMENT_HEADER_SIZE <= entry_offset < len(payload) + _SEGMENT_HEADER_SIZE:
        raise PackError("entry offset does not point into CODE 1")

    # CODE 0 is a sizing header followed physically by the jump table. The jump
    # table is copied to A5+32 at launch; its in-resource offset is 16.
    code0_header = struct.pack(
        ">IIII",
        _JUMP_TABLE_OFFSET + _JUMP_TABLE_ENTRY_SIZE,
        0,  # no application-owned storage below A5 in the single-image ABI
        _JUMP_TABLE_ENTRY_SIZE,
        _JUMP_TABLE_OFFSET,
    )
    unloaded_entry = struct.pack(
        ">HHHH",
        entry_offset,
        0x3F3C,  # MOVE.W #segment,-(SP)
        1,
        0xA9F0,  # _LoadSeg
    )
    code0 = code0_header + unloaded_entry

    # Near-model segment header: first jump-table entry offset and entry count.
    code1 = struct.pack(">HH", 0, 1) + payload
    return (
        Resource(b"CODE", 0, code0),
        Resource(b"CODE", 1, code1, attributes=_MAIN_CODE_ATTRIBUTES),
    )


def build_size_resource(
    *,
    preferred_size: int = 512 * 1024,
    minimum_size: int = 128 * 1024,
    flags: int = 0,
) -> Resource:
    for label, value in (
        ("preferred partition size", preferred_size),
        ("minimum partition size", minimum_size),
    ):
        if not 0 <= value <= 0xFFFFFFFF:
            raise PackError(f"{label} must fit in an unsigned 32-bit integer")
    if minimum_size > preferred_size:
        raise PackError("minimum partition size cannot exceed preferred partition size")
    if not 0 <= flags <= 0xFFFF:
        raise PackError("SIZE flags must fit in an unsigned 16-bit integer")
    return Resource(
        b"SIZE", -1, struct.pack(">HII", flags, preferred_size, minimum_size)
    )


def build_resource_fork(resources: Iterable[Resource]) -> bytes:
    resource_list = list(resources)
    if not resource_list:
        raise PackError("a resource fork must contain at least one resource")

    seen: set[tuple[bytes, int]] = set()
    for resource in resource_list:
        key = (resource.resource_type, resource.resource_id)
        if key in seen:
            raise PackError(
                f"duplicate resource {resource.resource_type!r} {resource.resource_id}"
            )
        seen.add(key)

    resource_list.sort(key=lambda resource: (resource.resource_type, resource.resource_id))

    data_area = bytearray()
    data_offsets: dict[tuple[bytes, int], int] = {}
    for resource in resource_list:
        while len(data_area) % 4:
            data_area.append(0)
        key = (resource.resource_type, resource.resource_id)
        data_offsets[key] = len(data_area)
        data_area += struct.pack(">I", len(resource.data))
        data_area += resource.data

    by_type: "OrderedDict[bytes, list[Resource]]" = OrderedDict()
    for resource in resource_list:
        by_type.setdefault(resource.resource_type, []).append(resource)

    names = bytearray()
    name_offsets: dict[tuple[bytes, int], int] = {}
    for resource in resource_list:
        key = (resource.resource_type, resource.resource_id)
        if resource.name is None:
            name_offsets[key] = 0xFFFF
        else:
            name_offsets[key] = len(names)
            names.append(len(resource.name))
            names += resource.name

    type_count = len(by_type)
    type_list = bytearray(struct.pack(">H", type_count - 1))
    type_entries = bytearray()
    reference_lists = bytearray()
    first_reference_offset = 2 + 8 * type_count

    for resource_type, typed_resources in by_type.items():
        reference_offset = first_reference_offset + len(reference_lists)
        if reference_offset > 0xFFFF:
            raise PackError("resource map reference-list offset exceeds 16 bits")
        type_entries += struct.pack(
            ">4sHH", resource_type, len(typed_resources) - 1, reference_offset
        )
        for resource in typed_resources:
            key = (resource.resource_type, resource.resource_id)
            data_offset = data_offsets[key]
            if data_offset > 0xFFFFFF:
                raise PackError("resource data offset exceeds the 24-bit format limit")
            packed_attributes_and_offset = (resource.attributes << 24) | data_offset
            reference_lists += struct.pack(
                ">hHII",
                resource.resource_id,
                name_offsets[key],
                packed_attributes_and_offset,
                0,
            )

    type_list += type_entries
    type_list += reference_lists

    map_header_size = 28
    type_list_offset = map_header_size
    name_list_offset = type_list_offset + len(type_list)
    if name_list_offset > 0xFFFF:
        raise PackError("resource name-list offset exceeds 16 bits")

    resource_map = bytearray(map_header_size)
    struct.pack_into(">HHH", resource_map, 22, 0, type_list_offset, name_list_offset)
    resource_map += type_list
    resource_map += names

    data_offset = 0x100
    map_offset = data_offset + len(data_area)
    file_header = struct.pack(
        ">IIII", data_offset, map_offset, len(data_area), len(resource_map)
    )
    resource_map[:16] = file_header

    return file_header + bytes(data_offset - len(file_header)) + data_area + resource_map


def _mac_time(value: _datetime.datetime | None) -> int:
    if value is None:
        value = _datetime.datetime.now(tz=_datetime.timezone.utc)
    elif value.tzinfo is None:
        value = value.replace(tzinfo=_datetime.timezone.utc)
    seconds = int((value.astimezone(_datetime.timezone.utc) - _MAC_EPOCH).total_seconds())
    if not 0 <= seconds <= 0xFFFFFFFF:
        raise PackError("Macintosh timestamp is outside the representable range")
    return seconds


def source_date_epoch() -> _datetime.datetime | None:
    """Return SOURCE_DATE_EPOCH as UTC, or None when it is not configured."""
    raw_value = os.environ.get("SOURCE_DATE_EPOCH")
    if raw_value is None:
        return None
    try:
        value = int(raw_value, 10)
        return _datetime.datetime.fromtimestamp(value, tz=_datetime.timezone.utc)
    except (OverflowError, OSError, ValueError) as exc:
        raise PackError(
            f"SOURCE_DATE_EPOCH must be a representable integer timestamp, got {raw_value!r}"
        ) from exc


def macbinary_crc(data: bytes) -> int:
    """Return the CRC-16/XMODEM value used by MacBinary II and III."""
    crc = 0
    for byte in data:
        crc ^= byte << 8
        for _ in range(8):
            crc = (
                ((crc << 1) ^ 0x1021) & 0xFFFF
                if crc & 0x8000
                else (crc << 1) & 0xFFFF
            )
    return crc


def _fourcc(text: str, label: str) -> bytes:
    try:
        encoded = text.encode("mac_roman")
    except UnicodeEncodeError as exc:
        raise PackError(f"{label} must be encodable as MacRoman") from exc
    if len(encoded) != 4:
        raise PackError(f"{label} must contain exactly four MacRoman bytes")
    return encoded


def build_macbinary(
    resource_fork: bytes,
    *,
    name: str,
    file_type: str = "APPL",
    creator: str = "LLVM",
    data_fork: bytes = b"",
    finder_flags: int = 0,
    version: int = _MACBINARY_VERSION,
    created: _datetime.datetime | None = None,
    modified: _datetime.datetime | None = None,
) -> bytes:
    try:
        encoded_name = name.encode("mac_roman")
    except UnicodeEncodeError as exc:
        raise PackError("MacBinary filename must be encodable as MacRoman") from exc
    if not 1 <= len(encoded_name) <= 63:
        raise PackError("MacBinary filename must contain 1 to 63 MacRoman bytes")
    if not 0 <= finder_flags <= 0xFFFF:
        raise PackError("Finder flags must fit in an unsigned 16-bit integer")
    if version not in (_MACBINARY_II_VERSION, _MACBINARY_VERSION):
        raise PackError(f"unsupported MacBinary output version {version}")
    if len(data_fork) > 0x7FFFFFFF or len(resource_fork) > 0x7FFFFFFF:
        raise PackError("MacBinary fork length exceeds the portable format limit")

    header = bytearray(_MACBINARY_BLOCK_SIZE)
    header[1] = len(encoded_name)
    header[2 : 2 + len(encoded_name)] = encoded_name
    header[65:69] = _fourcc(file_type, "file type")
    header[69:73] = _fourcc(creator, "creator code")
    header[73] = (finder_flags >> 8) & 0xFF
    header[101] = finder_flags & 0xFF
    struct.pack_into(">II", header, 83, len(data_fork), len(resource_fork))
    struct.pack_into(">II", header, 91, _mac_time(created), _mac_time(modified))
    if version == _MACBINARY_VERSION:
        header[102:106] = b"mBIN"
    header[122] = version
    header[123] = _MACBINARY_MIN_VERSION
    struct.pack_into(">H", header, 124, macbinary_crc(header[:124]))

    result = bytearray(header)
    result += data_fork
    result += bytes(_align(len(result), _MACBINARY_BLOCK_SIZE) - len(result))
    result += resource_fork
    result += bytes(_align(len(result), _MACBINARY_BLOCK_SIZE) - len(result))
    return bytes(result)

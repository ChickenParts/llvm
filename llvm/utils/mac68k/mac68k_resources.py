# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Parse and merge classic Macintosh resource forks."""

from __future__ import annotations

import struct
from collections.abc import Iterable

from mac68k_common import PackError
from mac68k_formats import Resource

_HEADER = struct.Struct(">IIII")
_TYPE_ENTRY = struct.Struct(">4sHH")
_REFERENCE = struct.Struct(">hHII")


def _slice(data: bytes, offset: int, size: int, description: str) -> bytes:
    if offset < 0 or size < 0 or offset > len(data) or size > len(data) - offset:
        raise PackError(f"truncated {description}")
    return data[offset : offset + size]


def parse_resource_fork(data: bytes) -> tuple[Resource, ...]:
    """Parse a resource fork without discarding names or attributes.

    Resource maps found in the wild either repeat the 16-byte file header or
    leave those bytes zero for the Resource Manager to fill in. Both forms are
    accepted; all offsets, lengths, reference lists, names, and duplicate keys
    are still checked strictly.
    """

    if len(data) < _HEADER.size:
        raise PackError("truncated resource fork header")
    data_offset, map_offset, data_length, map_length = _HEADER.unpack_from(data)
    _slice(data, data_offset, data_length, "resource data area")
    resource_map = _slice(data, map_offset, map_length, "resource map")
    if len(resource_map) < 28:
        raise PackError("truncated resource map header")
    if resource_map[:16] not in (data[:16], bytes(16)):
        raise PackError("resource map has an invalid copied header")

    _next_map, _file_ref, _attributes, type_offset, name_offset = struct.unpack_from(
        ">IHHHH", resource_map, 16
    )
    if type_offset + 2 > len(resource_map):
        raise PackError("resource type list is outside the map")
    if name_offset > len(resource_map):
        raise PackError("resource name list is outside the map")

    type_count = struct.unpack_from(">H", resource_map, type_offset)[0] + 1
    type_entries_end = type_offset + 2 + type_count * _TYPE_ENTRY.size
    if type_entries_end > len(resource_map):
        raise PackError("truncated resource type entries")

    resources: list[Resource] = []
    seen: set[tuple[bytes, int]] = set()
    for type_index in range(type_count):
        entry_offset = type_offset + 2 + type_index * _TYPE_ENTRY.size
        resource_type, count_minus_one, reference_offset = _TYPE_ENTRY.unpack_from(
            resource_map, entry_offset
        )
        reference_base = type_offset + reference_offset
        reference_count = count_minus_one + 1
        reference_end = reference_base + reference_count * _REFERENCE.size
        if reference_base < type_entries_end or reference_end > len(resource_map):
            raise PackError(
                f"resource reference list for {resource_type!r} is outside the map"
            )

        for reference_index in range(reference_count):
            reference = reference_base + reference_index * _REFERENCE.size
            resource_id, resource_name, attributes_and_offset, _handle = (
                _REFERENCE.unpack_from(resource_map, reference)
            )
            attributes = attributes_and_offset >> 24
            relative_data_offset = attributes_and_offset & 0xFFFFFF
            block_offset = data_offset + relative_data_offset
            length_data = _slice(data, block_offset, 4, "resource length")
            payload_length = struct.unpack(">I", length_data)[0]
            payload = _slice(
                data, block_offset + 4, payload_length, "resource payload"
            )

            name: bytes | None = None
            if resource_name != 0xFFFF:
                name_position = name_offset + resource_name
                name_length = _slice(
                    resource_map, name_position, 1, "resource name length"
                )[0]
                name = _slice(
                    resource_map,
                    name_position + 1,
                    name_length,
                    "resource name",
                )

            key = (resource_type, resource_id)
            if key in seen:
                raise PackError(
                    f"duplicate resource {resource_type!r} {resource_id}"
                )
            seen.add(key)
            resources.append(
                Resource(
                    resource_type,
                    resource_id,
                    payload,
                    attributes=attributes,
                    name=name,
                )
            )

    resources.sort(key=lambda resource: (resource.resource_type, resource.resource_id))
    return tuple(resources)


def merge_resources(
    generated: Iterable[Resource], imported_forks: Iterable[bytes]
) -> tuple[Resource, ...]:
    """Merge generated resources with complete imported resource forks.

    Generated resources win conceptually, but collisions are diagnosed instead
    of silently replacing either side. In particular, an application resource
    file cannot override the linker-generated CODE 0, CODE 1, or SIZE -1
    records.
    """

    merged: dict[tuple[bytes, int], Resource] = {}
    for resource in generated:
        key = (resource.resource_type, resource.resource_id)
        if key in merged:
            raise PackError(
                f"duplicate generated resource {resource.resource_type!r} "
                f"{resource.resource_id}"
            )
        merged[key] = resource

    for fork in imported_forks:
        for resource in parse_resource_fork(fork):
            key = (resource.resource_type, resource.resource_id)
            if key in merged:
                raise PackError(
                    f"resource input collides with generated or earlier resource "
                    f"{resource.resource_type!r} {resource.resource_id}"
                )
            merged[key] = resource

    return tuple(merged[key] for key in sorted(merged))

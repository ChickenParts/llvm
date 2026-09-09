#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""CODE resource construction and verification for classic Mac segments."""

from __future__ import annotations

import struct
from collections.abc import Iterable, Sequence

from mac68k_common import (
    PackError,
    _JUMP_TABLE_ENTRY_SIZE,
    _JUMP_TABLE_OFFSET,
    _NEAR_CODE_LIMIT,
    _RUNTIME_HEADER_SIZE,
    _SEGMENT_HEADER_SIZE,
)

try:
    from mac68k_common import _MAIN_CODE_ATTRIBUTES
except ImportError:
    from mac68k_common import _CODE_ONE_ATTRIBUTES as _MAIN_CODE_ATTRIBUTES

from mac68k_formats import Resource
from mac68k_resources import parse_resource_fork
from mac68k_segment_elf import LinkedSegment, ResolvedExport
from mac68k_segment_manifest import _validate_jump_table_capacity


def _resident_routine_bounds(
    main_payload: bytes, entry_count: int
) -> tuple[int, int]:
    """Return the valid CODE 1 routine interval, excluding runtime metadata."""

    from mac68k_verify import verify_runtime

    image_size, _relocation_count = verify_runtime(
        struct.pack(">HH", 0, entry_count) + main_payload,
        expected_entry_count=entry_count,
    )
    return (
        _SEGMENT_HEADER_SIZE + _RUNTIME_HEADER_SIZE,
        _SEGMENT_HEADER_SIZE + image_size,
    )


def build_segmented_code_resources(
    main_payload: bytes,
    main_entry_offset: int,
    segments: Iterable[LinkedSegment],
    *,
    resident_exports: Sequence[ResolvedExport] = (),
    main_attributes: int = _MAIN_CODE_ATTRIBUTES,
) -> tuple[Resource, ...]:
    """Build CODE 0 and all near-model CODE resources.

    Entry zero launches CODE 1. Additional resident exports immediately follow
    it, then extension entries are ordered first by segment ID and then by
    manifest order. This keeps every segment's entries contiguous, as required
    by the Segment Manager header.
    """

    linked = sorted(tuple(segments), key=lambda item: item.segment_id)
    resident = tuple(resident_exports)

    ids = [segment.segment_id for segment in linked]
    if len(ids) != len(set(ids)):
        raise PackError("multiple extension images use the same segment ID")

    public_names = [
        *(export.name for export in resident),
        *(
            export.name
            for segment in linked
            for export in segment.exports
        ),
    ]
    if len(public_names) != len(set(public_names)):
        raise PackError("multiple CODE entries export the same public name")

    if not main_payload:
        raise PackError("CODE 1 payload is empty")
    if len(main_payload) + _SEGMENT_HEADER_SIZE > _NEAR_CODE_LIMIT:
        raise PackError("CODE 1 exceeds the near-model segment limit")
    if not (
        _SEGMENT_HEADER_SIZE
        <= main_entry_offset
        < len(main_payload) + _SEGMENT_HEADER_SIZE
    ):
        raise PackError("CODE 1 entry offset does not point into its payload")
    if main_entry_offset & 1:
        raise PackError("CODE 1 entry offset is not word aligned")
    if not 0 <= main_attributes <= 0xFF:
        raise PackError("CODE 1 attributes do not fit in one byte")

    main_offsets = (main_entry_offset, *(export.offset for export in resident))
    entry_count = len(main_offsets) + sum(
        len(segment.exports) for segment in linked
    )
    _validate_jump_table_capacity(entry_count)

    resident_start, resident_end = _resident_routine_bounds(
        main_payload, len(main_offsets)
    )
    for index, routine_offset in enumerate(main_offsets):
        if not resident_start <= routine_offset < resident_end:
            description = (
                "launch entry"
                if index == 0
                else f"resident export {resident[index - 1].name!r}"
            )
            raise PackError(
                f"CODE 1 {description} does not point into the runtime image"
            )

    jump_table = bytearray()
    code_resources: list[Resource] = []
    first_entry_index = 0

    def add_segment(
        segment_id: int,
        payload: bytes,
        offsets: Sequence[int],
        attributes: int,
    ) -> None:
        nonlocal first_entry_index
        first_entry_offset = first_entry_index * _JUMP_TABLE_ENTRY_SIZE
        if first_entry_offset > 0xFFFF or len(offsets) > 0xFFFF:
            raise PackError(
                "segment header fields exceed the near-model word format"
            )
        segment_data = struct.pack(
            ">HH", first_entry_offset, len(offsets)
        ) + payload
        for offset in offsets:
            if not _SEGMENT_HEADER_SIZE <= offset < len(segment_data):
                raise PackError(
                    f"CODE {segment_id} jump-table entry is outside the segment"
                )
            if offset & 1:
                raise PackError(
                    f"CODE {segment_id} jump-table entry is not word aligned"
                )
            jump_table.extend(
                struct.pack(
                    ">HHHH",
                    offset,
                    0x3F3C,
                    segment_id,
                    0xA9F0,
                )
            )
        code_resources.append(
            Resource(
                b"CODE",
                segment_id,
                segment_data,
                attributes=attributes,
            )
        )
        first_entry_index += len(offsets)

    add_segment(1, main_payload, main_offsets, main_attributes)
    for segment in linked:
        add_segment(
            segment.segment_id,
            segment.payload,
            tuple(export.offset for export in segment.exports),
            segment.attributes,
        )

    jump_table_size = len(jump_table)
    code_zero = Resource(
        b"CODE",
        0,
        struct.pack(
            ">IIII",
            _JUMP_TABLE_OFFSET + jump_table_size,
            0,
            jump_table_size,
            _JUMP_TABLE_OFFSET,
        )
        + jump_table,
    )
    return (code_zero, *code_resources)


def verify_segmented_resource_fork(
    resource_fork: bytes,
) -> tuple[int, int]:
    """Validate near-model CODE 0 and every referenced CODE segment."""

    resources = parse_resource_fork(resource_fork)
    by_key = {
        (resource.resource_type, resource.resource_id): resource
        for resource in resources
    }
    try:
        code_zero = by_key[(b"CODE", 0)]
        code_one = by_key[(b"CODE", 1)]
    except KeyError as error:
        raise PackError(
            "segmented application is missing CODE 0 or CODE 1"
        ) from error

    if code_one.attributes & _MAIN_CODE_ATTRIBUTES != _MAIN_CODE_ATTRIBUTES:
        raise PackError("CODE 1 must remain preloaded and locked")
    if len(code_one.data) < _SEGMENT_HEADER_SIZE:
        raise PackError("CODE 1 is truncated")

    resident_first, resident_count = struct.unpack_from(">HH", code_one.data)
    if resident_first != 0 or resident_count == 0:
        raise PackError("CODE 1 has an invalid Segment Manager header")

    from mac68k_verify import verify_runtime

    image_size, _relocation_count = verify_runtime(
        code_one.data,
        expected_entry_count=resident_count,
    )
    resident_start = _SEGMENT_HEADER_SIZE + _RUNTIME_HEADER_SIZE
    resident_end = _SEGMENT_HEADER_SIZE + image_size

    if len(code_zero.data) < 16:
        raise PackError("CODE 0 is truncated")
    above_a5, below_a5, jump_size, jump_offset = struct.unpack_from(
        ">IIII", code_zero.data
    )
    if below_a5 != 0 or jump_offset != _JUMP_TABLE_OFFSET:
        raise PackError("CODE 0 has an unsupported A5-world layout")
    if jump_size == 0 or jump_size % _JUMP_TABLE_ENTRY_SIZE:
        raise PackError("CODE 0 jump-table size is invalid")
    if len(code_zero.data) != 16 + jump_size:
        raise PackError(
            "CODE 0 length does not match its jump-table size"
        )
    if above_a5 != _JUMP_TABLE_OFFSET + jump_size:
        raise PackError(
            "CODE 0 above-A5 size does not match its jump table"
        )

    entry_count = jump_size // _JUMP_TABLE_ENTRY_SIZE
    _validate_jump_table_capacity(entry_count)
    entries_by_segment: dict[int, list[tuple[int, int]]] = {}
    for index in range(entry_count):
        offset = 16 + index * _JUMP_TABLE_ENTRY_SIZE
        routine_offset, instruction, segment_id, trap = struct.unpack_from(
            ">HHHH", code_zero.data, offset
        )
        if instruction != 0x3F3C or trap != 0xA9F0:
            raise PackError(
                f"jump-table entry {index} is not an unloaded "
                "near-model entry"
            )
        if not 1 <= segment_id <= 0x7FFF:
            raise PackError(
                f"jump-table entry {index} has an invalid segment ID"
            )
        entries_by_segment.setdefault(segment_id, []).append(
            (index, routine_offset)
        )

    if 1 not in entries_by_segment or entries_by_segment[1][0][0] != 0:
        raise PackError("jump-table entry zero must launch CODE 1")

    for segment_id, entries in entries_by_segment.items():
        key = (b"CODE", segment_id)
        if key not in by_key:
            raise PackError(
                f"jump table references missing CODE {segment_id}"
            )
        segment = by_key[key]
        if len(segment.data) < _SEGMENT_HEADER_SIZE:
            raise PackError(f"CODE {segment_id} is truncated")

        first_offset, count = struct.unpack_from(">HH", segment.data)
        expected_first = entries[0][0] * _JUMP_TABLE_ENTRY_SIZE
        if first_offset != expected_first or count != len(entries):
            raise PackError(
                f"CODE {segment_id} header does not match its "
                "jump-table entries"
            )
        expected_indices = list(
            range(entries[0][0], entries[0][0] + len(entries))
        )
        if [index for index, _ in entries] != expected_indices:
            raise PackError(
                f"CODE {segment_id} jump-table entries are not contiguous"
            )
        for index, routine_offset in entries:
            if not (
                _SEGMENT_HEADER_SIZE
                <= routine_offset
                < len(segment.data)
            ):
                raise PackError(
                    f"jump-table entry {index} points outside "
                    f"CODE {segment_id}"
                )
            if routine_offset & 1:
                raise PackError(
                    f"jump-table entry {index} is not word aligned"
                )
            if segment_id == 1 and not (
                resident_start <= routine_offset < resident_end
            ):
                raise PackError(
                    f"jump-table entry {index} points into CODE 1 runtime "
                    "metadata instead of the linked image"
                )

    referenced = set(entries_by_segment)
    present = {
        resource.resource_id
        for resource in resources
        if resource.resource_type == b"CODE" and resource.resource_id > 0
    }
    if present != referenced:
        extras = ", ".join(
            str(value) for value in sorted(present - referenced)
        )
        raise PackError(f"unreferenced CODE resources: {extras}")
    return len(referenced), entry_count

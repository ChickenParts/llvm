#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Transport-container preservation and repacking for segmented Mac apps."""

from __future__ import annotations

import dataclasses
import pathlib
import struct
from collections.abc import Sequence

from mac68k_applesingle import build_applesingle, parse_applesingle
from mac68k_binhex import build_binhex, looks_like_binhex, parse_binhex
from mac68k_common import (
    PackError,
    _APPLESINGLE_DATA_FORK,
    _APPLESINGLE_FINDER_INFO,
    _APPLESINGLE_MAGIC,
    _JUMP_TABLE_ENTRY_SIZE,
    _JUMP_TABLE_OFFSET,
    _MACBINARY_II_VERSION,
    _MACBINARY_MIN_VERSION,
    _MACBINARY_VERSION,
    _RUNTIME_HEADER,
    _RUNTIME_HEADER_SIZE,
    _RUNTIME_MAGIC,
    _RUNTIME_VERSION,
    _SEGMENT_HEADER_SIZE,
)
from mac68k_formats import (
    Resource,
    build_macbinary,
    build_resource_fork,
    macbinary_crc,
    source_date_epoch,
)
from mac68k_elf import ELF32M68k
from mac68k_resources import parse_resource_fork
from mac68k_segment_code import (
    build_segmented_code_resources,
    verify_segmented_resource_fork,
)
from mac68k_segment_elf import (
    LinkedSegment,
    ResolvedExport,
    resolve_manifest,
    resolve_resident_exports,
)
from mac68k_segment_manifest import SegmentManifest

try:
    from mac68k_appledouble import (
        appledouble_header_path,
        parse_appledouble,
        write_appledouble_pair,
    )
    from mac68k_common import _APPLEDOUBLE_MAGIC
except ImportError:
    appledouble_header_path = None
    parse_appledouble = None
    write_appledouble_pair = None
    _APPLEDOUBLE_MAGIC = -1


@dataclasses.dataclass(frozen=True)
class ContainerImage:
    resource_fork: bytes
    name: str
    creator: str
    container_format: str
    finder_flags: int = 0


def _finder_metadata(
    entries: dict[int, bytes], default_creator: str = "LLVM"
) -> tuple[str, int]:
    finder = entries.get(_APPLESINGLE_FINDER_INFO)
    if finder is None:
        return default_creator, 0
    if len(finder) != 32:
        raise PackError("Finder Info entry must contain 32 bytes")
    if finder[:4] != b"APPL":
        raise PackError("segmented base container is not an APPL file")
    creator = finder[4:8].decode("mac_roman", errors="replace")
    flags = struct.unpack_from(">H", finder, 8)[0]
    return creator, flags


def _require_empty_data_fork(
    entries: dict[int, bytes], *, container: str
) -> None:
    if entries.get(_APPLESINGLE_DATA_FORK, b""):
        raise PackError(
            f"{container} base application has a non-empty data fork; "
            "segmented repacking currently supports resource-only applications"
        )


def _macbinary_resource_fork(data: bytes) -> tuple[bytes, str, str, str, int]:
    if len(data) < 128:
        raise PackError("truncated MacBinary header")
    header = data[:128]
    name_length = header[1]
    if header[0] != 0 or not 1 <= name_length <= 63:
        raise PackError("invalid MacBinary filename header")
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
    if struct.unpack_from(">H", header, 124)[0] != macbinary_crc(header[:124]):
        raise PackError("MacBinary header CRC mismatch")
    if header[65:69] != b"APPL":
        raise PackError("segmented base MacBinary file is not an APPL file")
    if struct.unpack_from(">H", header, 99)[0] != 0:
        raise PackError("MacBinary comments are not supported")
    if struct.unpack_from(">H", header, 120)[0] != 0:
        raise PackError("MacBinary secondary headers are not supported")
    data_length = struct.unpack_from(">I", header, 83)[0]
    resource_length = struct.unpack_from(">I", header, 87)[0]
    if data_length:
        raise PackError(
            "MacBinary base application has a non-empty data fork; segmented "
            "repacking currently supports resource-only applications"
        )
    resource_offset = 128 + ((data_length + 127) & -128)
    resource_end = resource_offset + resource_length
    container_end = (resource_end + 127) & -128
    if resource_offset > len(data) or resource_length > len(data) - resource_offset:
        raise PackError("truncated MacBinary resource fork")
    if len(data) != container_end:
        raise PackError("unexpected MacBinary length")
    if any(data[128 + data_length : resource_offset]):
        raise PackError("MacBinary data-fork padding is not zero")
    if any(data[resource_end:container_end]):
        raise PackError("MacBinary resource-fork padding is not zero")
    name = header[2 : 2 + name_length].decode("mac_roman", errors="replace")
    creator = header[69:73].decode("mac_roman", errors="replace")
    finder_flags = (header[73] << 8) | header[101]
    fmt = "macbinary2" if version == _MACBINARY_II_VERSION else "macbinary"
    return data[resource_offset:resource_end], name, creator, fmt, finder_flags


def read_container(path: pathlib.Path) -> ContainerImage:
    path = path.resolve()
    try:
        data = path.read_bytes()
    except OSError as error:
        raise PackError(f"cannot read {path}: {error}") from error

    fallback_name = path.name[2:] if path.name.startswith("._") else path.stem
    if path.suffix.lower() == ".hqx" or looks_like_binhex(data):
        parsed = parse_binhex(data)
        if parsed.file_type != "APPL":
            raise PackError("segmented base BinHex file is not an APPL file")
        if parsed.data_fork:
            raise PackError(
                "BinHex base application has a non-empty data fork; "
                "segmented repacking currently supports resource-only applications"
            )
        return ContainerImage(
            parsed.resource_fork,
            parsed.name or fallback_name,
            parsed.creator,
            "binhex",
            parsed.finder_flags,
        )

    if not path.name.startswith("._") and appledouble_header_path is not None:
        header_path = appledouble_header_path(path)
        if header_path.is_file():
            header_data = header_path.read_bytes()
            if (
                len(header_data) >= 4
                and struct.unpack_from(">I", header_data)[0]
                == _APPLEDOUBLE_MAGIC
            ):
                assert parse_appledouble is not None
                if data:
                    raise PackError(
                        "AppleDouble base application has a non-empty data fork; "
                        "segmented repacking currently supports resource-only "
                        "applications"
                    )
                parsed = parse_appledouble(header_data)
                creator, finder_flags = _finder_metadata(parsed.entries)
                return ContainerImage(
                    parsed.resource_fork,
                    parsed.real_name or fallback_name,
                    creator,
                    "appledouble",
                    finder_flags,
                )

    if len(data) >= 4:
        magic = struct.unpack_from(">I", data)[0]
        if magic == _APPLESINGLE_MAGIC:
            parsed = parse_applesingle(data)
            _require_empty_data_fork(parsed.entries, container="AppleSingle")
            creator, finder_flags = _finder_metadata(parsed.entries)
            return ContainerImage(
                parsed.resource_fork,
                parsed.real_name or fallback_name,
                creator,
                "applesingle",
                finder_flags,
            )
        if magic == _APPLEDOUBLE_MAGIC and parse_appledouble is not None:
            parsed = parse_appledouble(data)
            creator, finder_flags = _finder_metadata(parsed.entries)
            return ContainerImage(
                parsed.resource_fork,
                parsed.real_name or fallback_name,
                creator,
                "appledouble",
                finder_flags,
            )

    if len(data) >= 128 and 1 <= data[1] <= 63:
        resource_fork, name, creator, fmt, finder_flags = (
            _macbinary_resource_fork(data)
        )
        return ContainerImage(resource_fork, name, creator, fmt, finder_flags)

    parse_resource_fork(data)
    return ContainerImage(data, fallback_name, "LLVM", "resource-fork")


def _base_code_resources(
    resources: Sequence[Resource],
) -> tuple[Resource, Resource]:
    by_key = {
        (resource.resource_type, resource.resource_id): resource
        for resource in resources
    }
    try:
        code_zero = by_key[(b"CODE", 0)]
        code_one = by_key[(b"CODE", 1)]
    except KeyError as error:
        raise PackError("base application is missing CODE 0 or CODE 1") from error
    other_segments = sorted(
        resource.resource_id
        for resource in resources
        if resource.resource_type == b"CODE" and resource.resource_id > 1
    )
    if other_segments:
        raise PackError(
            "base application is already segmented; repack from its original "
            "single-segment output"
        )
    if len(code_zero.data) != 16 + _JUMP_TABLE_ENTRY_SIZE:
        raise PackError("base CODE 0 does not contain exactly one jump-table entry")
    above_a5, below_a5, jump_size, jump_offset = struct.unpack_from(
        ">IIII", code_zero.data
    )
    if (above_a5, below_a5, jump_size, jump_offset) != (
        _JUMP_TABLE_OFFSET + _JUMP_TABLE_ENTRY_SIZE,
        0,
        _JUMP_TABLE_ENTRY_SIZE,
        _JUMP_TABLE_OFFSET,
    ):
        raise PackError("base CODE 0 has an unsupported layout")
    return code_zero, code_one


def _packaged_runtime_identity(
    code_one: bytes,
) -> tuple[bytes, tuple[int, ...]]:
    if len(code_one) < _SEGMENT_HEADER_SIZE + _RUNTIME_HEADER_SIZE:
        raise PackError("base CODE 1 is truncated")
    runtime = code_one[_SEGMENT_HEADER_SIZE:]
    magic, version, image_size, table_offset, relocation_count = (
        _RUNTIME_HEADER.unpack_from(runtime)
    )
    if magic != _RUNTIME_MAGIC or version != _RUNTIME_VERSION:
        raise PackError("base CODE 1 has an unsupported runtime header")
    if image_size < _RUNTIME_HEADER_SIZE or image_size > len(runtime):
        raise PackError("base CODE 1 has an invalid runtime image size")
    if table_offset != image_size:
        raise PackError("base CODE 1 has an invalid relocation-table offset")
    table_size = relocation_count * 2
    if table_offset + table_size != len(runtime):
        raise PackError("base CODE 1 has an invalid relocation table")

    rebases: list[int] = []
    previous = -1
    table = runtime[table_offset : table_offset + table_size]
    for (runtime_offset,) in struct.iter_unpack(">H", table):
        if runtime_offset <= previous:
            raise PackError(
                "base CODE 1 relocation offsets are not strictly increasing"
            )
        if (
            runtime_offset < _RUNTIME_HEADER_SIZE
            or runtime_offset & 1
            or runtime_offset + 4 > image_size
        ):
            raise PackError(
                f"base CODE 1 has invalid relocation offset "
                f"0x{runtime_offset:x}"
            )
        rebases.append(runtime_offset - _RUNTIME_HEADER_SIZE)
        previous = runtime_offset

    return (
        runtime[_RUNTIME_HEADER_SIZE:image_size],
        tuple(rebases),
    )


def repack_application(
    base: ContainerImage,
    manifest: SegmentManifest,
    *,
    resident_exports: Sequence[ResolvedExport] = (),
    resident_elf: pathlib.Path | None = None,
) -> tuple[bytes, tuple[LinkedSegment, ...]]:
    resources = list(parse_resource_fork(base.resource_fork))
    code_zero, code_one = _base_code_resources(resources)
    entry_offset, instruction, segment_id, trap = struct.unpack_from(
        ">HHHH", code_zero.data, 16
    )
    if (instruction, segment_id, trap) != (0x3F3C, 1, 0xA9F0):
        raise PackError("base CODE 0 launch entry is not the standard unloaded entry")
    if len(code_one.data) < _SEGMENT_HEADER_SIZE:
        raise PackError("base CODE 1 is truncated")
    first_entry, entry_count = struct.unpack_from(">HH", code_one.data)
    if (first_entry, entry_count) != (0, 1):
        raise PackError("base CODE 1 does not describe the launch entry")

    resolved_resident = tuple(resident_exports)
    expected_entries = tuple(
        (export.name, export.symbol)
        for export in manifest.resident_exports
    )
    actual_entries = tuple(
        (export.name, export.symbol) for export in resolved_resident
    )
    if resolved_resident and resident_elf is not None:
        raise PackError(
            "resident exports and a resident ELF sidecar cannot both be "
            "provided"
        )
    if resolved_resident and actual_entries != expected_entries:
        raise PackError(
            "resolved resident exports do not match the segment manifest"
        )

    if manifest.resident_exports and not resolved_resident:
        if resident_elf is None:
            raise PackError(
                "segment manifest declares resident_exports but no resident "
                "ELF sidecar was provided"
            )
        resident = ELF32M68k.read(resident_elf)
        resident_image, resident_entry, resident_rebases = (
            resident.extract_runtime_image()
        )
        expected_image, expected_rebases = _packaged_runtime_identity(
            code_one.data
        )
        expected_entry = (
            entry_offset
            - _SEGMENT_HEADER_SIZE
            - _RUNTIME_HEADER_SIZE
        )
        if not 0 <= expected_entry < len(expected_image):
            raise PackError(
                "base CODE 0 launch entry is outside the linked resident image"
            )
        if resident_image != expected_image:
            raise PackError(
                f"{resident.source}: resident ELF image does not match "
                "packaged CODE 1; the sidecar is stale or belongs to "
                "another application"
            )
        if resident_entry != expected_entry:
            raise PackError(
                f"{resident.source}: resident ELF entry point does not match "
                "the packaged CODE 0 launch entry"
            )
        if tuple(resident_rebases) != expected_rebases:
            raise PackError(
                f"{resident.source}: resident ELF load-time rebases do not "
                "match packaged CODE 1"
            )
        resolved_resident = resolve_resident_exports(resident, manifest)
    elif resident_elf is not None:
        raise PackError(
            "--resident-elf requires resident_exports in the segment manifest"
        )

    linked = resolve_manifest(manifest)
    generated = build_segmented_code_resources(
        code_one.data[_SEGMENT_HEADER_SIZE:],
        entry_offset,
        linked,
        resident_exports=resolved_resident,
        main_attributes=code_one.attributes,
    )
    preserved = [
        resource
        for resource in resources
        if not (
            resource.resource_type == b"CODE"
            and resource.resource_id in (0, 1)
        )
    ]
    resource_fork = build_resource_fork((*generated, *preserved))
    verify_segmented_resource_fork(resource_fork)
    return resource_fork, linked


def write_container(
    output: pathlib.Path,
    resource_fork: bytes,
    *,
    container_format: str,
    name: str,
    creator: str,
    finder_flags: int = 0,
) -> tuple[pathlib.Path, ...]:
    timestamp = source_date_epoch()
    if container_format == "resource-fork":
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_bytes(resource_fork)
        return (output,)
    if container_format == "macbinary":
        data = build_macbinary(
            resource_fork,
            name=name,
            creator=creator,
            finder_flags=finder_flags,
            created=timestamp,
            modified=timestamp,
        )
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_bytes(data)
        return (output,)
    if container_format == "macbinary2":
        data = build_macbinary(
            resource_fork,
            name=name,
            creator=creator,
            finder_flags=finder_flags,
            version=_MACBINARY_II_VERSION,
            created=timestamp,
            modified=timestamp,
        )
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_bytes(data)
        return (output,)
    if container_format == "applesingle":
        data = build_applesingle(
            resource_fork,
            name=name,
            creator=creator,
            finder_flags=finder_flags,
            created=timestamp,
            modified=timestamp,
        )
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_bytes(data)
        return (output,)
    if container_format == "binhex":
        data = build_binhex(
            resource_fork,
            name=name,
            creator=creator,
            file_type="APPL",
            finder_flags=finder_flags,
        )
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_bytes(data)
        return (output,)
    if container_format == "appledouble":
        if write_appledouble_pair is None:
            raise PackError(
                "this toolchain build does not include AppleDouble support"
            )
        header = write_appledouble_pair(
            output,
            resource_fork,
            name=name,
            creator=creator,
            finder_flags=finder_flags,
            created=timestamp,
            modified=timestamp,
        )
        return output, header
    raise PackError(f"unsupported output format {container_format!r}")

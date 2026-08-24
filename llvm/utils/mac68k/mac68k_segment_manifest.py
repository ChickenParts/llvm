#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Manifest parsing and A5 veneer generation for classic Mac CODE segments."""

from __future__ import annotations

import dataclasses
import json
import pathlib
import re

from mac68k_common import (
    PackError,
    _JUMP_TABLE_ENTRY_SIZE,
    _JUMP_TABLE_OFFSET,
)

_MANIFEST_VERSION = 1
_STUB_SECTION = ".text.mac68k.jumptable"
_SYMBOL_RE = re.compile(r"[A-Za-z_.$][A-Za-z0-9_.$]*\Z")

@dataclasses.dataclass(frozen=True)
class SegmentExport:
    """One public jump-table name and its implementation symbol."""

    name: str
    symbol: str

    def __post_init__(self) -> None:
        for label, value in (("export name", self.name), ("implementation symbol", self.symbol)):
            if not _SYMBOL_RE.fullmatch(value):
                raise PackError(f"invalid classic segment {label} {value!r}")

@dataclasses.dataclass(frozen=True)
class SegmentSpec:
    """A manifest entry for one separately linked CODE resource."""

    segment_id: int
    elf_path: pathlib.Path
    exports: tuple[SegmentExport, ...]
    attributes: int = 0

    def __post_init__(self) -> None:
        if not 2 <= self.segment_id <= 0x7FFF:
            raise PackError("extension segment IDs must be in the range 2..32767")
        if not self.exports:
            raise PackError(f"segment {self.segment_id} exports no routines")
        if not 0 <= self.attributes <= 0xFF:
            raise PackError(f"segment {self.segment_id} attributes do not fit in one byte")
        names = [export.name for export in self.exports]
        symbols = [export.symbol for export in self.exports]
        if len(names) != len(set(names)):
            raise PackError(f"segment {self.segment_id} repeats an export name")
        if len(symbols) != len(set(symbols)):
            raise PackError(f"segment {self.segment_id} repeats an implementation symbol")

@dataclasses.dataclass(frozen=True)
class SegmentManifest:
    """Deterministically ordered collection of extension segment definitions."""

    path: pathlib.Path
    segments: tuple[SegmentSpec, ...]

    def __post_init__(self) -> None:
        if not self.segments:
            raise PackError("segment manifest contains no extension segments")
        ids = [segment.segment_id for segment in self.segments]
        if len(ids) != len(set(ids)):
            raise PackError("segment manifest repeats a segment ID")
        names = [export.name for segment in self.segments for export in segment.exports]
        if len(names) != len(set(names)):
            raise PackError("segment manifest repeats a public export name")

    def entries(self) -> tuple[tuple[int, SegmentExport], ...]:
        return tuple(
            (segment.segment_id, export)
            for segment in self.segments
            for export in segment.exports
        )

def _expect_mapping(value: object, description: str) -> dict[str, object]:
    if not isinstance(value, dict) or not all(isinstance(key, str) for key in value):
        raise PackError(f"{description} must be a JSON object")
    return value

def _expect_list(value: object, description: str) -> list[object]:
    if not isinstance(value, list):
        raise PackError(f"{description} must be a JSON array")
    return value

def _parse_export(value: object, *, segment_id: int) -> SegmentExport:
    if isinstance(value, str):
        return SegmentExport(value, value)
    item = _expect_mapping(value, f"segment {segment_id} export")
    unknown = set(item) - {"name", "symbol"}
    if unknown:
        raise PackError(
            f"segment {segment_id} export has unknown keys: {', '.join(sorted(unknown))}"
        )
    name = item.get("name")
    symbol = item.get("symbol", name)
    if not isinstance(name, str) or not isinstance(symbol, str):
        raise PackError(f"segment {segment_id} export name and symbol must be strings")
    return SegmentExport(name, symbol)

def load_manifest(path: pathlib.Path) -> SegmentManifest:
    """Load and strictly validate a versioned segment JSON manifest."""

    path = path.resolve()
    try:
        document = json.loads(path.read_text(encoding="utf-8"))
    except OSError as error:
        raise PackError(f"cannot read segment manifest {path}: {error}") from error
    except json.JSONDecodeError as error:
        raise PackError(
            f"malformed segment manifest {path}:{error.lineno}:{error.colno}: {error.msg}"
        ) from error

    root = _expect_mapping(document, "segment manifest")
    unknown = set(root) - {"version", "segments"}
    if unknown:
        raise PackError(f"segment manifest has unknown keys: {', '.join(sorted(unknown))}")
    if root.get("version") != _MANIFEST_VERSION:
        raise PackError(
            f"segment manifest version must be {_MANIFEST_VERSION}, got {root.get('version')!r}"
        )

    specs: list[SegmentSpec] = []
    for raw_segment in _expect_list(root.get("segments"), "segment manifest segments"):
        item = _expect_mapping(raw_segment, "segment entry")
        unknown = set(item) - {"id", "elf", "exports", "attributes"}
        if unknown:
            raise PackError(f"segment entry has unknown keys: {', '.join(sorted(unknown))}")
        segment_id = item.get("id")
        elf_name = item.get("elf")
        attributes = item.get("attributes", 0)
        if not isinstance(segment_id, int) or isinstance(segment_id, bool):
            raise PackError("segment id must be an integer")
        if not isinstance(elf_name, str) or not elf_name:
            raise PackError(f"segment {segment_id} elf must be a non-empty path string")
        if not isinstance(attributes, int) or isinstance(attributes, bool):
            raise PackError(f"segment {segment_id} attributes must be an integer")
        exports = tuple(
            _parse_export(export, segment_id=segment_id)
            for export in _expect_list(item.get("exports"), f"segment {segment_id} exports")
        )
        elf_path = pathlib.Path(elf_name)
        if not elf_path.is_absolute():
            elf_path = path.parent / elf_path
        specs.append(
            SegmentSpec(
                segment_id=segment_id,
                elf_path=elf_path.resolve(),
                exports=exports,
                attributes=attributes,
            )
        )

    specs.sort(key=lambda spec: spec.segment_id)
    return SegmentManifest(path=path, segments=tuple(specs))

def _validate_jump_table_capacity(entry_count: int) -> None:
    if entry_count <= 0:
        raise PackError("a classic application needs at least one jump-table entry")
    last_displacement = _JUMP_TABLE_OFFSET + (entry_count - 1) * _JUMP_TABLE_ENTRY_SIZE + 2
    if last_displacement > 0x7FFF:
        raise PackError(
            "near-model jump table exceeds the signed 16-bit A5 displacement range"
        )

def jump_table_entries(manifest: SegmentManifest) -> tuple[tuple[int, int, SegmentExport], ...]:
    """Return ``(index, segment_id, export)`` tuples for generated stubs."""

    entries = tuple(
        (index, segment_id, export)
        for index, (segment_id, export) in enumerate(manifest.entries(), start=1)
    )
    _validate_jump_table_capacity(1 + len(entries))
    return entries

def generate_stub_assembly(manifest: SegmentManifest) -> str:
    """Generate tail-jump veneers preserving the ordinary M68k C stack ABI."""

    lines = [
        "; Auto-generated by llvm-mac68k-segment; do not edit.",
        f'.section {_STUB_SECTION},"ax",@progbits',
        ".p2align 1",
        "",
    ]
    for index, segment_id, export in jump_table_entries(manifest):
        displacement = _JUMP_TABLE_OFFSET + index * _JUMP_TABLE_ENTRY_SIZE + 2
        lines.extend(
            (
                f"; CODE {segment_id}, jump-table entry {index}",
                f".globl {export.name}",
                f".type {export.name},@function",
                f"{export.name}:",
                f"        jmp     {displacement}(%a5)",
                f".size {export.name}, .-{export.name}",
                "",
            )
        )
    return "\n".join(lines)

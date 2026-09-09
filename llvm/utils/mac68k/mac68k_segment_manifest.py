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
_RESIDENT_STUB_SECTION = ".text.mac68k.jumptable"
_IMPORT_STUB_SECTION = ".text.mac68k.imports"
_SYMBOL_RE = re.compile(r"[A-Za-z_.$][A-Za-z0-9_.$]*\Z")
_FORBIDDEN_LINK_INPUTS = {
    "-o",
    "--output",
    "-r",
    "--relocatable",
    "-shared",
    "--shared",
    "-pie",
    "--pie",
    "-T",
    "--script",
}


@dataclasses.dataclass(frozen=True)
class SegmentExport:
    """One public jump-table name and its implementation symbol."""

    name: str
    symbol: str

    def __post_init__(self) -> None:
        for label, value in (
            ("export name", self.name),
            ("implementation symbol", self.symbol),
        ):
            if not _SYMBOL_RE.fullmatch(value):
                raise PackError(f"invalid classic segment {label} {value!r}")


@dataclasses.dataclass(frozen=True)
class SegmentImport:
    """One imported public entry and the local veneer symbol which names it."""

    name: str
    symbol: str

    def __post_init__(self) -> None:
        for label, value in (
            ("import name", self.name),
            ("local import symbol", self.symbol),
        ):
            if not _SYMBOL_RE.fullmatch(value):
                raise PackError(f"invalid classic segment {label} {value!r}")


@dataclasses.dataclass(frozen=True)
class SegmentSpec:
    """A manifest entry for one separately linked CODE resource."""

    segment_id: int
    elf_path: pathlib.Path
    exports: tuple[SegmentExport, ...]
    attributes: int = 0
    imports: tuple[SegmentImport, ...] = ()
    inputs: tuple[str, ...] = ()

    def __post_init__(self) -> None:
        if not 2 <= self.segment_id <= 0x7FFF:
            raise PackError("extension segment IDs must be in the range 2..32767")
        if not self.exports:
            raise PackError(f"segment {self.segment_id} exports no routines")
        if not 0 <= self.attributes <= 0xFF:
            raise PackError(
                f"segment {self.segment_id} attributes do not fit in one byte"
            )

        export_names = [export.name for export in self.exports]
        export_symbols = [export.symbol for export in self.exports]
        import_names = [item.name for item in self.imports]
        import_symbols = [item.symbol for item in self.imports]
        if len(export_names) != len(set(export_names)):
            raise PackError(f"segment {self.segment_id} repeats an export name")
        if len(export_symbols) != len(set(export_symbols)):
            raise PackError(
                f"segment {self.segment_id} repeats an implementation symbol"
            )
        if len(import_names) != len(set(import_names)):
            raise PackError(f"segment {self.segment_id} repeats an import target")
        if len(import_symbols) != len(set(import_symbols)):
            raise PackError(f"segment {self.segment_id} repeats an import symbol")
        collisions = set(export_symbols) & set(import_symbols)
        if collisions:
            names = ", ".join(sorted(collisions))
            raise PackError(
                f"segment {self.segment_id} uses symbols as both exports and "
                f"imports: {names}"
            )

        for value in self.inputs:
            if not value or "\0" in value:
                raise PackError(
                    f"segment {self.segment_id} has an invalid linker input"
                )
            spelling = value.split("=", 1)[0]
            if (
                spelling in _FORBIDDEN_LINK_INPUTS
                or (value.startswith("-o") and value != "-o")
                or (value.startswith("-T") and value != "-T")
            ):
                raise PackError(
                    f"segment {self.segment_id} linker input {value!r} "
                    "would override the managed segment link"
                )
            if (
                not value.startswith(("-", "@"))
                and pathlib.Path(value) == self.elf_path
            ):
                raise PackError(
                    f"segment {self.segment_id} uses its output ELF as an input"
                )


@dataclasses.dataclass(frozen=True)
class SegmentManifest:
    """Deterministically ordered CODE segment and resident entry definitions."""

    path: pathlib.Path
    segments: tuple[SegmentSpec, ...]
    resident_exports: tuple[SegmentExport, ...] = ()

    def __post_init__(self) -> None:
        if not self.segments:
            raise PackError("segment manifest contains no extension segments")

        ids = [segment.segment_id for segment in self.segments]
        if len(ids) != len(set(ids)):
            raise PackError("segment manifest repeats a segment ID")

        exports = [
            *self.resident_exports,
            *(
                export
                for segment in self.segments
                for export in segment.exports
            ),
        ]
        names = [export.name for export in exports]
        if len(names) != len(set(names)):
            raise PackError("segment manifest repeats a public export name")

        resident_symbols = [export.symbol for export in self.resident_exports]
        if len(resident_symbols) != len(set(resident_symbols)):
            raise PackError("segment manifest repeats a resident export symbol")

        entries = self.entry_map()
        for segment in self.segments:
            own_exports = {export.name for export in segment.exports}
            for item in segment.imports:
                target = entries.get(item.name)
                if target is None:
                    raise PackError(
                        f"segment {segment.segment_id} imports unknown public "
                        f"entry {item.name!r}"
                    )
                if target[1] == segment.segment_id or item.name in own_exports:
                    raise PackError(
                        f"segment {segment.segment_id} imports its own export "
                        f"{item.name!r}"
                    )

    def entries(self) -> tuple[tuple[int, SegmentExport], ...]:
        """Return public entries in deterministic jump-table order."""

        return (
            *((1, export) for export in self.resident_exports),
            *(
                (segment.segment_id, export)
                for segment in self.segments
                for export in segment.exports
            ),
        )

    def entry_map(self) -> dict[str, tuple[int, int, SegmentExport]]:
        """Map public names to ``(index, segment_id, export)`` tuples."""

        return {
            export.name: (index, segment_id, export)
            for index, (segment_id, export) in enumerate(
                self.entries(), start=1
            )
        }

    def segment(self, segment_id: int) -> SegmentSpec:
        for segment in self.segments:
            if segment.segment_id == segment_id:
                return segment
        raise PackError(f"segment manifest has no segment {segment_id}")


def _expect_mapping(value: object, description: str) -> dict[str, object]:
    if not isinstance(value, dict) or not all(
        isinstance(key, str) for key in value
    ):
        raise PackError(f"{description} must be a JSON object")
    return value


def _expect_list(value: object, description: str) -> list[object]:
    if not isinstance(value, list):
        raise PackError(f"{description} must be a JSON array")
    return value


def _parse_export(value: object, *, description: str) -> SegmentExport:
    if isinstance(value, str):
        return SegmentExport(value, value)
    item = _expect_mapping(value, description)
    unknown = set(item) - {"name", "symbol"}
    if unknown:
        raise PackError(
            f"{description} has unknown keys: {', '.join(sorted(unknown))}"
        )
    name = item.get("name")
    symbol = item.get("symbol", name)
    if not isinstance(name, str) or not isinstance(symbol, str):
        raise PackError(f"{description} name and symbol must be strings")
    return SegmentExport(name, symbol)


def _parse_import(value: object, *, segment_id: int) -> SegmentImport:
    description = f"segment {segment_id} import"
    if isinstance(value, str):
        return SegmentImport(value, value)
    item = _expect_mapping(value, description)
    unknown = set(item) - {"name", "symbol"}
    if unknown:
        raise PackError(
            f"{description} has unknown keys: {', '.join(sorted(unknown))}"
        )
    name = item.get("name")
    symbol = item.get("symbol", name)
    if not isinstance(name, str) or not isinstance(symbol, str):
        raise PackError(f"{description} name and symbol must be strings")
    return SegmentImport(name, symbol)


def _resolve_link_input(value: str, base: pathlib.Path) -> str:
    """Resolve path-bearing LLD inputs relative to the manifest directory."""

    if not value or "\0" in value:
        raise PackError("segment linker inputs must be non-empty strings")

    if value.startswith("@") and len(value) > 1:
        response = pathlib.Path(value[1:])
        if not response.is_absolute():
            response = base / response
        return "@" + str(response.resolve())

    if value.startswith("-L") and len(value) > 2:
        directory = pathlib.Path(value[2:])
        if not directory.is_absolute():
            directory = base / directory
        return "-L" + str(directory.resolve())

    prefix = "--library-path="
    if value.startswith(prefix):
        directory = pathlib.Path(value[len(prefix) :])
        if not directory.is_absolute():
            directory = base / directory
        return prefix + str(directory.resolve())

    if value.startswith("-"):
        return value

    path = pathlib.Path(value)
    if not path.is_absolute():
        path = base / path
    return str(path.resolve())


def load_manifest(path: pathlib.Path) -> SegmentManifest:
    """Load and strictly validate a versioned segment JSON manifest."""

    path = path.resolve()
    try:
        document = json.loads(path.read_text(encoding="utf-8"))
    except OSError as error:
        raise PackError(f"cannot read segment manifest {path}: {error}") from error
    except json.JSONDecodeError as error:
        raise PackError(
            f"malformed segment manifest {path}:{error.lineno}:"
            f"{error.colno}: {error.msg}"
        ) from error

    root = _expect_mapping(document, "segment manifest")
    unknown = set(root) - {"version", "resident_exports", "segments"}
    if unknown:
        raise PackError(
            f"segment manifest has unknown keys: {', '.join(sorted(unknown))}"
        )
    if root.get("version") != _MANIFEST_VERSION:
        raise PackError(
            f"segment manifest version must be {_MANIFEST_VERSION}, "
            f"got {root.get('version')!r}"
        )

    resident_exports = tuple(
        _parse_export(value, description="resident export")
        for value in _expect_list(
            root.get("resident_exports", []),
            "segment manifest resident_exports",
        )
    )

    specs: list[SegmentSpec] = []
    for raw_segment in _expect_list(
        root.get("segments"), "segment manifest segments"
    ):
        item = _expect_mapping(raw_segment, "segment entry")
        unknown = set(item) - {
            "id",
            "elf",
            "exports",
            "imports",
            "inputs",
            "attributes",
        }
        if unknown:
            raise PackError(
                f"segment entry has unknown keys: "
                f"{', '.join(sorted(unknown))}"
            )
        segment_id = item.get("id")
        elf_name = item.get("elf")
        attributes = item.get("attributes", 0)
        if not isinstance(segment_id, int) or isinstance(segment_id, bool):
            raise PackError("segment id must be an integer")
        if not isinstance(elf_name, str) or not elf_name:
            raise PackError(
                f"segment {segment_id} elf must be a non-empty path string"
            )
        if not isinstance(attributes, int) or isinstance(attributes, bool):
            raise PackError(
                f"segment {segment_id} attributes must be an integer"
            )

        exports = tuple(
            _parse_export(
                export,
                description=f"segment {segment_id} export",
            )
            for export in _expect_list(
                item.get("exports"), f"segment {segment_id} exports"
            )
        )
        imports = tuple(
            _parse_import(value, segment_id=segment_id)
            for value in _expect_list(
                item.get("imports", []), f"segment {segment_id} imports"
            )
        )
        raw_inputs = _expect_list(
            item.get("inputs", []), f"segment {segment_id} inputs"
        )
        if not all(isinstance(value, str) for value in raw_inputs):
            raise PackError(
                f"segment {segment_id} inputs must contain only strings"
            )
        inputs = tuple(
            _resolve_link_input(value, path.parent)
            for value in raw_inputs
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
                imports=imports,
                inputs=inputs,
            )
        )

    specs.sort(key=lambda spec: spec.segment_id)
    return SegmentManifest(
        path=path,
        segments=tuple(specs),
        resident_exports=resident_exports,
    )


def _validate_jump_table_capacity(entry_count: int) -> None:
    if entry_count <= 0:
        raise PackError(
            "a classic application needs at least one jump-table entry"
        )
    last_displacement = (
        _JUMP_TABLE_OFFSET
        + (entry_count - 1) * _JUMP_TABLE_ENTRY_SIZE
        + 2
    )
    if last_displacement > 0x7FFF:
        raise PackError(
            "near-model jump table exceeds the signed 16-bit A5 "
            "displacement range"
        )


def jump_table_entries(
    manifest: SegmentManifest,
) -> tuple[tuple[int, int, SegmentExport], ...]:
    """Return ``(index, segment_id, export)`` tuples after the launch entry."""

    entries = tuple(
        (index, segment_id, export)
        for index, (segment_id, export) in enumerate(
            manifest.entries(), start=1
        )
    )
    _validate_jump_table_capacity(1 + len(entries))
    return entries


def _veneer_lines(
    *,
    symbol: str,
    index: int,
    target_name: str,
    segment_id: int,
    comment_prefix: str,
) -> tuple[str, ...]:
    displacement = (
        _JUMP_TABLE_OFFSET + index * _JUMP_TABLE_ENTRY_SIZE + 2
    )
    return (
        f"; {comment_prefix} {target_name}: CODE {segment_id}, "
        f"jump-table entry {index}",
        f".globl {symbol}",
        f".type {symbol},@function",
        f"{symbol}:",
        f"        jmp     ({displacement},%a5)",
        f".size {symbol}, .-{symbol}",
        "",
    )


def generate_stub_assembly(manifest: SegmentManifest) -> str:
    """Generate resident veneers for all extension-segment public exports."""

    lines = [
        "; Auto-generated by llvm-mac68k-segment; do not edit.",
        f'.section {_RESIDENT_STUB_SECTION},"ax",@progbits',
        ".p2align 1",
        "",
    ]
    for index, segment_id, export in jump_table_entries(manifest):
        if segment_id == 1:
            continue
        lines.extend(
            _veneer_lines(
                symbol=export.name,
                index=index,
                target_name=export.name,
                segment_id=segment_id,
                comment_prefix="resident veneer for",
            )
        )
    return "\n".join(lines)


def generate_import_stub_assembly(
    manifest: SegmentManifest, segment_id: int
) -> str:
    """Generate local veneers for imports used by one extension segment."""

    segment = manifest.segment(segment_id)
    if not segment.imports:
        return ""

    entries = manifest.entry_map()
    lines = [
        "; Auto-generated by llvm-mac68k-segment; do not edit.",
        f'.section {_IMPORT_STUB_SECTION},"ax",@progbits',
        ".p2align 1",
        "",
    ]
    for item in segment.imports:
        index, target_segment, _export = entries[item.name]
        lines.extend(
            _veneer_lines(
                symbol=item.symbol,
                index=index,
                target_name=item.name,
                segment_id=target_segment,
                comment_prefix=f"CODE {segment_id} import",
            )
        )
    return "\n".join(lines)

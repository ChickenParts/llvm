#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""ELF validation and linking for classic Mac near-model CODE segments."""

from __future__ import annotations

import dataclasses
import pathlib
import subprocess
import sys
from collections.abc import Sequence

from mac68k_common import (
    PackError,
    R_68K_NONE,
    R_68K_PC8,
    R_68K_PC16,
    R_68K_PC32,
    SHF_ALLOC,
    SHF_EXECINSTR,
    SHF_WRITE,
    SHN_UNDEF,
    SHT_PROGBITS,
    SHT_SYMTAB,
    _NEAR_CODE_LIMIT,
    _RELOC_NAMES,
    _RELOC_WIDTHS,
    _RUNTIME_HEADER_SIZE,
    _SEGMENT_HEADER_SIZE,
)
from mac68k_elf import ELF32M68k, ELFSection, ELFSymbol
from mac68k_segment_manifest import SegmentManifest, SegmentSpec

_SEGMENT_SECTION = ".mac68k.segment"
_RUNTIME_IMAGE_SECTIONS = (".mac68k.image", ".mac68k.code")
_ALLOWED_SEGMENT_RELOCS = {
    R_68K_NONE,
    R_68K_PC8,
    R_68K_PC16,
    R_68K_PC32,
}


@dataclasses.dataclass(frozen=True)
class ResolvedExport:
    name: str
    symbol: str
    offset: int


@dataclasses.dataclass(frozen=True)
class LinkedSegment:
    segment_id: int
    payload: bytes
    exports: tuple[ResolvedExport, ...]
    attributes: int = 0
    source: str = "<memory>"

    def __post_init__(self) -> None:
        if not 2 <= self.segment_id <= 0x7FFF:
            raise PackError(
                "extension segment IDs must be in the range 2..32767"
            )
        if not self.payload:
            raise PackError(f"segment {self.segment_id} is empty")
        if len(self.payload) + _SEGMENT_HEADER_SIZE > _NEAR_CODE_LIMIT:
            raise PackError(
                f"segment {self.segment_id} exceeds the near-model CODE limit"
            )
        if not self.exports:
            raise PackError(
                f"segment {self.segment_id} has no jump-table entries"
            )
        for export in self.exports:
            if export.offset < _SEGMENT_HEADER_SIZE:
                raise PackError(
                    f"segment {self.segment_id} export {export.name!r} "
                    "points into its header"
                )
            if export.offset >= len(self.payload) + _SEGMENT_HEADER_SIZE:
                raise PackError(
                    f"segment {self.segment_id} export {export.name!r} "
                    "is outside the segment"
                )
            if export.offset & 1:
                raise PackError(
                    f"segment {self.segment_id} export {export.name!r} "
                    "is not word aligned"
                )


def _symbol_table(elf: ELF32M68k) -> ELFSection:
    tables = [
        section
        for section in elf.sections
        if section.section_type == SHT_SYMTAB
    ]
    if len(tables) != 1:
        raise PackError(
            f"{elf.source}: expected exactly one static symbol table"
        )
    return tables[0]


def _relative_relocation_offset(
    relocation_offset: int, segment: ELFSection
) -> int:
    if (
        segment.address
        <= relocation_offset
        < segment.address + segment.size
    ):
        return relocation_offset - segment.address
    if 0 <= relocation_offset < segment.size:
        return relocation_offset
    return -1


def _symbols_by_name(elf: ELF32M68k) -> dict[str, ELFSymbol]:
    result: dict[str, ELFSymbol] = {}
    for symbol in elf.symbols_for(_symbol_table(elf)):
        if not symbol.name:
            continue
        previous = result.get(symbol.name)
        if previous is not None and (
            previous.value != symbol.value
            or previous.section_index != symbol.section_index
        ):
            raise PackError(
                f"{elf.source}: symbol {symbol.name!r} is multiply defined"
            )
        result[symbol.name] = symbol
    return result


def _runtime_image_section(elf: ELF32M68k) -> ELFSection:
    for name in _RUNTIME_IMAGE_SECTIONS:
        section = elf.sections_by_name.get(name)
        if section is not None:
            return section
    raise PackError(
        f"{elf.source}: missing .mac68k.image; "
        "link with utils/mac68k/mac68k.ld"
    )


def resolve_resident_exports(
    elf: ELF32M68k, manifest: SegmentManifest
) -> tuple[ResolvedExport, ...]:
    """Resolve manifest resident exports into CODE 1 routine offsets."""

    if not manifest.resident_exports:
        return ()

    image = _runtime_image_section(elf)
    symbols = _symbols_by_name(elf)
    resolved: list[ResolvedExport] = []
    for export in manifest.resident_exports:
        symbol = symbols.get(export.symbol)
        if symbol is None:
            raise PackError(
                f"{elf.source}: missing resident export symbol "
                f"{export.symbol!r}"
            )
        if symbol.section_index != image.index:
            raise PackError(
                f"{elf.source}: resident export symbol {export.symbol!r} "
                f"is outside {image.name}"
            )
        relative = symbol.value - image.address
        if not 0 <= relative < image.size:
            raise PackError(
                f"{elf.source}: resident export symbol {export.symbol!r} "
                "has an invalid value"
            )
        offset = (
            _SEGMENT_HEADER_SIZE
            + _RUNTIME_HEADER_SIZE
            + relative
        )
        if offset & 1:
            raise PackError(
                f"{elf.source}: resident export symbol {export.symbol!r} "
                "is not word aligned"
            )
        resolved.append(
            ResolvedExport(
                name=export.name,
                symbol=export.symbol,
                offset=offset,
            )
        )
    return tuple(resolved)


def resolve_segment(spec: SegmentSpec) -> LinkedSegment:
    """Read, validate, and resolve exports in one extension-segment ELF."""

    elf = ELF32M68k.read(spec.elf_path)
    segment = elf.sections_by_name.get(_SEGMENT_SECTION)
    if segment is None:
        raise PackError(
            f"{elf.source}: missing {_SEGMENT_SECTION}; "
            "link with mac68k-segment.ld"
        )
    if segment.section_type != SHT_PROGBITS:
        raise PackError(f"{elf.source}: {_SEGMENT_SECTION} is not PROGBITS")
    expected_flags = SHF_ALLOC | SHF_EXECINSTR
    if segment.flags & expected_flags != expected_flags:
        raise PackError(
            f"{elf.source}: {_SEGMENT_SECTION} is not allocatable "
            "executable code"
        )
    if segment.flags & SHF_WRITE:
        raise PackError(
            f"{elf.source}: {_SEGMENT_SECTION} must not be writable"
        )
    if segment.address != 0:
        raise PackError(
            f"{elf.source}: {_SEGMENT_SECTION} must be linked at address zero"
        )
    if segment.size == 0:
        raise PackError(f"{elf.source}: {_SEGMENT_SECTION} is empty")
    if segment.size + _SEGMENT_HEADER_SIZE > _NEAR_CODE_LIMIT:
        raise PackError(
            f"{elf.source}: extension segment exceeds the near-model CODE limit"
        )

    for section in elf.sections:
        if (
            section.index == segment.index
            or not (section.flags & SHF_ALLOC)
            or section.size == 0
        ):
            continue
        if section.name == ".note.gnu.build-id":
            continue
        raise PackError(
            f"{elf.source}: allocated section {section.name!r} is outside "
            f"{_SEGMENT_SECTION}; extension segments may contain only "
            "code and read-only constants"
        )

    for relocation in elf.relocations_for(segment):
        relocation_name = _RELOC_NAMES.get(
            relocation.relocation_type, str(relocation.relocation_type)
        )
        relative_offset = _relative_relocation_offset(
            relocation.offset, segment
        )
        width = _RELOC_WIDTHS.get(relocation.relocation_type)
        if (
            relative_offset < 0
            or width is None
            or relative_offset + width > segment.size
        ):
            raise PackError(
                f"{elf.source}: invalid {relocation_name} offset "
                f"0x{relocation.offset:x}"
            )
        if relocation.relocation_type not in _ALLOWED_SEGMENT_RELOCS:
            raise PackError(
                f"{elf.source}: extension segment contains non-PC-relative "
                f"relocation {relocation_name} at 0x{relative_offset:x}"
            )
        if relocation.relocation_type == R_68K_NONE:
            continue
        if relocation.symbol.section_index == SHN_UNDEF:
            raise PackError(
                f"{elf.source}: extension segment references undefined "
                f"symbol {relocation.symbol.name or relocation.symbol.index!r}"
            )
        if relocation.symbol.section_index != segment.index:
            raise PackError(
                f"{elf.source}: extension segment PC-relative reference "
                f"targets "
                f"{relocation.symbol.name or relocation.symbol.index!r} "
                "outside the segment"
            )

    symbols = _symbols_by_name(elf)
    resolved: list[ResolvedExport] = []
    for export in spec.exports:
        symbol = symbols.get(export.symbol)
        if symbol is None:
            raise PackError(
                f"{elf.source}: missing exported symbol {export.symbol!r}"
            )
        if symbol.section_index != segment.index:
            raise PackError(
                f"{elf.source}: exported symbol {export.symbol!r} "
                "is outside the segment"
            )
        relative = symbol.value - segment.address
        if not 0 <= relative < segment.size:
            raise PackError(
                f"{elf.source}: exported symbol {export.symbol!r} "
                "has an invalid value"
            )
        resolved.append(
            ResolvedExport(
                name=export.name,
                symbol=export.symbol,
                offset=_SEGMENT_HEADER_SIZE + relative,
            )
        )

    return LinkedSegment(
        segment_id=spec.segment_id,
        payload=elf.section_data(segment),
        exports=tuple(resolved),
        attributes=spec.attributes,
        source=elf.source,
    )


def resolve_manifest(
    manifest: SegmentManifest,
) -> tuple[LinkedSegment, ...]:
    """Resolve all manifest segments, building declared inputs when present."""

    if any(spec.inputs for spec in manifest.segments):
        # Import lazily to avoid a module cycle: the CLI frontend imports this
        # module for the primitive ELF operations used by the builder.
        from mac68k_segments import build_manifest_segments

        return build_manifest_segments(manifest)
    return tuple(resolve_segment(spec) for spec in manifest.segments)


def link_segment(
    spec: SegmentSpec,
    inputs: Sequence[str],
    *,
    linker: str,
    script: pathlib.Path,
    echo: bool = False,
) -> LinkedSegment:
    if not inputs:
        raise PackError("segment link requires at least one input")
    spec.elf_path.parent.mkdir(parents=True, exist_ok=True)
    command = [
        linker,
        "--emit-relocs",
        "--gc-sections",
        "--no-warn-rwx-segments",
        "-T",
        str(script),
        *(
            item
            for export in spec.exports
            for item in ("--undefined", export.symbol)
        ),
        *inputs,
        "-o",
        str(spec.elf_path),
    ]
    if echo:
        print("+ " + " ".join(command), file=sys.stderr)
    process = subprocess.run(command, check=False)
    if process.returncode:
        raise PackError(
            f"segment linker exited with status {process.returncode}"
        )
    return resolve_segment(spec)

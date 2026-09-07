# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Bounds-checked ELF32/M68k reader for classic Mac runtime images."""

from __future__ import annotations

import dataclasses
import pathlib
import struct

from mac68k_common import (
    EM_68K,
    ET_EXEC,
    R_68K_32,
    R_68K_NONE,
    SHF_ALLOC,
    SHF_EXECINSTR,
    SHN_ABS,
    SHN_UNDEF,
    SHT_NOBITS,
    SHT_PROGBITS,
    SHT_RELA,
    SHT_STRTAB,
    SHT_SYMTAB,
    PackError,
    _NEAR_CODE_LIMIT,
    _POSITION_INDEPENDENT_RELOCS,
    _RELOC_NAMES,
    _RELOC_WIDTHS,
    _RUNTIME_HEADER_SIZE,
    _SEGMENT_HEADER_SIZE,
)


@dataclasses.dataclass(frozen=True)
class ELFSection:
    index: int
    name: str
    section_type: int
    flags: int
    address: int
    offset: int
    size: int
    link: int
    info: int
    alignment: int
    entry_size: int


@dataclasses.dataclass(frozen=True)
class ELFSymbol:
    table: ELFSection
    index: int
    name: str
    value: int
    size: int
    info: int
    other: int
    section_index: int

    @property
    def symbol_type(self) -> int:
        return self.info & 0x0F


@dataclasses.dataclass(frozen=True)
class ELFRelocation:
    section: ELFSection
    target: ELFSection
    offset: int
    symbol_index: int
    relocation_type: int
    addend: int
    symbol: ELFSymbol


class ELF32M68k:
    """Minimal, bounds-checked ELF32 big-endian reader for the packer contract."""

    _EHDR = struct.Struct(">16sHHIIIIIHHHHHH")
    _SHDR = struct.Struct(">IIIIIIIIII")
    _RELA = struct.Struct(">IIi")
    _SYM = struct.Struct(">IIIBBH")

    def __init__(self, data: bytes, *, source: str = "<memory>") -> None:
        self.data = data
        self.source = source
        if len(data) < self._EHDR.size:
            raise PackError(f"{source}: file is too short to be ELF32")

        (
            ident,
            self.file_type,
            self.machine,
            version,
            self.entry,
            self.program_header_offset,
            section_header_offset,
            self.flags,
            ehdr_size,
            _program_header_size,
            _program_header_count,
            section_header_size,
            section_count,
            section_name_index,
        ) = self._EHDR.unpack_from(data)

        if ident[:4] != b"\x7fELF":
            raise PackError(f"{source}: not an ELF file")
        if ident[4] != 1:
            raise PackError(f"{source}: expected ELFCLASS32, found class {ident[4]}")
        if ident[5] != 2:
            raise PackError(
                f"{source}: expected a big-endian M68k ELF file, found data encoding {ident[5]}"
            )
        if ident[6] != 1 or version != 1:
            raise PackError(f"{source}: unsupported ELF version")
        if ehdr_size != self._EHDR.size:
            raise PackError(
                f"{source}: unexpected ELF header size {ehdr_size} (wanted {self._EHDR.size})"
            )
        if self.file_type != ET_EXEC:
            raise PackError(
                f"{source}: expected a statically linked ET_EXEC image, found e_type {self.file_type}"
            )
        if self.machine != EM_68K:
            raise PackError(
                f"{source}: expected EM_68K ({EM_68K}), found e_machine {self.machine}"
            )
        if section_count == 0:
            raise PackError(f"{source}: extended or empty section tables are not supported")
        if section_header_size != self._SHDR.size:
            raise PackError(
                f"{source}: unexpected section header size {section_header_size}"
            )
        table_size = section_count * section_header_size
        self._check_range(section_header_offset, table_size, "section header table")
        if section_name_index >= section_count:
            raise PackError(f"{source}: invalid section-name string-table index")

        raw_headers: list[tuple[int, ...]] = []
        for index in range(section_count):
            off = section_header_offset + index * section_header_size
            raw_headers.append(self._SHDR.unpack_from(data, off))

        name_header = raw_headers[section_name_index]
        name_offset, name_size = name_header[4], name_header[5]
        self._check_range(name_offset, name_size, "section-name string table")
        names = data[name_offset : name_offset + name_size]

        sections: list[ELFSection] = []
        for index, header in enumerate(raw_headers):
            (
                raw_name,
                section_type,
                flags,
                address,
                offset,
                size,
                link,
                info,
                alignment,
                entry_size,
            ) = header
            name = self._read_c_string(names, raw_name, f"section {index} name")
            if section_type != SHT_NOBITS:
                self._check_range(offset, size, f"section {name or index}")
            sections.append(
                ELFSection(
                    index=index,
                    name=name,
                    section_type=section_type,
                    flags=flags,
                    address=address,
                    offset=offset,
                    size=size,
                    link=link,
                    info=info,
                    alignment=alignment,
                    entry_size=entry_size,
                )
            )

        self.sections = tuple(sections)
        self.sections_by_name = {section.name: section for section in sections}
        self._symbol_cache: dict[int, tuple[ELFSymbol, ...]] = {}

    @classmethod
    def read(cls, path: pathlib.Path) -> "ELF32M68k":
        try:
            data = path.read_bytes()
        except OSError as exc:
            raise PackError(f"cannot read {path}: {exc}") from exc
        return cls(data, source=str(path))

    def _check_range(self, offset: int, size: int, description: str) -> None:
        if (
            offset < 0
            or size < 0
            or offset > len(self.data)
            or size > len(self.data) - offset
        ):
            raise PackError(f"{self.source}: truncated or invalid {description}")

    def _read_c_string(self, table: bytes, offset: int, description: str) -> str:
        if offset >= len(table):
            raise PackError(f"{self.source}: invalid {description} offset {offset}")
        end = table.find(b"\0", offset)
        if end < 0:
            raise PackError(f"{self.source}: unterminated {description}")
        return table[offset:end].decode("ascii", errors="replace")

    def section_data(self, section: ELFSection) -> bytes:
        if section.section_type == SHT_NOBITS:
            return b"\0" * section.size
        return self.data[section.offset : section.offset + section.size]

    def symbols_for(self, table: ELFSection) -> tuple[ELFSymbol, ...]:
        cached = self._symbol_cache.get(table.index)
        if cached is not None:
            return cached
        if table.section_type != SHT_SYMTAB:
            raise PackError(f"{self.source}: {table.name!r} is not a symbol table")
        if table.entry_size not in (0, self._SYM.size):
            raise PackError(
                f"{self.source}: {table.name} has unsupported symbol entry size {table.entry_size}"
            )
        if table.size % self._SYM.size:
            raise PackError(f"{self.source}: malformed symbol table {table.name}")
        if table.link >= len(self.sections):
            raise PackError(f"{self.source}: {table.name} has an invalid string-table link")
        strings = self.sections[table.link]
        if strings.section_type != SHT_STRTAB:
            raise PackError(f"{self.source}: {table.name} does not link to a string table")
        names = self.section_data(strings)
        payload = self.section_data(table)
        result: list[ELFSymbol] = []
        for index, off in enumerate(range(0, len(payload), self._SYM.size)):
            name_offset, value, size, info, other, section_index = self._SYM.unpack_from(
                payload, off
            )
            name = self._read_c_string(names, name_offset, f"symbol {index} name")
            result.append(
                ELFSymbol(
                    table=table,
                    index=index,
                    name=name,
                    value=value,
                    size=size,
                    info=info,
                    other=other,
                    section_index=section_index,
                )
            )
        symbols = tuple(result)
        self._symbol_cache[table.index] = symbols
        return symbols

    def relocations_for(self, target: ELFSection) -> tuple[ELFRelocation, ...]:
        result: list[ELFRelocation] = []
        for section in self.sections:
            if section.section_type != SHT_RELA or section.info != target.index:
                continue
            if section.entry_size not in (0, self._RELA.size):
                raise PackError(
                    f"{self.source}: {section.name} has unsupported RELA entry size {section.entry_size}"
                )
            if section.size % self._RELA.size:
                raise PackError(f"{self.source}: malformed relocation section {section.name}")
            if section.link >= len(self.sections):
                raise PackError(f"{self.source}: {section.name} has an invalid symbol-table link")
            symbol_table = self.sections[section.link]
            symbols = self.symbols_for(symbol_table)
            payload = self.section_data(section)
            for off in range(0, len(payload), self._RELA.size):
                r_offset, r_info, r_addend = self._RELA.unpack_from(payload, off)
                symbol_index = r_info >> 8
                if symbol_index >= len(symbols):
                    raise PackError(
                        f"{self.source}: {section.name} references invalid symbol {symbol_index}"
                    )
                result.append(
                    ELFRelocation(
                        section=section,
                        target=target,
                        offset=r_offset,
                        symbol_index=symbol_index,
                        relocation_type=r_info & 0xFF,
                        addend=r_addend,
                        symbol=symbols[symbol_index],
                    )
                )
        return tuple(result)

    def _image_section(self) -> ELFSection:
        image = self.sections_by_name.get(".mac68k.image")
        if image is None:
            # Accept the original bootstrap name long enough for old linked ELF
            # intermediates to produce a useful migration diagnostic.
            image = self.sections_by_name.get(".mac68k.code")
        if image is None:
            raise PackError(
                f"{self.source}: missing .mac68k.image; link with utils/mac68k/mac68k.ld"
            )
        return image

    @staticmethod
    def _relative_relocation_offset(relocation: ELFRelocation, image: ELFSection) -> int:
        # In ET_EXEC files r_offset is normally a virtual address. Some tools
        # preserve section-relative offsets when --emit-relocs is used, so
        # accept both representations when the distinction is unambiguous.
        if image.address <= relocation.offset < image.address + image.size:
            return relocation.offset - image.address
        if relocation.offset < image.size:
            return relocation.offset
        return -1

    def extract_runtime_image(
        self, *, allow_unsafe_relocations: bool = False
    ) -> tuple[bytes, int, tuple[int, ...]]:
        image = self._image_section()
        expected_flags = SHF_ALLOC | SHF_EXECINSTR
        if (image.flags & expected_flags) != expected_flags:
            raise PackError(
                f"{self.source}: {image.name} is not both allocatable and executable"
            )
        if image.section_type != SHT_PROGBITS:
            raise PackError(f"{self.source}: {image.name} is not PROGBITS")
        if image.address != 0:
            raise PackError(
                f"{self.source}: {image.name} must be linked at address zero, found 0x{image.address:x}"
            )
        if image.size == 0:
            raise PackError(f"{self.source}: {image.name} is empty")
        if image.size + _SEGMENT_HEADER_SIZE + _RUNTIME_HEADER_SIZE > _NEAR_CODE_LIMIT:
            raise PackError(
                f"{self.source}: runtime image is already too large for classic near-model CODE 1"
            )
        if not (image.address <= self.entry < image.address + image.size):
            raise PackError(
                f"{self.source}: entry point 0x{self.entry:x} is outside {image.name}"
            )

        for section in self.sections:
            if section.index == image.index or not (section.flags & SHF_ALLOC) or section.size == 0:
                continue
            if section.name in {".note.gnu.build-id"}:
                continue
            raise PackError(
                f"{self.source}: allocated section {section.name!r} is outside {image.name}; "
                "all runtime code and data must be collected into one movable image"
            )

        rebases: list[int] = []
        for relocation in self.relocations_for(image):
            relocation_name = _RELOC_NAMES.get(
                relocation.relocation_type, str(relocation.relocation_type)
            )
            relative_offset = self._relative_relocation_offset(relocation, image)
            width = _RELOC_WIDTHS.get(relocation.relocation_type)
            if relative_offset < 0 or width is None or relative_offset + width > image.size:
                raise PackError(
                    f"{self.source}: invalid {relocation_name} offset 0x{relocation.offset:x}"
                )
            if relocation.relocation_type == R_68K_NONE:
                continue
            if relocation.relocation_type == R_68K_32:
                symbol = relocation.symbol
                if symbol.section_index == SHN_UNDEF:
                    raise PackError(
                        f"{self.source}: R_68K_32 at 0x{relative_offset:x} references "
                        f"undefined symbol {symbol.name or symbol.index!r}"
                    )
                if symbol.section_index == SHN_ABS:
                    if allow_unsafe_relocations:
                        continue
                    raise PackError(
                        f"{self.source}: absolute symbol {symbol.name or symbol.index!r} "
                        "cannot be load-time rebased"
                    )
                if symbol.section_index != image.index:
                    if allow_unsafe_relocations:
                        continue
                    raise PackError(
                        f"{self.source}: R_68K_32 at 0x{relative_offset:x} targets symbol "
                        f"{symbol.name or symbol.index!r} outside {image.name}"
                    )
                if relative_offset & 1:
                    raise PackError(
                        f"{self.source}: R_68K_32 at 0x{relative_offset:x} is not word aligned"
                    )
                rebases.append(relative_offset)
                continue
            if relocation.relocation_type in _POSITION_INDEPENDENT_RELOCS:
                continue
            if allow_unsafe_relocations:
                continue
            raise PackError(
                f"{self.source}: movable image contains unsupported relocation "
                f"{relocation_name} at 0x{relative_offset:x}"
            )

        if len(rebases) != len(set(rebases)):
            raise PackError(f"{self.source}: multiple load-time relocations target one word")
        return self.section_data(image), self.entry - image.address, tuple(sorted(rebases))

    def extract_code(self, *, allow_unsafe_relocations: bool = False) -> tuple[bytes, int]:
        """Compatibility shim for the original raw-CODE bootstrap API."""
        image, entry, _rebases = self.extract_runtime_image(
            allow_unsafe_relocations=allow_unsafe_relocations
        )
        return image, _SEGMENT_HEADER_SIZE + entry

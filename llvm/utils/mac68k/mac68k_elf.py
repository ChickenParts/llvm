# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Bounds-checked ELF32/M68k reader for classic Mac CODE packaging."""

from __future__ import annotations

import dataclasses
import pathlib
import struct

from mac68k_common import (
    EM_68K,
    ET_EXEC,
    SHF_ALLOC,
    SHF_EXECINSTR,
    SHF_WRITE,
    SHT_NOBITS,
    SHT_PROGBITS,
    SHT_RELA,
    PackError,
    _NEAR_CODE_LIMIT,
    _RELOC_NAMES,
    _SAFE_CODE_RELOCS,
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
class ELFRelocation:
    section: ELFSection
    target: ELFSection
    offset: int
    symbol_index: int
    relocation_type: int
    addend: int


class ELF32M68k:
    """Minimal, bounds-checked ELF32 big-endian reader for the packer contract."""

    _EHDR = struct.Struct(">16sHHIIIIIHHHHHH")
    _SHDR = struct.Struct(">IIIIIIIIII")
    _RELA = struct.Struct(">IIi")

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
                raise PackError(
                    f"{self.source}: malformed relocation section {section.name}"
                )
            payload = self.section_data(section)
            for off in range(0, len(payload), self._RELA.size):
                r_offset, r_info, r_addend = self._RELA.unpack_from(payload, off)
                result.append(
                    ELFRelocation(
                        section=section,
                        target=target,
                        offset=r_offset,
                        symbol_index=r_info >> 8,
                        relocation_type=r_info & 0xFF,
                        addend=r_addend,
                    )
                )
        return tuple(result)

    def extract_code(self, *, allow_unsafe_relocations: bool = False) -> tuple[bytes, int]:
        try:
            code = self.sections_by_name[".mac68k.code"]
        except KeyError as exc:
            raise PackError(
                f"{self.source}: missing .mac68k.code; link with utils/mac68k/mac68k.ld"
            ) from exc

        expected_flags = SHF_ALLOC | SHF_EXECINSTR
        if (code.flags & expected_flags) != expected_flags:
            raise PackError(
                f"{self.source}: .mac68k.code is not both allocatable and executable"
            )
        if code.flags & SHF_WRITE:
            raise PackError(f"{self.source}: .mac68k.code must be read-only")
        if code.section_type != SHT_PROGBITS:
            raise PackError(f"{self.source}: .mac68k.code is not PROGBITS")
        if code.size == 0:
            raise PackError(f"{self.source}: .mac68k.code is empty")
        if code.size + _SEGMENT_HEADER_SIZE > _NEAR_CODE_LIMIT:
            raise PackError(
                f"{self.source}: CODE 1 would be {code.size + _SEGMENT_HEADER_SIZE} bytes; "
                f"the classic near-model limit is {_NEAR_CODE_LIMIT}"
            )
        if not (code.address <= self.entry < code.address + code.size):
            raise PackError(
                f"{self.source}: entry point 0x{self.entry:x} is outside .mac68k.code"
            )

        # The bootstrap contract has no A5 global-data world yet.  Reject any
        # other allocated payload rather than silently dropping it.
        for section in self.sections:
            if (
                section.index == code.index
                or not (section.flags & SHF_ALLOC)
                or section.size == 0
            ):
                continue
            # GNU/LLVM metadata sections may carry SHF_ALLOC but are not runtime
            # payload.  The linker script normally discards all of these.
            if section.name in {".note.gnu.build-id"}:
                continue
            raise PackError(
                f"{self.source}: allocated section {section.name!r} is outside .mac68k.code; "
                "the bootstrap ABI does not yet support writable globals or separate segments"
           )

        unsafe = [
            reloc
            for reloc in self.relocations_for(code)
            if reloc.relocation_type not in _SAFE_CODE_RELOCS
        ]
        if unsafe and not allow_unsafe_relocations:
            first = unsafe[0]
            name = _RELOC_NAMES.get(first.relocation_type, str(first.relocation_type))
            raise PackError(
                f"{self.source}: movable CODE 1 contains unsafe relocation {name} "
                f"at 0x{first.offset:x}; compile position-independently or pass "
                "--allow-unsafe-relocations only for deliberate fixed-address experiments"
           )

        entry_offset = _SEGMENT_HEADER_SIZE + (self.entry - code.address)
        if not 0 <= entry_offset <= 0xFFFF:
            raise PackError(f"{self.source}: entry point cannot fit in a near-model jump entry")
        return self.section_data(code), entry_offset


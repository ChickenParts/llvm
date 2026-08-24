# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Shared constants and diagnostics for the classic 68K Mac packager."""

from __future__ import annotations

import datetime as _datetime
import struct


class PackError(ValueError):
    """Raised when an input cannot be represented safely as a classic app."""


# ELF constants used by the deliberately small parser below.
ET_EXEC = 2
EM_68K = 4
SHT_NULL = 0
SHT_PROGBITS = 1
SHT_SYMTAB = 2
SHT_STRTAB = 3
SHT_RELA = 4
SHT_NOBITS = 8
SHT_REL = 9
SHF_WRITE = 0x1
SHF_ALLOC = 0x2
SHF_EXECINSTR = 0x4
SHN_UNDEF = 0
SHN_ABS = 0xFFF1
STT_NOTYPE = 0
STT_OBJECT = 1
STT_FUNC = 2
STT_SECTION = 3

# M68k relocation numbers used by LLVM's ELF backend.
R_68K_NONE = 0
R_68K_32 = 1
R_68K_16 = 2
R_68K_8 = 3
R_68K_PC32 = 4
R_68K_PC16 = 5
R_68K_PC8 = 6
R_68K_GOTPCREL32 = 7
R_68K_GOTPCREL16 = 8
R_68K_GOTPCREL8 = 9
R_68K_GOTOFF32 = 10
R_68K_GOTOFF16 = 11
R_68K_GOTOFF8 = 12
R_68K_PLT32 = 13
R_68K_PLT16 = 14
R_68K_PLT8 = 15
R_68K_PLTOFF32 = 16
R_68K_PLTOFF16 = 17
R_68K_PLTOFF8 = 18

# These relocations are already position independent after the static link.
_POSITION_INDEPENDENT_RELOCS = {
    R_68K_NONE,
    R_68K_PC32,
    R_68K_PC16,
    R_68K_PC8,
    R_68K_PLT32,
    R_68K_PLT16,
    R_68K_PLT8,
}

_RELOC_WIDTHS = {
    R_68K_NONE: 0,
    R_68K_32: 4,
    R_68K_16: 2,
    R_68K_8: 1,
    R_68K_PC32: 4,
    R_68K_PC16: 2,
    R_68K_PC8: 1,
    R_68K_GOTPCREL32: 4,
    R_68K_GOTPCREL16: 2,
    R_68K_GOTPCREL8: 1,
    R_68K_GOTOFF32: 4,
    R_68K_GOTOFF16: 2,
    R_68K_GOTOFF8: 1,
    R_68K_PLT32: 4,
    R_68K_PLT16: 2,
    R_68K_PLT8: 1,
    R_68K_PLTOFF32: 4,
    R_68K_PLTOFF16: 2,
    R_68K_PLTOFF8: 1,
}

_RELOC_NAMES = {
    R_68K_NONE: "R_68K_NONE",
    R_68K_32: "R_68K_32",
    R_68K_16: "R_68K_16",
    R_68K_8: "R_68K_8",
    R_68K_PC32: "R_68K_PC32",
    R_68K_PC16: "R_68K_PC16",
    R_68K_PC8: "R_68K_PC8",
    R_68K_GOTPCREL32: "R_68K_GOTPCREL32",
    R_68K_GOTPCREL16: "R_68K_GOTPCREL16",
    R_68K_GOTPCREL8: "R_68K_GOTPCREL8",
    R_68K_GOTOFF32: "R_68K_GOTOFF32",
    R_68K_GOTOFF16: "R_68K_GOTOFF16",
    R_68K_GOTOFF8: "R_68K_GOTOFF8",
    R_68K_PLT32: "R_68K_PLT32",
    R_68K_PLT16: "R_68K_PLT16",
    R_68K_PLT8: "R_68K_PLT8",
    R_68K_PLTOFF32: "R_68K_PLTOFF32",
    R_68K_PLTOFF16: "R_68K_PLTOFF16",
    R_68K_PLTOFF8: "R_68K_PLTOFF8",
}

# Runtime image wrapped around the statically linked ELF output section.
# Offsets in the relocation table are measured from the start of this header;
# the values at those offsets are rebased by adding the address of the ELF image
# immediately following the header.
_RUNTIME_MAGIC = b"M68K"
_RUNTIME_VERSION = 1
_RUNTIME_HEADER = struct.Struct(">4sIIII")
_RUNTIME_HEADER_SIZE = _RUNTIME_HEADER.size

# Classic near-model segment limits. CODE resource 1 begins with a four-byte
# segment header, so all runtime-image bytes and relocation records must fit in
# the remaining space.
_NEAR_CODE_LIMIT = 0x8000
_SEGMENT_HEADER_SIZE = 4
_JUMP_TABLE_OFFSET = 32
_JUMP_TABLE_ENTRY_SIZE = 8

# Resource Manager attributes for the always-resident main CODE segment.
_RESOURCE_PRELOAD = 0x04
_RESOURCE_LOCKED = 0x10
_MAIN_CODE_ATTRIBUTES = _RESOURCE_PRELOAD | _RESOURCE_LOCKED

# MacBinary II and III constants.
_MACBINARY_BLOCK_SIZE = 128
_MACBINARY_II_VERSION = 129
_MACBINARY_VERSION = 130
_MACBINARY_MIN_VERSION = _MACBINARY_II_VERSION
_MAC_EPOCH = _datetime.datetime(1904, 1, 1, tzinfo=_datetime.timezone.utc)

# AppleSingle/AppleDouble version 2 constants.
_APPLESINGLE_MAGIC = 0x00051600
_APPLEDOUBLE_MAGIC = 0x00051607
_APPLESINGLE_VERSION = 0x00020000
_APPLESINGLE_DATA_FORK = 1
_APPLESINGLE_RESOURCE_FORK = 2
_APPLESINGLE_REAL_NAME = 3
_APPLESINGLE_FILE_DATES = 8
_APPLESINGLE_FINDER_INFO = 9
_APPLESINGLE_EPOCH = _datetime.datetime(2000, 1, 1, tzinfo=_datetime.timezone.utc)

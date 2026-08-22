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
SHF_WRITE = 0x1
SHF_ALLOC = 0x2
SHF_EXECINSTR = 0x4

# M68k relocations that remain position-independent after a static link.
R_68K_NONE = 0
R_68K_PC32 = 4
R_68K_PC16 = 5
R_68K_PC8 = 6
R_68K_PLT32 = 13
R_68K_PLT16 = 14
R_68K_PLT8 = 15
_SAFE_CODE_RELOCS = {
    R_68K_NONE,
    R_68K_PC32,
    R_68K_PC16,
    R_68K_PC8,
    R_68K_PLT32,
    R_68K_PLT16,
    R_68K_PLT8,
}
_RELOC_NAMES = {
    0: "R_68K_NONE",
    1: "R_68K_32",
    2: "R_68K_16",
    3: "R_68K_8",
    4: "R_68K_PC32",
    5: "R_68K_PC16",
    6: "R_68K_PC8",
    7: "R_68K_GOTPCREL32",
    8: "R_68K_GOTPCREL16",
    9: "R_68K_GOTPCREL8",
    10: "R_68K_GOTOFF32",
    11: "R_68K_GOTOFF16",
    12: "R_68K_GOTOFF8",
    13: "R_68K_PLT32",
    14: "R_68K_PLT16",
    15: "R_68K_PLT8",
    16: "R_68K_PLTOFF32",
    17: "R_68K_PLTOFF16",
    18: "R_68K_PLTOFF8",
}

# Classic near-model segment limits.  CODE resource 1 begins with a four-byte
# segment header, so payload code has four fewer bytes than the resource limit.
_NEAR_CODE_LIMIT = 0x8000
_SEGMENT_HEADER_SIZE = 4
_JUMP_TABLE_OFFSET = 32
_JUMP_TABLE_ENTRY_SIZE = 8

# MacBinary III constants.
_MACBINARY_BLOCK_SIZE = 128
_MACBINARY_VERSION = 130
_MACBINARY_MIN_VERSION = 129
_MAC_EPOCH = _datetime.datetime(1904, 1, 1, tzinfo=_datetime.timezone.utc)

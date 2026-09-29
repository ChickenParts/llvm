//===- MachOStructs.h -------------------------------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file defines structures used in the MachO object file format. Note that
// unlike llvm/BinaryFormat/MachO.h, the structs here are defined in terms of
// endian- and alignment-compatibility wrappers.
//
//===----------------------------------------------------------------------===//

#ifndef LLD_MACHO_MACHO_STRUCTS_H
#define LLD_MACHO_MACHO_STRUCTS_H

#include "llvm/Support/Endian.h"

namespace lld::structs {

struct nlist_64 {
  llvm::support::ulittle32_t n_strx;
  uint8_t n_type;
  uint8_t n_sect;
  llvm::support::ulittle16_t n_desc;
  llvm::support::ulittle64_t n_value;
};

struct nlist {
  llvm::support::ulittle32_t n_strx;
  uint8_t n_type;
  uint8_t n_sect;
  llvm::support::ulittle16_t n_desc;
  llvm::support::ulittle32_t n_value;
};

// The historical M68k NeXT Mach-O ABI is ILP32 and big-endian. Keep its
// integer fields endian-qualified so the normal input/output templates can
// decode and serialize it without relying on the host byte order.
struct nlist_be {
  llvm::support::ubig32_t n_strx;
  uint8_t n_type;
  uint8_t n_sect;
  llvm::support::ubig16_t n_desc;
  llvm::support::ubig32_t n_value;
};

struct mach_header_be {
  llvm::support::ubig32_t magic;
  llvm::support::ubig32_t cputype;
  llvm::support::ubig32_t cpusubtype;
  llvm::support::ubig32_t filetype;
  llvm::support::ubig32_t ncmds;
  llvm::support::ubig32_t sizeofcmds;
  llvm::support::ubig32_t flags;
};

struct load_command_be {
  llvm::support::ubig32_t cmd;
  llvm::support::ubig32_t cmdsize;
};

struct segment_command_be {
  llvm::support::ubig32_t cmd;
  llvm::support::ubig32_t cmdsize;
  char segname[16];
  llvm::support::ubig32_t vmaddr;
  llvm::support::ubig32_t vmsize;
  llvm::support::ubig32_t fileoff;
  llvm::support::ubig32_t filesize;
  llvm::support::ubig32_t maxprot;
  llvm::support::ubig32_t initprot;
  llvm::support::ubig32_t nsects;
  llvm::support::ubig32_t flags;
};

struct section_be {
  char sectname[16];
  char segname[16];
  llvm::support::ubig32_t addr;
  llvm::support::ubig32_t size;
  llvm::support::ubig32_t offset;
  llvm::support::ubig32_t align;
  llvm::support::ubig32_t reloff;
  llvm::support::ubig32_t nreloc;
  llvm::support::ubig32_t flags;
  llvm::support::ubig32_t reserved1;
  llvm::support::ubig32_t reserved2;
};

struct symtab_command_be {
  llvm::support::ubig32_t cmd;
  llvm::support::ubig32_t cmdsize;
  llvm::support::ubig32_t symoff;
  llvm::support::ubig32_t nsyms;
  llvm::support::ubig32_t stroff;
  llvm::support::ubig32_t strsize;
};

struct linker_option_command_be {
  llvm::support::ubig32_t cmd;
  llvm::support::ubig32_t cmdsize;
  llvm::support::ubig32_t count;
};

struct entry_point_command {
  llvm::support::ulittle32_t cmd;
  llvm::support::ulittle32_t cmdsize;
  llvm::support::ulittle64_t entryoff;
  llvm::support::ulittle64_t stacksize;
};

} // namespace lld::structs

#endif

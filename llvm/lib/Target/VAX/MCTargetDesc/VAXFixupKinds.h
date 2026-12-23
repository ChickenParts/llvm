//===-- VAXFixupKinds.h - VAX Specific Fixup Entries --------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
// VAX ELF relocations (binutils elf/vax.h): NONE/32/16/8/PC32/PC16/PC8,
// GOT32, PLT32, plus COPY/GLOB_DAT/JMP_SLOT/RELATIVE dynamic entries and the
// GNU VTINHERIT/VTENTRY extensions. The static subset below is what the
// native object writer emits; the rest are recognized for readobj/disasm
// and rejected with diagnostics by LLD when misused.
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_VAX_MCTARGETDESC_VAXFIXUPKINDS_H
#define LLVM_LIB_TARGET_VAX_MCTARGETDESC_VAXFIXUPKINDS_H

#include "llvm/MC/MCFixup.h"

namespace llvm {
namespace VAX {
// This table *must* be in the same order as
// MCFixupKindInfo Infos[VAX::NumTargetFixupKinds] in VAXAsmBackend.cpp.
enum Fixups {
  FIXUP_VAX_NONE = FirstTargetFixupKind, // R_VAX_NONE
  FIXUP_VAX_32,                          // R_VAX_32
  FIXUP_VAX_16,                          // R_VAX_16
  FIXUP_VAX_8,                           // R_VAX_8
  FIXUP_VAX_PC32,                        // R_VAX_PC32
  FIXUP_VAX_PC16,                        // R_VAX_PC16
  FIXUP_VAX_PC8,                         // R_VAX_PC8
  FIXUP_VAX_GOT32,                       // R_VAX_GOT32
  FIXUP_VAX_PLT32,                       // R_VAX_PLT32
  FIXUP_VAX_TPREL32,                     // R_VAX_TPREL32
  FIXUP_VAX_GOTTPREL32,                  // R_VAX_GOTTPREL32
  FIXUP_VAX_TLSGD32,                     // R_VAX_TLSGD32

  // Marker
  LastTargetFixupKind,
  NumTargetFixupKinds = LastTargetFixupKind - FirstTargetFixupKind
};
} // namespace VAX
} // namespace llvm

#endif // LLVM_LIB_TARGET_VAX_MCTARGETDESC_VAXFIXUPKINDS_H

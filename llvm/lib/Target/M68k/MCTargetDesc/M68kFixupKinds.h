//===-- M68kFixupKinds.h - M68k Specific Fixup Entries ----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// This file contains M68k specific fixup entries.
///
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_M68k_MCTARGETDESC_M68kFIXUPKINDS_H
#define LLVM_LIB_TARGET_M68k_MCTARGETDESC_M68kFIXUPKINDS_H

#include "llvm/MC/MCFixup.h"

namespace llvm {
namespace M68k {
enum Fixups {
  fixup_M68k_Branch8 = FirstTargetFixupKind,
  // A resolved label difference used as a brief PC-index displacement is a
  // literal displacement, not an address to subtract the fixup location from.
  fixup_M68k_PCIndexDisp8,
  // Explicit Sun PC-index base displacements are absolute fields whose final
  // resolved values must fit the selected width.
  fixup_M68k_SunPCIBD16,
  fixup_M68k_SunPCIBD32,
  fixup_M68k_Immediate8,
  fixup_M68k_Immediate16,
  fixup_M68k_Immediate32,
  LastTargetFixupKind,
  NumTargetFixupKinds = LastTargetFixupKind - FirstTargetFixupKind
};
} // namespace M68k

static inline unsigned getFixupKindLog2Size(unsigned Kind) {
  switch (Kind) {
  case FK_Data_1:
  case M68k::fixup_M68k_Branch8:
  case M68k::fixup_M68k_PCIndexDisp8:
  case M68k::fixup_M68k_Immediate8:
    return 0;
  case FK_Data_2:
  case M68k::fixup_M68k_SunPCIBD16:
  case M68k::fixup_M68k_Immediate16:
    return 1;
  case FK_Data_4:
  case M68k::fixup_M68k_SunPCIBD32:
  case M68k::fixup_M68k_Immediate32:
    return 2;
  }
  llvm_unreachable("invalid fixup kind!");
}
} // namespace llvm

#endif // LLVM_LIB_TARGET_M68k_MCTARGETDESC_M68kFIXUPKINDS_H

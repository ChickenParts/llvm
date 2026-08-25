//===- X86IA16CPUFloor.h - IA-16 instruction generation floors -*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Extend the strict 8086-through-Pentium instruction ceiling with the original
// Pentium MMX instruction set.  The base implementation remains isolated in
// X86IA16CPUFloorBase.h so later upstream floor changes can be rebased without
// weakening the explicit legacy-opcode allowlist.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_X86_MCTARGETDESC_X86IA16CPUFLOOR_EXTENDED_H
#define LLVM_LIB_TARGET_X86_MCTARGETDESC_X86IA16CPUFLOOR_EXTENDED_H

#define getX86IA16CPUFloor getX86IA16CPUFloorBase
#define isX86IA16CPUFloorAvailable isX86IA16CPUFloorAvailableBase
#define getX86IA16CPUFloorName getX86IA16CPUFloorNameBase
#include "X86IA16CPUFloorBase.h"
#undef getX86IA16CPUFloor
#undef isX86IA16CPUFloorAvailable
#undef getX86IA16CPUFloorName

namespace llvm {

inline constexpr X86IA16CPUFloor X86IA16PentiumMMXFloor =
    static_cast<X86IA16CPUFloor>(8);

inline bool x86IA16UsesMMXRegister(const MCInst &Inst) {
  for (unsigned I = 0; I != Inst.getNumOperands(); ++I) {
    const MCOperand &Operand = Inst.getOperand(I);
    if (!Operand.isReg())
      continue;
    switch (Operand.getReg().id()) {
    case X86::MM0:
    case X86::MM1:
    case X86::MM2:
    case X86::MM3:
    case X86::MM4:
    case X86::MM5:
    case X86::MM6:
    case X86::MM7:
      return true;
    default:
      break;
    }
  }
  return false;
}

inline bool isX86IA16PentiumMMXInstruction(const MCInst &Inst,
                                            const MCInstrInfo &MII) {
  if (Inst.getOpcode() == X86::EMMS)
    return true;

  const uint64_t TSFlags = MII.get(Inst.getOpcode()).TSFlags;
  const unsigned OpMap = TSFlags & X86II::OpMapMask;
  if ((TSFlags & X86II::OpPrefixMask) != 0 || OpMap != X86II::TB ||
      !x86IA16UsesMMXRegister(Inst))
    return false;

  const unsigned BaseOpcode = X86II::getBaseOpcodeFor(TSFlags);
  switch (BaseOpcode) {
  // Pack, unpack, compare, and MMX/GPR-memory moves.
  case 0x60:
  case 0x61:
  case 0x62:
  case 0x63:
  case 0x64:
  case 0x65:
  case 0x66:
  case 0x67:
  case 0x68:
  case 0x69:
  case 0x6a:
  case 0x6b:
  case 0x6e:
  case 0x6f:
  case 0x71:
  case 0x72:
  case 0x73:
  case 0x74:
  case 0x75:
  case 0x76:
  case 0x7e:
  case 0x7f:
  // Packed arithmetic, logical, multiply, and variable shifts from the
  // original 1997 MMX ISA.  Deliberately omit SSE/MMX2 additions such as
  // PAVGB, PMINUB, PMAXSW, PMULHUW, PSADBW, and PSHUFW.
  case 0xd1:
  case 0xd2:
  case 0xd3:
  case 0xd5:
  case 0xd8:
  case 0xd9:
  case 0xdb:
  case 0xdc:
  case 0xdd:
  case 0xdf:
  case 0xe1:
  case 0xe2:
  case 0xe5:
  case 0xe8:
  case 0xe9:
  case 0xeb:
  case 0xec:
  case 0xed:
  case 0xef:
  case 0xf1:
  case 0xf2:
  case 0xf3:
  case 0xf5:
  case 0xf8:
  case 0xf9:
  case 0xfa:
  case 0xfc:
  case 0xfd:
  case 0xfe:
    return true;
  default:
    return false;
  }
}

inline X86IA16CPUFloor getX86IA16CPUFloor(const MCInst &Inst,
                                          const MCInstrInfo &MII) {
  if (isX86IA16PentiumMMXInstruction(Inst, MII))
    return X86IA16PentiumMMXFloor;
  return getX86IA16CPUFloorBase(Inst, MII);
}

inline bool isX86IA16CPUFloorAvailable(X86IA16CPUFloor Floor,
                                       const MCSubtargetInfo &STI) {
  if (Floor == X86IA16PentiumMMXFloor)
    return STI.hasFeature(X86::FeatureMMX);
  return isX86IA16CPUFloorAvailableBase(Floor, STI);
}

inline StringRef getX86IA16CPUFloorName(X86IA16CPUFloor Floor) {
  if (Floor == X86IA16PentiumMMXFloor)
    return "Pentium MMX or later";
  return getX86IA16CPUFloorNameBase(Floor);
}

} // namespace llvm

#endif // LLVM_LIB_TARGET_X86_MCTARGETDESC_X86IA16CPUFLOOR_EXTENDED_H

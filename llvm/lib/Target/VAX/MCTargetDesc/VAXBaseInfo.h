//===-- VAXBaseInfo.h - Top level definitions for VAX MC ----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_VAX_MCTARGETDESC_VAXBASEINFO_H
#define LLVM_LIB_TARGET_VAX_MCTARGETDESC_VAXBASEINFO_H

#include "VAXMCTargetDesc.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/Support/DataTypes.h"
#include "llvm/Support/ErrorHandling.h"

namespace llvm {

namespace VAXII {
// VAX Specific MachineOperand flags.
enum TOF {
  MO_NO_FLAG,
  MO_ABS_HI,
  MO_ABS_LO,
};
} // namespace VAXII

// VAX register numbers are the low 4 bits of operand specifiers:
// R0-R11 = 0-11, AP = 12, FP = 13, SP = 14, PC = 15.
static inline unsigned getVAXRegisterNumbering(MCRegister Reg) {
  switch (Reg.id()) {
  case VAX::R0: return 0;
  case VAX::R1: return 1;
  case VAX::R2: return 2;
  case VAX::R3: return 3;
  case VAX::R4: return 4;
  case VAX::R5: return 5;
  case VAX::R6: return 6;
  case VAX::R7: return 7;
  case VAX::R8: return 8;
  case VAX::R9: return 9;
  case VAX::R10: return 10;
  case VAX::R11: return 11;
  case VAX::AP: return 12;
  case VAX::FP: return 13;
  case VAX::SP: return 14;
  case VAX::PC: return 15;
  default:
    llvm_unreachable("Unknown VAX register number!");
  }
}

// VAX opcode bytes (integer subset, validated against GNU objdump).
namespace VAXOp {
enum : uint8_t {
  HALT = 0x00, NOP = 0x01, RET = 0x04, BRB = 0x11, BNEQ = 0x12,
  BEQL = 0x13, BGTR = 0x14, BLEQ = 0x15, JSB = 0x16, JMP = 0x17,
  BGEQ = 0x18, BLSS = 0x19, BGEQU = 0x1E, BLSSU = 0x1F, BVC = 0x1C,
  BVS = 0x1D, BRW = 0x31, CVTWL = 0x32, MOVZWL = 0x3C, PUSHL = 0xDD,
  ADDL2 = 0xC0, ADDL3 = 0xC1, SUBL2 = 0xC2, SUBL3 = 0xC3, MULL2 = 0xC4,
  MULL3 = 0xC5, DIVL3 = 0xC7, BISL3 = 0xC9, MCOML = 0xD2, BICL3 = 0xCB,
  XORL3 = 0xCD, MOVL = 0xD0, CMPL = 0xD1, MNEGL = 0xCE, MNEGB = 0x8E, MOVB = 0x90,
  MOVZBL = 0x9A, CVTBL = 0x98, MOVAB = 0x9E, PUSHAB = 0x9F, MOVW = 0xB0,
  PUSHR = 0xBB, POPR = 0xBA, CLRB = 0x94, CLRL = 0xD4, TSTL = 0xD5,
  INCL = 0xD6, SOBGTR = 0xF5,
  DECL = 0xD7, ADWC = 0xD8, MTPR = 0xDA, MFPR = 0xDB, MOVQ = 0x7D,
  ASHL = 0x78, EXTZV = 0xEF, INSV = 0xF0, SUBB3 = 0x83, CALLS = 0xFB, CALLG = 0xFA,
};
} // namespace VAXOp

} // namespace llvm
#endif // LLVM_LIB_TARGET_VAX_MCTARGETDESC_VAXBASEINFO_H

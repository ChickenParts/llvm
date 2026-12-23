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
#include "llvm/ADT/StringRef.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/Support/DataTypes.h"
#include "llvm/Support/ErrorHandling.h"
#include <cassert>

namespace llvm {

namespace VAXII {
// VAX Specific MachineOperand flags.
enum TOF {
  MO_NO_FLAG,
  MO_ABS_HI,
  MO_ABS_LO,
  MO_GOT32,
  MO_PLT32,
  MO_TPREL32,
  MO_GOTTPREL32,
  MO_TLSGD32,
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

static inline MCRegister getVAXRegisterFromNumbering(unsigned Number) {
  static const MCRegister Map[16] = {
      VAX::R0, VAX::R1, VAX::R2, VAX::R3, VAX::R4, VAX::R5,
      VAX::R6, VAX::R7, VAX::R8, VAX::R9, VAX::R10, VAX::R11,
      VAX::AP, VAX::FP, VAX::SP, VAX::PC};
  assert(Number < 16 && "invalid VAX register number");
  return Map[Number];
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
  INCL = 0xD6,
  DECL = 0xD7, ADWC = 0xD8, MTPR = 0xDA, MFPR = 0xDB, MOVQ = 0x7D,
  ASHL = 0x78, EXTZV = 0xEF, INSV = 0xF0, SUBB3 = 0x83, CALLS = 0xFB, CALLG = 0xFA,
};
} // namespace VAXOp
// Operand formats are in assembly order. b/w/l/q specify immediate widths;
// p is a signed byte displacement relative to the end of the field.
struct VAXAsmEncoding {
  unsigned Opcode;
  uint8_t Byte;
  StringLiteral Operands;
};

inline constexpr VAXAsmEncoding VAXAsmEncodings[] = {
    {VAX::REI, 0x02, ""},
    {VAX::BPT, 0x03, ""},
    {VAX::RSB, 0x05, ""},
    {VAX::LDPCTX, 0x06, ""},
    {VAX::SVPCTX, 0x07, ""},
    {VAX::INDEX, 0x0a, "llllll"},
    {VAX::CRC, 0x0b, "llwl"},
    {VAX::PROBER, 0x0c, "bwl"},
    {VAX::PROBEW, 0x0d, "bwl"},
    {VAX::INSQUE, 0x0e, "ll"},
    {VAX::REMQUE, 0x0f, "ll"},
    {VAX::MOVC3, 0x28, "wll"},
    {VAX::CMPC3, 0x29, "wll"},
    {VAX::MOVC5, 0x2c, "wlbwl"},
    {VAX::MOVTUC, 0x2f, "wlblwl"},
    {VAX::LOCC, 0x3a, "bwl"},
    {VAX::ADAWI, 0x58, "ww"},
    {VAX::INSQHI, 0x5c, "ll"},
    {VAX::INSQTI, 0x5d, "ll"},
    {VAX::REMQHI, 0x5e, "ll"},
    {VAX::REMQTI, 0x5f, "ll"},
    {VAX::ASHQ, 0x79, "bqq"},
    {VAX::EMUL, 0x7a, "lllq"},
    {VAX::EDIV, 0x7b, "lqll"},
    {VAX::BISPSW, 0xb8, "w"},
    {VAX::BICPSW, 0xb9, "w"},
    {VAX::CHMK, 0xbc, "w"},
    {VAX::CHME, 0xbd, "w"},
    {VAX::CHMS, 0xbe, "w"},
    {VAX::CHMU, 0xbf, "w"},
    {VAX::ADDL2asm, VAXOp::ADDL2, "ll"},
    {VAX::ADDL3asm, VAXOp::ADDL3, "lll"},
    {VAX::SUBL2asm, VAXOp::SUBL2, "ll"},
    {VAX::SUBL3asm, VAXOp::SUBL3, "lll"},
    {VAX::MULL2asm, VAXOp::MULL2, "ll"},
    {VAX::MULL3asm, VAXOp::MULL3, "lll"},
    {VAX::BICL2, 0xca, "ll"},
    {VAX::CASEL, 0xcf, "lll"},
    {VAX::CMPLasm, VAXOp::CMPL, "ll"},
    {VAX::MOVPSL, 0xdc, "l"},
    {VAX::BBS, 0xe0, "lbp"},
    {VAX::BBC, 0xe1, "lbp"},
    {VAX::BBSSI, 0xe6, "lbp"},
    {VAX::BBCCI, 0xe7, "lbp"},
    {VAX::FFS, 0xea, "lbbl"},
    {VAX::AOBLSS, 0xf2, "llp"},
    {VAX::SOBGEQ, 0xf4, "lp"},
    {VAX::SOBGTR, 0xf5, "lp"},
    {VAX::XFC, 0xfc, ""},
};

inline unsigned getVAXImmediateSize(char Format) {
  switch (Format) {
  case 'b': return 1;
  case 'w': return 2;
  case 'l': return 4;
  case 'q': return 8;
  default: llvm_unreachable("unknown VAX operand format");
  }
}

} // namespace llvm
#endif // LLVM_LIB_TARGET_VAX_MCTARGETDESC_VAXBASEINFO_H

//===-- VAXMCExpr.h - VAX MC expression helpers ----------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_VAX_MCTARGETDESC_VAXMCEXPR_H
#define LLVM_LIB_TARGET_VAX_MCTARGETDESC_VAXMCEXPR_H

#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/Support/Casting.h"
#include "llvm/Support/ErrorHandling.h"
#include <cassert>
#include <cstdint>

namespace llvm {
namespace VAXMCExpr {

enum class Kind : uint8_t {
  Immediate,
  Absolute,
  Deferred,
  RegisterIndirect,
  RegisterAutoDecrement,
  RegisterAutoIncrement,
  RegisterAutoIncrementDeferred,
  RegisterDisplacement,
  RegisterDisplacementDeferred,
  Index,
  GOT32,
  PLT32,
  TPREL32,
  GOTTPREL32,
  TLSGD32,
  DTPMOD32,
  DTPREL32,
};

// Keep these target-private expression specifiers separate from the older
// VAX::S_ABS_HI/S_ABS_LO expressions printed by VAXMCAsmInfo.
enum : uint16_t {
  S_Immediate = 0x100,
  S_Absolute = 0x101,
  S_Deferred = 0x102,
  S_RegisterIndirect = 0x110,
  S_RegisterAutoIncrement = 0x120,
  S_RegisterDisplacement = 0x130,
  S_GOT32 = 0x140,
  S_PLT32 = 0x141,
  S_TPREL32 = 0x142,
  S_GOTTPREL32 = 0x143,
  S_TLSGD32 = 0x144,
  S_DTPMOD32 = 0x145,
  S_DTPREL32 = 0x146,
  S_RegisterAutoIncrementDeferred = 0x150,
  S_RegisterDisplacementDeferred = 0x160,
  S_RegisterAutoDecrement = 0x170,
  S_Index = 0x180,
};

inline uint16_t getSpecifier(Kind K, unsigned RegNo = 0) {
  switch (K) {
  case Kind::Immediate:
    return S_Immediate;
  case Kind::Absolute:
    return S_Absolute;
  case Kind::Deferred:
    return S_Deferred;
  case Kind::RegisterIndirect:
    assert(RegNo < 16 && "invalid VAX register number");
    return S_RegisterIndirect + RegNo;
  case Kind::RegisterAutoIncrement:
    assert(RegNo < 16 && "invalid VAX register number");
    return S_RegisterAutoIncrement + RegNo;
  case Kind::RegisterDisplacement:
    assert(RegNo < 16 && "invalid VAX register number");
    return S_RegisterDisplacement + RegNo;
  case Kind::RegisterAutoIncrementDeferred:
    assert(RegNo < 16 && "invalid VAX register number");
    return S_RegisterAutoIncrementDeferred + RegNo;
  case Kind::RegisterDisplacementDeferred:
    assert(RegNo < 16 && "invalid VAX register number");
    return S_RegisterDisplacementDeferred + RegNo;
  case Kind::RegisterAutoDecrement:
    assert(RegNo < 16 && "invalid VAX register number");
    return S_RegisterAutoDecrement + RegNo;
  case Kind::Index:
    assert(RegNo < 16 && "invalid VAX register number");
    return S_Index + RegNo;
  case Kind::GOT32:
    return S_GOT32;
  case Kind::PLT32:
    return S_PLT32;
  case Kind::TPREL32:
    return S_TPREL32;
  case Kind::GOTTPREL32:
    return S_GOTTPREL32;
  case Kind::TLSGD32:
    return S_TLSGD32;
  case Kind::DTPMOD32:
    return S_DTPMOD32;
  case Kind::DTPREL32:
    return S_DTPREL32;
  }
  llvm_unreachable("unknown VAX expression kind");
}

inline bool decodeSpecifier(uint16_t Specifier, Kind &K, unsigned &RegNo) {
  RegNo = 0;
  switch (Specifier) {
  case S_Immediate:
    K = Kind::Immediate;
    return true;
  case S_Absolute:
    K = Kind::Absolute;
    return true;
  case S_Deferred:
    K = Kind::Deferred;
    return true;
  case S_GOT32:
    K = Kind::GOT32;
    return true;
  case S_PLT32:
    K = Kind::PLT32;
    return true;
  case S_TPREL32:
    K = Kind::TPREL32;
    return true;
  case S_GOTTPREL32:
    K = Kind::GOTTPREL32;
    return true;
  case S_TLSGD32:
    K = Kind::TLSGD32;
    return true;
  case S_DTPMOD32:
    K = Kind::DTPMOD32;
    return true;
  case S_DTPREL32:
    K = Kind::DTPREL32;
    return true;
  default:
    break;
  }
  if (Specifier >= S_RegisterIndirect && Specifier < S_RegisterIndirect + 16) {
    K = Kind::RegisterIndirect;
    RegNo = Specifier - S_RegisterIndirect;
    return true;
  }
  if (Specifier >= S_RegisterAutoIncrement &&
      Specifier < S_RegisterAutoIncrement + 16) {
    K = Kind::RegisterAutoIncrement;
    RegNo = Specifier - S_RegisterAutoIncrement;
    return true;
  }
  if (Specifier >= S_RegisterDisplacement &&
      Specifier < S_RegisterDisplacement + 16) {
    K = Kind::RegisterDisplacement;
    RegNo = Specifier - S_RegisterDisplacement;
    return true;
  }
  if (Specifier >= S_RegisterAutoIncrementDeferred &&
      Specifier < S_RegisterAutoIncrementDeferred + 16) {
    K = Kind::RegisterAutoIncrementDeferred;
    RegNo = Specifier - S_RegisterAutoIncrementDeferred;
    return true;
  }
  if (Specifier >= S_RegisterDisplacementDeferred &&
      Specifier < S_RegisterDisplacementDeferred + 16) {
    K = Kind::RegisterDisplacementDeferred;
    RegNo = Specifier - S_RegisterDisplacementDeferred;
    return true;
  }
  if (Specifier >= S_RegisterAutoDecrement &&
      Specifier < S_RegisterAutoDecrement + 16) {
    K = Kind::RegisterAutoDecrement;
    RegNo = Specifier - S_RegisterAutoDecrement;
    return true;
  }
  if (Specifier >= S_Index && Specifier < S_Index + 16) {
    K = Kind::Index;
    RegNo = Specifier - S_Index;
    return true;
  }
  return false;
}

inline const MCExpr *createExpr(const MCExpr *Value, Kind K, unsigned RegNo,
                                MCContext &Ctx) {
  return MCSpecifierExpr::create(Value, getSpecifier(K, RegNo), Ctx);
}

inline const MCExpr *createRegisterExpr(int64_t Displacement, unsigned RegNo,
                                        Kind K, MCContext &Ctx) {
  assert((K == Kind::RegisterIndirect || K == Kind::RegisterAutoIncrement ||
          K == Kind::RegisterDisplacement || K == Kind::RegisterAutoDecrement ||
          K == Kind::RegisterAutoIncrementDeferred ||
          K == Kind::RegisterDisplacementDeferred) &&
         "expected a VAX register-addressing kind");
  return createExpr(MCConstantExpr::create(Displacement, Ctx), K, RegNo, Ctx);
}

inline bool getKind(const MCExpr *Expr, Kind &K, unsigned &RegNo,
                    const MCSpecifierExpr **SpecifierExpr = nullptr) {
  const auto *SE = dyn_cast<MCSpecifierExpr>(Expr);
  if (SE) {
    if (!decodeSpecifier(SE->getSpecifier(), K, RegNo))
      return false;
    if (SpecifierExpr)
      *SpecifierExpr = SE;
    return true;
  }

  // The generic assembler parser stores a suffix directly on a simple
  // symbol reference. CodeGen-created expressions and suffixes applied to a
  // compound expression use MCSpecifierExpr instead.
  const auto *SRE = dyn_cast<MCSymbolRefExpr>(Expr);
  if (!SRE || !decodeSpecifier(SRE->getSpecifier(), K, RegNo))
    return false;
  if (SpecifierExpr)
    *SpecifierExpr = nullptr;
  return true;
}

inline bool isRegisterKind(Kind K) {
  return K == Kind::RegisterIndirect || K == Kind::RegisterAutoIncrement ||
         K == Kind::RegisterDisplacement ||
         K == Kind::RegisterAutoIncrementDeferred ||
         K == Kind::RegisterDisplacementDeferred ||
         K == Kind::RegisterAutoDecrement || K == Kind::Index;
}

} // namespace VAXMCExpr
} // namespace llvm

#endif // LLVM_LIB_TARGET_VAX_MCTARGETDESC_VAXMCEXPR_H

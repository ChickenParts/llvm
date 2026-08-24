//===-- M68kCallingConv.h - M68k Custom CC Routines -------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// This file contains the custom routines for the M68k Calling Convention
/// that aren't done by tablegen.
///
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_M68K_M68KCALLINGCONV_H
#define LLVM_LIB_TARGET_M68K_M68KCALLINGCONV_H

#include "MCTargetDesc/M68kMCTargetDesc.h"

#include "llvm/CodeGen/CallingConvLower.h"
#include "llvm/IR/CallingConv.h"
#include "llvm/IR/Function.h"
#include "llvm/Support/ErrorHandling.h"

namespace llvm {

/// Custom state to propagate LLVM type information to CC assigners.
struct M68kCCState : public CCState {
  ArrayRef<Type *> ArgTypeList;

private:
  SmallVector<unsigned, 8> PascalArgOffsets;
  unsigned PascalStackSize = 0;
  unsigned PascalStackBase = 0;
  bool PascalLayoutInitialized = false;
  bool PascalStackAllocated = false;

public:
  M68kCCState(ArrayRef<Type *> ArgTypes, CallingConv::ID CC, bool IsVarArg,
              MachineFunction &MF, SmallVectorImpl<CCValAssign> &Locs,
              LLVMContext &C)
      : CCState(CC, IsVarArg, MF, Locs, C), ArgTypeList(ArgTypes) {}

  void initializePascalLayout() {
    if (PascalLayoutInitialized)
      return;

    PascalArgOffsets.resize(ArgTypeList.size());
    for (size_t I = ArgTypeList.size(); I != 0; --I) {
      Type *Ty = ArgTypeList[I - 1];
      unsigned SlotSize = 0;
      if (Ty->isPointerTy()) {
        SlotSize = 4;
      } else if (Ty->isIntegerTy()) {
        unsigned Width = Ty->getIntegerBitWidth();
        if (Width <= 16)
          SlotSize = 2;
        else if (Width <= 32)
          SlotSize = 4;
      }

      if (SlotSize == 0)
        report_fatal_error(
            "classic M68k Pascal calling convention currently supports only "
            "integer and pointer arguments up to 32 bits");

      PascalArgOffsets[I - 1] = PascalStackSize;
      PascalStackSize += SlotSize;
    }
    PascalLayoutInitialized = true;
  }

  unsigned getPascalStackSize() const {
    assert(PascalLayoutInitialized && "Pascal layout was not initialized");
    return PascalStackSize;
  }

  unsigned getPascalArgOffset(unsigned ValNo) const {
    assert(PascalLayoutInitialized && "Pascal layout was not initialized");
    if (ValNo >= PascalArgOffsets.size())
      report_fatal_error(
          "classic M68k Pascal argument was split into unsupported values");
    return PascalStackBase + PascalArgOffsets[ValNo];
  }

  bool isPascalStackAllocated() const { return PascalStackAllocated; }

  void setPascalStackBase(unsigned Base) {
    PascalStackBase = Base;
    PascalStackAllocated = true;
  }
};

/// Assign fixed scalar classic Macintosh Pascal arguments to the stack.
///
/// Source-level Pascal arguments are pushed from left to right, so the final
/// argument is nearest the return address. Slots are naturally sized and
/// aligned to two bytes: byte and word arguments occupy two bytes, while long
/// and pointer arguments occupy four.
inline bool CC_M68k_Pascal_AssignToStack(
    unsigned &ValNo, MVT &ValVT, MVT &LocVT,
    CCValAssign::LocInfo &LocInfo, ISD::ArgFlagsTy &ArgFlags, CCState &State) {
  auto &CCInfo = static_cast<M68kCCState &>(State);
  CCInfo.initializePascalLayout();

  if (ArgFlags.isByVal())
    report_fatal_error(
        "classic M68k Pascal aggregate arguments are not supported yet");

  if (!CCInfo.isPascalStackAllocated()) {
    unsigned Base =
        State.AllocateStack(CCInfo.getPascalStackSize(), Align(2));
    CCInfo.setPascalStackBase(Base);
  }

  if (ValVT == MVT::i1 || ValVT == MVT::i8) {
    LocVT = MVT::i16;
    if (ArgFlags.isSExt())
      LocInfo = CCValAssign::SExt;
    else if (ArgFlags.isZExt() || ValVT == MVT::i1)
      LocInfo = CCValAssign::ZExt;
    else
      LocInfo = CCValAssign::AExt;
  } else if (ValVT == MVT::i16 || ValVT == MVT::i32) {
    LocVT = ValVT;
    LocInfo = CCValAssign::Full;
  } else {
    report_fatal_error(
        "classic M68k Pascal calling convention currently supports only "
        "integer and pointer arguments up to 32 bits");
  }

  State.addLoc(CCValAssign::getMem(ValNo, ValVT,
                                   CCInfo.getPascalArgOffset(ValNo), LocVT,
                                   LocInfo));
  return true;
}

/// NOTE this function is used to select registers for formal arguments and call
/// FIXME: Handling on pointer arguments is not complete
inline bool CC_M68k_Any_AssignToReg(unsigned &ValNo, MVT &ValVT, MVT &LocVT,
                                    CCValAssign::LocInfo &LocInfo,
                                    ISD::ArgFlagsTy &ArgFlags, CCState &State) {
  const M68kCCState &CCInfo = static_cast<M68kCCState &>(State);

  static const MCPhysReg DataRegList[] = {M68k::D0, M68k::D1, M68k::A0,
                                          M68k::A1};

  // Address registers have %a register priority
  static const MCPhysReg AddrRegList[] = {
      M68k::A0,
      M68k::A1,
      M68k::D0,
      M68k::D1,
  };

  const auto &ArgTypes = CCInfo.ArgTypeList;
  auto I = ArgTypes.begin(), End = ArgTypes.end();
  int No = ValNo;
  while (No > 0 && I != End) {
    No -= (*I)->isIntegerTy(64) ? 2 : 1;
    ++I;
  }

  bool IsPtr = I != End && (*I)->isPointerTy();

  unsigned Reg =
      IsPtr ? State.AllocateReg(AddrRegList) : State.AllocateReg(DataRegList);

  if (Reg) {
    State.addLoc(CCValAssign::getReg(ValNo, ValVT, Reg, LocVT, LocInfo));
    return true;
  }

  return false;
}

} // namespace llvm

#endif // LLVM_LIB_TARGET_M68K_M68KCALLINGCONV_H

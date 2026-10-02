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
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/IR/CallingConv.h"
#include "llvm/IR/Function.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/Target/TargetMachine.h"
#include "llvm/TargetParser/Triple.h"

namespace llvm {

/// NeXT's native-FPU mode retains the integer return registers used by its
/// established ABI: the most-significant word of a double is in D0 and the
/// least-significant word is in D1.
inline bool CC_M68k_NativeF64Return(
    unsigned &ValNo, MVT &ValVT, MVT &LocVT,
    CCValAssign::LocInfo &LocInfo, ISD::ArgFlagsTy &ArgFlags, CCState &State) {
  (void)ArgFlags;
  assert(ValVT == MVT::f64 && "Expected native-FPU double return");

  static const MCPhysReg Regs[] = {M68k::D0, M68k::D1};
  for (MCPhysReg Reg : Regs) {
    if (!State.AllocateReg(Reg))
      return false;
  }

  LocVT = MVT::i32;
  LocInfo = CCValAssign::Full;
  for (MCPhysReg Reg : Regs)
    State.addLoc(
        CCValAssign::getCustomReg(ValNo, ValVT, Reg, LocVT, LocInfo));
  return true;
}

/// Custom state to propagate LLVM type information to CC assigners.
struct M68kCCState : public CCState {
  ArrayRef<Type *> ArgTypeList;

private:
  enum class AnalysisKind {
    None,
    FormalArguments,
    CallOperands,
  };

  AnalysisKind Analysis = AnalysisKind::None;
  bool ClassicPascal = false;
  SmallVector<unsigned, 8> PascalArgOffsets;
  unsigned PascalStackSize = 0;
  unsigned PascalStackBase = 0;
  bool PascalLayoutInitialized = false;
  bool PascalStackAllocated = false;

  static bool isClassicMacOSTarget(const MachineFunction &MF) {
    const Triple &TT = MF.getTarget().getTargetTriple();
    return TT.getArch() == Triple::m68k && TT.getVendor() == Triple::Apple &&
           (TT.getOSName().starts_with("classic") ||
            TT.getEnvironmentName().starts_with("classic"));
  }

  class AnalysisScope {
    M68kCCState &State;

  public:
    AnalysisScope(M68kCCState &State, AnalysisKind Kind) : State(State) {
      assert(State.Analysis == AnalysisKind::None &&
             "nested M68k calling-convention analysis");
      State.Analysis = Kind;
    }

    ~AnalysisScope() { State.Analysis = AnalysisKind::None; }
  };

  static constexpr unsigned MaxClassicPascalAggregateSize = 256;

  void initializePascalLayoutFromFlags(ArrayRef<ISD::ArgFlagsTy> Flags) {
    if (PascalLayoutInitialized)
      return;
    if (!ClassicPascal)
      report_fatal_error(
          "classic Pascal layout requested for a non-classic M68k target");
    if (Flags.size() != ArgTypeList.size())
      report_fatal_error(
          "classic M68k Pascal split arguments are not supported");

    PascalArgOffsets.resize(ArgTypeList.size());
    for (size_t I = ArgTypeList.size(); I != 0; --I) {
      Type *Ty = ArgTypeList[I - 1];
      const ISD::ArgFlagsTy &ArgFlags = Flags[I - 1];
      unsigned SlotSize = 0;
      if (ArgFlags.isByVal()) {
        const unsigned Size = ArgFlags.getByValSize();
        if (Size == 0)
          report_fatal_error(
              "classic Macintosh Pascal by-value aggregate arguments "
              "require a nonzero size");
        if (Size > MaxClassicPascalAggregateSize)
          report_fatal_error(
              "classic Macintosh Pascal by-value aggregate arguments "
              "larger than 256 bytes are not supported");
        if (Size & 1)
          report_fatal_error(
              "classic Macintosh Pascal odd-sized by-value aggregate "
              "arguments are not supported");
        if (ArgFlags.getNonZeroByValAlign().value() > 2)
          report_fatal_error(
              "classic Macintosh Pascal by-value aggregate arguments "
              "require at most two-byte alignment");
        SlotSize = Size;
      } else if (Ty->isPointerTy()) {
        SlotSize = 4;
      } else if (Ty->isIntegerTy()) {
        unsigned Width = Ty->getIntegerBitWidth();
        if (Width == 1)
          report_fatal_error(
              "classic Macintosh Pascal _Bool arguments are not supported");
        if (Width <= 16)
          SlotSize = 2;
        else if (Width <= 32)
          SlotSize = 4;
      }

      if (SlotSize == 0)
        report_fatal_error(
            "classic M68k Pascal calling convention currently supports only "
            "integer and pointer arguments up to 32 bits plus even-sized "
            "by-value aggregates");

      PascalArgOffsets[I - 1] = PascalStackSize;
      PascalStackSize += SlotSize;
    }
    PascalLayoutInitialized = true;
  }

  template <typename ArgT>
  void initializePascalLayoutForArgs(const SmallVectorImpl<ArgT> &Args) {
    if (!ClassicPascal || PascalLayoutInitialized)
      return;
    SmallVector<ISD::ArgFlagsTy, 8> Flags;
    Flags.reserve(Args.size());
    for (const ArgT &Arg : Args)
      Flags.push_back(Arg.Flags);
    initializePascalLayoutFromFlags(Flags);
  }

public:
  M68kCCState(ArrayRef<Type *> ArgTypes, CallingConv::ID CC, bool IsVarArg,
              MachineFunction &MF, SmallVectorImpl<CCValAssign> &Locs,
              LLVMContext &C)
      : CCState(CC, IsVarArg, MF, Locs, C), ArgTypeList(ArgTypes),
        ClassicPascal(CC == CallingConv::M68k_RTD &&
                      isClassicMacOSTarget(MF)) {
    if (ClassicPascal && IsVarArg)
      report_fatal_error(
          "classic Macintosh Pascal variadic functions are not supported");
  }

  void AnalyzeFormalArguments(const SmallVectorImpl<ISD::InputArg> &Ins,
                              CCAssignFn Fn) {
    initializePascalLayoutForArgs(Ins);
    AnalysisScope Scope(*this, AnalysisKind::FormalArguments);
    CCState::AnalyzeFormalArguments(Ins, Fn);
  }

  void AnalyzeCallOperands(const SmallVectorImpl<ISD::OutputArg> &Outs,
                           CCAssignFn Fn) {
    initializePascalLayoutForArgs(Outs);
    AnalysisScope Scope(*this, AnalysisKind::CallOperands);
    CCState::AnalyzeCallOperands(Outs, Fn);
  }

  void AnalyzeCallOperands(SmallVectorImpl<MVT> &ArgVTs,
                           SmallVectorImpl<ISD::ArgFlagsTy> &Flags,
                           SmallVectorImpl<Type *> &OrigTys, CCAssignFn Fn) {
    if (ClassicPascal)
      initializePascalLayoutFromFlags(Flags);
    AnalysisScope Scope(*this, AnalysisKind::CallOperands);
    CCState::AnalyzeCallOperands(ArgVTs, Flags, OrigTys, Fn);
  }

  void AnalyzeArguments(const SmallVectorImpl<ISD::InputArg> &Ins,
                        CCAssignFn Fn) {
    AnalyzeFormalArguments(Ins, Fn);
  }

  void AnalyzeArguments(const SmallVectorImpl<ISD::OutputArg> &Outs,
                        CCAssignFn Fn) {
    AnalyzeCallOperands(Outs, Fn);
  }

  bool isClassicPascal() const { return ClassicPascal; }

  unsigned getPascalStackSize() const {
    if (!PascalLayoutInitialized)
      report_fatal_error("classic Pascal layout was not initialized");
    return PascalStackSize;
  }

  int64_t getPascalArgOffset(unsigned ValNo, MVT ValVT) const {
    if (!PascalLayoutInitialized)
      report_fatal_error("classic Pascal layout was not initialized");
    if (ValNo >= PascalArgOffsets.size())
      report_fatal_error(
          "classic M68k Pascal argument was split into unsupported values");

    int64_t Offset = PascalStackBase + PascalArgOffsets[ValNo];

    // LowerMemArgument historically adjusts i8/i16 formal stack offsets for
    // the generic C ABI's four-byte big-endian slots. Pascal stores these
    // values in two-byte slots. Bias the formal assignment so the existing
    // adjustment lands on the actual Pascal slot; outgoing stores retain the
    // unmodified physical offset.
    if (Analysis == AnalysisKind::FormalArguments &&
        (ValVT == MVT::i8 || ValVT == MVT::i16))
      Offset -= 2;

    return Offset;
  }

  bool isPascalStackAllocated() const { return PascalStackAllocated; }

  void setPascalStackBase(unsigned Base) {
    PascalStackBase = Base;
    PascalStackAllocated = true;
  }
};

/// Assign fixed scalar and by-value aggregate classic Macintosh Pascal
/// arguments to the stack.
///
/// Source-level Pascal arguments are pushed from left to right, so the final
/// argument is nearest the return address. Slots are naturally aligned to two
/// bytes: byte and word arguments occupy two bytes, long and pointer arguments
/// occupy four, and supported aggregates retain their exact even byte size.
inline bool CC_M68k_Pascal_AssignToStack(
    unsigned &ValNo, MVT &ValVT, MVT &LocVT,
    CCValAssign::LocInfo &LocInfo, ISD::ArgFlagsTy &ArgFlags, CCState &State) {
  auto &CCInfo = static_cast<M68kCCState &>(State);

  if (!CCInfo.isPascalStackAllocated()) {
    unsigned Base =
        State.AllocateStack(CCInfo.getPascalStackSize(), Align(2));
    CCInfo.setPascalStackBase(Base);
  }

  if (ArgFlags.isByVal()) {
    LocVT = ValVT;
    LocInfo = CCValAssign::Full;
    State.addLoc(CCValAssign::getMem(
        ValNo, ValVT, CCInfo.getPascalArgOffset(ValNo, ValVT), LocVT,
        LocInfo));
    return true;
  }

  if (ValVT == MVT::i1)
    report_fatal_error(
        "classic Macintosh Pascal _Bool arguments are not supported");

  if (ValVT == MVT::i8) {
    LocVT = MVT::i16;
    if (ArgFlags.isSExt())
      LocInfo = CCValAssign::SExt;
    else if (ArgFlags.isZExt())
      LocInfo = CCValAssign::ZExt;
    else
      LocInfo = CCValAssign::AExt;
  } else if (ValVT == MVT::i16 || ValVT == MVT::i32) {
    LocVT = ValVT;
    LocInfo = CCValAssign::Full;
  } else {
    report_fatal_error(
        "classic M68k Pascal calling convention currently supports only "
        "integer and pointer arguments up to 32 bits plus even-sized "
        "by-value aggregates");
  }

  State.addLoc(CCValAssign::getMem(
      ValNo, ValVT, CCInfo.getPascalArgOffset(ValNo, ValVT), LocVT, LocInfo));
  return true;
}

/// Reject values which do not match the supported classic Pascal parameter
/// slice.
inline bool CC_M68k_Pascal_RejectArgument(
    unsigned &, MVT &, MVT &, CCValAssign::LocInfo &, ISD::ArgFlagsTy &,
    CCState &) {
  report_fatal_error(
      "classic M68k Pascal calling convention currently supports only "
      "integer and pointer arguments up to 32 bits plus even-sized by-value "
      "aggregates");
}

/// Reject non-void results until the classic Pascal caller-allocated result
/// slot is modeled explicitly.
inline bool CC_M68k_Pascal_RejectReturn(
    unsigned &, MVT &, MVT &, CCValAssign::LocInfo &, ISD::ArgFlagsTy &,
    CCState &) {
  report_fatal_error(
      "classic Macintosh Pascal return values are not supported yet");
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

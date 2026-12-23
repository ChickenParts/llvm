//===-- M68kNativeFPUAsmEffectsPass.cpp - Order native FPU asm effects -----===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "M68k.h"
#include "M68kSubtarget.h"
#include "M68kTargetMachine.h"
#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/CodeGen/RuntimeLibcallUtil.h"
#include "llvm/IR/BasicBlock.h"
#include "llvm/IR/Dominators.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/IRBuilder.h"
#include "llvm/IR/InlineAsm.h"
#include "llvm/IR/IntrinsicInst.h"
#include "llvm/IR/PassManager.h"
#include "llvm/Pass.h"
#include "llvm/PassRegistry.h"
#include "llvm/Passes/PassBuilder.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/Support/raw_ostream.h"
#include "llvm/Transforms/Utils/PromoteMemToReg.h"
#include <optional>
#include <utility>

using namespace llvm;

#define DEBUG_TYPE "m68k-native-fpu-asm-effects"

namespace {

struct FPSRFPCRAccess {
  bool FPSR = false;
  bool FPCR = false;
};

static bool isSupportedStrictIntType(Type *Ty) {
  if (!Ty->isIntegerTy())
    return false;
  unsigned Width = Ty->getIntegerBitWidth();
  return Width <= 32 || Width == 64;
}

// Volatile raw copies use one integer instruction at word alignment.
// On M68040 and later binary32 MOVE and binary64 MOVEM support odd addresses;
// they can still require multiple bus transfers. Atomics use a separate path.
static bool isSupportedVolatileFPAccess(Type *Ty, Align Alignment,
                                        bool AllowUnaligned) {
  return (Ty->isFloatTy() || Ty->isDoubleTy()) &&
         (Alignment >= Align(2) || AllowUnaligned);
}

static bool containsRegister(StringRef Asm, StringRef RegName) {
  for (size_t Pos = Asm.find(RegName); Pos != StringRef::npos;
       Pos = Asm.find(RegName, Pos + RegName.size())) {
    const bool LeftBoundary =
        Pos == 0 || (!isAlnum(Asm[Pos - 1]) && Asm[Pos - 1] != '_');
    const size_t End = Pos + RegName.size();
    const bool RightBoundary =
        End == Asm.size() || (!isAlnum(Asm[End]) && Asm[End] != '_');
    if (LeftBoundary && RightBoundary)
      return true;
  }
  return false;
}

static bool containsFPRegisterConstraint(const InlineAsm &IA) {
  auto HasFConstraint = [](const InlineAsm::ConstraintCodeVector &Codes) {
    return llvm::any_of(Codes, [](const std::string &Code) {
      return Code == "f";
    });
  };

  for (const InlineAsm::ConstraintInfo &Constraint : IA.ParseConstraints()) {
    if (HasFConstraint(Constraint.Codes))
      return true;
    for (const InlineAsm::SubConstraintInfo &Alternative :
         Constraint.multipleAlternatives)
      if (HasFConstraint(Alternative.Codes))
        return true;
  }
  return false;
}

static FPSRFPCRAccess getControlRegisterAccess(const InlineAsm &IA) {
  FPSRFPCRAccess Access;
  std::string LowerAsm = IA.getAsmString().lower();
  SmallVector<StringRef, 8> Lines;
  StringRef(LowerAsm).split(Lines, '\n');

  for (StringRef Line : Lines) {
    Line = Line.trim(" \t");
    if (Line.empty())
      continue;

    const size_t Space = Line.find_first_of(" \t");
    StringRef Mnemonic =
        Space == StringRef::npos ? Line : Line.take_front(Space);
    StringRef Operands = Space == StringRef::npos
                             ? StringRef()
                             : Line.drop_front(Space).trim(" \t");
    const bool IsMoveLong = Mnemonic == "fmovel" || Mnemonic == "fmove.l";
    auto [Source, Destination] = Operands.split(',');
    if (IsMoveLong && Operands.contains(',')) {
      Source = Source.trim(" \t");
      Destination = Destination.trim(" \t");

      const bool SourceFPSR = containsRegister(Source, "fps") ||
                              containsRegister(Source, "fpsr");
      const bool DestinationFPSR = containsRegister(Destination, "fps") ||
                                   containsRegister(Destination, "fpsr");
      const bool SourceFPCR = containsRegister(Source, "fpc") ||
                              containsRegister(Source, "fpcr");
      const bool DestinationFPCR = containsRegister(Destination, "fpc") ||
                                   containsRegister(Destination, "fpcr");
      Access.FPSR |= SourceFPSR || DestinationFPSR;
      Access.FPCR |= SourceFPCR || DestinationFPCR;
      continue;
    }

    // Keep unknown control-register syntax conservative. The accepted NeXT
    // forms use FMOVEL, but an unrecognized template may still read or write
    // either architectural register.
    if (containsRegister(Line, "fps") || containsRegister(Line, "fpsr"))
      Access.FPSR = true;
    if (containsRegister(Line, "fpc") || containsRegister(Line, "fpcr"))
      Access.FPCR = true;
  }
  return Access;
}

static std::optional<unsigned>
getControlRegisterWriteOperand(const InlineAsm &IA) {
  std::string LowerAsm = IA.getAsmString().lower();
  SmallVector<StringRef, 8> Lines;
  StringRef(LowerAsm).split(Lines, '\n');

  for (StringRef Line : Lines) {
    Line = Line.trim(" \t");
    const size_t Space = Line.find_first_of(" \t");
    StringRef Mnemonic =
        Space == StringRef::npos ? Line : Line.take_front(Space);
    if (Mnemonic != "fmovel" && Mnemonic != "fmove.l")
      continue;

    StringRef Operands = Space == StringRef::npos
                             ? StringRef()
                             : Line.drop_front(Space).trim(" \t");
    auto [Source, Destination] = Operands.split(',');
    if (Destination.empty())
      continue;
    Destination = Destination.trim(" \t");
    if (!containsRegister(Destination, "fps") &&
        !containsRegister(Destination, "fpsr") &&
        !containsRegister(Destination, "fpc") &&
        !containsRegister(Destination, "fpcr"))
      continue;

    Source = Source.trim(" \t");
    if (Source.size() < 2 || (Source.front() != '$' && Source.front() != '%'))
      continue;
    unsigned OperandNo = 0;
    if (!Source.drop_front().getAsInteger(10, OperandNo))
      return OperandNo;
  }
  return std::nullopt;
}

static bool restrictControlRegisterWriteInput(CallBase &Call,
                                              const InlineAsm &IA) {
  std::optional<unsigned> AsmOperandNo = getControlRegisterWriteOperand(IA);
  if (!AsmOperandNo)
    return false;

  InlineAsm::ConstraintInfoVector Parsed = IA.ParseConstraints();
  unsigned CurrentAsmOperand = 0;
  std::optional<unsigned> ConstraintNo;
  for (unsigned I = 0; I != Parsed.size(); ++I) {
    if (Parsed[I].Type == InlineAsm::isClobber)
      continue;
    if (CurrentAsmOperand++ == *AsmOperandNo) {
      if (Parsed[I].Type == InlineAsm::isInput)
        ConstraintNo = I;
      break;
    }
  }
  if (!ConstraintNo)
    return false;

  const InlineAsm::ConstraintInfo &Input = Parsed[*ConstraintNo];
  if (!Input.multipleAlternatives.empty())
    return false;
  bool HasImmediate = false;
  bool HasRegister = false;
  for (const std::string &Code : Input.Codes) {
    HasImmediate |= Code == "i";
    HasRegister |= Code == "r";
  }
  if (!HasImmediate || !HasRegister)
    return false;

  SmallVector<StringRef, 8> ConstraintParts;
  IA.getConstraintString().split(ConstraintParts, ',');
  if (*ConstraintNo >= ConstraintParts.size())
    return false;
  StringRef Original = ConstraintParts[*ConstraintNo];
  // Clang expands the GNU `g` constraint to `imr`. An FMOVE into an FPU
  // control register has no immediate form, so keep the valid general-register
  // alternative and let ordinary codegen materialize constants into it.
  if (Original != "imr" && Original != "g")
    return false;

  std::string NewConstraints;
  raw_string_ostream OS(NewConstraints);
  for (unsigned I = 0; I != ConstraintParts.size(); ++I) {
    if (I)
      OS << ',';
    OS << (I == *ConstraintNo ? StringRef("r") : ConstraintParts[I]);
  }
  OS.flush();

  InlineAsm *RestrictedAsm = InlineAsm::get(
      IA.getFunctionType(), IA.getAsmString(), NewConstraints,
      IA.hasSideEffects(), IA.isAlignStack(), IA.getDialect(), IA.canThrow());
  Call.setCalledOperand(RestrictedAsm);
  return true;
}

static bool setHasSideEffects(CallBase &Call, const InlineAsm &IA) {
  bool Changed = false;
  if (!IA.hasSideEffects()) {
    InlineAsm *EffectfulAsm = InlineAsm::get(
        IA.getFunctionType(), IA.getAsmString(), IA.getConstraintString(),
        /*hasSideEffects=*/true, IA.isAlignStack(), IA.getDialect(),
        IA.canThrow());
    Call.setCalledOperand(EffectfulAsm);
    Changed = true;
  }
  // Clang attaches memory(none)/memory(read) to non-volatile inline asm.
  // Those attributes become unsound once the implicit architectural state is
  // modeled as an observable effect.
  if (Call.hasFnAttr(Attribute::Memory)) {
    Call.removeFnAttr(Attribute::Memory);
    Changed = true;
  }
  return Changed;
}

static bool processFunction(Function &F, const M68kSubtarget &STI) {
  if (!STI.usesNativeFPU())
    return false;

  SmallPtrSet<CallBase *, 16> EffectfulCalls;
  bool HasControlRegisterAccess = false;
  for (BasicBlock &BB : F) {
    for (Instruction &I : BB) {
      auto *Call = dyn_cast<CallBase>(&I);
      if (!Call)
        continue;
      auto *IA = dyn_cast<InlineAsm>(Call->getCalledOperand());
      if (!IA)
        continue;

      const bool HasFPConstraint = containsFPRegisterConstraint(*IA);
      const FPSRFPCRAccess Access = getControlRegisterAccess(*IA);
      if (HasFPConstraint || Access.FPSR || Access.FPCR)
        EffectfulCalls.insert(Call);
      HasControlRegisterAccess |= Access.FPSR || Access.FPCR;
    }
  }

  if (!HasControlRegisterAccess)
    return false;

  // Inline-asm has no generic representation for M68k's implicit FPSR/FPCR
  // dataflow. Make all floating-register operations and explicit control/status
  // transfers in this function effectful before optimization. An input-only
  // `f` constraint can still execute an operation that updates FPSR. Function
  // scope deliberately covers branches and loops, where local instruction
  // scans cannot reliably match an operation with a later status observation.
  bool Changed = false;
  for (CallBase *Call : EffectfulCalls) {
    auto *IA = cast<InlineAsm>(Call->getCalledOperand());
    Changed |= restrictControlRegisterWriteInput(*Call, *IA);
    IA = cast<InlineAsm>(Call->getCalledOperand());
    Changed |= setHasSideEffects(*Call, *IA);
  }
  return Changed;
}

static bool isStrictIntToRawFloat(const ConstrainedFPIntrinsic *FP) {
  if (!FP || FP->getExceptionBehavior() != fp::ExceptionBehavior::ebStrict ||
      !(FP->getType()->isFloatTy() || FP->getType()->isDoubleTy()) ||
      !isSupportedStrictIntType(FP->getArgOperand(0)->getType()))
    return false;
  Intrinsic::ID ID = FP->getIntrinsicID();
  auto Mode = FP->getRoundingMode();
  return (ID == Intrinsic::experimental_constrained_sitofp ||
          ID == Intrinsic::experimental_constrained_uitofp) &&
         Mode && *Mode != RoundingMode::Invalid;
}

static std::optional<unsigned>
getStrictIntegralRoundOperation(const ConstrainedFPIntrinsic *FP) {
  if (!FP || FP->getExceptionBehavior() != fp::ExceptionBehavior::ebStrict ||
      FP->hasOperandBundles() || FP->isMustTailCall() ||
      FP->getCallingConv() != CallingConv::C)
    return std::nullopt;
  Type *Input = FP->getArgOperand(0)->getType();
  if (FP->getType() != Input || !(Input->isFloatTy() || Input->isDoubleTy()))
    return std::nullopt;
  // These operation numbers are part of the compiler-rt rounding ABI.
  Intrinsic::ID ID = FP->getIntrinsicID();
  switch (ID) {
  case Intrinsic::experimental_constrained_ceil:
    return 0;
  case Intrinsic::experimental_constrained_floor:
    return 1;
  case Intrinsic::experimental_constrained_trunc:
    return 2;
  case Intrinsic::experimental_constrained_round:
    return 5;
  case Intrinsic::experimental_constrained_roundeven:
    return 6;
  case Intrinsic::experimental_constrained_rint:
  case Intrinsic::experimental_constrained_nearbyint: {
    auto Mode = FP->getRoundingMode();
    if (!Mode || *Mode == RoundingMode::Invalid)
      return std::nullopt;
    return ID == Intrinsic::experimental_constrained_rint ? 3 : 4;
  }
  default:
    return std::nullopt;
  }
}

// Return 0 for current-mode rounding and 1 for ties away from zero.
static std::optional<unsigned>
getStrictIntegerRoundOperation(const ConstrainedFPIntrinsic *FP) {
  if (!FP || FP->getExceptionBehavior() != fp::ExceptionBehavior::ebStrict ||
      FP->hasOperandBundles() || FP->isMustTailCall() ||
      FP->getCallingConv() != CallingConv::C ||
      !(FP->getType()->isIntegerTy(32) || FP->getType()->isIntegerTy(64)))
    return std::nullopt;
  Type *Input = FP->getArgOperand(0)->getType();
  if (!(Input->isFloatTy() || Input->isDoubleTy()))
    return std::nullopt;
  switch (FP->getIntrinsicID()) {
  case Intrinsic::experimental_constrained_lrint:
  case Intrinsic::experimental_constrained_llrint: {
    auto Mode = FP->getRoundingMode();
    return Mode && *Mode != RoundingMode::Invalid
               ? std::optional<unsigned>(0) : std::nullopt;
  }
  case Intrinsic::experimental_constrained_lround:
  case Intrinsic::experimental_constrained_llround:
    return 1;
  default:
    return std::nullopt;
  }
}

static bool isStrictMinMax(const ConstrainedFPIntrinsic *FP) {
  if (!FP || FP->getExceptionBehavior() != fp::ExceptionBehavior::ebStrict ||
      FP->hasOperandBundles() || FP->isMustTailCall() ||
      FP->getCallingConv() != CallingConv::C)
    return false;
  Type *Input = FP->getArgOperand(0)->getType();
  Intrinsic::ID ID = FP->getIntrinsicID();
  return (ID == Intrinsic::experimental_constrained_minnum ||
          ID == Intrinsic::experimental_constrained_maxnum ||
          ID == Intrinsic::experimental_constrained_minimum ||
          ID == Intrinsic::experimental_constrained_maximum) &&
         FP->getType() == Input && (Input->isFloatTy() || Input->isDoubleTy());
}

static std::optional<RTLIB::Libcall>
getStrictLibmCall(const ConstrainedFPIntrinsic *FP) {
  if (!FP || FP->getExceptionBehavior() != fp::ExceptionBehavior::ebStrict ||
      FP->hasOperandBundles() || FP->isMustTailCall() ||
      FP->getCallingConv() != CallingConv::C)
    return std::nullopt;
  auto Mode = FP->getRoundingMode();
  if (!Mode || *Mode == RoundingMode::Invalid)
    return std::nullopt;
  Type *Input = FP->getArgOperand(0)->getType();
  if (FP->getType() != Input ||
      !(Input->isFloatTy() || Input->isDoubleTy()))
    return std::nullopt;
  MVT VT = Input->isFloatTy() ? MVT::f32 : MVT::f64;
  Type *SecondArgType = nullptr;
  RTLIB::Libcall Libcall = RTLIB::UNKNOWN_LIBCALL;
  switch (FP->getIntrinsicID()) {
  case Intrinsic::experimental_constrained_ldexp:
    Libcall = RTLIB::getLDEXP(VT);
    SecondArgType = Type::getInt32Ty(FP->getContext());
    break;
  case Intrinsic::experimental_constrained_sin:
    Libcall = RTLIB::getSIN(VT);
    break;
  case Intrinsic::experimental_constrained_cos:
    Libcall = RTLIB::getCOS(VT);
    break;
  case Intrinsic::experimental_constrained_tan:
    Libcall = RTLIB::getTAN(VT);
    break;
  case Intrinsic::experimental_constrained_asin:
    Libcall = RTLIB::getASIN(VT);
    break;
  case Intrinsic::experimental_constrained_acos:
    Libcall = RTLIB::getACOS(VT);
    break;
  case Intrinsic::experimental_constrained_atan:
    Libcall = RTLIB::getATAN(VT);
    break;
  case Intrinsic::experimental_constrained_atan2:
    Libcall = RTLIB::getATAN2(VT);
    SecondArgType = Input;
    break;
  case Intrinsic::experimental_constrained_sinh:
    Libcall = RTLIB::getSINH(VT);
    break;
  case Intrinsic::experimental_constrained_cosh:
    Libcall = RTLIB::getCOSH(VT);
    break;
  case Intrinsic::experimental_constrained_tanh:
    Libcall = RTLIB::getTANH(VT);
    break;
  case Intrinsic::experimental_constrained_exp:
    Libcall = RTLIB::getEXP(VT);
    break;
  case Intrinsic::experimental_constrained_exp2:
    Libcall = RTLIB::getEXP2(VT);
    break;
  case Intrinsic::experimental_constrained_log:
    Libcall = RTLIB::getLOG(VT);
    break;
  case Intrinsic::experimental_constrained_log2:
    Libcall = RTLIB::getLOG2(VT);
    break;
  case Intrinsic::experimental_constrained_log10:
    Libcall = RTLIB::getLOG10(VT);
    break;
  case Intrinsic::experimental_constrained_pow:
    Libcall = RTLIB::getPOW(VT);
    SecondArgType = Input;
    break;
  default:
    return std::nullopt;
  }
  if (Libcall == RTLIB::UNKNOWN_LIBCALL ||
      FP->getNonMetadataArgCount() != (SecondArgType ? 2u : 1u) ||
      (SecondArgType && FP->getArgOperand(1)->getType() != SecondArgType))
    return std::nullopt;
  return Libcall;
}

static bool isStrictRawOperation(const ConstrainedFPIntrinsic *FP) {
  if (!FP || FP->getExceptionBehavior() != fp::ExceptionBehavior::ebStrict)
    return false;
  if (isStrictIntToRawFloat(FP) || getStrictIntegralRoundOperation(FP) ||
      getStrictIntegerRoundOperation(FP) ||
      isStrictMinMax(FP) || getStrictLibmCall(FP))
    return true;
  Intrinsic::ID ID = FP->getIntrinsicID();
  Type *Input = FP->getArgOperand(0)->getType();
  if (isa<ConstrainedFPCmpIntrinsic>(FP))
    return Input->isFloatTy() || Input->isDoubleTy();
  if (ID == Intrinsic::experimental_constrained_frem) {
    auto Mode = FP->getRoundingMode();
    return FP->getType() == Input &&
           (Input->isFloatTy() || Input->isDoubleTy()) && Mode &&
           *Mode != RoundingMode::Invalid;
  }
  if (ID == Intrinsic::experimental_constrained_fadd ||
      ID == Intrinsic::experimental_constrained_fsub ||
      ID == Intrinsic::experimental_constrained_fmul ||
      ID == Intrinsic::experimental_constrained_fdiv ||
      ID == Intrinsic::experimental_constrained_fma) {
    auto Mode = FP->getRoundingMode();
    if (!Mode || *Mode == RoundingMode::Invalid)
      return false;
    if (ID == Intrinsic::experimental_constrained_fma)
      return (FP->getType()->isFloatTy() && Input->isFloatTy()) ||
             (FP->getType()->isDoubleTy() && Input->isDoubleTy());
    return Input->isFloatTy() || Input->isDoubleTy();
  }
  if (ID == Intrinsic::experimental_constrained_sqrt) {
    auto Mode = FP->getRoundingMode();
    return (Input->isFloatTy() || Input->isDoubleTy()) && Mode &&
           *Mode != RoundingMode::Invalid;
  }
  if (ID == Intrinsic::experimental_constrained_fpext)
    return Input->isFloatTy() && FP->getType()->isDoubleTy();
  if (ID == Intrinsic::experimental_constrained_fptrunc) {
    auto Mode = FP->getRoundingMode();
    return Input->isDoubleTy() && FP->getType()->isFloatTy() && Mode &&
           *Mode != RoundingMode::Invalid;
  }
  return (ID == Intrinsic::experimental_constrained_fptosi ||
          ID == Intrinsic::experimental_constrained_fptoui) &&
         isSupportedStrictIntType(FP->getType()) &&
         (Input->isFloatTy() || Input->isDoubleTy());
}

// These operations are representation changes in the LangRef: neither the
// NaN class/payload nor the floating environment may change. Bundle semantics
// and nonstandard intrinsic call forms are outside this raw graph.
static bool isRawSignOperation(Value *V) {
  auto *I = dyn_cast<Instruction>(V);
  if (!I || !(I->getType()->isFloatTy() || I->getType()->isDoubleTy()))
    return false;
  if (I->getOpcode() == Instruction::FNeg)
    return true;
  auto *II = dyn_cast<IntrinsicInst>(I);
  return II && !II->hasOperandBundles() && !II->isMustTailCall() &&
         II->getCallingConv() == CallingConv::C &&
         (II->getIntrinsicID() == Intrinsic::fabs ||
          II->getIntrinsicID() == Intrinsic::copysign);
}

// Retain legacy lowering for explicit ordinary arithmetic users, but never
// use that fallback to bypass a rejected raw call-boundary graph.
static bool reachesOrdinaryFPCall(Value *V) {
  SmallVector<Value *, 8> Pending{V};
  SmallPtrSet<Value *, 8> Seen;
  while (!Pending.empty()) {
    Value *Current = Pending.pop_back_val();
    if (!Seen.insert(Current).second)
      continue;
    for (User *U : Current->users()) {
      if (auto *Call = dyn_cast<CallBase>(U)) {
        Function *Callee = Call->getCalledFunction();
        if (!Callee || !Callee->isIntrinsic())
          return true;
      }
      if (isa<BitCastInst, SelectInst, PHINode, FreezeInst>(U) ||
          isRawSignOperation(cast<Value>(U)))
        Pending.push_back(U);
    }
  }
  return false;
}

// Capture integer conversion rounding and sequencing before SelectionDAG.
static bool prepareIntToFP(Function &F, const M68kSubtarget &STI) {
  static_assert(static_cast<int>(RoundingMode::TowardZero) == 0 &&
                    static_cast<int>(RoundingMode::NearestTiesToEven) == 1 &&
                    static_cast<int>(RoundingMode::TowardPositive) == 2 &&
                    static_cast<int>(RoundingMode::TowardNegative) == 3 &&
                    static_cast<int>(RoundingMode::NearestTiesToAway) == 4,
                "M68k static-rounding runtime mode values must match LLVM");
  if (!STI.usesHardFloatABI())
    return false;
  SmallVector<ConstrainedFPIntrinsic *, 4> Work;
  for (BasicBlock &BB : F)
    for (Instruction &I : BB) {
      auto *FP = dyn_cast<ConstrainedFPIntrinsic>(&I);
      if (!FP ||
          (FP->getIntrinsicID() != Intrinsic::experimental_constrained_sitofp &&
           FP->getIntrinsicID() !=
               Intrinsic::experimental_constrained_uitofp) ||
          !(FP->getType()->isFloatTy() || FP->getType()->isDoubleTy()) ||
          !FP->getArgOperand(0)->getType()->isIntegerTy() ||
          FP->getArgOperand(0)->getType()->getIntegerBitWidth() > 32 ||
          FP->getExceptionBehavior() != fp::ExceptionBehavior::ebStrict)
        continue;
      auto Mode = FP->getRoundingMode();
      if (!Mode || *Mode == RoundingMode::Invalid)
        continue;
      // A rejected raw call graph must diagnose instead of falling back to
      // an FP-returning conversion and typed argument stores.
      if (reachesOrdinaryFPCall(FP))
        continue;
      Work.push_back(FP);
    }
  for (ConstrainedFPIntrinsic *FP : Work) {
    IRBuilder<> B(FP);
    bool Signed = FP->getIntrinsicID() ==
                  Intrinsic::experimental_constrained_sitofp;
    bool Double = FP->getType()->isDoubleTy();
    RoundingMode Mode = *FP->getRoundingMode();
    bool StaticFloat = !Double && Mode != RoundingMode::Dynamic;
    const char *Name = Double ? (Signed ? "__m68k_strict_floatsidf"
                                       : "__m68k_strict_floatunsidf")
                       : StaticFloat ? (Signed ? "__m68k_strict_floatsisf_mode"
                                               : "__m68k_strict_floatunsisf_mode")
                                     : (Signed ? "__m68k_strict_floatsisf"
                                               : "__m68k_strict_floatunsisf");
    SmallVector<Type *, 2> Types(StaticFloat ? 2 : 1, B.getInt32Ty());
    FunctionType *FT = FunctionType::get(FP->getType(), Types, false);
    FunctionCallee Callee = F.getParent()->getOrInsertFunction(Name, FT);
    Value *Input = FP->getArgOperand(0);
    if (!Input->getType()->isIntegerTy(32))
      Input = Signed ? B.CreateSExt(Input, B.getInt32Ty())
                     : B.CreateZExt(Input, B.getInt32Ty());
    SmallVector<Value *, 2> Args{Input};
    if (StaticFloat)
      Args.push_back(B.getInt32(static_cast<int>(Mode)));
    CallInst *Call = B.CreateCall(Callee, Args);
    FP->replaceAllUsesWith(Call);
    FP->eraseFromParent();
  }
  return !Work.empty();
}

static bool isRawCallABI(const CallInst *Call) {
  if (!Call || Call->isInlineAsm() || Call->isMustTailCall() ||
      Call->hasOperandBundles() || Call->getCallingConv() != CallingConv::C)
    return false;
  Function *Callee = Call->getCalledFunction();
  return !Callee || !Callee->isIntrinsic();
}

static bool isRawCallResult(Value *V) {
  auto *Call = dyn_cast<CallInst>(V);
  return isRawCallABI(Call) && !Call->hasFnAttr(Attribute::ReturnsTwice) &&
         (V->getType()->isFloatTy() || V->getType()->isDoubleTy());
}

// A frontend argument spill can otherwise be promoted back to an FP SSA
// argument and materialized through an FPU register in another basic block.
// Only rewrite a single, nonescaping entry-block argument spill.
static StoreInst *getRawArgumentSpill(LoadInst *Load) {
  auto *Slot = dyn_cast<AllocaInst>(Load->getPointerOperand());
  if (!Slot || Slot->getParent() != &Load->getFunction()->getEntryBlock())
    return nullptr;
  StoreInst *Store = nullptr;
  for (User *U : Slot->users()) {
    if (auto *S = dyn_cast<StoreInst>(U)) {
      if (Store || S->getPointerOperand() != Slot || S->isVolatile() ||
          S->isAtomic() || !isa<Argument>(S->getValueOperand()) ||
          S->getValueOperand()->getType() != Load->getType() ||
          S->getParent() != Slot->getParent())
        return nullptr;
      Store = S;
    } else if (auto *L = dyn_cast<LoadInst>(U)) {
      if (L->getPointerOperand() != Slot || L->getType() != Load->getType() ||
          L->isAtomic() || L->isVolatile())
        return nullptr;
    } else {
      return nullptr;
    }
  }
  if (!Store ||
      (Load->getParent() == Store->getParent() && !Store->comesBefore(Load)))
    return nullptr;
  return Store;
}

// Multiple stores already expressed as integer argument or constant bits do
// not create an FP spill, and promotion keeps their values in integer SSA.
static bool isRawIntegerSlot(LoadInst *Load) {
  auto *Slot = dyn_cast<AllocaInst>(Load->getPointerOperand());
  if (!Slot)
    return false;
  Type *BitsTy = IntegerType::get(Load->getContext(),
                                  Load->getType()->getPrimitiveSizeInBits());
  bool HasStore = false;
  for (User *U : Slot->users()) {
    if (auto *S = dyn_cast<StoreInst>(U)) {
      Value *Value = S->getValueOperand();
      if (S->getPointerOperand() != Slot || S->isVolatile() || S->isAtomic() ||
          Value->getType() != BitsTy || !isa<Argument, ConstantInt>(Value))
        return false;
      HasStore = true;
    } else if (auto *L = dyn_cast<LoadInst>(U)) {
      if (L->getPointerOperand() != Slot || L->getType() != Load->getType() ||
          L->isVolatile() || L->isAtomic())
        return false;
    } else {
      return false;
    }
  }
  return HasStore;
}

// Keep a call-visible local in memory. Only its direct strict-result stores,
// ordinary scalar loads, lifetime markers, and supported pointer calls are
// admitted. A call may capture and mutate it; each load stays at its site.
static bool isRawCallVisibleSlot(LoadInst *Load) {
  auto *Slot = dyn_cast<AllocaInst>(Load->getPointerOperand());
  if (!Slot || Slot->getAllocatedType() != Load->getType() ||
      !(Load->getType()->isFloatTy() || Load->getType()->isDoubleTy()))
    return false;
  bool HasStore = false, HasCall = false;
  for (User *U : Slot->users()) {
    if (auto *S = dyn_cast<StoreInst>(U)) {
      auto *FP = dyn_cast<ConstrainedFPIntrinsic>(S->getValueOperand());
      if (S->getPointerOperand() != Slot || S->isVolatile() || S->isAtomic() ||
          S->getValueOperand()->getType() != Load->getType() ||
          !isStrictRawOperation(FP) || FP->hasOperandBundles() ||
          FP->isMustTailCall() || FP->getCallingConv() != CallingConv::C)
        return false;
      HasStore = true;
    } else if (auto *L = dyn_cast<LoadInst>(U)) {
      if (L->getPointerOperand() != Slot || L->getType() != Load->getType() ||
          L->isVolatile() || L->isAtomic())
        return false;
    } else if (auto *Call = dyn_cast<CallInst>(U)) {
      if (auto *Intrinsic = dyn_cast<IntrinsicInst>(Call)) {
        if (Intrinsic->isLifetimeStartOrEnd())
          continue;
        return false;
      }
      if (!isRawCallABI(Call) || Call->hasFnAttr(Attribute::ReturnsTwice) ||
          Call->arg_size() != 1 || Call->getArgOperand(0) != Slot)
        return false;
      HasCall = true;
    } else {
      return false;
    }
  }
  return HasStore && HasCall;
}

// Collect only bit-preserving FP dataflow. A placeholder in Seen permits PHI
// cycles; calls, arithmetic and memory accesses with observable read behavior
// need separate treatment.
static bool collectRawFPGraph(Value *V, SmallPtrSetImpl<Value *> &Seen,
                              bool AllowUnaligned) {
  if (!Seen.insert(V).second)
    return true;
  if (isa<Argument, ConstantFP, UndefValue, PoisonValue>(V))
    return true;
  if (auto *FP = dyn_cast<ConstrainedFPIntrinsic>(V)) {
    if (!isStrictRawOperation(FP) ||
        !(FP->getType()->isFloatTy() || FP->getType()->isDoubleTy()))
      return false;
    if (isStrictIntToRawFloat(FP))
      return true;
    if (!collectRawFPGraph(FP->getArgOperand(0), Seen, AllowUnaligned))
      return false;
    if (FP->getNonMetadataArgCount() == 1)
      return true;
    if (FP->getNonMetadataArgCount() == 2) {
      Value *Right = FP->getArgOperand(1);
      return (getStrictLibmCall(FP) && Right->getType()->isIntegerTy(32)) ||
             collectRawFPGraph(Right, Seen, AllowUnaligned);
    }
    return FP->getIntrinsicID() == Intrinsic::experimental_constrained_fma &&
           FP->getNonMetadataArgCount() == 3 &&
           collectRawFPGraph(FP->getArgOperand(1), Seen, AllowUnaligned) &&
           collectRawFPGraph(FP->getArgOperand(2), Seen, AllowUnaligned);
  }
  if (isRawCallResult(V)) {
    auto *Call = cast<CallInst>(V);
    for (Value *Arg : Call->args())
      if (Arg->getType()->isFPOrFPVectorTy() &&
          (!(Arg->getType()->isFloatTy() || Arg->getType()->isDoubleTy()) ||
           !collectRawFPGraph(Arg, Seen, AllowUnaligned)))
        return false;
    return true;
  }
  if (isRawSignOperation(V)) {
    auto *I = cast<Instruction>(V);
    if (!collectRawFPGraph(I->getOperand(0), Seen, AllowUnaligned))
      return false;
    auto *II = dyn_cast<IntrinsicInst>(I);
    return !II || II->getIntrinsicID() != Intrinsic::copysign ||
           collectRawFPGraph(II->getArgOperand(1), Seen, AllowUnaligned);
  }
  if (auto *Cast = dyn_cast<BitCastInst>(V)) {
    Value *Input = Cast->getOperand(0);
    return Input->getType()->isIntegerTy();
  }
  if (auto *Load = dyn_cast<LoadInst>(V))
    return (!isa<AllocaInst>(Load->getPointerOperand()) || Load->isVolatile() ||
            Load->isAtomic() || isRawIntegerSlot(Load) ||
            isRawCallVisibleSlot(Load) || getRawArgumentSpill(Load)) &&
           (!Load->isAtomic() ||
            (Load->getType()->isFloatTy() && Load->getAlign() >= Align(4))) &&
           (!Load->isVolatile() ||
            isSupportedVolatileFPAccess(Load->getType(), Load->getAlign(),
                                        AllowUnaligned));
  if (auto *Select = dyn_cast<SelectInst>(V))
    return collectRawFPGraph(Select->getTrueValue(), Seen, AllowUnaligned) &&
           collectRawFPGraph(Select->getFalseValue(), Seen, AllowUnaligned);
  if (auto *Freeze = dyn_cast<FreezeInst>(V))
    return collectRawFPGraph(Freeze->getOperand(0), Seen, AllowUnaligned);
  if (auto *Phi = dyn_cast<PHINode>(V))
    return llvm::all_of(Phi->incoming_values(), [&](Value *Incoming) {
      return collectRawFPGraph(Incoming, Seen, AllowUnaligned);
    });
  return false;
}

static bool isRawCallArgument(Value *V, User *U) {
  auto *Call = dyn_cast<CallInst>(U);
  if (!isRawCallABI(Call) ||
      !(V->getType()->isFloatTy() || V->getType()->isDoubleTy()))
    return false;
  return llvm::any_of(Call->args(), [V](const Use &Arg) {
    return Arg.get() == V;
  });
}

// A call is an indivisible ABI boundary. Preserve every floating argument,
// including those unrelated to the first constrained operation, so argument
// setup cannot accidentally materialize another signaling NaN through the FPU.
static bool collectRawCallArguments(SmallPtrSetImpl<Value *> &Graph,
                                    Value *Result, bool AllowUnaligned) {
  SmallVector<Value *, 16> Pending(Graph.begin(), Graph.end());
  Pending.push_back(Result);
  SmallPtrSet<CallInst *, 8> Calls;
  SmallPtrSet<Value *, 16> Visited;
  auto AddGraph = [&](Value *Root) {
    if (Graph.contains(Root))
      return true;
    SmallPtrSet<Value *, 16> Extra;
    if (!collectRawFPGraph(Root, Extra, AllowUnaligned))
      return false;
    for (Value *Node : Extra)
      if (Graph.insert(Node).second)
        Pending.push_back(Node);
    return true;
  };
  while (!Pending.empty()) {
    Value *V = Pending.pop_back_val();
    // Constants are module-uniqued; their other users may belong to entirely
    // unrelated functions. Own the incoming constant value, not its users.
    if (isa<Constant>(V) || !Visited.insert(V).second)
      continue;
    for (User *U : V->users()) {
      // Follow bit-preserving users as well as producers. A float/int/float
      // round trip followed by a select must not escape raw ownership and
      // reintroduce FPU argument transfers after the original cast is erased.
      if (isa<BitCastInst, SelectInst, PHINode, FreezeInst>(U) ||
          isRawSignOperation(cast<Value>(U))) {
        Type *Ty = U->getType();
        if (Ty->isFloatTy() || Ty->isDoubleTy()) {
          if (!AddGraph(U))
            return false;
        } else if (Ty->isIntegerTy(32) || Ty->isIntegerTy(64)) {
          Pending.push_back(U);
        }
        continue;
      }
      if (!isRawCallArgument(V, U))
        continue;
      auto *Call = cast<CallInst>(U);
      if (!Calls.insert(Call).second)
        continue;
      for (Value *Arg : Call->args()) {
        if (!Arg->getType()->isFPOrFPVectorTy())
          continue;
        if (!(Arg->getType()->isFloatTy() || Arg->getType()->isDoubleTy()))
          return false;
        if (!AddGraph(Arg))
          return false;
      }
    }
  }
  return true;
}

// Classification must consume the integer shadow, not rematerialize an sNaN
// in an FPU register. Only scalar, ordinary intrinsic calls are supported.
static bool isRawFPClass(Value *V, User *U) {
  auto *II = dyn_cast<IntrinsicInst>(U);
  return II && II->getIntrinsicID() == Intrinsic::is_fpclass &&
         II->getArgOperand(0) == V &&
         (V->getType()->isFloatTy() || V->getType()->isDoubleTy()) &&
         isa<ConstantInt>(II->getArgOperand(1)) && !II->hasOperandBundles() &&
         !II->isMustTailCall() && II->getCallingConv() == CallingConv::C;
}

// IEEE binary32/binary64 classification is purely representational. A NaN's
// sign is irrelevant; its quiet bit distinguishes the two NaN classes.
static Value *emitRawFPClass(IRBuilder<> &B, Value *Bits, unsigned Mask) {
  Type *Ty = Bits->getType();
  unsigned Width = Ty->getIntegerBitWidth();
  unsigned FractionBits = Width == 32 ? 23 : 52;
  APInt FractionMask = APInt::getLowBitsSet(Width, FractionBits);
  APInt ExponentMask = APInt::getSignedMaxValue(Width) & ~FractionMask;
  Value *Zero = ConstantInt::get(Ty, 0);
  Value *Fraction = B.CreateAnd(Bits, ConstantInt::get(Ty, FractionMask));
  Value *Exponent = B.CreateAnd(Bits, ConstantInt::get(Ty, ExponentMask));
  Value *ExpZero = B.CreateICmpEQ(Exponent, Zero);
  Value *ExpAll = B.CreateICmpEQ(Exponent, ConstantInt::get(Ty, ExponentMask));
  Value *FracZero = B.CreateICmpEQ(Fraction, Zero);
  Value *Negative = B.CreateICmpSLT(Bits, Zero);
  Value *Result = B.getFalse();
  auto Add = [&](unsigned Class, Value *Test) {
    if (Mask & Class)
      Result = B.CreateOr(Result, Test);
  };
  Value *NaN = B.CreateAnd(ExpAll, B.CreateNot(FracZero));
  Value *Quiet = B.CreateICmpNE(
      B.CreateAnd(Fraction, ConstantInt::get(Ty, APInt::getOneBitSet(
                                                     Width, FractionBits - 1))),
      Zero);
  Add(fcSNan, B.CreateAnd(NaN, B.CreateNot(Quiet)));
  Add(fcQNan, B.CreateAnd(NaN, Quiet));
  auto AddSigned = [&](unsigned NegClass, unsigned PosClass, Value *Test) {
    Add(NegClass, B.CreateAnd(Test, Negative));
    Add(PosClass, B.CreateAnd(Test, B.CreateNot(Negative)));
  };
  AddSigned(fcNegInf, fcPosInf, B.CreateAnd(ExpAll, FracZero));
  AddSigned(fcNegNormal, fcPosNormal,
            B.CreateAnd(B.CreateNot(ExpZero), B.CreateNot(ExpAll)));
  AddSigned(fcNegSubnormal, fcPosSubnormal,
            B.CreateAnd(ExpZero, B.CreateNot(FracZero)));
  AddSigned(fcNegZero, fcPosZero, B.CreateAnd(ExpZero, FracZero));
  return Result;
}

static bool isRawBitCopy(Value *V, User *U, bool AllowUnaligned) {
  if (isRawFPClass(V, U))
    return true;
  if (auto *Cast = dyn_cast<BitCastInst>(U))
    return Cast->getOperand(0) == V &&
           Cast->getType()->isIntegerTy(V->getType()->getPrimitiveSizeInBits());
  if (auto *Store = dyn_cast<StoreInst>(U))
    return Store->getValueOperand() == V &&
           (!Store->isAtomic() ||
            (V->getType()->isFloatTy() && Store->getAlign() >= Align(4))) &&
           (!Store->isVolatile() ||
            isSupportedVolatileFPAccess(V->getType(), Store->getAlign(),
                                        AllowUnaligned));
  return isRawCallArgument(V, U);
}

static bool isQuietRawResult(Value *V, SmallPtrSetImpl<Value *> &Seen) {
  if (!Seen.insert(V).second)
    return true;
  if (auto *FP = dyn_cast<ConstrainedFPIntrinsic>(V))
    return isStrictRawOperation(FP) &&
           (FP->getType()->isFloatTy() || FP->getType()->isDoubleTy());
  if (isRawSignOperation(V))
    return isQuietRawResult(cast<Instruction>(V)->getOperand(0), Seen);
  if (auto *Select = dyn_cast<SelectInst>(V))
    return isQuietRawResult(Select->getTrueValue(), Seen) &&
           isQuietRawResult(Select->getFalseValue(), Seen);
  if (auto *Phi = dyn_cast<PHINode>(V))
    return llvm::all_of(Phi->incoming_values(), [&](Value *Incoming) {
      return isQuietRawResult(Incoming, Seen);
    });
  return false;
}

static bool isRawResultReturn(Value *V, User *U, bool AllowUnaligned) {
  auto *Ret = dyn_cast<ReturnInst>(U);
  if (!Ret || Ret->getReturnValue() != V ||
      !(V->getType()->isFloatTy() || V->getType()->isDoubleTy()))
    return false;
  SmallPtrSet<Value *, 8> QuietSeen;
  if (isQuietRawResult(V, QuietSeen))
    return true;
  if (!isa<SelectInst, PHINode>(V))
    return false;
  SmallPtrSet<Value *, 16> Seen;
  if (!collectRawFPGraph(V, Seen, AllowUnaligned))
    return false;
  return llvm::any_of(Seen, [](Value *Node) {
    auto *FP = dyn_cast<ConstrainedFPIntrinsic>(Node);
    return FP && (FP->getType()->isFloatTy() || FP->getType()->isDoubleTy());
  });
}

// Keep raw FP bits in data registers so later IR combines cannot turn their
// integer operations back into an early FPU transfer.
static Value *keepIntegerFPBits(IRBuilder<> &B, Value *Bits) {
  Type *IntTy = Bits->getType();
  Type *I32 = B.getInt32Ty();
  FunctionType *FT = FunctionType::get(I32, {I32}, false);
  InlineAsm *Identity = InlineAsm::get(FT, "", "=d,0", /*hasSideEffects=*/true);
  auto KeepWord = [&](Value *Word) { return B.CreateCall(Identity, {Word}); };
  if (IntTy->isIntegerTy(32))
    return KeepWord(Bits);
  Value *High = KeepWord(B.CreateTrunc(B.CreateLShr(Bits, 32), I32));
  Value *Low = KeepWord(B.CreateTrunc(Bits, I32));
  return B.CreateOr(B.CreateShl(B.CreateZExt(High, IntTy), 32),
                    B.CreateZExt(Low, IntTy));
}

static bool prepareStrictFmulAdd(Function &F, const M68kSubtarget &STI) {
  if (!STI.usesHardFloatABI())
    return false;

  SmallVector<ConstrainedFPIntrinsic *, 4> Work;
  for (BasicBlock &BB : F)
    for (Instruction &I : BB) {
      auto *FP = dyn_cast<ConstrainedFPIntrinsic>(&I);
      if (!FP ||
          FP->getIntrinsicID() != Intrinsic::experimental_constrained_fmuladd ||
          FP->getExceptionBehavior() != fp::ExceptionBehavior::ebStrict ||
          FP->hasOperandBundles() || FP->isMustTailCall() ||
          FP->getCallingConv() != CallingConv::C ||
          !(FP->getType()->isFloatTy() || FP->getType()->isDoubleTy()))
        continue;
      auto Mode = FP->getRoundingMode();
      if (!Mode || *Mode == RoundingMode::Invalid)
        continue;
      Work.push_back(FP);
    }

  for (ConstrainedFPIntrinsic *FP : Work) {
    // LangRef allows constrained.fmuladd to be lowered either fused or as
    // separate constrained multiply and add operations. M68k's strict raw
    // path has no fused multiply-add instruction; choose the unfused form and
    // retain the original rounding and exception behavior on both operations.
    IRBuilder<> B(FP);
    B.SetCurrentDebugLocation(FP->getDebugLoc());
    std::optional<RoundingMode> Rounding = FP->getRoundingMode();
    std::optional<fp::ExceptionBehavior> Except = FP->getExceptionBehavior();
    Value *Product = B.CreateConstrainedFPBinOp(
        Intrinsic::experimental_constrained_fmul, FP->getArgOperand(0),
        FP->getArgOperand(1), {}, "m68k.fmuladd.product", nullptr, Rounding,
        Except);
    CallInst *Sum = B.CreateConstrainedFPBinOp(
        Intrinsic::experimental_constrained_fadd, Product, FP->getArgOperand(2),
        {}, FP->getName(), nullptr, Rounding, Except);
    Sum->takeName(FP);
    FP->replaceAllUsesWith(Sum);
    FP->eraseFromParent();
  }
  return !Work.empty();
}

// Loading an sNaN into an FPU register can signal and quiet it before the
// conversion. Keep eligible values as integer bits from their original source.
static bool prepareStrictRawOperations(Function &F, const M68kSubtarget &STI) {
  if (!STI.usesHardFloatABI())
    return false;
  struct Candidate {
    ConstrainedFPIntrinsic *Operation;
    SmallVector<Value *, 16> Graph;
    bool Active = true;
  };
  SmallVector<Candidate, 4> Candidates;
  SmallVector<ConstrainedFPIntrinsic *, 4> Work;
  SmallPtrSet<Instruction *, 16> OriginalNodes;
  SmallPtrSet<Instruction *, 16> Copies;
  SmallPtrSet<AllocaInst *, 4> CallVisibleSlots;
  for (BasicBlock &BB : F)
    for (Instruction &I : BB) {
      auto *FP = dyn_cast<ConstrainedFPIntrinsic>(&I);
      if (!isStrictRawOperation(FP))
        continue;
      if (auto Libcall = getStrictLibmCall(FP)) {
        const M68kTargetLowering *TLI = STI.getTargetLowering();
        RTLIB::LibcallImpl Impl = TLI->getLibcallImpl(*Libcall);
        if (Impl == RTLIB::Unsupported ||
            TLI->getLibcallLoweringInfo().getLibcallImplCallingConv(Impl) !=
                CallingConv::C)
          continue;
      }
      SmallPtrSet<Value *, 16> Graph;
      if (isStrictIntToRawFloat(FP)) {
        // Integer inputs already have the required representation. Make the
        // conversion a graph root even without a later strict consumer, so a
        // call or store does not rematerialize its result through the FPU.
        Graph.insert(FP);
      } else {
        Value *Input = FP->getArgOperand(0);
        if (!collectRawFPGraph(Input, Graph, STI.atLeastM68040()))
          continue;
        if (FP->getNonMetadataArgCount() == 2) {
          Value *Right = FP->getArgOperand(1);
          if (!(getStrictLibmCall(FP) && Right->getType()->isIntegerTy(32)) &&
              !collectRawFPGraph(Right, Graph, STI.atLeastM68040()))
            continue;
        } else if (FP->getIntrinsicID() ==
                   Intrinsic::experimental_constrained_fma) {
          if (!collectRawFPGraph(FP->getArgOperand(1), Graph,
                                 STI.atLeastM68040()) ||
              !collectRawFPGraph(FP->getArgOperand(2), Graph,
                                 STI.atLeastM68040()))
            continue;
        }
      }
      if (!collectRawCallArguments(Graph, FP, STI.atLeastM68040()))
        continue;
      Candidate C{FP};
      C.Graph.append(Graph.begin(), Graph.end());
      Candidates.push_back(std::move(C));
    }

  // A shared graph is safe only if every strict operation that consumes it is
  // also rewritten. Prune candidates to a fixpoint: rejecting one operation
  // may make another operation's previously supported use unsafe.
  bool Pruned;
  do {
    SmallPtrSet<Value *, 32> Nodes;
    SmallPtrSet<Instruction *, 16> Operations;
    for (const Candidate &C : Candidates)
      if (C.Active) {
        Nodes.insert(C.Graph.begin(), C.Graph.end());
        Operations.insert(C.Operation);
      }
    Pruned = false;
    for (Candidate &C : Candidates) {
      if (!C.Active)
        continue;
      // A terminal floating result is not necessarily an input to another
      // candidate, so validate its users as well as the input graph.
      Value *Result = C.Operation;
      if (Result->getType()->isFloatingPointTy() &&
          llvm::any_of(Result->users(), [&](User *U) {
            return !Nodes.contains(U) &&
                   !isRawBitCopy(Result, U, STI.atLeastM68040()) &&
                   !isRawResultReturn(Result, U, STI.atLeastM68040()) &&
                   !Operations.contains(dyn_cast<Instruction>(U));
          })) {
        C.Active = false;
        Pruned = true;
        continue;
      }
      for (Value *V : C.Graph) {
        if (isa<Constant>(V))
          continue;
        if (auto *Producer = dyn_cast<ConstrainedFPIntrinsic>(V)) {
          if (!Operations.contains(Producer)) {
            C.Active = false;
            Pruned = true;
            break;
          }
        }
        bool Unsafe = llvm::any_of(V->users(), [&](User *U) {
          return !Nodes.contains(U) &&
                 !isRawBitCopy(V, U, STI.atLeastM68040()) &&
                 !isRawResultReturn(V, U, STI.atLeastM68040()) &&
                 !Operations.contains(dyn_cast<Instruction>(U));
        });
        if (Unsafe) {
          C.Active = false;
          Pruned = true;
          break;
        }
      }
    }
  } while (Pruned);

  for (const Candidate &C : Candidates) {
    if (!C.Active)
      continue;
    for (Value *V : C.Graph) {
      if (auto *Load = dyn_cast<LoadInst>(V))
        if (isRawCallVisibleSlot(Load))
          CallVisibleSlots.insert(cast<AllocaInst>(Load->getPointerOperand()));
      if (auto *I = dyn_cast<Instruction>(V)) {
        bool PreserveVolatileLoad = false;
        if (auto *Load = dyn_cast<LoadInst>(I))
          PreserveVolatileLoad = Load->isVolatile();
        if (!isRawCallResult(I) && !PreserveVolatileLoad)
          OriginalNodes.insert(I);
      }
      // Constants are module-uniqued and can have unrelated users in other
      // functions; the graph only owns their use as an incoming value.
      if (isa<Constant>(V))
        continue;
      for (User *U : V->users())
        if (isRawBitCopy(V, U, STI.atLeastM68040()) ||
            isRawResultReturn(V, U, STI.atLeastM68040()))
          Copies.insert(cast<Instruction>(U));
    }
    // Terminal bit-preserving consumers need the integer shadow too.
    Value *Result = C.Operation;
    if (Result->getType()->isFloatingPointTy() &&
        llvm::any_of(Result->users(), [&](User *U) {
          return isRawBitCopy(Result, U, STI.atLeastM68040());
        })) {
      OriginalNodes.insert(C.Operation);
      for (User *U : Result->users())
        if (isRawBitCopy(Result, U, STI.atLeastM68040()) ||
            isRawResultReturn(Result, U, STI.atLeastM68040()))
          Copies.insert(cast<Instruction>(U));
    }
    Work.push_back(C.Operation);
  }

  SmallPtrSet<AllocaInst *, 4> RewrittenSpills;
  DenseMap<Value *, Value *> RawValues;
  SmallVector<std::pair<PHINode *, PHINode *>, 4> PendingPhis;
  std::function<Value *(Value *)> RawBits;
  std::function<Value *(ConstrainedFPIntrinsic *)> EmitRawOperation;
  RawBits = [&](Value *V) -> Value * {
    if (Value *Existing = RawValues.lookup(V))
      return Existing;
    if (auto *FP = dyn_cast<ConstrainedFPIntrinsic>(V))
      return EmitRawOperation(FP);
    Type *IntTy = V->getType()->isFloatTy() ? Type::getInt32Ty(F.getContext())
                                            : Type::getInt64Ty(F.getContext());
    if (auto *Phi = dyn_cast<PHINode>(V)) {
      PHINode *Raw = PHINode::Create(IntTy, Phi->getNumIncomingValues(), "",
                                     Phi->getIterator());
      RawValues[V] = Raw;
      PendingPhis.emplace_back(Phi, Raw);
      return Raw;
    }
    Value *Raw;
    if (isa<Argument, Constant>(V)) {
      IRBuilder<> B(&*F.getEntryBlock().getFirstInsertionPt());
      Raw = B.CreateBitCast(V, IntTy);
      if (isa<Argument>(V)) {
        // Prevent the optimizer from folding integer selects back into FP
        // selects. An FP transfer of a signaling NaN would signal early.
        // Empty tied data-register asm keeps each word unchanged and makes
        // its integer representation opaque to subsequent IR combines.
        Raw = keepIntegerFPBits(B, Raw);
      }
    } else if (isRawCallResult(V)) {
      auto *Call = cast<CallInst>(V);
      IRBuilder<> Entry(&*F.getEntryBlock().getFirstInsertionPt());
      auto *StorageTy = ArrayType::get(Entry.getInt32Ty(), 4);
      AllocaInst *Slot =
          Entry.CreateAlloca(StorageTy, nullptr, "m68k.call.result");
      Slot->setAlignment(Align(4));
      IRBuilder<> B(Call->getNextNode());
      B.SetCurrentDebugLocation(Call->getDebugLoc());
      FunctionType *CaptureTy = FunctionType::get(
          B.getVoidTy(), {Slot->getType(), Call->getType()}, false);
      InlineAsm *Capture = InlineAsm::get(
          CaptureTy, "fmovem.x %fp0, ($0)\n\tfmove.l %fpcr, 12($0)",
          "a,{fp0},~{memory}", true);
      // FMOVEM may leave its 16-bit padding untouched. Initialize it so the
      // complete first word can be loaded without reading undef. The decoder
      // ignores the low 16 padding bits.
      B.CreateAlignedStore(B.getInt32(0), Slot, Align(4));
      B.CreateCall(Capture, {Slot, Call});
      SmallVector<Value *, 4> Words;
      for (unsigned I = 0; I != 4; ++I) {
        Value *Ptr = B.CreateInBoundsGEP(StorageTy, Slot,
                                         {B.getInt32(0), B.getInt32(I)});
        Value *Word = B.CreateAlignedLoad(B.getInt32Ty(), Ptr, Align(4));
        Words.push_back(Word);
      }
      FunctionCallee Decode = F.getParent()->getOrInsertFunction(
          V->getType()->isFloatTy() ? "__m68k_fp80_to_sf_bits"
                                    : "__m68k_fp80_to_df_bits",
          IntTy, B.getInt32Ty(), B.getInt32Ty(), B.getInt32Ty(),
          B.getInt32Ty());
      Raw = B.CreateCall(Decode, Words);
    } else if (isRawSignOperation(V)) {
      auto *I = cast<Instruction>(V);
      Value *Magnitude = RawBits(I->getOperand(0));
      IRBuilder<> B(I);
      B.SetCurrentDebugLocation(I->getDebugLoc());
      unsigned Width = IntTy->getIntegerBitWidth();
      Value *SignMask = ConstantInt::get(IntTy, APInt::getSignMask(Width));
      Value *MagnitudeMask = ConstantInt::get(IntTy, ~APInt::getSignMask(Width));
      if (I->getOpcode() == Instruction::FNeg) {
        Raw = B.CreateXor(Magnitude, SignMask);
      } else {
        auto *II = cast<IntrinsicInst>(I);
        Raw = B.CreateAnd(Magnitude, MagnitudeMask);
        if (II->getIntrinsicID() == Intrinsic::copysign)
          Raw = B.CreateOr(
              Raw, B.CreateAnd(RawBits(II->getArgOperand(1)), SignMask));
      }
    } else if (auto *Cast = dyn_cast<BitCastInst>(V)) {
      IRBuilder<> B(Cast->getNextNode());
      Raw = keepIntegerFPBits(B, Cast->getOperand(0));
    } else if (auto *Load = dyn_cast<LoadInst>(V)) {
      if (Load->isVolatile()) {
        // Keep volatile memory operations in their original FP-typed IR form.
        // Target lowering may select the raw integer access for this bitcast,
        // but the IR-level volatile load must not change type.
        IRBuilder<> B(Load->getNextNode());
        B.SetCurrentDebugLocation(Load->getDebugLoc());
        Raw = keepIntegerFPBits(B, B.CreateBitCast(Load, IntTy));
      } else {
        IRBuilder<> B(Load);
        if (auto *Slot = dyn_cast<AllocaInst>(Load->getPointerOperand());
            Slot && !Load->isAtomic() && !isRawIntegerSlot(Load) &&
            !CallVisibleSlots.contains(Slot)) {
          if (RewrittenSpills.insert(Slot).second) {
            StoreInst *Old = getRawArgumentSpill(Load);
            assert(Old && "raw argument spill must have been validated");
            Value *Bits = RawBits(Old->getValueOperand());
            IRBuilder<> StoreBuilder(Old);
            Old->setOperand(0,
                            StoreBuilder.CreateBitCast(Bits, Load->getType()));
          }
        }
        auto *RawLoad = B.CreateLoad(IntTy, Load->getPointerOperand());
        RawLoad->setAlignment(Load->getAlign());
        RawLoad->setVolatile(Load->isVolatile());
        RawLoad->setAtomic(Load->getOrdering(), Load->getSyncScopeID());
        RawLoad->setDebugLoc(Load->getDebugLoc());
        RawLoad->copyMetadata(
            *Load, {LLVMContext::MD_tbaa, LLVMContext::MD_alias_scope,
                    LLVMContext::MD_noalias, LLVMContext::MD_invariant_load,
                    LLVMContext::MD_nontemporal, LLVMContext::MD_access_group});
        Raw = keepIntegerFPBits(B, RawLoad);
      }
    } else if (auto *Freeze = dyn_cast<FreezeInst>(V)) {
      Value *Input = RawBits(Freeze->getOperand(0));
      IRBuilder<> B(Freeze);
      Raw = B.CreateFreeze(Input);
    } else {
      auto *Select = cast<SelectInst>(V);
      Value *True = RawBits(Select->getTrueValue());
      Value *False = RawBits(Select->getFalseValue());
      IRBuilder<> B(Select);
      Raw = B.CreateSelect(Select->getCondition(), True, False);
    }
    RawValues[V] = Raw;
    return Raw;
  };

  std::function<CallInst *(ConstrainedFPIntrinsic *)> EmitStrictLibmCall;
  EmitStrictLibmCall = [&](ConstrainedFPIntrinsic *FP) -> CallInst * {
    auto Libcall = getStrictLibmCall(FP);
    assert(Libcall && "strict libm call must have a supported mapping");
    const M68kTargetLowering *TLI = STI.getTargetLowering();
    RTLIB::LibcallImpl Impl = TLI->getLibcallImpl(*Libcall);
    assert(Impl != RTLIB::Unsupported &&
           "strict libm call must have an available implementation");
    CallingConv::ID LibcallCC =
        TLI->getLibcallLoweringInfo().getLibcallImplCallingConv(Impl);
    assert(LibcallCC == CallingConv::C &&
           "raw strict libm calls require the C calling convention");
    StringRef Name = RTLIB::RuntimeLibcallsInfo::getLibcallImplName(Impl);

    IRBuilder<> B(FP);
    B.SetCurrentDebugLocation(FP->getDebugLoc());
    SmallVector<Type *, 2> ArgTypes;
    SmallVector<Value *, 2> Args;
    for (unsigned I = 0; I != FP->getNonMetadataArgCount(); ++I) {
      Value *Arg = FP->getArgOperand(I);
      Type *ArgTy = Arg->getType();
      ArgTypes.push_back(ArgTy);
      if (ArgTy->isIntegerTy())
        Args.push_back(Arg);
      else
        Args.push_back(B.CreateBitCast(RawBits(Arg), ArgTy));
    }
    FunctionType *FT = FunctionType::get(FP->getType(), ArgTypes, false);
    FunctionCallee Callee = F.getParent()->getOrInsertFunction(Name, FT);
    CallInst *Call = B.CreateCall(Callee, Args, FP->getName());
    Call->setCallingConv(LibcallCC);
    Call->addFnAttr(Attribute::StrictFP);
    Call->addFnAttr(Attribute::NoBuiltin);
    Call->setDebugLoc(FP->getDebugLoc());
    return Call;
  };

  EmitRawOperation = [&](ConstrainedFPIntrinsic *FP) -> Value * {
    if (Value *Existing = RawValues.lookup(FP))
      return Existing;
    IRBuilder<> B(FP);
    Type *I32 = B.getInt32Ty();
    Intrinsic::ID ID = FP->getIntrinsicID();
    if (isStrictIntToRawFloat(FP)) {
      bool Signed = ID == Intrinsic::experimental_constrained_sitofp;
      Value *Input = FP->getArgOperand(0);
      unsigned InputWidth = Input->getType()->getIntegerBitWidth();
      if (InputWidth == 64) {
        Value *High = B.CreateTrunc(B.CreateLShr(Input, 32), I32);
        Value *Low = B.CreateTrunc(Input, I32);
        RoundingMode Mode = *FP->getRoundingMode();
        Value *ModeValue = B.getInt32(
            Mode == RoundingMode::Dynamic ? 5 : static_cast<unsigned>(Mode));
        bool Double = FP->getType()->isDoubleTy();
        const char *Name = Double ? (Signed ? "__m68k_strict_floatdidf_raw"
                                            : "__m68k_strict_floatundidf_raw")
                                  : (Signed ? "__m68k_strict_floatdisf_raw"
                                            : "__m68k_strict_floatundisf_raw");
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            Name, Double ? B.getInt64Ty() : I32, I32, I32, I32);
        RawValues[FP] = B.CreateCall(Callee, {High, Low, ModeValue});
        return RawValues[FP];
      }
      if (InputWidth < 32)
        Input = Signed ? B.CreateSExt(Input, I32) : B.CreateZExt(Input, I32);
      if (FP->getType()->isDoubleTy()) {
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            Signed ? "__m68k_strict_floatsidf_raw"
                   : "__m68k_strict_floatunsidf_raw",
            B.getInt64Ty(), I32);
        RawValues[FP] = B.CreateCall(Callee, {Input});
        return RawValues[FP];
      }
      RoundingMode Mode = *FP->getRoundingMode();
      Value *ModeValue = B.getInt32(
          Mode == RoundingMode::Dynamic ? 5 : static_cast<unsigned>(Mode));
      FunctionCallee Callee = F.getParent()->getOrInsertFunction(
          Signed ? "__m68k_strict_floatsisf_raw"
                 : "__m68k_strict_floatunsisf_raw",
          I32, I32, I32);
      RawValues[FP] = B.CreateCall(Callee, {Input, ModeValue});
      return RawValues[FP];
    }
    Value *Left = RawBits(FP->getArgOperand(0));
    if (getStrictLibmCall(FP)) {
      CallInst *Call = EmitStrictLibmCall(FP);
      RawValues[FP] = RawBits(Call);
      return RawValues[FP];
    }
    if (auto Operation = getStrictIntegralRoundOperation(FP)) {
      unsigned Mode = 0;
      if (auto Rounding = FP->getRoundingMode())
        Mode = *Rounding == RoundingMode::Dynamic
                   ? 5
                   : static_cast<unsigned>(*Rounding);
      if (FP->getType()->isFloatTy()) {
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            "__m68k_strict_roundsf_raw", I32, I32, I32, I32);
        RawValues[FP] = B.CreateCall(
            Callee, {Left, B.getInt32(*Operation), B.getInt32(Mode)});
      } else {
        Value *High = B.CreateTrunc(B.CreateLShr(Left, 32), I32);
        Value *Low = B.CreateTrunc(Left, I32);
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            "__m68k_strict_rounddf_raw", B.getInt64Ty(), I32, I32, I32, I32);
        RawValues[FP] = B.CreateCall(
            Callee, {High, Low, B.getInt32(*Operation), B.getInt32(Mode)});
      }
      return RawValues[FP];
    }
    if (isStrictMinMax(FP)) {
      Value *Right = RawBits(FP->getArgOperand(1));
      bool Propagate = ID == Intrinsic::experimental_constrained_minimum ||
                       ID == Intrinsic::experimental_constrained_maximum;
      bool Maximum = ID == Intrinsic::experimental_constrained_maxnum ||
                     ID == Intrinsic::experimental_constrained_maximum;
      if (FP->getType()->isFloatTy()) {
        if (Propagate) {
          FunctionCallee Callee = F.getParent()->getOrInsertFunction(
              Maximum ? "__m68k_strict_maximumsf_raw"
                      : "__m68k_strict_minimumsf_raw", I32, I32, I32);
          RawValues[FP] = B.CreateCall(Callee, {Left, Right});
        } else {
          FunctionCallee Callee = F.getParent()->getOrInsertFunction(
              "__m68k_strict_minmaxsf_raw", I32, I32, I32, I32);
          RawValues[FP] = B.CreateCall(Callee, {Left, Right, B.getInt32(Maximum)});
        }
      } else {
        auto High = [&](Value *V) {
          return B.CreateTrunc(B.CreateLShr(V, 32), I32);
        };
        if (Propagate) {
          FunctionCallee Callee = F.getParent()->getOrInsertFunction(
              Maximum ? "__m68k_strict_maximumdf_raw"
                      : "__m68k_strict_minimumdf_raw",
              B.getInt64Ty(), I32, I32, I32, I32);
          RawValues[FP] = B.CreateCall(
              Callee, {High(Left), B.CreateTrunc(Left, I32), High(Right),
                       B.CreateTrunc(Right, I32)});
        } else {
          FunctionCallee Callee = F.getParent()->getOrInsertFunction(
              "__m68k_strict_minmaxdf_raw", B.getInt64Ty(), I32, I32, I32,
              I32, I32);
          RawValues[FP] = B.CreateCall(
              Callee, {High(Left), B.CreateTrunc(Left, I32), High(Right),
                       B.CreateTrunc(Right, I32), B.getInt32(Maximum)});
        }
      }
      return RawValues[FP];
    }
    if (ID == Intrinsic::experimental_constrained_fma) {
      Value *Right = RawBits(FP->getArgOperand(1));
      Value *Addend = RawBits(FP->getArgOperand(2));
      RoundingMode Mode = *FP->getRoundingMode();
      Value *ModeValue = B.getInt32(
          Mode == RoundingMode::Dynamic ? 5 : static_cast<unsigned>(Mode));
      if (FP->getType()->isFloatTy()) {
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            "__m68k_strict_fmasf_raw", I32, I32, I32, I32, I32);
        RawValues[FP] =
            B.CreateCall(Callee, {Left, Right, Addend, ModeValue});
      } else {
        auto AppendWords = [&](SmallVectorImpl<Value *> &Args, Value *Bits) {
          Args.push_back(B.CreateTrunc(B.CreateLShr(Bits, 32), I32));
          Args.push_back(B.CreateTrunc(Bits, I32));
        };
        SmallVector<Value *, 7> Args;
        AppendWords(Args, Left);
        AppendWords(Args, Right);
        AppendWords(Args, Addend);
        Args.push_back(ModeValue);
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            "__m68k_strict_fmadf_raw", B.getInt64Ty(), I32, I32, I32, I32,
            I32, I32, I32);
        RawValues[FP] = B.CreateCall(Callee, Args);
      }
      return RawValues[FP];
    }
    if (ID == Intrinsic::experimental_constrained_fpext) {
      FunctionCallee Callee = F.getParent()->getOrInsertFunction(
          "__m68k_strict_extsfdf_raw", B.getInt64Ty(), I32);
      RawValues[FP] = B.CreateCall(Callee, {Left});
      return RawValues[FP];
    }
    if (ID == Intrinsic::experimental_constrained_frem) {
      Value *Right = RawBits(FP->getArgOperand(1));
      if (FP->getType()->isFloatTy()) {
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            "__m68k_strict_remsf_raw", I32, I32, I32);
        RawValues[FP] = B.CreateCall(Callee, {Left, Right});
      } else {
        Value *LeftHigh = B.CreateTrunc(B.CreateLShr(Left, 32), I32);
        Value *LeftLow = B.CreateTrunc(Left, I32);
        Value *RightHigh = B.CreateTrunc(B.CreateLShr(Right, 32), I32);
        Value *RightLow = B.CreateTrunc(Right, I32);
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            "__m68k_strict_remdf_raw", B.getInt64Ty(), I32, I32, I32, I32);
        RawValues[FP] = B.CreateCall(
            Callee, {LeftHigh, LeftLow, RightHigh, RightLow});
      }
      return RawValues[FP];
    }
    RoundingMode Mode = *FP->getRoundingMode();
    Value *ModeValue = B.getInt32(
        Mode == RoundingMode::Dynamic ? 5 : static_cast<unsigned>(Mode));
    bool IsDoubleInput = FP->getArgOperand(0)->getType()->isDoubleTy();
    SmallVector<Value *, 6> Args;
    auto AppendBits = [&](Value *Bits) {
      if (IsDoubleInput) {
        Args.push_back(B.CreateTrunc(B.CreateLShr(Bits, 32), I32));
        Args.push_back(B.CreateTrunc(Bits, I32));
      } else {
        Args.push_back(Bits);
      }
    };
    AppendBits(Left);
    bool Binary = FP->getNonMetadataArgCount() == 2;
    if (Binary)
      AppendBits(RawBits(FP->getArgOperand(1)));
    Args.push_back(ModeValue);
    bool MulDiv = ID == Intrinsic::experimental_constrained_fmul ||
                  ID == Intrinsic::experimental_constrained_fdiv;
    if (Binary)
      Args.push_back(
          B.getInt32(ID == Intrinsic::experimental_constrained_fsub ||
                     ID == Intrinsic::experimental_constrained_fdiv));
    const char *Name = ID == Intrinsic::experimental_constrained_fptrunc
                           ? "__m68k_strict_truncdfsf_raw"
                       : ID == Intrinsic::experimental_constrained_sqrt
                           ? (IsDoubleInput ? "__m68k_strict_sqrtdf_raw"
                                            : "__m68k_strict_sqrtsf_raw")
                       : MulDiv ? (IsDoubleInput ? "__m68k_strict_muldivdf_raw"
                                                 : "__m68k_strict_muldivsf_raw")
                                : (IsDoubleInput ? "__m68k_strict_adddf_raw"
                                                 : "__m68k_strict_addsf_raw");
    SmallVector<Type *, 6> ParamTypes(Args.size(), I32);
    Type *ResultType = FP->getType()->isFloatTy() ? I32 : B.getInt64Ty();
    FunctionType *FT = FunctionType::get(ResultType, ParamTypes, false);
    FunctionCallee Callee = F.getParent()->getOrInsertFunction(Name, FT);
    RawValues[FP] = B.CreateCall(Callee, Args);
    return RawValues[FP];
  };

  for (ConstrainedFPIntrinsic *FP : Work) {
    IRBuilder<> B(FP);
    Type *I32 = B.getInt32Ty();
    if (!OriginalNodes.contains(FP) && getStrictLibmCall(FP)) {
      CallInst *Call = EmitStrictLibmCall(FP);
      FP->replaceAllUsesWith(Call);
      FP->eraseFromParent();
      continue;
    }
    if (OriginalNodes.contains(FP)) {
      if (FP->use_empty() && getStrictLibmCall(FP)) {
        if (!RawValues.count(FP))
          EmitStrictLibmCall(FP);
      } else {
        RawBits(FP);
      }
      continue;
    }
    bool IsSigned =
        FP->getIntrinsicID() == Intrinsic::experimental_constrained_fptosi;
    Value *Replacement;
    if (FP->getIntrinsicID() == Intrinsic::experimental_constrained_frem ||
        getStrictIntegralRoundOperation(FP) || isStrictMinMax(FP)) {
      Value *Bits = EmitRawOperation(FP);
      if (FP->use_empty()) {
        // The helper call carries the strict exception effect. An unused
        // result needs no typed FP return bridge.
        FP->eraseFromParent();
        continue;
      }
      if (FP->getType()->isFloatTy()) {
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            "__m68k_strict_rawsf_to_fp", B.getFloatTy(), I32);
        Replacement = B.CreateCall(Callee, {Bits});
      } else {
        Value *High = B.CreateTrunc(B.CreateLShr(Bits, 32), I32);
        Value *Low = B.CreateTrunc(Bits, I32);
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            "__m68k_strict_rawdf_to_fp", B.getDoubleTy(), I32, I32);
        Replacement = B.CreateCall(Callee, {High, Low});
      }
    } else if (auto *Cmp = dyn_cast<ConstrainedFPCmpIntrinsic>(FP)) {
      Value *Left = RawBits(Cmp->getArgOperand(0));
      Value *Right = RawBits(Cmp->getArgOperand(1));
      Value *Signaling = B.getInt32(Cmp->isSignaling());
      CallInst *Call;
      if (Cmp->getArgOperand(0)->getType()->isFloatTy()) {
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            "__m68k_strict_cmpsf_bits", I32, I32, I32, I32);
        Call = B.CreateCall(Callee, {Left, Right, Signaling});
      } else {
        Value *LH = B.CreateTrunc(B.CreateLShr(Left, 32), I32);
        Value *LL = B.CreateTrunc(Left, I32);
        Value *RH = B.CreateTrunc(B.CreateLShr(Right, 32), I32);
        Value *RL = B.CreateTrunc(Right, I32);
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            "__m68k_strict_cmpdf_bits", I32, I32, I32, I32, I32, I32);
        Call = B.CreateCall(Callee, {LH, LL, RH, RL, Signaling});
      }
      static constexpr unsigned Masks[] = {0, 2, 4, 6, 1, 3, 5, 7,
                                           8, 10, 12, 14, 9, 11, 13, 15};
      Value *Match = B.CreateAnd(Call, B.getInt32(Masks[Cmp->getPredicate()]));
      Replacement = B.CreateICmpNE(Match, B.getInt32(0));
    } else if (FP->getIntrinsicID() ==
               Intrinsic::experimental_constrained_fma) {
      Value *Bits = EmitRawOperation(FP);
      if (FP->use_empty()) {
        // The raw helper carries the strict exception effect without needing
        // an FP0 result when the intrinsic's value is unused.
        FP->eraseFromParent();
        continue;
      }
      if (FP->getType()->isFloatTy()) {
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            "__m68k_strict_rawsf_to_fp", B.getFloatTy(), I32);
        Replacement = B.CreateCall(Callee, {Bits});
      } else {
        Value *High = B.CreateTrunc(B.CreateLShr(Bits, 32), B.getInt32Ty());
        Value *Low = B.CreateTrunc(Bits, B.getInt32Ty());
        FunctionCallee DoubleCallee = F.getParent()->getOrInsertFunction(
            "__m68k_strict_rawdf_to_fp", B.getDoubleTy(), B.getInt32Ty(),
            B.getInt32Ty());
        Replacement = B.CreateCall(DoubleCallee, {High, Low});
      }
    } else if (FP->getIntrinsicID() == Intrinsic::experimental_constrained_fadd ||
               FP->getIntrinsicID() == Intrinsic::experimental_constrained_fsub ||
               FP->getIntrinsicID() == Intrinsic::experimental_constrained_fmul ||
               FP->getIntrinsicID() == Intrinsic::experimental_constrained_fdiv) {
      Value *Left = RawBits(FP->getArgOperand(0));
      Value *Right = RawBits(FP->getArgOperand(1));
      RoundingMode Mode = *FP->getRoundingMode();
      unsigned ModeValue = Mode == RoundingMode::Dynamic
                               ? 5
                               : static_cast<unsigned>(Mode);
      bool MulDiv = FP->getIntrinsicID() == Intrinsic::experimental_constrained_fmul ||
                    FP->getIntrinsicID() == Intrinsic::experimental_constrained_fdiv;
      Value *Operation = B.getInt32(
          FP->getIntrinsicID() == Intrinsic::experimental_constrained_fsub ||
          FP->getIntrinsicID() == Intrinsic::experimental_constrained_fdiv);
      if (FP->getType()->isFloatTy()) {
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            MulDiv ? "__m68k_strict_muldivsf_bits" : "__m68k_strict_addsf_bits",
            B.getFloatTy(), I32, I32, I32, I32);
        Replacement = B.CreateCall(Callee,
                                   {Left, Right, B.getInt32(ModeValue), Operation});
      } else {
        Value *LH = B.CreateTrunc(B.CreateLShr(Left, 32), I32);
        Value *LL = B.CreateTrunc(Left, I32);
        Value *RH = B.CreateTrunc(B.CreateLShr(Right, 32), I32);
        Value *RL = B.CreateTrunc(Right, I32);
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            MulDiv ? "__m68k_strict_muldivdf_bits" : "__m68k_strict_adddf_bits",
            B.getDoubleTy(), I32, I32, I32, I32,
            I32, I32);
        Replacement = B.CreateCall(
            Callee, {LH, LL, RH, RL, B.getInt32(ModeValue), Operation});
      }
    } else if (FP->getIntrinsicID() == Intrinsic::experimental_constrained_sqrt) {
      Value *Bits = RawBits(FP->getArgOperand(0));
      RoundingMode Mode = *FP->getRoundingMode();
      unsigned ModeValue = Mode == RoundingMode::Dynamic
                               ? 5
                               : static_cast<unsigned>(Mode);
      if (FP->getType()->isFloatTy()) {
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            "__m68k_strict_sqrtsf_bits", B.getFloatTy(), I32, I32);
        Replacement = B.CreateCall(Callee, {Bits, B.getInt32(ModeValue)});
      } else {
        Value *High = B.CreateTrunc(B.CreateLShr(Bits, 32), I32);
        Value *Low = B.CreateTrunc(Bits, I32);
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            "__m68k_strict_sqrtdf_bits", B.getDoubleTy(), I32, I32, I32);
        Replacement = B.CreateCall(Callee, {High, Low, B.getInt32(ModeValue)});
      }
    } else if (FP->getIntrinsicID() == Intrinsic::experimental_constrained_fpext) {
      Value *Bits = RawBits(FP->getArgOperand(0));
      FunctionCallee Callee = F.getParent()->getOrInsertFunction(
          "__m68k_strict_extsfdf_bits", B.getDoubleTy(), I32);
      Replacement = B.CreateCall(Callee, {Bits});
    } else if (FP->getIntrinsicID() ==
               Intrinsic::experimental_constrained_fptrunc) {
      Value *Bits = RawBits(FP->getArgOperand(0));
      Value *High = B.CreateTrunc(B.CreateLShr(Bits, 32), I32);
      Value *Low = B.CreateTrunc(Bits, I32);
      RoundingMode Mode = *FP->getRoundingMode();
      unsigned ModeValue = Mode == RoundingMode::Dynamic
                               ? 5
                               : static_cast<unsigned>(Mode);
      FunctionCallee Callee = F.getParent()->getOrInsertFunction(
          "__m68k_strict_truncdfsf_bits", B.getFloatTy(), I32, I32, I32);
      Replacement = B.CreateCall(Callee, {High, Low, B.getInt32(ModeValue)});
    } else if (auto Operation = getStrictIntegerRoundOperation(FP)) {
      Value *Bits = RawBits(FP->getArgOperand(0));
      bool IsDouble = FP->getArgOperand(0)->getType()->isDoubleTy();
      bool Is64 = FP->getType()->isIntegerTy(64);
      unsigned Mode = 0;
      if (auto Rounding = FP->getRoundingMode())
        Mode = *Rounding == RoundingMode::Dynamic
                   ? 5 : static_cast<unsigned>(*Rounding);
      SmallVector<Value *, 5> Args;
      if (IsDouble) {
        Args.push_back(B.CreateTrunc(B.CreateLShr(Bits, 32), I32));
        Args.push_back(B.CreateTrunc(Bits, I32));
      } else {
        Args.push_back(Bits);
      }
      Args.push_back(B.getInt32(Is64 ? 64 : 32));
      Args.push_back(B.getInt32(*Operation));
      Args.push_back(B.getInt32(Mode));
      const char *Name = IsDouble ? (Is64 ? "__m68k_strict_irounddfdi_raw"
                                           : "__m68k_strict_irounddfsi_raw")
                                  : (Is64 ? "__m68k_strict_iroundsfdi_raw"
                                           : "__m68k_strict_iroundsfsi_raw");
      SmallVector<Type *, 5> ParamTypes(Args.size(), I32);
      FunctionType *FT = FunctionType::get(FP->getType(), ParamTypes, false);
      FunctionCallee Callee = F.getParent()->getOrInsertFunction(Name, FT);
      Replacement = B.CreateCall(Callee, Args);
    } else if (FP->getType()->isIntegerTy(64)) {
      Value *Bits = RawBits(FP->getArgOperand(0));
      if (FP->getArgOperand(0)->getType()->isFloatTy()) {
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            IsSigned ? "__m68k_strict_fixsfdi_bits"
                     : "__m68k_strict_fixunssfdi_bits",
            B.getInt64Ty(), I32);
        Replacement = B.CreateCall(Callee, {Bits});
      } else {
        Value *High = B.CreateTrunc(B.CreateLShr(Bits, 32), I32);
        Value *Low = B.CreateTrunc(Bits, I32);
        FunctionCallee Callee = F.getParent()->getOrInsertFunction(
            IsSigned ? "__m68k_strict_fixdfdi_bits"
                     : "__m68k_strict_fixunsdfdi_bits",
            B.getInt64Ty(), I32, I32);
        Replacement = B.CreateCall(Callee, {High, Low});
      }
    } else if (FP->getArgOperand(0)->getType()->isFloatTy()) {
      Value *Bits = RawBits(FP->getArgOperand(0));
      const char *Name = IsSigned ? "__m68k_strict_fixsfsi_bits"
                                  : "__m68k_strict_fixunssfsi_bits";
      FunctionCallee Callee =
          F.getParent()->getOrInsertFunction(Name, I32, I32);
      Replacement = B.CreateCall(Callee, {Bits});
      if (FP->getType()->getIntegerBitWidth() < 32)
        Replacement = B.CreateTrunc(Replacement, FP->getType());
    } else {
      Value *Bits = RawBits(FP->getArgOperand(0));
      Value *High = B.CreateTrunc(B.CreateLShr(Bits, 32), I32);
      Value *Low = B.CreateTrunc(Bits, I32);
      const char *Name = IsSigned ? "__m68k_strict_fixdfsi_bits"
                                  : "__m68k_strict_fixunsdfsi_bits";
      FunctionCallee Callee =
          F.getParent()->getOrInsertFunction(Name, I32, I32, I32);
      Replacement = B.CreateCall(Callee, {High, Low});
      if (FP->getType()->getIntegerBitWidth() < 32)
        Replacement = B.CreateTrunc(Replacement, FP->getType());
    }
    FP->replaceAllUsesWith(Replacement);
    FP->eraseFromParent();
  }
  // Materialize all terminal-copy shadows before filling PHIs. A PHI used
  // only by a bitcast, store, return or C argument need not be an input to any
  // constrained operation in Work; first creating it during copy replacement
  // would otherwise leave its incoming edges unresolved.
  for (Instruction *I : Copies) {
    if (auto *II = dyn_cast<IntrinsicInst>(I);
        II && II->getIntrinsicID() == Intrinsic::is_fpclass) {
      RawBits(II->getArgOperand(0));
    } else if (auto *Call = dyn_cast<CallInst>(I)) {
      for (Use &Arg : Call->args()) {
        Value *Old = Arg.get();
        if (!(Old->getType()->isFloatTy() || Old->getType()->isDoubleTy()))
          continue;
        Value *Bits = RawBits(Old);
        IRBuilder<> B(Call);
        Arg.set(B.CreateBitCast(Bits, Old->getType()));
      }
    } else if (auto *Ret = dyn_cast<ReturnInst>(I)) {
      RawBits(Ret->getReturnValue());
    } else if (auto *Cast = dyn_cast<BitCastInst>(I)) {
      RawBits(Cast->getOperand(0));
    } else {
      RawBits(cast<StoreInst>(I)->getValueOperand());
    }
  }

  // Fill PHIs after operation calls have been materialized. Delaying the
  // incoming edges permits a raw operation to feed its own loop-carried PHI.
  for (size_t I = 0; I < PendingPhis.size(); ++I) {
    PHINode *Old = PendingPhis[I].first;
    PHINode *Raw = PendingPhis[I].second;
    for (unsigned J = 0; J < Old->getNumIncomingValues(); ++J)
      Raw->addIncoming(RawBits(Old->getIncomingValue(J)),
                       Old->getIncomingBlock(J));
  }
  for (Instruction *I : Copies) {
    if (auto *II = dyn_cast<IntrinsicInst>(I);
        II && II->getIntrinsicID() == Intrinsic::is_fpclass) {
      IRBuilder<> B(II);
      B.SetCurrentDebugLocation(II->getDebugLoc());
      Value *Bits = RawBits(II->getArgOperand(0));
      unsigned Mask = cast<ConstantInt>(II->getArgOperand(1))->getZExtValue();
      II->replaceAllUsesWith(emitRawFPClass(B, Bits, Mask));
      II->eraseFromParent();
      continue;
    }
    if (isa<CallInst>(I))
      continue;
    if (auto *Ret = dyn_cast<ReturnInst>(I)) {
      Value *Old = Ret->getReturnValue();
      Value *Bits = RawBits(Old);
      IRBuilder<> B(Ret);
      FunctionCallee Callee;
      CallInst *Result;
      SmallPtrSet<Value *, 8> Seen;
      bool Exact = !isQuietRawResult(Old, Seen);
      if (Old->getType()->isFloatTy()) {
        Callee = F.getParent()->getOrInsertFunction(
            Exact ? "__m68k_strict_rawsf_to_fp_exact"
                  : "__m68k_strict_rawsf_to_fp",
            B.getFloatTy(), B.getInt32Ty());
        Result = B.CreateCall(Callee, {Bits});
      } else {
        Value *High = B.CreateTrunc(B.CreateLShr(Bits, 32), B.getInt32Ty());
        Value *Low = B.CreateTrunc(Bits, B.getInt32Ty());
        Callee = F.getParent()->getOrInsertFunction(
            Exact ? "__m68k_strict_rawdf_to_fp_exact"
                  : "__m68k_strict_rawdf_to_fp",
            B.getDoubleTy(), B.getInt32Ty(), B.getInt32Ty());
        Result = B.CreateCall(Callee, {High, Low});
      }
      Ret->setOperand(0, Result);
      continue;
    }
    if (auto *Cast = dyn_cast<BitCastInst>(I)) {
      Cast->replaceAllUsesWith(RawBits(Cast->getOperand(0)));
      Cast->eraseFromParent();
      continue;
    }
    auto *Store = cast<StoreInst>(I);
    Value *Bits = RawBits(Store->getValueOperand());
    IRBuilder<> B(Store);
    if (Store->isVolatile() &&
        (Store->getValueOperand()->getType()->isFloatTy() ||
         Store->getValueOperand()->getType()->isDoubleTy())) {
      // Preserve the original volatile FP store in IR. SelectionDAG's
      // bitcast-store fold can choose the integer move while keeping its MMO.
      if (auto *Load = dyn_cast<LoadInst>(Store->getValueOperand()))
        if (Load->isVolatile())
          Bits = keepIntegerFPBits(B, Bits);
      Store->setOperand(
          0, B.CreateBitCast(Bits, Store->getValueOperand()->getType()));
    } else {
      StoreInst *RawStore = B.CreateAlignedStore(
          Bits, Store->getPointerOperand(), Store->getAlign());
      RawStore->setVolatile(Store->isVolatile());
      RawStore->setAtomic(Store->getOrdering(), Store->getSyncScopeID());
      RawStore->setDebugLoc(Store->getDebugLoc());
      RawStore->copyMetadata(
          *Store, {LLVMContext::MD_tbaa, LLVMContext::MD_alias_scope,
                   LLVMContext::MD_noalias, LLVMContext::MD_nontemporal,
                   LLVMContext::MD_access_group});
      Store->eraseFromParent();
    }
  }
  // Every remaining use of a rewritten node is internal to the graph. Drop
  // all edges first so loop cycles can be erased; FP-typed volatile loads are
  // deliberately excluded from OriginalNodes and remain as observable IR.
  for (Instruction *I : OriginalNodes) {
    assert(llvm::all_of(I->users(),
                        [&](User *U) {
                          return OriginalNodes.contains(
                              dyn_cast<Instruction>(U));
                        }) &&
           "raw FP graph has an unexpected external use");
    I->dropAllReferences();
  }
  for (Instruction *I : OriginalNodes)
    I->eraseFromParent();
  if (!Work.empty())
    F.addFnAttr("m68k-raw-fp-bits");
  return !Work.empty();
}

// Clang's unoptimized local variables often contain loop-carried FP state.
// Promote nonescaping scalar FP allocas with multiple stores or a single
// qualified result or raw sign/select/PHI graph. Validate the resulting SSA
// uses before lowering any strict operation.
static bool promoteStrictFPLocals(Function &F, const M68kSubtarget &STI) {
  if (F.isDeclaration() || !STI.usesHardFloatABI())
    return false;
  bool HasStrict = false;
  for (BasicBlock &BB : F)
    for (Instruction &I : BB)
      if (auto *FP = dyn_cast<ConstrainedFPIntrinsic>(&I))
        HasStrict |= isStrictRawOperation(FP);
  if (!HasStrict)
    return false;
  SmallVector<AllocaInst *, 4> Slots;
  for (Instruction &I : F.getEntryBlock()) {
    auto *Slot = dyn_cast<AllocaInst>(&I);
    if (!Slot ||
        !(Slot->getAllocatedType()->isFloatTy() ||
          Slot->getAllocatedType()->isDoubleTy()) ||
        !isAllocaPromotable(Slot))
      continue;
    unsigned Stores = 0;
    bool HasRawResult = false;
    for (User *U : Slot->users()) {
      if (auto *Store = dyn_cast<StoreInst>(U)) {
        ++Stores;
        Value *Stored = Store->getValueOperand();
        HasRawResult |=
            isRawCallResult(Stored) || isa<ConstrainedFPIntrinsic>(Stored);
        if (isa<PHINode, SelectInst>(Stored) || isRawSignOperation(Stored)) {
          SmallPtrSet<Value *, 16> Seen;
          HasRawResult |= collectRawFPGraph(Stored, Seen, STI.atLeastM68040());
        }
      }
    }
    if (Stores > 1 || (Stores == 1 && HasRawResult))
      Slots.push_back(Slot);
  }
  if (Slots.empty())
    return false;
  DominatorTree DT(F);
  SmallVector<Instruction *, 4> Instructions(Slots.begin(), Slots.end());
  PromoteMemToReg(Instructions, DT);
  return true;
}

// Extract the exponent from raw IEEE bits. Keeping this in integer IR matters
// for NaNs and denormals: the fallback helper must inspect the original stack
// bits before an FPU load can raise or trap.
static Value *getIEEEExponent(IRBuilder<> &B, Value *Bits, bool IsDouble) {
  if (!IsDouble) {
    Value *Shifted = B.CreateLShr(Bits, B.getInt32(23));
    return B.CreateAnd(Shifted, B.getInt32(0xff), "m68k.fp.exponent");
  }

  Value *Shifted = B.CreateLShr(Bits, B.getInt64(52));
  Value *Exponent = B.CreateAnd(Shifted, B.getInt64(0x7ff));
  return B.CreateTrunc(Exponent, B.getInt32Ty(), "m68k.fp.exponent");
}

static StringRef getMulDivHelper(unsigned Opcode, Type *Ty) {
  const bool IsDouble = Ty->isDoubleTy();
  if (Opcode == Instruction::FMul)
    return IsDouble ? "__muldf3" : "__mulsf3";
  assert(Opcode == Instruction::FDiv && "expected floating multiply/divide");
  return IsDouble ? "__divdf3" : "__divsf3";
}

static Value *getNormalMulDivGate(IRBuilder<> &B, BinaryOperator &Op,
                                  Value *BitsA, Value *BitsB) {
  const bool IsDouble = Op.getType()->isDoubleTy();
  const unsigned MinNormalExponent = 1;
  const unsigned MaxNormalExponent = IsDouble ? 2046 : 254;
  Value *ExponentA = getIEEEExponent(B, BitsA, IsDouble);
  Value *ExponentB = getIEEEExponent(B, BitsB, IsDouble);

  Value *NormalA =
      B.CreateAnd(B.CreateICmpUGE(ExponentA, B.getInt32(MinNormalExponent)),
                  B.CreateICmpULE(ExponentA, B.getInt32(MaxNormalExponent)));
  Value *NormalB =
      B.CreateAnd(B.CreateICmpUGE(ExponentB, B.getInt32(MinNormalExponent)),
                  B.CreateICmpULE(ExponentB, B.getInt32(MaxNormalExponent)));

  Value *InRange;
  if (Op.getOpcode() == Instruction::FMul) {
    // For significands in [1, 2), the exact product is in
    // [2^(ea+eb), 2^(ea+eb+2)). Requiring emin <= ea+eb <= emax-2
    // keeps the rounded result normal and finite. In biased fields this is
    // b+1 <= Ea+Eb <= 3b-2.
    const unsigned MinSum = IsDouble ? 1024 : 128;
    const unsigned MaxSum = IsDouble ? 3067 : 379;
    Value *ExponentSum = B.CreateAdd(ExponentA, ExponentB);
    InRange = B.CreateAnd(B.CreateICmpUGE(ExponentSum, B.getInt32(MinSum)),
                          B.CreateICmpULE(ExponentSum, B.getInt32(MaxSum)));
  } else {
    // The significand ratio is in (1/2, 2), so emin+1 <= ea-eb <= emax-1
    // keeps the rounded quotient normal and finite. Bias cancels from the
    // exponent-field difference.
    const int MinDifference = IsDouble ? -1021 : -125;
    const int MaxDifference = IsDouble ? 1022 : 126;
    Value *ExponentDifference = B.CreateSub(ExponentA, ExponentB);
    InRange = B.CreateAnd(
        B.CreateICmpSGE(ExponentDifference, B.getInt32(MinDifference)),
        B.CreateICmpSLE(ExponentDifference, B.getInt32(MaxDifference)));
  }
  return B.CreateAnd(B.CreateAnd(NormalA, NormalB), InRange,
                     "m68k.muldiv.normal");
}

// Ordinary Linux hard-float multiply/divide can use the 040/060's explicit
// single/double precision operations only when both inputs and every possible
// rounded result are normal. Other domains keep the existing compiler-rt call
// intact: they include zeros, denormals, infinities, NaNs, overflow, and
// underflow, for which the kernel's 040 unsupported-data handler may be
// required.
static bool prepareOrdinaryMulDiv(Function &F, const M68kSubtarget &STI) {
  if (!STI.usesHardFloatABI() || !STI.atLeastM68040() ||
      F.hasFnAttribute(Attribute::StrictFP) ||
      F.hasFnAttribute(Attribute::OptimizeNone) || F.hasOptSize() ||
      F.hasFnAttribute("m68k-raw-fp-bits"))
    return false;

  SmallVector<BinaryOperator *, 8> Operations;
  for (BasicBlock &BB : F)
    for (Instruction &I : BB) {
      auto *Op = dyn_cast<BinaryOperator>(&I);
      if (!Op ||
          (Op->getOpcode() != Instruction::FMul &&
           Op->getOpcode() != Instruction::FDiv) ||
          !(Op->getType()->isFloatTy() || Op->getType()->isDoubleTy()))
        continue;
      Operations.push_back(Op);
    }
  if (Operations.empty())
    return false;

  // Restrict this first slice to raw-bit inputs that can be read without an
  // FPU operation: function arguments, simple loads, and constants. In
  // particular, do not read an intermediate FPU result back through a typed
  // store just to classify its exponent.
  auto IsRawInput = [](Value *Input) {
    if (isa<Argument>(Input) || isa<ConstantFP>(Input))
      return true;
    auto *Load = dyn_cast<LoadInst>(Input);
    return Load && !Load->isAtomic();
  };
  SmallPtrSet<BinaryOperator *, 8> DirectOperations;
  for (BinaryOperator *Op : Operations)
    if (llvm::all_of(Op->operands(), [&](const Use &Operand) {
          return IsRawInput(Operand.get());
        }))
      DirectOperations.insert(Op);

  SmallPtrSet<Value *, 16> DirectInputs;
  for (BinaryOperator *Op : DirectOperations)
    for (Value *Operand : Op->operands())
      if (!isa<ConstantFP>(Operand))
        DirectInputs.insert(Operand);

  // Remove operations until every source is used only by the operations that
  // remain eligible. This closure prevents a source shared with an ineligible
  // operation from being loaded into an FPU register before another gate.
  SmallPtrSet<BinaryOperator *, 8> EligibleSet;
  for (BinaryOperator *Op : DirectOperations)
    EligibleSet.insert(Op);
  SmallPtrSet<Value *, 16> RawSources;
  bool Pruned;
  do {
    RawSources.clear();
    for (Value *Input : DirectInputs)
      if (!Input->use_empty() &&
          llvm::all_of(Input->users(), [&](User *U) {
            return EligibleSet.contains(dyn_cast<BinaryOperator>(U));
          }))
        RawSources.insert(Input);

    Pruned = false;
    for (BinaryOperator *Op : Operations) {
      if (!EligibleSet.contains(Op))
        continue;
      bool HasUnrawInput = llvm::any_of(Op->operands(), [&](const Use &Operand) {
        return !isa<ConstantFP>(Operand.get()) &&
               !RawSources.contains(Operand.get());
      });
      if (HasUnrawInput) {
        EligibleSet.erase(Op);
        Pruned = true;
      }
    }
  } while (Pruned);

  SmallVector<BinaryOperator *, 8> EligibleOperations;
  for (BinaryOperator *Op : Operations)
    if (EligibleSet.contains(Op))
      EligibleOperations.push_back(Op);
  if (EligibleOperations.empty())
    return false;

  DenseMap<Value *, Value *> RawInputBits;
  IRBuilder<> EntryBuilder(&*F.getEntryBlock().getFirstInsertionPt());
  auto GetRawBits = [&](Value *Input) -> Value * {
    if (Value *Existing = RawInputBits.lookup(Input))
      return Existing;
    Type *IntTy = Input->getType()->isFloatTy() ? EntryBuilder.getInt32Ty()
                                                : EntryBuilder.getInt64Ty();
    Value *Bits;
    if (auto *Constant = dyn_cast<ConstantFP>(Input)) {
      Bits = ConstantExpr::getBitCast(Constant, IntTy);
    } else if (auto *Arg = dyn_cast<Argument>(Input)) {
      Bits = keepIntegerFPBits(
          EntryBuilder,
          EntryBuilder.CreateBitCast(Arg, IntTy,
                                     Arg->getName() + ".m68k.raw-bits"));
    } else {
      auto *Load = cast<LoadInst>(Input);
      if (Load->isVolatile()) {
        IRBuilder<> B(Load->getNextNode());
        B.SetCurrentDebugLocation(Load->getDebugLoc());
        Bits = keepIntegerFPBits(
            B, B.CreateBitCast(Load, IntTy, "m68k.fp.load-bits"));
      } else {
        IRBuilder<> B(Load);
        B.SetCurrentDebugLocation(Load->getDebugLoc());
        auto *RawLoad =
            B.CreateAlignedLoad(IntTy, Load->getPointerOperand(),
                                Load->getAlign(), "m68k.fp.raw-load");
        RawLoad->copyMetadata(
            *Load, {LLVMContext::MD_tbaa, LLVMContext::MD_alias_scope,
                    LLVMContext::MD_noalias, LLVMContext::MD_invariant_load,
                    LLVMContext::MD_nontemporal, LLVMContext::MD_access_group});
        Bits = keepIntegerFPBits(B, RawLoad);
      }
    }
    RawInputBits[Input] = Bits;
    return Bits;
  };

  DenseMap<BinaryOperator *, std::pair<Value *, Value *>> RawOperationInputs;
  for (BinaryOperator *Op : EligibleOperations)
    RawOperationInputs[Op] = {GetRawBits(Op->getOperand(0)),
                              GetRawBits(Op->getOperand(1))};

  for (BinaryOperator *Op : Operations) {
    auto RawOperands = RawOperationInputs.find(Op);
    if (RawOperands == RawOperationInputs.end())
      continue;
    BasicBlock *Origin = Op->getParent();
    BasicBlock *Continue =
        Origin->splitBasicBlock(Op->getIterator(), "m68k.muldiv.cont");
    Instruction *OldBranch = Origin->getTerminator();
    IRBuilder<> GateBuilder(OldBranch);
    GateBuilder.SetCurrentDebugLocation(Op->getDebugLoc());
    Value *Safe =
        getNormalMulDivGate(GateBuilder, *Op, RawOperands->second.first,
                            RawOperands->second.second);

    BasicBlock *Fast =
        BasicBlock::Create(F.getContext(), "m68k.muldiv.fast", &F, Continue);
    BasicBlock *Slow = BasicBlock::Create(F.getContext(),
                                          "m68k.muldiv.fallback", &F, Continue);
    GateBuilder.CreateCondBr(Safe, Fast, Slow);
    OldBranch->eraseFromParent();

    Type *Ty = Op->getType();
    const bool IsDouble = Ty->isDoubleTy();
    const char *Asm = Op->getOpcode() == Instruction::FMul
                          ? (IsDouble ? "fdmul.x $2, $0" : "fsmul.x $2, $0")
                          : (IsDouble ? "fddiv.x $2, $0" : "fsdiv.x $2, $0");
    FunctionType *FastType = FunctionType::get(Ty, {Ty, Ty}, false);
    InlineAsm *FastOperation =
        InlineAsm::get(FastType, Asm, "=f,0,f", /*hasSideEffects=*/true);

    IRBuilder<> FastBuilder(Fast);
    FastBuilder.SetCurrentDebugLocation(Op->getDebugLoc());
    Value *FastA = FastBuilder.CreateBitCast(RawOperands->second.first, Ty,
                                             "m68k.muldiv.fast.a");
    Value *FastB = FastBuilder.CreateBitCast(RawOperands->second.second, Ty,
                                             "m68k.muldiv.fast.b");
    Value *FastResult = FastBuilder.CreateCall(FastOperation, {FastA, FastB},
                                               "m68k.muldiv.fast.result");
    FastBuilder.CreateBr(Continue);

    FunctionCallee Helper = F.getParent()->getOrInsertFunction(
        getMulDivHelper(Op->getOpcode(), Ty), FastType);
    IRBuilder<> SlowBuilder(Slow);
    SlowBuilder.SetCurrentDebugLocation(Op->getDebugLoc());
    Value *SlowA = SlowBuilder.CreateBitCast(RawOperands->second.first, Ty,
                                             "m68k.muldiv.fallback.a");
    Value *SlowB = SlowBuilder.CreateBitCast(RawOperands->second.second, Ty,
                                             "m68k.muldiv.fallback.b");
    Value *FallbackResult = SlowBuilder.CreateCall(
        Helper, {SlowA, SlowB}, "m68k.muldiv.fallback.result");
    SlowBuilder.CreateBr(Continue);

    PHINode *Result = PHINode::Create(Ty, 2, Op->getName() + ".m68k.result",
                                      Continue->begin());
    Result->setDebugLoc(Op->getDebugLoc());
    Result->addIncoming(FastResult, Fast);
    Result->addIncoming(FallbackResult, Slow);
    Op->replaceAllUsesWith(Result);
    Op->eraseFromParent();
  }
  return true;
}

// The hard-float raw helpers implement the same operation and rounding mode
// while preserving its exception behavior. That is permitted for
// fpexcept.ignore and is a conservative lowering of fpexcept.maytrap: the
// helper cannot raise exceptions beyond those produced by the original
// operation. Normalize both behaviors here and reuse strict raw lowering.
// Unsupported operations and shapes remain constrained and are diagnosed
// after preparation.
static bool prepareFPExceptionBehavior(Function &F, const M68kSubtarget &STI) {
  if (F.isDeclaration() || !STI.usesHardFloatABI())
    return false;

  LLVMContext &Context = F.getContext();
  MetadataAsValue *Strict = MetadataAsValue::get(
      Context, MDString::get(Context, "fpexcept.strict"));
  bool Changed = false;
  for (BasicBlock &BB : F)
    for (Instruction &I : BB)
      if (auto *FP = dyn_cast<ConstrainedFPIntrinsic>(&I);
          FP && (FP->getExceptionBehavior() == fp::ExceptionBehavior::ebIgnore ||
                 FP->getExceptionBehavior() ==
                     fp::ExceptionBehavior::ebMayTrap)) {
        FP->setArgOperand(FP->arg_size() - 1, Strict);
        Changed = true;
      }
  return Changed;
}

static bool prepareM68kFPFunction(Function &F, const M68kSubtarget &STI) {
  bool Changed = prepareFPExceptionBehavior(F, STI);
  // Clang's LLVM-IR input path can supply subtarget defaults only through the
  // live target machine. Persist them before native-FPU preparation: its IR
  // (including explicit FP register constraints) may next be lowered by LTO
  // with a different target machine. Ordinary FP producers need the same ABI
  // even when they have no operations for this pass to rewrite. Fill the two
  // defaults independently; explicit per-function settings remain
  // authoritative.
  if (!F.isDeclaration() && STI.usesNativeFPU()) {
    if (!F.hasFnAttribute("target-cpu")) {
      F.addFnAttr("target-cpu", STI.getCPU());
      Changed = true;
    }
    if (!F.hasFnAttribute("target-features")) {
      F.addFnAttr("target-features", STI.getFeatureString());
      Changed = true;
    }
  }
  Changed |= processFunction(F, STI);
  Changed |= prepareStrictFmulAdd(F, STI);
  Changed |= promoteStrictFPLocals(F, STI);
  Changed |= prepareStrictRawOperations(F, STI);
  Changed |= prepareIntToFP(F, STI);
  Changed |= prepareOrdinaryMulDiv(F, STI);
  if (STI.usesHardFloatABI())
    for (BasicBlock &BB : F)
      for (Instruction &I : BB)
        if (auto *FP = dyn_cast<ConstrainedFPIntrinsic>(&I))
          reportFatalUsageError(Twine("M68k hard-float cannot safely lower "
                                      "constrained operation ") +
                                FP->getCalledFunction()->getName() +
                                " in function " + F.getName());
  return Changed;
}

class M68kNativeFPUAsmEffectsPass
    : public RequiredPassInfoMixin<M68kNativeFPUAsmEffectsPass> {
  M68kTargetMachine &TM;

public:
  explicit M68kNativeFPUAsmEffectsPass(M68kTargetMachine &TM) : TM(TM) {}

  PreservedAnalyses run(Function &F, FunctionAnalysisManager &) {
    if (!prepareM68kFPFunction(F, *TM.getSubtargetImpl(F)))
      return PreservedAnalyses::all();
    return PreservedAnalyses::none();
  }
};

class M68kNativeFPUAsmEffectsLegacyPass final : public FunctionPass {
  M68kTargetMachine &TM;

public:
  static char ID;

  explicit M68kNativeFPUAsmEffectsLegacyPass(M68kTargetMachine &TM)
      : FunctionPass(ID), TM(TM) {}

  StringRef getPassName() const override {
    return "M68k native FPU inline assembly effect ordering";
  }

  bool runOnFunction(Function &F) override {
    const M68kSubtarget &STI = *TM.getSubtargetImpl(F);
    bool Changed = prepareM68kFPFunction(F, STI);
    return Changed;
  }
};

char M68kNativeFPUAsmEffectsLegacyPass::ID = 0;

} // namespace

FunctionPass *llvm::createM68kNativeFPUAsmEffectsPass(M68kTargetMachine &TM) {
  return new M68kNativeFPUAsmEffectsLegacyPass(TM);
}

void llvm::registerM68kNativeFPUAsmEffectsPass(PassBuilder &PB,
                                               M68kTargetMachine &TM) {
  auto AddPreparation = [&TM](ModulePassManager &MPM, OptimizationLevel) {
    FunctionPassManager FPM;
    FPM.addPass(M68kNativeFPUAsmEffectsPass(TM));
    MPM.addPass(createModuleToFunctionPassAdaptor(std::move(FPM)));
  };
  PB.registerPipelineStartEPCallback(AddPreparation);
  PB.registerFullLinkTimeOptimizationEarlyEPCallback(AddPreparation);
  PB.registerThinLinkTimeOptimizationEarlyEPCallback(AddPreparation);
}

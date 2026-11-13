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
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/IR/BasicBlock.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/InlineAsm.h"
#include "llvm/IR/IRBuilder.h"
#include "llvm/IR/IntrinsicInst.h"
#include "llvm/IR/PassManager.h"
#include "llvm/Pass.h"
#include "llvm/Passes/PassBuilder.h"
#include "llvm/PassRegistry.h"
#include "llvm/Support/raw_ostream.h"
#include <optional>
#include <utility>

using namespace llvm;

#define DEBUG_TYPE "m68k-native-fpu-asm-effects"

namespace {

struct FPSRFPCRAccess {
  bool FPSR = false;
  bool FPCR = false;
};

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

static bool isStrictFPToInt(const ConstrainedFPIntrinsic *FP) {
  return FP &&
         (FP->getIntrinsicID() == Intrinsic::experimental_constrained_fptosi ||
          FP->getIntrinsicID() == Intrinsic::experimental_constrained_fptoui) &&
         FP->getType()->isIntegerTy(32) &&
         (FP->getArgOperand(0)->getType()->isDoubleTy() ||
          FP->getArgOperand(0)->getType()->isFloatTy()) &&
         FP->getExceptionBehavior() == fp::ExceptionBehavior::ebStrict;
}

// Keep the original bits of a stack argument, ordinary load or select of two
// single-use arguments consumed only by supported strict conversions.
// until the strict conversion. Loading an sNaN into an FPU register can raise
// and quiet it before the conversion itself. More general SSA shapes require
// a complete raw-bit dataflow and are deliberately left to existing lowering.
static bool prepareStrictFPToInt(Function &F, const M68kSubtarget &STI) {
  if (!STI.usesHardFloatABI())
    return false;
  SmallVector<ConstrainedFPIntrinsic *, 4> Work;
  for (BasicBlock &BB : F)
    for (Instruction &I : BB) {
      auto *FP = dyn_cast<ConstrainedFPIntrinsic>(&I);
      if (!isStrictFPToInt(FP))
        continue;
      Value *Input = FP->getArgOperand(0);
      auto *Load = dyn_cast<LoadInst>(Input);
      auto *Select = dyn_cast<SelectInst>(Input);
      auto *Phi = dyn_cast<PHINode>(Input);
      bool RawSelect = Select && isa<Argument>(Select->getTrueValue()) &&
                       isa<Argument>(Select->getFalseValue()) &&
                       Select->getTrueValue()->hasOneUse() &&
                       Select->getFalseValue()->hasOneUse();
      bool RawPhi = Phi && llvm::all_of(Phi->incoming_values(), [](Value *V) {
                      return isa<Argument>(V) && V->hasOneUse();
                    });
      if (!isa<Argument>(Input) &&
          (!Load || Load->isVolatile() || Load->isAtomic()) && !RawSelect &&
          !RawPhi)
        continue;
      if (!llvm::all_of(Input->users(), [](const User *U) {
            return isStrictFPToInt(dyn_cast<ConstrainedFPIntrinsic>(U));
          }))
        continue;
      Work.push_back(FP);
    }

  for (ConstrainedFPIntrinsic *FP : Work) {
    IRBuilder<> B(FP);
    Type *I32 = B.getInt32Ty();
    bool IsSigned =
        FP->getIntrinsicID() == Intrinsic::experimental_constrained_fptosi;
    auto RawBits = [&](Type *IntTy) -> Value * {
      Value *Input = FP->getArgOperand(0);
      if (auto *Select = dyn_cast<SelectInst>(Input)) {
        Value *True = B.CreateBitCast(Select->getTrueValue(), IntTy);
        Value *False = B.CreateBitCast(Select->getFalseValue(), IntTy);
        return B.CreateSelect(Select->getCondition(), True, False);
      }
      if (auto *Phi = dyn_cast<PHINode>(Input)) {
        PHINode *Raw = PHINode::Create(IntTy, Phi->getNumIncomingValues(), "",
                                       Phi->getIterator());
        IRBuilder<> EntryBuilder(&*F.getEntryBlock().getFirstInsertionPt());
        for (unsigned I = 0; I < Phi->getNumIncomingValues(); ++I) {
          BasicBlock *Pred = Phi->getIncomingBlock(I);
          Value *Bits =
              EntryBuilder.CreateBitCast(Phi->getIncomingValue(I), IntTy);
          Raw->addIncoming(Bits, Pred);
        }
        return Raw;
      }
      return B.CreateBitCast(Input, IntTy);
    };
    CallInst *Call;
    if (FP->getArgOperand(0)->getType()->isFloatTy()) {
      Value *Bits = RawBits(I32);
      const char *Name = IsSigned ? "__m68k_strict_fixsfsi_bits"
                                  : "__m68k_strict_fixunssfsi_bits";
      FunctionCallee Callee =
          F.getParent()->getOrInsertFunction(Name, I32, I32);
      Call = B.CreateCall(Callee, {Bits});
    } else {
      Value *Bits = RawBits(B.getInt64Ty());
      Value *High = B.CreateTrunc(B.CreateLShr(Bits, 32), I32);
      Value *Low = B.CreateTrunc(Bits, I32);
      const char *Name = IsSigned ? "__m68k_strict_fixdfsi_bits"
                                  : "__m68k_strict_fixunsdfsi_bits";
      FunctionCallee Callee =
          F.getParent()->getOrInsertFunction(Name, I32, I32, I32);
      Call = B.CreateCall(Callee, {High, Low});
    }
    FP->replaceAllUsesWith(Call);
    FP->eraseFromParent();
  }
  return !Work.empty();
}

class M68kNativeFPUAsmEffectsPass
    : public RequiredPassInfoMixin<M68kNativeFPUAsmEffectsPass> {
  M68kTargetMachine &TM;

public:
  explicit M68kNativeFPUAsmEffectsPass(M68kTargetMachine &TM) : TM(TM) {}

  PreservedAnalyses run(Function &F, FunctionAnalysisManager &) {
    if (!processFunction(F, *TM.getSubtargetImpl(F)))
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
    bool Changed = processFunction(F, STI);
    return prepareStrictFPToInt(F, STI) || Changed;
  }
};

char M68kNativeFPUAsmEffectsLegacyPass::ID = 0;

} // namespace

FunctionPass *llvm::createM68kNativeFPUAsmEffectsPass(M68kTargetMachine &TM) {
  return new M68kNativeFPUAsmEffectsLegacyPass(TM);
}

void llvm::registerM68kNativeFPUAsmEffectsPass(PassBuilder &PB,
                                               M68kTargetMachine &TM) {
  PB.registerPipelineStartEPCallback(
      [&TM](ModulePassManager &MPM, OptimizationLevel) {
        FunctionPassManager FPM;
        FPM.addPass(M68kNativeFPUAsmEffectsPass(TM));
        MPM.addPass(createModuleToFunctionPassAdaptor(std::move(FPM)));
      });
}

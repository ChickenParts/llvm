//===-- M68kClassicPascalResults.cpp - Classic Pascal results ------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// This file layers caller-owned classic Macintosh Pascal scalar and aggregate
/// result slots over the generic M68k SelectionDAG call and return lowering.
///
//===----------------------------------------------------------------------===//

#include "M68kISelLowering.h"
#include "M68kCallingConv.h"
#include "M68kInstrInfo.h"
#include "M68kMachineFunction.h"
#include "M68kSubtarget.h"
#include "M68kTargetMachine.h"

#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/MachineRegisterInfo.h"
#include "llvm/CodeGen/SelectionDAG.h"
#include "llvm/IR/DataLayout.h"
#include "llvm/IR/DerivedTypes.h"
#include "llvm/IR/GlobalValue.h"
#include "llvm/IR/Module.h"
#include "llvm/Support/ErrorHandling.h"

#include <cstdint>
#include <optional>

using namespace llvm;

#include "M68kGenCallingConv.inc"

namespace {

bool isClassicPascalCC(CallingConv::ID CC, const M68kSubtarget &Subtarget) {
  return CC == CallingConv::M68k_RTD && Subtarget.isClassicMacOS();
}

/// Return the caller-owned scalar result slot size, zero for void, or ~0U
/// when the scalar ABI cannot represent the source result type.
unsigned getClassicPascalScalarResultSlotSize(const Type *RetTy) {
  if (!RetTy || RetTy->isVoidTy())
    return 0;
  if (RetTy->isPointerTy() || RetTy->isIntegerTy(32))
    return 4;
  if (RetTy->isIntegerTy(8) || RetTy->isIntegerTy(16))
    return 2;
  return ~0U;
}

[[noreturn]] void diagnoseUnsupportedClassicPascalScalarResult() {
  report_fatal_error(
      "classic Macintosh Pascal results currently support only one integer "
      "or pointer value of 8, 16, or 32 bits");
}

[[noreturn]] void diagnoseUnsupportedClassicPascalAggregateResult() {
  report_fatal_error(
      "classic Macintosh Pascal aggregate results require one fixed-size, "
      "nonempty sret value");
}

struct ClassicPascalAggregateResult {
  Type *Ty = nullptr;
  uint64_t ValueBytes = 0;
  unsigned SlotBytes = 0;

  bool isInline() const { return ValueBytes <= 4; }
};

ClassicPascalAggregateResult
getClassicPascalAggregateResult(Type *Ty, const DataLayout &DL) {
  if (!Ty || !Ty->isAggregateType() || !Ty->isSized())
    diagnoseUnsupportedClassicPascalAggregateResult();

  TypeSize Size = DL.getTypeAllocSize(Ty);
  if (Size.isScalable())
    diagnoseUnsupportedClassicPascalAggregateResult();

  uint64_t ValueBytes = Size.getFixedValue();
  if (ValueBytes == 0)
    diagnoseUnsupportedClassicPascalAggregateResult();

  // Inside Macintosh specifies the value itself for results of four bytes or
  // less and a pointer to caller storage for larger results. Stack items remain
  // word-aligned, so one- and three-byte inline aggregates reserve two and four
  // bytes respectively while retaining their bytes at the beginning of the
  // item.
  unsigned SlotBytes =
      ValueBytes <= 4 ? unsigned((ValueBytes + 1) & ~uint64_t(1)) : 4;
  return {Ty, ValueBytes, SlotBytes};
}

Type *getClassicPascalCallSRetType(
    TargetLowering::CallLoweringInfo &CLI) {
  if (CLI.Outs.empty() || !CLI.Outs.front().Flags.isSRet() ||
      CLI.getArgs().empty())
    return nullptr;

  Type *Ty = CLI.getArgs().front().IndirectType;
  if (!Ty && CLI.CB)
    Ty = CLI.CB->getParamStructRetType(0);
  return Ty;
}

void rejectAdditionalSRetArguments(
    const SmallVectorImpl<ISD::OutputArg> &Outs) {
  for (unsigned I = 1, E = Outs.size(); I != E; ++I)
    if (Outs[I].Flags.isSRet())
      diagnoseUnsupportedClassicPascalAggregateResult();
}

void rejectAdditionalSRetArguments(
    const SmallVectorImpl<ISD::InputArg> &Ins) {
  for (unsigned I = 1, E = Ins.size(); I != E; ++I)
    if (Ins[I].Flags.isSRet())
      diagnoseUnsupportedClassicPascalAggregateResult();
}

} // end anonymous namespace

SDValue M68kTargetLowering::LowerCall(
    TargetLowering::CallLoweringInfo &CLI,
    SmallVectorImpl<SDValue> &InVals) const {
  const bool IsClassicPascal =
      isClassicPascalCC(CLI.CallConv, Subtarget);
  if (!IsClassicPascal)
    return LowerCallBase(CLI, InVals);

  SelectionDAG &DAG = CLI.DAG;
  const SDLoc &DL = CLI.DL;
  SmallVectorImpl<ISD::OutputArg> &Outs = CLI.Outs;
  SmallVectorImpl<SDValue> &OutVals = CLI.OutVals;

  const bool HasSRet = !Outs.empty() && Outs.front().Flags.isSRet();
  const unsigned ScalarResultBytes =
      HasSRet ? 0 : getClassicPascalScalarResultSlotSize(CLI.RetTy);
  ClassicPascalAggregateResult AggregateResult;
  if (HasSRet) {
    rejectAdditionalSRetArguments(Outs);
    if (!CLI.RetTy || !CLI.RetTy->isVoidTy() || !CLI.Ins.empty() ||
        Outs.size() != OutVals.size())
      diagnoseUnsupportedClassicPascalAggregateResult();
    AggregateResult = getClassicPascalAggregateResult(
        getClassicPascalCallSRetType(CLI), DAG.getDataLayout());
  }

  const unsigned ResultBytes =
      HasSRet ? AggregateResult.SlotBytes : ScalarResultBytes;

  // Preserve the established path exactly for classic Pascal procedures that
  // do not return a value.
  if (ResultBytes == 0)
    return LowerCallBase(CLI, InVals);

  if (!HasSRet &&
      (ResultBytes == ~0U || CLI.Ins.size() != 1))
    diagnoseUnsupportedClassicPascalScalarResult();
  if (CLI.IsVarArg)
    report_fatal_error(
        "classic Macintosh Pascal variadic functions are not supported");
  if (CLI.CB && CLI.CB->isMustTailCall())
    report_fatal_error(
        "classic Macintosh Pascal calls with result slots do not support "
        "musttail");
  if (Outs.size() != CLI.getArgs().size())
    report_fatal_error(
        "classic Macintosh Pascal call argument metadata is inconsistent");

  // A caller-owned result slot prevents a normal sibling/tail call because the
  // caller must regain control to consume and release that slot.
  CLI.IsTailCall = false;

  SDValue Chain = CLI.Chain;
  SDValue Callee = CLI.Callee;
  MachineFunction &MF = DAG.getMachineFunction();

  // LLVM represents aggregate returns with a leading sret pointer. Classic
  // Pascal does not pass that pointer as a formal parameter: the result item is
  // outside the parameter area and is left for the caller. Analyze only the
  // source-level parameters and handle the result item explicitly below.
  const unsigned FirstFormal = HasSRet ? 1 : 0;
  SmallVector<ISD::OutputArg, 8> PascalOuts;
  PascalOuts.append(Outs.begin() + FirstFormal, Outs.end());

  SmallVector<Type *, 8> ArgTypes;
  for (unsigned I = FirstFormal, E = CLI.getArgs().size(); I != E; ++I)
    ArgTypes.push_back(CLI.getArgs()[I].Ty);

  if (ArgTypes.size() != PascalOuts.size())
    report_fatal_error(
        "classic Macintosh Pascal split arguments are not supported");

  SmallVector<CCValAssign, 16> ArgLocs;
  M68kCCState CCInfo(ArgTypes, CLI.CallConv, /*IsVarArg=*/false, MF,
                     ArgLocs, *DAG.getContext());
  CCInfo.AnalyzeCallOperands(PascalOuts, CC_M68k);

  const unsigned ArgumentBytes = CCInfo.getAlignedCallFrameSize();
  const unsigned TotalBytes = ArgumentBytes + ResultBytes;
  Chain = DAG.getCALLSEQ_START(Chain, TotalBytes, 0, DL);

  const M68kRegisterInfo *RegInfo = Subtarget.getRegisterInfo();
  SDValue StackPtr = DAG.getCopyFromReg(
      Chain, DL, RegInfo->getStackRegister(),
      getPointerTy(DAG.getDataLayout()));

  // The source-level Pascal result precedes the first parameter, so after the
  // left-to-right pushes it occupies the bytes immediately above all formal
  // arguments. Preserve its pre-call address across the call.
  SDValue ResultPtr = DAG.getNode(
      ISD::ADD, DL, getPointerTy(DAG.getDataLayout()), StackPtr,
      DAG.getIntPtrConstant(ArgumentBytes, DL));

  SDValue SRetDestination = HasSRet ? OutVals.front() : SDValue();
  SmallVector<SDValue, 8> MemOpChains;

  if (HasSRet && !AggregateResult.isInline()) {
    // Results larger than four bytes use a four-byte result item containing
    // the caller's destination pointer.
    MemOpChains.push_back(DAG.getStore(
        Chain, DL, SRetDestination, ResultPtr,
        MachinePointerInfo::getStack(MF, ArgumentBytes)));
  }

  for (unsigned I = 0, E = ArgLocs.size(); I != E; ++I) {
    const unsigned OutIndex = I + FirstFormal;
    ISD::ArgFlagsTy Flags = Outs[OutIndex].Flags;
    if (Flags.isInAlloca())
      report_fatal_error(
          "classic Macintosh Pascal calls do not support inalloca");

    const CCValAssign &VA = ArgLocs[I];
    if (!VA.isMemLoc())
      report_fatal_error(
          "classic Macintosh Pascal arguments must be stack assigned");

    const EVT LocVT = VA.getLocVT();
    SDValue Arg = OutVals[OutIndex];
    switch (VA.getLocInfo()) {
    default:
      llvm_unreachable("unknown classic Pascal argument location info");
    case CCValAssign::Full:
      break;
    case CCValAssign::SExt:
      Arg = DAG.getNode(ISD::SIGN_EXTEND, DL, LocVT, Arg);
      break;
    case CCValAssign::ZExt:
      Arg = DAG.getNode(ISD::ZERO_EXTEND, DL, LocVT, Arg);
      break;
    case CCValAssign::AExt:
      Arg = DAG.getNode(ISD::ANY_EXTEND, DL, LocVT, Arg);
      break;
    case CCValAssign::BCvt:
      Arg = DAG.getBitcast(LocVT, Arg);
      break;
    case CCValAssign::Indirect: {
      SDValue SpillSlot = DAG.CreateStackTemporary(VA.getValVT());
      int FI = cast<FrameIndexSDNode>(SpillSlot)->getIndex();
      Chain = DAG.getStore(
          Chain, DL, Arg, SpillSlot,
          MachinePointerInfo::getFixedStack(DAG.getMachineFunction(), FI));
      Arg = SpillSlot;
      break;
    }
    }

    MemOpChains.push_back(
        LowerMemOpCallTo(Chain, StackPtr, Arg, DL, DAG, VA, Flags));
  }

  if (!MemOpChains.empty())
    Chain = DAG.getNode(ISD::TokenFactor, DL, MVT::Other, MemOpChains);

  if (Callee->getOpcode() == ISD::GlobalAddress) {
    auto *G = cast<GlobalAddressSDNode>(Callee);
    const GlobalValue *GV = G->getGlobal();
    if (!GV->hasDLLImportStorageClass()) {
      const unsigned char OpFlags =
          Subtarget.classifyGlobalFunctionReference(GV);
      Callee = DAG.getTargetGlobalAddress(
          GV, DL, getPointerTy(DAG.getDataLayout()), G->getOffset(), OpFlags);
      if (OpFlags == M68kII::MO_GOTPCREL) {
        Callee = DAG.getNode(M68kISD::WrapperPC, DL,
                             getPointerTy(DAG.getDataLayout()), Callee);
        Callee = DAG.getLoad(
            getPointerTy(DAG.getDataLayout()), DL, DAG.getEntryNode(), Callee,
            MachinePointerInfo::getGOT(MF));
      }
    }
  } else if (auto *S = dyn_cast<ExternalSymbolSDNode>(Callee)) {
    const Module *Mod = MF.getFunction().getParent();
    const unsigned char OpFlags =
        Subtarget.classifyGlobalFunctionReference(nullptr, *Mod);
    Callee = DAG.getTargetExternalSymbol(
        S->getSymbol(), getPointerTy(DAG.getDataLayout()), OpFlags);
  }

  SmallVector<SDValue, 4> Ops;
  Ops.push_back(Chain);
  Ops.push_back(Callee);

  const uint32_t *Mask =
      RegInfo->getCallPreservedMask(MF, CLI.CallConv);
  assert(Mask && "missing classic Pascal call-preserved mask");
  Ops.push_back(DAG.getRegisterMask(Mask));

  Chain = DAG.getNode(M68kISD::CALL, DL, {MVT::Other, MVT::Glue}, Ops);
  SDValue InGlue = Chain.getValue(1);

  // The callee removes only its formal parameters. CALLSEQ_END releases the
  // remaining caller-owned result item. ResultPtr still names the old bytes;
  // the chain consumes them immediately after the glued call sequence.
  Chain = DAG.getCALLSEQ_END(Chain, TotalBytes, ArgumentBytes, InGlue, DL);

  if (HasSRet) {
    if (!AggregateResult.isInline())
      return Chain;

    // For one- through four-byte aggregates the result item contains the value
    // itself. LLVM's sret destination is separate, so copy only the actual
    // object bytes out of the word-rounded result item.
    SDValue SizeNode =
        DAG.getConstant(AggregateResult.ValueBytes, DL, MVT::i32);
    return DAG.getMemcpy(
        Chain, DL, SRetDestination, ResultPtr, SizeNode, Align(1),
        /*isVolatile=*/false, /*AlwaysInline=*/true,
        /*CI=*/nullptr, std::nullopt, MachinePointerInfo(),
        MachinePointerInfo());
  }

  SDValue Result = DAG.getLoad(
      CLI.Ins.front().VT, DL, Chain, ResultPtr,
      MachinePointerInfo::getStack(MF, ArgumentBytes));
  InVals.push_back(Result);
  return Result.getValue(1);
}

SDValue M68kTargetLowering::LowerFormalArguments(
    SDValue Chain, CallingConv::ID CCID, bool IsVarArg,
    const SmallVectorImpl<ISD::InputArg> &Ins, const SDLoc &DL,
    SelectionDAG &DAG, SmallVectorImpl<SDValue> &InVals) const {
  if (!isClassicPascalCC(CCID, Subtarget))
    return LowerFormalArgumentsBase(Chain, CCID, IsVarArg, Ins, DL, DAG,
                                    InVals);

  if (IsVarArg)
    report_fatal_error(
        "classic Macintosh Pascal variadic functions are not supported");

  MachineFunction &MF = DAG.getMachineFunction();
  Function &F = MF.getFunction();
  const bool HasSRet = !Ins.empty() && Ins.front().Flags.isSRet();

  if (!HasSRet) {
    if (getClassicPascalScalarResultSlotSize(F.getReturnType()) == ~0U)
      diagnoseUnsupportedClassicPascalScalarResult();
    return LowerFormalArgumentsBase(Chain, CCID, IsVarArg, Ins, DL, DAG,
                                    InVals);
  }

  rejectAdditionalSRetArguments(Ins);
  Type *SRetTy = F.getParamStructRetType(0);
  ClassicPascalAggregateResult AggregateResult =
      getClassicPascalAggregateResult(SRetTy, DAG.getDataLayout());

  // As in LowerCall, keep LLVM's hidden sret pointer out of the formal Pascal
  // parameter area. Analyze only the source-level parameters.
  SmallVector<ISD::InputArg, 8> PascalIns;
  PascalIns.append(Ins.begin() + 1, Ins.end());

  SmallVector<Type *, 8> ArgTypes;
  unsigned ArgNo = 0;
  for (Argument &Arg : F.args()) {
    if (ArgNo++ == 0)
      continue;
    ArgTypes.push_back(Arg.getType());
  }

  if (ArgTypes.size() != PascalIns.size())
    report_fatal_error(
        "classic Macintosh Pascal split arguments are not supported");

  SmallVector<CCValAssign, 16> ArgLocs;
  M68kCCState CCInfo(ArgTypes, CCID, /*IsVarArg=*/false, MF, ArgLocs,
                     *DAG.getContext());
  CCInfo.AnalyzeFormalArguments(PascalIns, CC_M68k);

  MachineFrameInfo &MFI = MF.getFrameInfo();
  auto *MMFI = MF.getInfo<M68kMachineFunctionInfo>();
  const unsigned StackSize = CCInfo.getStackSize();

  // Fixed-object offsets exclude the return address. The result item follows
  // the complete formal-parameter area and is never included in callee pop.
  const int ResultFI = MFI.CreateFixedObject(
      AggregateResult.SlotBytes, StackSize, /*IsImmutable=*/false,
      /*IsAliased=*/true);
  SDValue ResultItem =
      DAG.getFrameIndex(ResultFI, getPointerTy(DAG.getDataLayout()));

  SDValue SRetValue;
  if (AggregateResult.isInline()) {
    // The function body writes directly into the inline result item.
    SRetValue = ResultItem;
  } else {
    // Larger values receive the caller destination pointer stored in the
    // four-byte result item.
    SRetValue = DAG.getLoad(
        getPointerTy(DAG.getDataLayout()), DL, Chain, ResultItem,
        MachinePointerInfo::getFixedStack(MF, ResultFI));
  }
  InVals.push_back(SRetValue);

  for (unsigned I = 0, E = ArgLocs.size(); I != E; ++I) {
    const unsigned OriginalIndex = I + 1;
    const CCValAssign &VA = ArgLocs[I];
    if (!VA.isMemLoc())
      report_fatal_error(
          "classic Macintosh Pascal arguments must be stack assigned");

    SDValue ArgValue =
        LowerMemArgument(Chain, CCID, Ins, DL, DAG, VA, MFI, OriginalIndex);

    if (VA.getLocInfo() == CCValAssign::Indirect)
      ArgValue = DAG.getLoad(VA.getValVT(), DL, Chain, ArgValue,
                             MachinePointerInfo());

    InVals.push_back(ArgValue);
  }

  MMFI->setBytesToPopOnReturn(StackSize);
  MMFI->setArgumentStackSize(StackSize);
  return Chain;
}

bool M68kTargetLowering::CanLowerReturn(
    CallingConv::ID CCID, MachineFunction &MF, bool IsVarArg,
    const SmallVectorImpl<ISD::OutputArg> &Outs, LLVMContext &Context,
    const Type *RetTy) const {
  if (!isClassicPascalCC(CCID, Subtarget))
    return CanLowerReturnBase(CCID, MF, IsVarArg, Outs, Context, RetTy);
  if (IsVarArg)
    return false;

  // Aggregate source returns deliberately report false here so SelectionDAG
  // represents them with sret. The custom call/formal hooks then map that sret
  // pointer onto the native Pascal result item.
  const unsigned ResultBytes =
      getClassicPascalScalarResultSlotSize(RetTy);
  return ResultBytes != ~0U &&
         ((ResultBytes == 0 && Outs.empty()) ||
          (ResultBytes != 0 && Outs.size() == 1));
}

SDValue M68kTargetLowering::LowerReturn(
    SDValue Chain, CallingConv::ID CCID, bool IsVarArg,
    const SmallVectorImpl<ISD::OutputArg> &Outs,
    const SmallVectorImpl<SDValue> &OutVals, const SDLoc &DL,
    SelectionDAG &DAG) const {
  if (!isClassicPascalCC(CCID, Subtarget))
    return LowerReturnBase(Chain, CCID, IsVarArg, Outs, OutVals, DL, DAG);

  MachineFunction &MF = DAG.getMachineFunction();
  auto *MFI = MF.getInfo<M68kMachineFunctionInfo>();
  const unsigned ResultBytes =
      getClassicPascalScalarResultSlotSize(MF.getFunction().getReturnType());

  if (IsVarArg)
    report_fatal_error(
        "classic Macintosh Pascal variadic functions are not supported");
  if (ResultBytes == ~0U ||
      (ResultBytes == 0 ? !Outs.empty() || !OutVals.empty()
                        : Outs.size() != 1 || OutVals.size() != 1))
    diagnoseUnsupportedClassicPascalScalarResult();

  if (ResultBytes) {
    // Fixed incoming-object offsets exclude the return address. The complete
    // formal-argument byte count therefore names the caller-owned result slot.
    const int FI = MF.getFrameInfo().CreateFixedObject(
        ResultBytes, MFI->getArgumentStackSize(), /*IsImmutable=*/false,
        /*IsAliased=*/true);
    SDValue ResultPtr =
        DAG.getFrameIndex(FI, getPointerTy(DAG.getDataLayout()));
    Chain = DAG.getStore(
        Chain, DL, OutVals.front(), ResultPtr,
        MachinePointerInfo::getFixedStack(MF, FI));
  }

  SmallVector<SDValue, 2> RetOps;
  RetOps.push_back(Chain);
  RetOps.push_back(
      DAG.getTargetConstant(MFI->getBytesToPopOnReturn(), DL, MVT::i32));
  return DAG.getNode(M68kISD::RET, DL, MVT::Other, RetOps);
}

//===-- M68kClassicPascalResults.cpp - Classic Pascal calls --------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// Lower native classic Macintosh Pascal calls with caller-owned scalar,
/// floating-point, and aggregate result items.
///
//===----------------------------------------------------------------------===//

#include "M68kClassicPascalResults.h"
#include "M68kInstrInfo.h"
#include "M68kMachineFunction.h"
#include "M68kTargetMachine.h"

#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/MachineRegisterInfo.h"
#include "llvm/CodeGen/SelectionDAG.h"
#include "llvm/IR/GlobalValue.h"
#include "llvm/IR/Module.h"

#include <optional>

using namespace llvm;
using namespace llvm::M68kClassicPascal;

#include "M68kGenCallingConv.inc"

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
  const ClassicPascalDirectResult DirectResult =
      HasSRet ? ClassicPascalDirectResult()
              : getClassicPascalDirectResult(CLI.RetTy);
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
      HasSRet ? AggregateResult.SlotBytes : DirectResult.SlotBytes;

  // Preserve the established path exactly for classic Pascal procedures that
  // do not return a value.
  if (ResultBytes == 0)
    return LowerCallBase(CLI, InVals);

  if (!HasSRet &&
      (DirectResult.isUnsupported() ||
       !hasExpectedDirectResultParts(DirectResult, CLI.Ins)))
    diagnoseUnsupportedClassicPascalDirectResult();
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

  SDValue IndirectDirectResultStorage;
  std::optional<int> IndirectDirectResultFI;
  if (!HasSRet && DirectResult.Indirect) {
    const int FI = MF.getFrameInfo().CreateStackObject(
        DirectResult.ValueBytes, Align(2), /*isSpillSlot=*/false);
    IndirectDirectResultFI = FI;
    IndirectDirectResultStorage =
        DAG.getFrameIndex(FI, getPointerTy(DAG.getDataLayout()));
  }

  Chain = DAG.getCALLSEQ_START(Chain, TotalBytes, 0, DL);

  const M68kRegisterInfo *RegInfo = Subtarget.getRegisterInfo();
  SDValue StackPtr = DAG.getCopyFromReg(
      Chain, DL, RegInfo->getStackRegister(),
      getPointerTy(DAG.getDataLayout()));
  // Capture the call-frame base before the call even when there are no source
  // arguments whose stores would otherwise carry this dependency.
  Chain = StackPtr.getValue(1);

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
        MachinePointerInfo::getStack(MF, ArgumentBytes), Align(2)));
  } else if (!HasSRet && DirectResult.Indirect) {
    // Double results use the same pointer-item shape as other values larger
    // than four bytes. The temporary is an ordinary caller frame object, not
    // part of the transient call sequence.
    MemOpChains.push_back(DAG.getStore(
        Chain, DL, IndirectDirectResultStorage, ResultPtr,
        MachinePointerInfo::getStack(MF, ArgumentBytes), Align(2)));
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

  // Consume the caller-owned result before CALLSEQ_END releases its stack
  // storage. The end node intentionally is not glued directly to the call so
  // the loads or inline copy remain between the call and final adjustment.
  if (HasSRet) {
    if (AggregateResult.isInline()) {
      // For one- through four-byte aggregates the result item contains the
      // value itself. LLVM's sret destination is separate, so copy only the
      // actual object bytes out of the word-rounded result item.
      SDValue SizeNode =
          DAG.getConstant(AggregateResult.ValueBytes, DL, MVT::i32);
      Chain = DAG.getMemcpy(
          Chain, DL, SRetDestination, ResultPtr, SizeNode, Align(1),
          /*isVolatile=*/false, /*AlwaysInline=*/true,
          /*CI=*/nullptr, std::nullopt, MachinePointerInfo(),
          MachinePointerInfo::getStack(MF, ArgumentBytes));
    }
  } else if (DirectResult.Indirect) {
    assert(IndirectDirectResultFI &&
           "missing classic Pascal indirect direct-result storage");

    // M68k legalizes a double into two i32 call-result parts. Read the native
    // big-endian words in address order; TargetLowering::LowerCallTo rejoins
    // them into the source double after this hook returns.
    for (unsigned I = 0; I != DirectResult.NumParts; ++I) {
      const unsigned Offset = I * 4;
      SDValue PartPtr = IndirectDirectResultStorage;
      if (Offset)
        PartPtr = DAG.getNode(
            ISD::ADD, DL, getPointerTy(DAG.getDataLayout()), PartPtr,
            DAG.getIntPtrConstant(Offset, DL));
      SDValue Part = DAG.getLoad(
          CLI.Ins[I].VT, DL, Chain, PartPtr,
          MachinePointerInfo::getFixedStack(
              MF, *IndirectDirectResultFI, Offset),
          Align(2));
      InVals.push_back(Part);
      Chain = Part.getValue(1);
    }
  } else {
    SDValue Result = DAG.getLoad(
        CLI.Ins.front().VT, DL, Chain, ResultPtr,
        MachinePointerInfo::getStack(MF, ArgumentBytes), Align(2));
    InVals.push_back(Result);
    Chain = Result.getValue(1);
  }

  // The callee removed the formal parameters. Release the remaining native
  // Pascal result item only after its contents have been consumed.
  return DAG.getCALLSEQ_END(Chain, TotalBytes, ArgumentBytes, SDValue(), DL);
}
